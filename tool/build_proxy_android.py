"""Build FlClash's pinned Concord Android core and JNI bindings from source.

Cross-compilation settings adapted from FlClash android/core/build.gradle.kts,
2026-12-27. See assets/licenses/flclash.txt. SPDX-License-Identifier: GPL-3.0-only
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request

from ci.check_flclash import CONCORD, JNI, ROOT, verify_build_inputs

URL = f"https://codeload.github.com/concord-net/concord/tar.gz/{CONCORD}"
SHA256 = "77dce45b5015edd70fdeb62511e36641fb21ece9098a469c989c13e1458c433f"
# Mozilla CA extract used by the pinned FlClash release workflow.
CA_BUNDLE = ROOT / "assets/proxy/ca-certificates.crt"
CA_SHA256 = "a41b5d356aea97a529fe27e0f7316d2f9d946d75927476cf9cf1b90637d00505"
NDK = "28.2.13676358"
RUST = "1.100.0"
GO = "1.27.3"
TARGETS = {
    "arm64-v8a": ("aarch64-linux-android", "aarch64-linux-android"),
    "armeabi-v7a": ("armv7-linux-androideabi", "armv7a-linux-androideabi"),
    "x86_64": ("x86_64-linux-android", "x86_64-linux-android"),
}
LIBRARIES = ("libconcord.so", "libconcord_tsnet.so", "libcore_jni.so")
OUTPUT = ROOT / "build/proxy"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def download_verified(archive: Path, url: str, sha256: str) -> Path:
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.exists():
        with tempfile.TemporaryDirectory(dir=archive.parent) as temp:
            download = Path(temp) / "download"
            with urllib.request.urlopen(url, timeout=90) as response, download.open("wb") as out:
                shutil.copyfileobj(response, out)
            if digest(download) != sha256:
                raise ValueError(f"Unexpected source archive digest: {archive.name}")
            download.replace(archive)
    if not archive.is_file() or digest(archive) != sha256:
        raise ValueError(f"Invalid cached source: {archive.name}")
    return archive


def sources(cache: Path) -> Path:
    """Only extract the verified upstream source archive, including its lockfiles."""
    archive = download_verified(cache / f"concord-{CONCORD}.tar.gz", URL, SHA256)
    directory = cache / f"concord-{CONCORD}"
    # A temporary cache may lose individual files while keeping its directory
    # tree. Check the actual sources on reuse and repair incomplete extractions.
    if directory.is_symlink():
        raise ValueError("Unexpected Concord cache link")
    with tarfile.open(archive) as tar:
        for item in tar:
            path = cache / item.name
            if (not (item.isfile() or item.isdir()) or not path.resolve().is_relative_to(directory)
                    or path.is_symlink() or path.resolve() != path):
                raise ValueError("Unexpected Concord archive member")
            if item.isdir():
                path.mkdir(parents=True, exist_ok=True)
                continue
            data = tar.extractfile(item).read()
            if not path.is_file() or path.read_bytes() != data:
                path.parent.mkdir(parents=True, exist_ok=True)
                with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
                    out.write(data)
                os.chmod(out.name, item.mode & 0o777)
                os.replace(out.name, path)
    if digest(CA_BUNDLE) != CA_SHA256:
        raise ValueError("Unexpected FlClash CA bundle digest")
    shutil.copyfile(CA_BUNDLE, directory / "assets/ca-certificates.crt")
    return directory


def build(cache: Path, core: Path, ndk: Path, abi: str) -> None:
    target, clang = TARGETS[abi]
    short = target.replace("-", "_")
    host = next((ndk / "toolchains/llvm/prebuilt").glob("*/bin/llvm-ar")).parent.parent
    compiler = host / "bin" / f"{clang}24-clang"
    cc = compiler
    if abi == "armeabi-v7a":
        # Concord isolates cgo from the host environment and reads CC_<target>
        # as a single executable. NDK r28's ARM32 linker still defaults to 4 KiB.
        # Set the page size at link time so xtask hashes the aligned library.
        cc = cache / compiler.name
        driver = shlex.quote(str(compiler))
        wrapper = (
            "#!/bin/sh\n"
            'for arg in "$@"; do\n'
            f'  case "$arg" in -c|-E|-S|-M|-MM|--version|-v) exec {driver} "$@";; esac\n'
            'done\n'
            f'exec {driver} "$@" -Wl,-z,max-page-size=16384\n'
        )
        if not cc.exists() or cc.read_text() != wrapper:
            cc.write_text(wrapper)
            cc.chmod(0o755)
    toolchain = cache / f"{abi}.cmake"
    toolchain.write_text(f'set(ANDROID_ABI "{abi}")\nset(ANDROID_PLATFORM "android-24")\n'
                         f'include("{ndk}/build/cmake/android.toolchain.cmake")\n')
    dist = cache / "dist" / abi
    cargo_target = cache / "target"
    env = dict(os.environ, RUSTUP_TOOLCHAIN=RUST, GOTOOLCHAIN="local", GOTELEMETRY="off",
               CARGO_TARGET_DIR=str(cargo_target), ANDROID_NDK_HOME=str(ndk), ANDROID_NDK_ROOT=str(ndk),
               BORING_BSSL_RUST_CPPLIB="c++_static", CONCORD_PRODUCT_NAME="华润赢", CONCORD_TSNET_REQUIRED="1",
               CMAKE_POLICY_VERSION_MINIMUM="3.5", GO=shutil.which("go") or "go")
    env.update({
        f"CC_{short}": str(cc),
        f"CXX_{short}": f"{compiler}++",
        f"AR_{short}": str(host / "bin/llvm-ar"),
        f"CARGO_TARGET_{short.upper()}_LINKER": str(compiler),
        f"CARGO_TARGET_{short.upper()}_RUSTFLAGS": "-C link-arg=-Wl,-z,max-page-size=16384",
        f"CMAKE_TOOLCHAIN_FILE_{short}": str(toolchain),
        f"BINDGEN_EXTRA_CLANG_ARGS_{short}": f"--sysroot={host}/sysroot --target={clang}24",
    })
    if platform.system() == "Darwin" and not env.get("LIBCLANG_PATH"):
        developer = subprocess.check_output(["xcode-select", "-p"], text=True).strip()
        env["LIBCLANG_PATH"] = developer + "/Toolchains/XcodeDefault.xctoolchain/usr/lib"
    if f"go{GO}" not in subprocess.check_output(["go", "version"], env=env, text=True).split():
        raise ValueError(f"Use Go {GO} on PATH")
    if subprocess.check_output(["rustc", "--version"], env=env, text=True).split()[1] != RUST:
        raise ValueError(f"Install Rust {RUST} and target {target}")
    # The pinned boring-sys reads rustfmt's output to name generated enums on x86_64.
    subprocess.run(["rustfmt", "--version"], env=env, check=True)
    subprocess.run(["cargo", "run", "--locked", "--target", "host-tuple", "-p", "xtask", "--",
                    "dist", "--target", target, "--out", str(dist), "--remap", f"{cache}=/build"],
                   cwd=core, env=env, check=True)
    manifest = json.loads((dist / "dist.json").read_text())
    if manifest["target"] != target:
        raise ValueError("Wrong Concord target")
    for component, filename in zip(("core", "tsnet"), LIBRARIES):
        entry = manifest[component]
        if entry["file"] != filename or entry["sha256"] != digest(dist / filename):
            raise ValueError(f"Invalid {component} build")
    env["CONCORD_LIB_DIR"] = str(dist)
    # Cargo can pass a symlinked CARGO_HOME to rustc verbatim. Rust records
    # that spelling in panic locations even in a stripped release library.
    cargo_home = Path(env.get("CARGO_HOME", Path.home() / ".cargo")).absolute()
    cargo_prefixes = dict.fromkeys((cargo_home, cargo_home.resolve()))
    env["CARGO_ENCODED_RUSTFLAGS"] = "\x1f".join([
        "-C", "link-arg=-Wl,-z,max-page-size=16384", f"--remap-path-prefix={ROOT}=.",
        *(f"--remap-path-prefix={prefix}=/cargo" for prefix in cargo_prefixes),
        f"--remap-path-prefix={cache}=/build",
    ])
    subprocess.run(["cargo", "build", "--release", "--locked", "--target", target],
                   cwd=JNI, env=env, check=True)
    output = OUTPUT / "jniLibs" / abi
    output.mkdir(parents=True, exist_ok=True)
    for path in (dist / LIBRARIES[0], dist / LIBRARIES[1], cargo_target / target / "release" / LIBRARIES[2]):
        headers = subprocess.check_output([host / "bin/llvm-readelf", "-lW", path], text=True)
        loads = [line.split() for line in headers.splitlines() if line.strip().startswith("LOAD ")]
        if not loads or any(int(line[-1], 16) < 16384 for line in loads):
            raise ValueError(f"{path.name} does not support 16 KiB pages")
        shutil.copy2(path, output / path.name)
        print(abi, path.name, digest(path))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--abi", choices=TARGETS, action="append", help="Repeat or omit for all three")
    parser.add_argument("--cache", type=Path, default=OUTPUT / "native")
    args = parser.parse_args()
    verify_build_inputs(allow_archive=True)
    cache = args.cache.resolve()
    ndk = (Path(os.environ["ANDROID_HOME"]) / "ndk" / NDK).resolve()
    if not (ndk / "source.properties").is_file():
        raise FileNotFoundError(f"Install Android NDK {NDK}")
    core = sources(cache)
    for abi in args.abi or TARGETS:
        build(cache, core, ndk, abi)


if __name__ == "__main__":
    main()
