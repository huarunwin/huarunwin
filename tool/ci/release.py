"""Release metadata and GitHub publication; no credentials are stored on disk."""

from contextlib import ExitStack
import hashlib
from http.client import HTTPException
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen
from uuid import uuid4
import zipfile

from android_release import ABIS, ABI_VERSION_OFFSETS, APPLICATION_ID


OUTPUT = Path("build/release")
HUB_UPDATES_URL = "https://raw.githubusercontent.com/huarunwin/huarunwin-hub/main/api/updates.json"
NUMBER = r"(?:0|[1-9][0-9]*)"
IDENTIFIER = rf"(?:{NUMBER}|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
VERSION = rf"({NUMBER}\.{NUMBER}\.{NUMBER})(-{IDENTIFIER}(?:\.{IDENTIFIER})*)?"
SEMVER = VERSION + r"(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?"
PACKAGES = ("macos-arm64.dmg", "macos-amd64.dmg",
            "windows-amd64-setup.exe", "windows-amd64.zip",
            "windows-arm64-setup.exe", "windows-arm64.zip", "android-armeabi-v7a.apk",
            "android-arm64-v8a.apk", "android-x86_64.apk", "android-signing.json",
            "linux-amd64.tar.gz", "proxy-source.tar.gz")


def validate_channel(data):
    if not isinstance(data, dict):
        raise ValueError("Update channel must be an object")
    published = data.get("publishedVersion")
    if ("publishedVersion" not in data
            or (published is not None
                and (not isinstance(published, str) or not re.fullmatch(VERSION, published)))):
        raise ValueError("publishedVersion must be a semantic version without build metadata")
    releases = data.get("releases")
    if not isinstance(releases, list):
        raise ValueError("Update channel must contain a releases array")
    versions = set()
    for entry in releases:
        if not isinstance(entry, dict):
            raise ValueError("Each changelog entry must be an object")
        version = entry.get("version")
        if not isinstance(version, str) or not re.fullmatch(VERSION, version):
            raise ValueError("Each changelog version must be a semantic version without build metadata")
        if version in versions:
            raise ValueError(f"Duplicate changelog version: {version}")
        versions.add(version)
        changes = entry.get("changes")
        if (not isinstance(changes, list) or not changes
                or any(not isinstance(item, str) or not item.strip() for item in changes)):
            raise ValueError(f"Changelog for {version} must contain non-empty changes")
    if published is not None and published not in versions:
        raise ValueError(f"publishedVersion {published} has no changelog")
    return data


def tag_version(tag):
    parsed = re.fullmatch(rf"v({NUMBER}\.{NUMBER}\.{NUMBER})", tag)
    if not parsed:
        raise ValueError("Release tags must use vX.Y.Z, for example v0.1.0, without suffixes")
    return parsed[1]


def validate_hub_changelog(data, version, *, channel="release", required=True):
    entry = data.get(channel) if isinstance(data, dict) else None
    try:
        validate_channel(entry)
    except ValueError as error:
        raise ValueError(f"Invalid Hub api/updates.json {channel} channel: {error}") from error
    for release in entry["releases"]:
        if release["version"] == version:
            return release["changes"]
    if required:
        raise ValueError(f"Missing Hub changelog for {version}; publish its {channel}.releases entry "
                         "to huarunwin-hub/main/api/updates.json before creating the tag")
    return []


def read_hub_updates():
    # Check the public feed, not an unpushed sibling checkout or a private API response.
    request = Request(HUB_UPDATES_URL, headers={"Accept": "application/json", "Cache-Control": "no-cache"})
    try:
        with urlopen(request, timeout=30) as response:
            return json.load(response)
    except (URLError, TimeoutError, json.JSONDecodeError, UnicodeDecodeError) as error:
        raise ValueError(f"Cannot validate Hub api/updates.json at {HUB_UPDATES_URL}: {error}") from error


def check_tag(tag):
    version = tag_version(tag)
    validate_hub_changelog(read_hub_updates(), version)
    return version


def metadata(env, pubspec, updates):
    match = re.search(r"^version:\s*[\"']?([^\s\"']+)", pubspec, re.MULTILINE)
    base = re.fullmatch(SEMVER, match[1]) if match else None
    if not base:
        raise ValueError("pubspec.yaml must contain a semantic version")
    ref = env["GITHUB_REF"]
    if ref == "refs/heads/pre":
        tag, pre, version = "pre", True, base[1]
    elif ref.startswith("refs/tags/") and ref != "refs/tags/pre":
        tag = ref.removeprefix("refs/tags/")
        version = tag_version(tag)
        pre = False
    else:
        raise ValueError("Only refs/heads/pre and formal version tags can be released")
    sha = env["GITHUB_SHA"]
    number = env["GITHUB_RUN_NUMBER"]
    if not re.fullmatch(r"[0-9a-f]{40}", sha) or not number.isdecimal() or int(number) < 1:
        raise ValueError("Invalid GitHub build identity")
    # The rolling tag controls publication only. All packages use the same
    # version, signing identity and update channel as the matching formal tag.
    stem = f"HuarunWin-{version}"
    changes = validate_hub_changelog(updates, version, required=not pre)
    return dict(tag=tag, prerelease=pre, sha=sha, build_name=version,
                build_number=number, asset_stem=stem, app_version=version,
                version=f"v{version}", changes=changes, update_channel="release",
                assets=[f"{stem}-{suffix}" for suffix in PACKAGES]
                + [f"{stem}.sha256"])


class GitHub:
    def __init__(self, repo, token):
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
            raise ValueError("Invalid repository")
        self.root = f"https://api.github.com/repos/{repo}"
        self.token = token

    def request(self, method, path, data=None, missing_ok=False, asset=None):
        url = path if path.startswith("https://") else self.root + path
        headers = {"Authorization": f"Bearer {self.token}",
                   "Accept": "application/vnd.github+json",
                   "X-GitHub-Api-Version": "2022-11-28"}
        if asset:
            headers.update({"Content-Type": "application/octet-stream",
                            "Content-Length": str(asset.stat().st_size)})
            with asset.open("rb") as stream:
                return self._send(Request(url, data=stream, headers=headers, method=method))
        if data is not None:
            data = json.dumps(data).encode()
            headers["Content-Type"] = "application/json"
        return self._send(Request(url, data=data, headers=headers, method=method), missing_ok)

    @staticmethod
    def _send(request, missing_ok=False):
        try:
            with urlopen(request, timeout=120) as response:
                content = response.read()
                return json.loads(content) if content else None
        except HTTPError as error:
            if missing_ok and error.code == 404:
                return None
            raise RuntimeError(f"GitHub API returned HTTP {error.code}") from None


def current_commit(api, tag, *, published=False):
    ref = "heads/pre" if tag == "pre" and not published else "tags/" + quote(tag, safe="")
    obj = api.request("GET", "/git/ref/" + ref)["object"]
    for _ in range(8):
        if obj["type"] == "commit":
            return obj["sha"]
        if obj["type"] != "tag":
            break
        obj = api.request("GET", "/git/tags/" + obj["sha"])["object"]
    raise ValueError("Tag does not point to a commit")


def release_notes(info, run_url):
    repository_url = run_url.split("/actions/runs/", 1)[0]
    repository = repository_url.removeprefix("https://github.com/")
    tag = quote(info["tag"], safe="")
    download_root = f"{repository_url}/releases/download/{tag}"
    counter = "https://img.shields.io/github/downloads/" + repository + f"/{tag}/total?" + urlencode({
        "label": f'downloads@{info["app_version"]}', "logo": "github", "style": "flat-square",
    })
    groups = (
        ("Android", "android", (
            ("APK", "ARM64", "android-arm64-v8a.apk", "2E7D32"),
            ("APK", "ARMv7", "android-armeabi-v7a.apk", "43A047"),
            ("APK", "x64", "android-x86_64.apk", "66BB6A"),
        )),
        ("Linux", "", (
            ("tar.gz", "amd64", "linux-amd64.tar.gz", "FCC624"),
        )),
        ("Windows", "", (
            ("Setup", "x64", "windows-amd64-setup.exe", "0078D4"),
            ("Portable", "x64", "windows-amd64.zip", "408CBF"),
            ("Setup", "ARM64", "windows-arm64-setup.exe", "0078D4"),
            ("Portable", "ARM64", "windows-arm64.zip", "408CBF"),
        )),
        ("macOS 13+", "apple", (
            ("DMG", "Apple Silicon", "macos-arm64.dmg", "333333"),
            ("DMG", "Intel x64", "macos-amd64.dmg", "0071E3"),
        )),
    )
    rows = []
    for platform, logo, packages in groups:
        buttons = []
        for label, architecture, suffix, color in packages:
            name = f'{info["asset_stem"]}-{suffix}'
            if name not in info["assets"]:
                continue
            parameters = dict(label=label, message=architecture, color=color, style="flat-square")
            if logo:
                parameters.update(logo=logo, logoColor="white")
            badge = "https://img.shields.io/static/v1?" + urlencode(parameters)
            buttons.append(f"[![{platform} {label} {architecture}]({badge})]({download_root}/{name})")
        if buttons:
            rows.append(f"| {platform} | " + "<br>".join(buttons) + " |")
    changes = "\n".join(f"- {change}" for change in info["changes"])
    changelog_notes = f"## 更新日志\n\n{changes}\n\n" if changes else ""
    macos_notes = ""
    if any(name.endswith(("-macos-arm64.dmg", "-macos-amd64.dmg")) for name in info["assets"]):
        macos_notes = """
## 常见问题排查

**macOS 提示“应用已损坏，无法打开”或“无法验证开发者”？**

macOS 安装包目前使用 ad-hoc 签名，尚未接入 Apple Developer ID 签名和公证，首次打开时可能被 Gatekeeper 拦截。确认安装包来自本项目 GitHub Releases，并核对 `.sha256` 附件中的校验值后，可以按以下方式处理：

1. 将应用拖入“应用程序”文件夹，打开“终端”，执行：

   ```sh
   xattr -rd com.apple.quarantine "/Applications/华润赢.app"
   ```

   > 旧版应用名仍为 `HuarunWin.app`（如 v0.2.0）时，请将路径改为 `/Applications/HuarunWin.app`；自行改名或安装到其他位置时，按实际路径调整。仅在提示权限不足时，在命令前加 `sudo`。

2. 或者在“系统设置 → 隐私与安全性”中点击“仍要打开”（如系统提供此按钮），按提示确认。

上述命令仅移除该应用的下载隔离标记，不等于签名或公证，也不能修复安装包损坏、无效签名或架构不兼容。仍无法打开时，请重新下载与设备架构对应的安装包。
"""
    return (f"[![GitHub 下载量]({counter})]({repository_url}/releases/tag/{tag})\n\n"
            f"{changelog_notes}## 下载\n\n按设备系统和架构选择安装包：\n\n"
            "| 平台 | 下载 |\n| --- | --- |\n" + "\n".join(rows)
            + "\n\nWindows：x64 适用于 Windows 10 1809 及以上，ARM64 适用于 Windows 11。"
            "Setup 为安装版，Portable 需完整解压后运行 `huarunwin.exe`。\n"
            "Linux amd64 需要 GTK 3 和 libsecret。"
            f'请先安装[运行依赖]({repository_url}/blob/{info["sha"]}/docs/installation.md#linux-运行与安装)，'
            "再解压 tar.gz 并运行 `huarunwin`。\n"
            + macos_notes
            + f'\n[对应源码]({repository_url}/tree/{info["sha"]}) '
            f'· [源码 ZIP]({repository_url}/archive/{info["sha"]}.zip) '
            f'· [代理依赖源码]({download_root}/{info["asset_stem"]}-proxy-source.tar.gz) '
            f'· [GPL-3.0-only]({repository_url}/blob/{info["sha"]}/LICENSE) '
            f'· [构建记录]({run_url})\n\n'
            f'[Android 证书指纹]({download_root}/{info["asset_stem"]}-android-signing.json) '
            f'· [SHA-256 校验值]({download_root}/{info["asset_stem"]}.sha256)')


def sha256_of(stream):
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    return digest.hexdigest()


def file_digest(path):
    with path.open("rb") as stream:
        return sha256_of(stream)


def verify_upload(asset, path, upload_name):
    if (asset.get("name") != upload_name or asset.get("size") != path.stat().st_size
            or asset.get("state") != "uploaded"):
        raise ValueError(f"GitHub did not accept the complete asset: {path.name}")
    digest = file_digest(path)
    if asset.get("digest") != "sha256:" + digest:
        raise ValueError(f"GitHub upload digest mismatch: {path.name}")
    return digest


def public_asset(url, *, byte_limit=None):
    # Public links must work without a runner token, including any CDN redirect.
    request = Request(url, headers={"Cache-Control": "no-cache"})
    for attempt in range(4):
        try:
            with urlopen(request, timeout=120) as response:
                if byte_limit is None:
                    return sha256_of(response)
                data = response.read(byte_limit + 1)
                if len(data) > byte_limit:
                    raise ValueError("Unexpected public download size")
                return data
        except (OSError, URLError, HTTPException):
            if attempt == 3:
                # Redirects can include short-lived signed CDN parameters.
                raise ValueError(f"Cannot download {url.split('/')[-1]} anonymously") from None
            time.sleep(3 * 2 ** attempt)


def verify_client_source(repo, sha):
    """Before publication, compare the public ZIP with exactly what Git exports."""
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("Invalid source commit")
    prefix = f"{repo.split('/')[-1]}-{sha}/"
    local = subprocess.check_output(["git", "archive", "--format=zip", f"--prefix={prefix}", sha])
    data = public_asset(f"https://github.com/{repo}/archive/{sha}.zip",
                        byte_limit=len(local) * 2 + 1024 * 1024)
    with zipfile.ZipFile(io.BytesIO(local)) as expected, zipfile.ZipFile(io.BytesIO(data)) as public:
        files = {entry.filename: entry for entry in expected.infolist() if not entry.is_dir()}
        names = [entry.filename for entry in public.infolist() if not entry.is_dir()]
        if not files or len(names) != len(files) or set(names) != set(files):
            raise ValueError("Public source ZIP has missing, duplicate or unexpected files")
        for path, entry in files.items():
            if (public.getinfo(path).file_size != entry.file_size
                    or public.read(path) != expected.read(entry)):
                raise ValueError(f"Public source ZIP differs from Git: {path}")
    print(f"Verified public client source ZIP: {len(files)} files")


def verify_preview_downloads(run_url, digests):
    # Same-version replacements are verified under temporary names first.
    # Keep the last working tag and links until every new file is readable.
    project = run_url.split("/actions/runs/", 1)[0]
    for name, digest in digests.items():
        if public_asset(f"{project}/releases/download/pre/{name}") != digest:
            raise ValueError(f"Preview download digest mismatch: {name}")


def verify_public(api, repo, info, run_url, checksums_path):
    tag = quote(info["tag"], safe="")
    release = api.request("GET", f"/releases/tags/{tag}")
    body = release.get("body") or ""
    if (release.get("draft") or release.get("prerelease") != info["prerelease"]
            or release.get("tag_name") != info["tag"]
            or current_commit(api, info["tag"], published=True) != info["sha"]):
        raise ValueError("Public release identity does not match this build")
    remote = {asset["name"]: asset for asset in release["assets"]}
    if set(info["assets"]) != set(remote) or len(remote) != len(release["assets"]):
        raise ValueError("Unexpected public release attachment list")
    project = f"https://github.com/{repo}"
    root = f"{project}/releases/download/{tag}/"
    links = [f'{project}/tree/{info["sha"]}', f'{project}/archive/{info["sha"]}.zip',
             f'{project}/blob/{info["sha"]}/LICENSE', *(root + name for name in info["assets"])]
    if any(f"]({url})" not in body for url in links):
        raise ValueError("Missing source, license or download link in public release")
    runs = re.findall(r"\[构建记录\]\(" + re.escape(project) + r"/actions/runs/([0-9]+)\)", body)
    if len(runs) != 1:
        raise ValueError("Missing or ambiguous public build record")
    same_run = run_url == f"{project}/actions/runs/{runs[0]}"
    build_number = int(info["build_number"])
    if not same_run:
        # A second dispatch on a published version must verify the retained
        # packages against the original build number, never republish them.
        if info["prerelease"]:
            raise ValueError("Published preview belongs to a different run")
        original = api.request("GET", f"/actions/runs/{runs[0]}")
        if original.get("head_sha") != info["sha"] or original.get("run_number", 0) < 1:
            raise ValueError("Published build record has a different source")
        build_number = original["run_number"]
    checksum_name = info["assets"][-1]
    checksums = public_asset(root + checksum_name, byte_limit=64 * 1024)
    if same_run and checksums != checksums_path.read_bytes():
        raise ValueError("Public checksums do not match the locally verified packages")
    expected = {}
    for line in checksums.decode("ascii").splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})  (\S+)", line)
        if not match or match[2] in expected:
            raise ValueError("Invalid public checksum manifest")
        expected[match[2]] = match[1]
    if set(expected) != set(info["assets"][:-1]):
        raise ValueError("Missing or unexpected checksum entries")
    expected[checksum_name] = hashlib.sha256(checksums).hexdigest()
    signing_name = info["asset_stem"] + "-android-signing.json"
    for name, digest in expected.items():
        asset = remote[name]
        if (asset["state"] != "uploaded" or asset["size"] <= 0
                or asset.get("digest") != "sha256:" + digest):
            raise ValueError(f"Public attachment metadata mismatch: {name}")
        if name == checksum_name:
            continue
        if name == signing_name:
            data = public_asset(root + name, byte_limit=64 * 1024)
            actual = hashlib.sha256(data).hexdigest()
            signing = json.loads(data)
        else:
            actual = public_asset(root + name)
        if actual != digest:
            raise ValueError(f"Public download digest mismatch: {name}")
        print(f"Verified public download: {name}")
    verify_signing_manifest(info, signing, expected, build_number)


def verify_signing_manifest(info, signing, expected, build_number):
    records = {record["file"]: record for record in signing["packages"]}
    if (signing["channel"] != info["update_channel"] or len(records) != len(ABIS)
            or len(signing["packages"]) != len(records)):
        raise ValueError("Unexpected public Android signing manifest")
    certificates = set()
    for abi, arch in ABIS.items():
        name = f'{info["asset_stem"]}-android-{abi}.apk'
        record = records.get(name, {})
        if (record.get("applicationId") != APPLICATION_ID or record.get("arch") != arch
                or record.get("platform") != "Android"
                or record.get("version") != info["app_version"] or record.get("sha256") != expected[name]
                or record.get("versionCode") != build_number + ABI_VERSION_OFFSETS[abi]
                or not re.fullmatch(r"[0-9a-f]{64}", record.get("certificateSha256", ""))):
            raise ValueError(f"Unexpected public Android signing record: {name}")
        certificates.add(record["certificateSha256"])
    if len(certificates) != 1:
        raise ValueError("Android split APKs must share the same signing identity")


def verify_packages(info, directory):
    names = info["assets"][:-1]
    if set(p.name for p in directory.iterdir()) != set(names):
        raise ValueError("Missing or unexpected package files")
    digests = {}
    for name in names:
        path = directory / name
        if not path.is_file() or path.stat().st_size == 0:
            raise ValueError(f"Missing or empty package: {name}")
        digests[name] = file_digest(path)
        print(f"Verified {name}: {path.stat().st_size} bytes")
    signing = json.loads((directory / f'{info["asset_stem"]}-android-signing.json').read_text())
    verify_signing_manifest(info, signing, digests, int(info["build_number"]))
    (directory / info["assets"][-1]).write_text(
        "".join(f"{digest}  {name}\n" for name, digest in digests.items()), encoding="ascii")


def publish(api, info, directory, run_url):
    paths = [directory / name for name in info["assets"]]
    for path in paths:
        if not path.is_file() or not path.stat().st_size:
            raise ValueError(f"Missing or empty release asset: {path.name}")
    if current_commit(api, info["tag"]) != info["sha"]:
        print("Source has advanced; skipping this outdated release.")
        return False

    release = api.request("GET", "/releases/tags/" + quote(info["tag"], safe=""), missing_ok=True)
    created = release is None
    if created:
        release = api.request("POST", "/releases", {
            "tag_name": info["tag"], "target_commitish": info["sha"], "draft": True,
            "prerelease": info["prerelease"], "name": info["version"],
        })
    endpoint = f'/releases/{release["id"]}'
    old_assets = release.get("assets", [])
    with ExitStack() as rollback:
        if created:
            rollback.callback(api.request, "DELETE", endpoint)
        existing = {asset["name"]: asset for asset in old_assets}
        existing_names = set(existing)
        body = release.get("body") or ""
        if info["tag"] != "pre" and not release.get("draft"):
            if info["sha"] not in body:
                raise ValueError("This version is already published from a different commit; use a new version")
            if not set(info["assets"]).issubset(existing_names):
                raise ValueError("Published release has incomplete assets; inspect it before retrying")
            print("This version is already published; retaining its packages and release notes.")
            return True
        if (set(info["assets"]).issubset(existing_names) and not release.get("draft")
                and re.search(re.escape(run_url) + r"(?![0-9])", body) and info["sha"] in body):
            obsolete = [asset for asset in old_assets if asset["name"] not in info["assets"]]
            if obsolete:
                verify_preview_downloads(run_url, {p.name: file_digest(p) for p in paths})
                if current_commit(api, info["tag"]) != info["sha"]:
                    raise ValueError("Source advanced before preview cleanup")
                for asset in obsolete:
                    api.request("DELETE", f'/releases/assets/{asset["id"]}')
            print("This build is already published.")
            return True
        rolling = info["tag"] == "pre" and not created and not release.get("draft")
        if rolling and info["sha"] in body:
            previous = re.search(r"/actions/runs/([0-9]+)\)", body)
            if previous:
                run = api.request("GET", f"/actions/runs/{previous[1]}")
                if run["run_number"] > int(info["build_number"]):
                    print("A newer build of this commit is already published.")
                    return False
        conflicts = existing_names.intersection(info["assets"])
        if conflicts and not rolling:
            raise ValueError("Incomplete release with conflicting assets; inspect it before retrying")

        # GitHub requires unique filenames within each release. Keep all old
        # assets live while uploading and checking the new set anonymously.
        nonce = uuid4().hex
        upload = release["upload_url"].split("{", 1)[0]
        uploaded_digests = {}
        replacements = []
        for path in paths:
            name = path.name
            staged = f"upload-{nonce}-{name}" if name in conflicts else name
            asset = api.request("POST", upload + "?" + urlencode({"name": staged}), asset=path)
            if not created:
                rollback.callback(api.request, "DELETE", f'/releases/assets/{asset["id"]}')
            uploaded_digests[staged] = verify_upload(asset, path, staged)
            if staged != name:
                replacements.append((name, staged, asset["id"]))
        if rolling:
            verify_preview_downloads(run_url, uploaded_digests)
        if current_commit(api, info["tag"]) != info["sha"]:
            raise ValueError("Source changed during upload; previous release retained")

        # Swap each pair in turn, checksums last. Reverse completed renames on
        # failure before discarding staged uploads. Old IDs survive until commit.
        for name, staged, new_id in replacements:
            old_url = f'/releases/assets/{existing[name]["id"]}'
            new_url = f"/releases/assets/{new_id}"
            api.request("PATCH", old_url, {"name": f"previous-{nonce}-{name}"})
            rollback.callback(api.request, "PATCH", old_url, {"name": name})
            api.request("PATCH", new_url, {"name": name})
            rollback.callback(api.request, "PATCH", new_url, {"name": staged})
        if replacements:
            verify_preview_downloads(run_url, {name: uploaded_digests[staged]
                                               for name, staged, _ in replacements})
            if current_commit(api, "pre") != info["sha"]:
                raise ValueError("Source advanced during preview replacement")

        if info["tag"] == "pre":
            ref = api.request("GET", "/git/ref/tags/pre", missing_ok=True)
            if ref:
                api.request("PATCH", "/git/refs/tags/pre", {"sha": info["sha"], "force": True})
                rollback.callback(api.request, "PATCH", "/git/refs/tags/pre",
                                  {"sha": ref["object"]["sha"], "force": True})
            else:
                api.request("POST", "/git/refs", {"ref": "refs/tags/pre", "sha": info["sha"]})
                rollback.callback(api.request, "DELETE", "/git/refs/tags/pre")
        api.request("PATCH", endpoint, {
            "name": info["version"], "body": release_notes(info, run_url),
            "draft": False, "prerelease": info["prerelease"],
            "make_latest": "false" if info["prerelease"] else "legacy",
        })
        rollback.pop_all()
    # Remove obsolete packages only after the new build has been published.
    for asset in old_assets:
        api.request("DELETE", f'/releases/assets/{asset["id"]}')
    return True


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "check-tag":
        version = check_tag(sys.argv[2])
        print(f"Public Hub changelog is ready for v{version}.")
        return
    command = sys.argv[1] if len(sys.argv) == 2 else ""
    if command == "validate":
        ref = os.environ.get("GITHUB_REF", "")
        if ref.startswith("refs/tags/") and ref != "refs/tags/pre":
            check_tag(ref.removeprefix("refs/tags/"))
            print("Public Hub changelog is valid.")
        else:
            print("No formal tag; prepared Hub changelog is not required.")
    elif command == "metadata":
        info = metadata(os.environ, Path("pubspec.yaml").read_text(),
                        read_hub_updates())
        OUTPUT.mkdir(parents=True, exist_ok=True)
        (OUTPUT / "metadata.json").write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n")
        if os.environ.get("GITHUB_OUTPUT"):
            with open(os.environ["GITHUB_OUTPUT"], "a") as output:
                for key in ("build_name", "build_number", "asset_stem", "update_channel"):
                    output.write(f"{key}={info[key]}\n")
        print(f'Release: {info["tag"]}; version: {info["version"]}; native version: {info["build_name"]}')
    elif command == "publish":
        info = json.loads((OUTPUT / "metadata.json").read_text())
        # Recompute identity instead of trusting metadata left by a previous job.
        if info != metadata(os.environ, Path("pubspec.yaml").read_text(),
                            read_hub_updates()):
            raise ValueError("Release metadata does not match this run")
        repo = os.environ["GITHUB_REPOSITORY"]
        url = f'https://github.com/{repo}/actions/runs/{os.environ["GITHUB_RUN_ID"]}'
        packages = OUTPUT / "packages"
        verify_packages(info, packages)
        api = GitHub(repo, os.environ["GH_TOKEN"])
        verify_client_source(repo, info["sha"])
        result = publish(api, info, packages, url)
        if result:
            verify_public(api, repo, info, url, packages / info["assets"][-1])
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
                summary.write(f'[Release](https://github.com/{repo}/releases/tag/{quote(info["tag"], safe="")})\n'
                              if result else "源码已有更新，本次未覆盖 Release。\n")
    else:
        raise ValueError("Usage: python3 tool/ci/release.py validate|metadata|publish|check-tag vX.Y.Z")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Release failed: {error}")
