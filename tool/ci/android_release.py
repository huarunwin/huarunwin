"""Build Android releases with an existing signing identity and verify each APK."""

import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

from build import OFFLINE_DOCUMENTS, flutter_command


ROOT = Path(__file__).resolve().parents[2]
APPLICATION_ID = "win.huarun.huarunwin"
ABIS = {"armeabi-v7a": "armv7", "arm64-v8a": "arm64", "x86_64": "x64"}
ELF_TYPES = {"armeabi-v7a": (1, 40), "arm64-v8a": (2, 183), "x86_64": (2, 62)}
VERSION_ASSET = "third_party/FlClash/pubspec.yaml"
CA_ASSET = "assets/proxy/ca-certificates.crt"
PROXY_LIBRARIES = ("libconcord.so", "libconcord_tsnet.so", "libcore_jni.so", "libnative.so", "libsqlite3.so")
# Flutter 3.50.3 split APK codes: ABI_VERSION * 1000 + build number.
# Recheck the pinned Flutter Gradle plugin when upgrading .fvmrc.
ABI_VERSION_OFFSETS = {"armeabi-v7a": 1000, "arm64-v8a": 2000, "x86_64": 4000}
SECRETS = ("ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS",
           "ANDROID_KEY_PASSWORD", "ANDROID_SIGNING_CERT_SHA256")


def certificate_digest(value: str) -> str:
    digest = value.replace(":", "").strip().lower()
    if not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise ValueError("ANDROID_SIGNING_CERT_SHA256 must be the release certificate SHA-256")
    return digest


def property_value(value: str) -> str:
    # java.util.Properties reads Latin-1 and treats backslashes as escapes.
    encoded = []
    for character in value:
        if character in "\\:=#! ":
            encoded.append("\\" + character)
        elif character == "\n":
            encoded.append("\\n")
        elif character == "\r":
            encoded.append("\\r")
        elif character == "\t":
            encoded.append("\\t")
        elif ord(character) > 126:
            units = character.encode("utf-16-be")
            encoded.extend(f"\\u{int.from_bytes(units[i:i + 2], 'big'):04x}"
                           for i in range(0, len(units), 2))
        else:
            encoded.append(character)
    return "".join(encoded)


def android_sdk() -> Path:
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if not sdk:
        raise ValueError("Set ANDROID_HOME to the Android SDK")
    return Path(sdk)


def sdk_tool(name: str) -> Path:
    candidates = [path for path in (android_sdk() / "build-tools").glob(f"*/{name}")
                  if re.fullmatch(r"\d+(?:\.\d+)*", path.parent.name)]
    if not candidates:
        raise ValueError(f"Android SDK build-tools must provide {name}")
    return max(candidates, key=lambda path: tuple(map(int, path.parent.name.split("."))))


def verify_release_libraries(apk: Path, abi: str) -> None:
    """zipalign checks ZIP offsets, not the LOAD segments of the packaged libraries."""
    toolchains = android_sdk() / "ndk/28.2.13676358/toolchains/llvm/prebuilt"
    reader = next(toolchains.glob("*/bin/llvm-readelf"), None)
    if not reader:
        raise ValueError("Install the pinned Android NDK with llvm-readelf")
    with zipfile.ZipFile(apk) as archive, tempfile.TemporaryDirectory() as temp:
        entries = [entry for entry in archive.infolist()
                   if entry.filename.startswith(f"lib/{abi}/") and entry.filename.endswith(".so")]
        names = {entry.filename for entry in entries}
        required = {f"lib/{abi}/{name}" for name in ("libapp.so", "libflutter.so", *PROXY_LIBRARIES)}
        if len(names) != len(entries) or not required.issubset(names):
            raise ValueError("Missing or duplicate native libraries in the release APK")
        library = Path(temp) / "library.so"
        for entry in entries:
            with archive.open(entry) as source, library.open("wb") as target:
                shutil.copyfileobj(source, target)
            headers = subprocess.check_output([reader, "-lW", library], text=True)
            loads = [line.split() for line in headers.splitlines() if line.strip().startswith("LOAD ")]
            # Android's 16 KiB page targets are 64-bit. Keep the stricter
            # build requirement for our Concord and JNI libraries on every ABI.
            core = Path(entry.filename).name in {"libconcord.so", "libconcord_tsnet.so", "libcore_jni.so"}
            minimum = 4096 if abi == "armeabi-v7a" and not core else 16384
            if not loads or any(int(row[-1], 16) < minimum for row in loads):
                raise ValueError(f"APK library does not support {minimum // 1024} KiB pages: {entry.filename}")


def verify_payload(apk: Path, abi: str, manifest: str) -> None:
    """Verify the shipped split rather than an intermediate jniLibs directory."""
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        architectures = {name.split('/')[1] for name in names
                         if name.startswith('lib/') and name.endswith('.so')}
        if architectures != {abi}:
            raise ValueError("APK native architecture does not match its asset name")
        libraries = [name for name in names if name.startswith("lib/") and name.endswith(".so")]
        for library in PROXY_LIBRARIES:
            if libraries.count(f"lib/{abi}/{library}") != 1:
                raise ValueError(f"Missing or duplicate proxy library: {library}")
        for path in libraries:
            with archive.open(path) as stream:
                header = stream.read(20)
            if (len(header) < 20 or header[:4] != b"\x7fELF" or header[5] != 1 or
                    (header[4], int.from_bytes(header[18:20], "little")) != ELF_TYPES[abi]):
                raise ValueError(f"Wrong ELF architecture: {path}")
        bundle = (ROOT / CA_ASSET).read_bytes()
        asset = "assets/flutter_assets/" + CA_ASSET
        if (not bundle or names.count(asset) != 1 or archive.read(asset) != bundle
                or bundle not in archive.read(f"lib/{abi}/libconcord.so")):
            raise ValueError("Missing or stale CA bundle in Flutter or Concord")
        for name in (*OFFLINE_DOCUMENTS, VERSION_ASSET):
            path = "assets/flutter_assets/" + name
            if names.count(path) != 1 or archive.read(path) != (ROOT / name).read_bytes():
                raise ValueError(f"Missing or stale offline document: {name}")
    # Stop at the next sibling. Permissions or exported flags on a receiver
    # following this service must not satisfy the service's own checks.
    services = re.finditer(r"^( *)E: service\b(.*?)(?=^\1E: |\Z)", manifest, re.M | re.S)
    vpn = []
    for service in services:
        block = service[2]
        attributes = re.split(r"(?m)^ *E: ", block, maxsplit=1)[0]
        if re.search(r'E: action\b[^\n]*\n *A: android:name\([^)]+\)="android\.net\.VpnService"', block):
            vpn.append(attributes)
    if len(vpn) != 1:
        raise ValueError("Expected one Android VPN service")
    attributes = vpn[0]
    if (not re.search(r'android:name\([^)]+\)="com\.follow\.clash\.service\.VpnService"', attributes)
            or not re.search(r'android:permission\([^)]+\)="android\.permission\.BIND_VPN_SERVICE"', attributes)
            or not re.search(r"android:exported\([^)]+\)=\(type 0x12\)0x0\b", attributes)):
        raise ValueError("Missing or unsafe Android VPN service")


def verify_apk(apk: Path, version: str, build_number: int,
               expected_certificate: str, abi: str, *, channel: str = "release") -> dict:
    if channel not in {"debug", "release"}:
        raise ValueError("Unknown Android signing channel")
    result = subprocess.run([str(sdk_tool("apksigner")), "verify", "--verbose", "--print-certs", str(apk)],
                            text=True, capture_output=True, check=True)
    signer_count = re.search(r"^Number of signers:\s*(\d+)\s*$", result.stdout, re.MULTILINE)
    # Recent build-tools print scheme-specific labels, e.g. "V2 Signer:".
    # A single signer may be repeated across schemes; never include a source stamp.
    certificates = {certificate_digest(value) for value in re.findall(
        r"^(?:Signer #\d+|V\d+(?:\.\d+)? Signer(?: #\d+)?):? certificate SHA-256 digest: ([0-9a-fA-F]+)\s*$",
        result.stdout, re.MULTILINE | re.IGNORECASE)}
    if not signer_count or int(signer_count[1]) != 1 or certificates != {expected_certificate}:
        raise ValueError("APK signing certificate does not match the configured release identity")
    if channel == "release" and re.search(
            r"certificate DN:.*CN=Android Debug(?:,|$)", result.stdout, re.IGNORECASE | re.MULTILINE):
        raise ValueError("A debug signing certificate cannot be published to the release channel")
    badging = subprocess.run([str(sdk_tool("aapt")), "dump", "badging", str(apk)],
                             text=True, capture_output=True, check=True).stdout
    package = re.search(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging, re.MULTILINE)
    if (not package or package[1] != APPLICATION_ID or package[3] != version
            or int(package[2]) != build_number + ABI_VERSION_OFFSETS[abi]):
        raise ValueError("APK application ID, version name or version code does not match this release")
    manifest = subprocess.run([str(sdk_tool("aapt")), "dump", "xmltree", str(apk), "AndroidManifest.xml"],
                              text=True, capture_output=True, check=True).stdout
    verify_payload(apk, abi, manifest)
    subprocess.run([str(sdk_tool("zipalign")), "-c", "-P", "16", "4", str(apk)], check=True)
    return {"file": apk.name, "platform": "Android", "arch": ABIS[abi],
            "applicationId": package[1], "version": package[3], "versionCode": int(package[2]),
            "certificateSha256": expected_certificate,
            "sha256": hashlib.sha256(apk.read_bytes()).hexdigest()}


def verify_proxy_brand(apk: Path) -> None:
    with zipfile.ZipFile(apk) as archive:
        files = ("inject.sh", "module.prop", "post-fs-data.sh", "root.sh", "service.sh",
                 "update-binary", "updater-script")
        for name in files:
            path = "assets/mitm_ca/" + name
            if archive.namelist().count(path) != 1 or not archive.getinfo(path).file_size:
                raise ValueError(f"Missing or duplicate Android proxy resource: {name}")
            data = archive.read(path)
            if b"\r" in data:
                raise ValueError(f"Android proxy scripts must use LF: {name}")
            if name in ("module.prop", "root.sh"):
                lines = data.decode().splitlines()
                if [s for s in lines if s.startswith("id=")] != ["id=huarunwin_proxy_ca"]:
                    raise ValueError(f"Wrong Android proxy module identity: {name}")
                if name == "module.prop" and "name=华润赢代理证书" not in lines:
                    raise ValueError("Wrong Android proxy module name")
    table = subprocess.check_output([str(sdk_tool("aapt2")), "dump", "resources", str(apk)],
                                    encoding="utf-8")
    for key, value in (("app_name", "华润赢"), ("service_channel_name", "代理服务")):
        if not re.search(rf'string/{key}\s+\(\) "{value}"', table):
            raise ValueError(f"Wrong Android proxy label: {key}")
    for key in ("ic_service", "tv_banner"):
        if f"drawable/{key}" not in table:
            raise ValueError(f"Missing Android proxy drawable: {key}")


def package() -> None:
    missing = [name for name in SECRETS if not os.environ.get(name)]
    if missing:
        raise ValueError("Configure GitHub signing Secrets before publishing: " + ", ".join(missing))
    expected = certificate_digest(os.environ["ANDROID_SIGNING_CERT_SHA256"])
    info = json.loads((ROOT / "build/release/metadata.json").read_text())
    if info["update_channel"] not in {"debug", "release"}:
        raise ValueError("Unknown Android signing channel")
    # package_local.py uses disposable credentials and a -local.N version.
    if os.environ.get("GITHUB_ACTIONS") == "true" and (
            info["update_channel"] != "release" or info["app_version"] != info["build_name"]):
        raise ValueError("Signed CI packages require the release channel and an unsuffixed version")
    properties = ROOT / "android/key.properties"
    if properties.exists():
        raise ValueError("Refusing to overwrite android/key.properties; use a clean CI checkout")
    flutter = flutter_command()
    output = ROOT / "build/release/packages"
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="huarunwin-signing-") as directory:
        store = Path(directory) / "release.jks"
        store.write_bytes(base64.b64decode("".join(os.environ["ANDROID_KEYSTORE_BASE64"].split()), validate=True))
        store.chmod(0o600)
        values = {"storeFile": str(store), "storePassword": os.environ["ANDROID_KEYSTORE_PASSWORD"],
                  "keyAlias": os.environ["ANDROID_KEY_ALIAS"], "keyPassword": os.environ["ANDROID_KEY_PASSWORD"]}
        created = False
        try:
            with properties.open("x", encoding="ascii") as stream:
                created = True
                properties.chmod(0o600)
                stream.write("".join(f"{key}={property_value(value)}\n" for key, value in values.items()))
            subprocess.run([*flutter, "build", "apk", "--release", "--no-pub", "--split-per-abi",
                            "--build-name", info["app_version"], "--build-number", info["build_number"],
                            f'--dart-define=HUARUNWIN_VERSION={info["app_version"]}',
                            f'--dart-define=HUARUNWIN_UPDATE_CHANNEL={info["update_channel"]}'],
                           cwd=ROOT, check=True)
            verified = []
            for abi in ABIS:
                source = ROOT / f"build/app/outputs/flutter-apk/app-{abi}-release.apk"
                record = verify_apk(source, info["app_version"], int(info["build_number"]), expected, abi,
                                    channel=info["update_channel"])
                verify_release_libraries(source, abi)
                verify_proxy_brand(source)
                target = output / f'{info["asset_stem"]}-android-{abi}.apk'
                shutil.copyfile(source, target)
                record["file"] = target.name
                verified.append(record)
            (output / f'{info["asset_stem"]}-android-signing.json').write_text(
                json.dumps({"channel": info["update_channel"], "packages": verified}, indent=2) + "\n")
        finally:
            if created:
                properties.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        package()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        # Never include captured tool output or signing values in CI errors.
        sys.exit(str(error) if isinstance(error, ValueError) else "Android release build or verification failed")
