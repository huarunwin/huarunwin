"""Time local release-mode builds without publication or release credentials."""

import argparse
import base64
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import secrets
import subprocess
import sys
import tempfile
import time

from build import ROOT, flutter_command


def configure_workers(jobs):
    for key in ("CARGO_BUILD_JOBS", "CMAKE_BUILD_PARALLEL_LEVEL", "GOMAXPROCS"):
        os.environ[key] = str(jobs)
    options = os.environ.get("GRADLE_OPTS", "")
    os.environ["GRADLE_OPTS"] = f"{options} -Dorg.gradle.workers.max={jobs} -Dorg.gradle.caching=true"


def android_cache():
    configured = os.environ.get("ANDROID_CORE_CACHE")
    if configured:
        return Path(configured).expanduser().resolve()
    base = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    return base / "huarunwin" / "android-cores"


@contextmanager
def desktop_cache(target, arch):
    """Keep Cargo overrides local to Concord, whose Windows paths can exceed MAX_PATH."""
    root = os.environ.get("HUARUNWIN_DESKTOP_CACHE")
    config = ROOT / "third_party/FlClash/.dart_tool/embedded/.cargo/config.toml"
    if config.exists() or (not root and target != "windows"):
        yield
        return
    cache = (Path(root).expanduser().resolve() / f"{target}-{arch}" if root
             else ROOT / "build/core")
    config.parent.mkdir(parents=True, exist_ok=True)
    with config.open("x", encoding="utf8") as file:
        file.write(f"[build]\ntarget-dir = {json.dumps(str(cache))}\n")
    try:
        yield
    finally:
        config.unlink(missing_ok=True)


def test_signing():
    """Use a disposable identity only for local APKs, never the release key."""
    password = secrets.token_hex(24)
    alias = "local-benchmark"
    with tempfile.TemporaryDirectory() as directory:
        store = Path(directory) / "local.p12"
        env = dict(os.environ, LOCAL_STORE_PASSWORD=password)
        options = ["-keystore", store, "-alias", alias, "-storepass:env", "LOCAL_STORE_PASSWORD"]
        subprocess.run(["keytool", "-genkeypair", *options, "-keyalg", "RSA", "-keysize", "2048",
                        "-storetype", "PKCS12", "-dname", "CN=Local packaging test", "-validity", "30"],
                       check=True, env=env)
        cert = subprocess.check_output(["keytool", "-exportcert", *options], env=env)
        return dict(ANDROID_KEYSTORE_BASE64=base64.b64encode(store.read_bytes()).decode("ascii"),
                    ANDROID_KEYSTORE_PASSWORD=password, ANDROID_KEY_ALIAS=alias,
                    ANDROID_KEY_PASSWORD=password, ANDROID_SIGNING_CERT_SHA256=hashlib.sha256(cert).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("windows", "linux", "android", "android-core", "android-apk"))
    parser.add_argument("--number", type=int, default=1)
    parser.add_argument("--arm64", action="store_true", help="Cross-build desktop ARM64 on an x64 host")
    parser.add_argument("--jobs", type=int, default=min(6, max(1, (os.cpu_count() or 2) // 2)),
                        help="Limit native and Gradle workers per build (default: half the CPUs, up to 6)")
    parser.add_argument("--no-core-cache", action="store_true", help="Skip Android library archives")
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") == "true" or not 1 <= args.number <= 65535:
        parser.error("Local builds only; use a build number between 1 and 65535")
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    if args.arm64 and (args.target not in ("windows", "linux")
                       or platform.system().lower() != args.target
                       or platform.machine().lower() not in ("amd64", "x86_64")):
        parser.error("--arm64 requires a matching Windows or Linux x64 host")
    configure_workers(args.jobs)
    os.chdir(ROOT)
    if args.target != "android-core":
        sdk = json.loads(subprocess.check_output([*flutter_command(), "--version", "--machine"]))
        if sdk["frameworkVersion"] != json.loads(Path(".fvmrc").read_text())["flutter"]:
            parser.error("Install the Flutter SDK pinned by .fvmrc")
    pubspec = Path("pubspec.yaml").read_text(encoding="utf8")
    version = re.search(r"^version:\s*(\d+\.\d+\.\d+)", pubspec, re.M)[1]
    name = f"{version}-local.{args.number}"
    release = Path("build/release")
    release.mkdir(parents=True, exist_ok=True)
    info = dict(build_name=version, build_number=str(args.number), app_version=name,
                asset_stem=f"HuarunWin-{name}", update_channel="debug")
    if args.target != "android-core":
        metadata = release / "metadata.json"
        if metadata.exists() and not re.fullmatch(
                r"\d+\.\d+\.\d+-local\.\d+", json.loads(metadata.read_text()).get("app_version", "")):
            parser.error("Refusing to overwrite existing release metadata; use a separate checkout")
        metadata.write_text(json.dumps(info))
    report_target = args.target + ("-arm64" if args.arm64 else "")
    report = release / f"local-{report_target}.json"
    timings = {}

    def step(label, *command, env=None):
        print(f"Starting {label}", flush=True)
        report.write_text(json.dumps(dict(version=name, steps=timings, running=label), indent=2) + "\n")
        start = time.monotonic()
        ok = False
        try:
            subprocess.run(command, check=True, env=env)
            ok = True
        finally:
            elapsed = round(time.monotonic() - start, 2)
            timings[label] = dict(seconds=elapsed, success=ok)
            total = round(sum(item["seconds"] for item in timings.values()), 2)
            report.write_text(json.dumps(dict(version=name, steps=timings, seconds=total), indent=2) + "\n")
            print(f"{label}: {elapsed}s, success={ok}", flush=True)

    if args.target == "windows":
        arch = "arm64" if args.arm64 or platform.machine().lower() == "arm64" else "amd64"
        with desktop_cache("windows", arch):
            options = ["-CrossArm64"] if args.arm64 else []
            step("windows-" + arch, "pwsh", "-NoProfile", "-File", "tool/ci/package_windows.ps1",
                 "-Architecture", arch, *options)
    elif args.target == "linux":
        arch = "arm64" if args.arm64 else "amd64"
        with desktop_cache("linux", arch):
            options = ["--arm64"] if args.arm64 else []
            step("linux-" + arch, sys.executable, "tool/ci/build.py", "package-linux", *options)
    elif args.target in ("android", "android-core"):
        cache_args = []
        if not args.no_core_cache:
            cache = android_cache()
            cache.mkdir(mode=0o700, parents=True, exist_ok=True)
            cache_args = ["--library-cache", cache]
        for abi in ("arm64-v8a", "armeabi-v7a", "x86_64"):
            step(abi, sys.executable, "tool/build_proxy_android.py", "--abi", abi, *cache_args)
    if args.target in ("android", "android-apk"):
        print("Local test only: signing all APKs with a new disposable certificate.", flush=True)
        step("split-apks", sys.executable, "tool/ci/android_release.py",
             env=dict(os.environ, RUSTUP_TOOLCHAIN="1.99.0", **test_signing()))


if __name__ == "__main__":
    main()
