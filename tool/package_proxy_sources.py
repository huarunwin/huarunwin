"""Collect pinned source distributions alongside the client source link in a Release.

Only add verified upstream archives and committed sources from the pinned Fork. Never archive a build directory, home,
private checkout, environment, or a command's raw metadata.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile
from urllib.error import HTTPError

from build_proxy_android import CA_BUNDLE, OUTPUT, RUST, TARGETS, digest, download_verified, sources
from ci.check_flclash import CONCORD, FORK, JNI, PRISM, ROOT, verify_build_inputs

PRISM_SHA = "a9ddcdf48f9de00bb2d28a430fa80e2b4d3b464745e31ab553448e39160c82bd"
GSON = "gson-2.14.0-sources.jar"
GSON_SHA = "a4873f0ef88981cab520c3d7449cd89a68e605f15e9fe46e1aa2c77d5f87eb6f"
CRATES_IO = "registry+https://github.com/rust-lang/crates.io-index"


def run(directory: Path, *command: str) -> str:
    return subprocess.check_output(command, cwd=directory, text=True, env=dict(
        os.environ, RUSTUP_TOOLCHAIN=RUST, GOTOOLCHAIN="local", GOTELEMETRY="off",
    ))


def rust_sources(directory: Path):
    targets = ["host-tuple", *(target for target, _ in TARGETS.values())]
    if directory != JNI:
        targets.extend(("aarch64-apple-darwin", "x86_64-apple-darwin", "x86_64-unknown-linux-gnu",
                        "x86_64-pc-windows-msvc", "aarch64-pc-windows-msvc"))
    # Cargo 1.100 can panic when resolving multiple target filters together.
    packages = {}
    for target in targets:
        args = ["cargo", "metadata", "--format-version", "1", "--locked", "--filter-platform", target]
        if directory.name == "helper" and "windows" in target:
            args += ["--features", "windows-service"]
        for package in json.loads(run(directory, *args))["packages"]:
            packages[package["id"]] = package
    lock = (directory / "Cargo.lock").read_text()
    for package in packages.values():
        if package["source"] is None:
            continue  # Local crate included in the FlClash or Concord source.
        if package["source"] != CRATES_IO:
            raise ValueError("Unexpected Cargo registry")
        name, version = package["name"], package["version"]
        source = Path(package["manifest_path"]).parent
        path = source.parents[2] / "cache" / source.parent.name / f"{name}-{version}.crate"
        checksum = digest(path)
        entry = f'name = "{name}"\nversion = "{version}"\nsource = "{CRATES_IO}"\nchecksum = "{checksum}"'
        if entry not in lock:
            raise ValueError(f"Unverified Cargo source: {name} {version}")
        yield "cargo/" + path.name, path, package["license"]


def go_sources(directory: Path):
    sums = set((directory / "go.sum").read_text().splitlines())
    modules = run(directory, "go", "mod", "download", "-json").strip()
    run(directory, "go", "mod", "verify")
    root = Path(run(directory, "go", "env", "GOMODCACHE").strip()).resolve() / "cache/download"
    decoder = json.JSONDecoder()
    while modules:
        item, end = decoder.raw_decode(modules)
        modules = modules[end:].lstrip()
        if f'{item["Path"]} {item["Version"]} {item["Sum"]}' not in sums:
            raise ValueError("Unpinned Go source")
        path = Path(item["Zip"]).resolve()
        name = path.relative_to(root)
        if name.suffix != ".zip" or path.is_symlink():
            raise ValueError("Unexpected Go source archive")
        yield "go/" + name.as_posix(), path


def include(archive, name, data):
    member = tarfile.TarInfo("proxy-source/" + name)
    member.size = len(data)
    archive.addfile(member, io.BytesIO(data))


def flclash_source(cache: Path, commit: str) -> Path:
    output = cache / f"FlClash-{commit}.tar.gz"
    with tempfile.TemporaryDirectory(dir=cache) as temp:
        archive = Path(temp) / "source.tar.gz"
        run(FORK, "git", "archive", "--format=tar.gz", f"--prefix=FlClash-{commit}/",
            f"--output={archive}", commit, "--", ".", ":(exclude)windows/EnableLoopback.exe")
        archive.replace(output)
    return output


def gson_source(cache: Path) -> Path:
    path = f"maven2/com/google/code/gson/gson/2.14.0/{GSON}"
    try:
        return download_verified(cache / GSON, f"https://repo.maven.apache.org/{path}", GSON_SHA)
    except HTTPError as error:
        if error.code != 429:
            raise
        print("Maven Central rate limited the Gson source request; trying Google's mirror.")
        return download_verified(cache / GSON, f"https://maven-central.storage-download.googleapis.com/{path}", GSON_SHA)


def package(cache: Path, output: Path):
    commit = verify_build_inputs()
    core = sources(cache)
    fork = flclash_source(cache, commit)
    if (ROOT / "assets/licenses/concord.txt").read_bytes() != (core / "THIRD_PARTY_NOTICES.md").read_bytes():
        raise ValueError("Concord source and bundled notices differ")
    files = {
        fork.name: fork,
        CA_BUNDLE.relative_to(ROOT).as_posix(): CA_BUNDLE,
        f"concord-{CONCORD}.tar.gz": cache / f"concord-{CONCORD}.tar.gz",
        f"prism_ui-{PRISM}.tar.gz": download_verified(
            cache / f"prism_ui-{PRISM}.tar.gz",
            f"https://codeload.github.com/chen08209/prism_ui/tar.gz/{PRISM}", PRISM_SHA),
        GSON: gson_source(cache),
    }
    licenses = {}
    for directory in (core, JNI, FORK / "plugins/native/rust", FORK / "services/helper"):
        for name, path, license_id in rust_sources(directory):
            files[name] = path
            licenses[name] = license_id
    go = dict(go_sources(core / "crates/tsnet/go"))
    if not go or not licenses:
        raise ValueError("Empty native dependency set")
    files.update(go)
    print(f"Verified {len(licenses)} crate sources and {len(go)} Go module sources")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        bundle = Path(temp) / "bundle.tar.gz"
        with tarfile.open(bundle, "w:gz", compresslevel=1) as archive:
            checksums = []
            for name, path in sorted(files.items()):
                data = path.read_bytes()
                checksums.append(f"{hashlib.sha256(data).hexdigest()}  {name}\n")
                include(archive, name, data)
            include(archive, "SHA256SUMS", "".join(checksums).encode())
            include(archive, "cargo-licenses.json", json.dumps(licenses, indent=2, sort_keys=True).encode())
            for name in ("assets/licenses/flclash.txt", "assets/licenses/concord.txt", "docs/development.md"):
                include(archive, name, (ROOT / name).read_bytes())
            include(archive, "README.txt", (
                "本包与同一次发布说明中的客户端源码 ZIP 配套使用。构建步骤见 docs/development.md。\n"
                "客户端源码含修改后的 Flutter 代码、宿主 Android 适配和构建脚本。\n"
                "Windows 回环工具由客户端 windows/loopback 构建，FlClash 归档排除上游预编译的 windows/EnableLoopback.exe。\n"
                "本包保留 FlClash 适配分支（含 android/core/jni）、Concord（含内置依赖）、Prism UI、Gson、Cargo 和 Go 模块的源码归档。\n"
                "各组件许可与版权声明见原始归档及 assets/licenses。核对请运行 sha256sum -c SHA256SUMS。\n"
            ).encode())
        bundle.replace(output)
    print(output.name, digest(output))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=OUTPUT / "native")
    parser.add_argument("--output", type=Path, help="Local verification output path")
    args = parser.parse_args()
    output = args.output
    if output is None:
        stem = json.loads((ROOT / "build/release/metadata.json").read_text())["asset_stem"]
        if not re.fullmatch(r"HuarunWin-[0-9A-Za-z.-]+", stem):
            raise ValueError("Invalid release stem")
        output = ROOT / "build/release/packages" / f"{stem}-proxy-source.tar.gz"
    package(args.cache.resolve(), output.resolve())


if __name__ == "__main__":
    main()
