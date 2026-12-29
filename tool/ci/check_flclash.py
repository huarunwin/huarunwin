"""Check reviewed FlClash pins offline, or report an upstream upgrade for review."""

import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
MODULE = "third_party/FlClash"
FORK = ROOT / MODULE
SPEC = ROOT / "docs/flclash-adaptation.md"
JNI = FORK / "android/core/jni"
CONCORD = "75f4014f32e149732979cf167485820199263400"
PRISM = "c661c8040033daac613f12e8bedae0f4d061e69f"
DEPENDENCIES = {"concord": CONCORD, "plugins/prism_ui": PRISM}
STATIC_HELPER_CONSTANTS = re.compile(
    r"\b(appHelperService|helperServiceKey|helperPortKey|helperSocketPath|helperUnitPath)\b"
)


def git(*args, cwd=FORK):
    return subprocess.check_output(["git", *args], cwd=cwd, text=True).strip()


def reviewed_pins(markdown):
    matches = re.findall(
        r"https://github\.com/huarunwin/FlClash/compare/([a-f0-9]{40})\.\.\.([a-f0-9]{40})\)",
        markdown,
    )
    if len(matches) != 1:
        raise ValueError("Keep one current upstream...fork comparison in docs/flclash-adaptation.md")
    return matches[0]


def changed(before, after):
    return set(git("diff", "--name-only", "--no-renames", before, after, "--").splitlines())


def candidate_summary(upstream, fork, revision):
    changes = changed(upstream, revision)
    overlap = changes & changed(upstream, fork)
    shallow = git("rev-parse", "--is-shallow-repository") == "true"
    commits = git("log", "--oneline", "--no-decorate", f"{upstream}..{revision}", "--")
    features = [line for line in commits.splitlines()
                if re.match(r"^[0-9a-f]+ feat(?:\([^)]+\))?!?:", line)]
    notes = git("diff", "--unified=0", upstream, revision, "--", "CHANGELOG.md")
    additions = [line[1:] for line in notes.splitlines() if line.startswith("+") and not line.startswith("+++ ")]
    native = git("diff", "--submodule=short", "--no-renames", upstream, revision, "--", *DEPENDENCIES)
    jni = sorted(path for path in changes if path.startswith("android/core/jni/"))
    return "\n".join([
        f"Upstream review required: {upstream} -> {revision}",
        f"Reviewed fork: {fork}",
        f"Changed paths: {len(changes)}. Also adapted: {len(overlap)} (renames counted as delete/add).",
        "Check release notes and behavior manually, including changes without a feat marker.",
        "\nPotential features (commit subjects):", "\n".join(features) or "(none tagged)",
        "\nAdded changelog lines:", "\n".join(additions) or "(none)",
        "\nConcord and Prism UI pin changes:", native or "(none)",
        "\nAndroid JNI paths:", "\n".join(jni) or "(none)",
        "\nShared paths to inspect (not necessarily merge conflicts):", "\n".join(sorted(overlap)) or "(none)",
        "\nAvailable commits (shallow history may be incomplete):" if shallow else "\nAll commits:",
        commits or "(none available)",
        "\nFile summary:", git("diff", "--stat", "--submodule=short", upstream, revision, "--"),
    ])


def report_candidate(upstream, fork, candidate):
    revision = git("rev-parse", "--verify", "--end-of-options", candidate + "^{commit}")
    if revision == upstream:
        print("Upstream matches the reviewed baseline.")
        return
    summary = candidate_summary(upstream, fork, revision)
    report = ROOT / "build/proxy" / f"flclash-review-{revision[:12]}.txt"
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(summary + "\n", encoding="utf-8")
    print(summary)
    print(f"Report: {report.relative_to(ROOT)}")
    raise ValueError("Review new features with the user and record decisions before merging.")


def verify_embedded_guards(root=None, fork=None):
    root = ROOT if root is None else root
    fork = FORK if fork is None else fork
    lib_dir = fork / "lib"
    constant_file = lib_dir / "common/constant.dart"
    for dart_file in sorted(lib_dir.rglob("*.dart")):
        if dart_file == constant_file:
            continue
        for lineno, line in enumerate(dart_file.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("//", 1)[0]
            match = STATIC_HELPER_CONSTANTS.search(code)
            if match:
                rel = dart_file.relative_to(fork)
                raise ValueError(f"Use activeHelper* instead of {match.group(1)} in {rel}:{lineno}")
    ca_bundle = root / "assets/proxy/ca-certificates.crt"
    if not ca_bundle.is_file():
        raise ValueError("Missing embedded CA bundle assets/proxy/ca-certificates.crt")
    actual = hashlib.sha256(ca_bundle.read_bytes()).hexdigest()
    checks = (
        (root / "tool/build_proxy_android.py", r'CA_SHA256\s*=\s*"([a-f0-9]{64})"'),
        (fork / "plugins/setup/setup_hooks/lib/src/embedded.dart", r"_expectedCa\s*=\s*'([a-f0-9]{64})'"),
    )
    for path, pattern in checks:
        match = re.search(pattern, path.read_text(encoding="utf-8"))
        if not match or match.group(1) != actual:
            raise ValueError(f"CA bundle digest mismatch in {path.relative_to(root)}")


def verify_host_brand():
    # Match the embedded contract, not upstream attribution or protocol identifiers.
    config = (FORK / "lib/common/embedding.dart").read_text(encoding="utf-8")
    for key, value in (("hostAppName", "华润赢"), ("hostIdentifier", "HuarunWin"),
                       ("hostTrayRoot", "assets/brand/tray"), ("hostBackupRoot", "/HuarunWin/Proxy")):
        if not re.search(rf"^const {key}\s*=\s*'{re.escape(value)}';", config, re.M):
            raise ValueError(f"Unexpected embedded identity: {key}")
    android = ROOT / "android/app/src/main"
    ns = "{http://schemas.android.com/apk/res/android}"
    app = ET.parse(android / "AndroidManifest.xml").find("application")
    if (app is None or app.get(ns + "label") != "华润赢"
            or app.get(ns + "banner") != "@drawable/tv_banner"):
        raise ValueError("Incorrect Android application identity or TV banner")
    tile = app.find(f"service[@{ns}name='com.follow.clash.TileService']")
    if (tile is None or tile.get(ns + "icon") != "@drawable/ic_service"
            or tile.get(ns + "label") != "华润赢"):
        raise ValueError("Incorrect Android proxy tile identity")
    for resource in ("drawable/ic_service.xml", "drawable-xhdpi/tv_banner.png"):
        if not (android / "res" / resource).is_file():
            raise ValueError(f"Missing host Android drawable: {resource}")


def verify_sources(upstream, fork):
    for name in ("Cargo.lock", "Cargo.toml", "build.rs", "src/lib.rs", "rust-toolchain.toml"):
        if not (JNI / name).is_file():
            raise ValueError(f"Missing FlClash JNI file {name}. Initialize the submodule or extract its source archive.")
    notices = (ROOT / "assets/licenses/flclash.txt").read_text(encoding="utf-8").splitlines()
    for repo, commit in (("concord-net/FlClash", upstream), ("huarunwin/FlClash", fork),
                         ("concord-net/concord", CONCORD),
                         ("chen08209/prism_ui", PRISM)):
        if f"https://github.com/{repo}/tree/{commit}" not in notices:
            raise ValueError(f"Missing or stale revision in offline notice for {repo}")
    verify_embedded_guards()
    verify_host_brand()


def verify_build_inputs(*, allow_archive=False):
    upstream, fork = reviewed_pins(SPEC.read_text(encoding="utf-8"))
    if allow_archive and not (ROOT / ".git").exists() and not (FORK / ".git").exists():
        # The paired Release archives contain source trees without Git metadata.
        verify_sources(upstream, fork)
    else:
        verify(upstream, fork)
    return fork


def verify(upstream, fork):
    if git("rev-parse", ":" + MODULE, cwd=ROOT) != fork or git("rev-parse", "HEAD") != fork:
        raise ValueError("FlClash checkout, submodule pin and reviewed fork commit must match")
    if git("status", "--porcelain", "--untracked-files=normal"):
        raise ValueError("Unreviewed changes in the FlClash checkout")
    for path, expected in DEPENDENCIES.items():
        if git("rev-parse", f"{fork}:{path}") != expected:
            raise ValueError(f"FlClash {path} pin differs from the native build revision")
        # Android-only CI checks out the Fork without its nested submodules.
        if (FORK / path / ".git").exists() and git("rev-parse", "HEAD", cwd=FORK / path) != expected:
            raise ValueError(f"Unexpected checkout for {path}")
    verify_sources(upstream, fork)
    # Shallow CI checkouts have only the exact reviewed gitlink.
    if git("rev-parse", "--is-shallow-repository") == "false":
        git("merge-base", "--is-ancestor", upstream, fork)
        print(f"Reviewed adaptation touches {len(changed(upstream, fork))} paths (renames counted separately).")
    print(f"FlClash {upstream[:8]} -> {fork[:8]} verified.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", help="Local upstream commit or fetched ref to compare, without merging")
    args = parser.parse_args()
    if args.candidate:
        upstream, fork = reviewed_pins(SPEC.read_text(encoding="utf-8"))
        report_candidate(upstream, fork, args.candidate)
    else:
        verify_build_inputs()


if __name__ == "__main__":
    try:
        main()
    except (ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
