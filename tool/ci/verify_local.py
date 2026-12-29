"""Check one isolated local Android, Windows x64 and Linux amd64 package set."""

import argparse
import json
from pathlib import Path
import re
import tarfile
import zipfile

from build import ROOT
from release import ABIS, sha256_of, verify_packages


def check_core(read, core):
    with read("manifest.json") as stream:
        manifest = json.load(stream)
    with read(core) as stream:
        if sha256_of(stream) != manifest["coreSha256"]:
            raise ValueError(f"Packaged core digest mismatch: {core}")


def check_desktop(packages, stem):
    with zipfile.ZipFile(packages / f"{stem}-windows-amd64.zip") as archive:
        required = {"huarunwin.exe", "HuarunWinProxyHelper.exe", "concord_tsnet.dll",
                    "flutter_windows.dll", "data/app.so"}
        if not required.issubset(archive.namelist()) or archive.testzip() is not None:
            raise ValueError("Incomplete or corrupt Windows portable ZIP")
        check_core(archive.open, "FlClashCore.exe")
    with tarfile.open(packages / f"{stem}-linux-amd64.tar.gz") as archive:
        for name in ("huarunwin", "HuarunWinProxyHelper", "FlClashCore"):
            item = archive.getmember("./" + name)
            if not item.isfile() or not item.mode & 0o111:
                raise ValueError(f"Missing Linux executable: {name}")
        check_core(lambda name: archive.extractfile("./" + name), "FlClashCore")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="Staged packages/ and three local-*.json reports")
    args = parser.parse_args()
    directory = args.directory
    reports = {}
    for target, steps in (("android", {*ABIS, "split-apks"}), ("windows", {"windows-amd64"}),
                          ("linux", {"linux-amd64"})):
        report = json.loads((directory / f"local-{target}.json").read_text())
        if set(report["steps"]) != steps or not all(s["success"] for s in report["steps"].values()):
            raise ValueError(f"Incomplete local build: {target}")
        reports[target] = report
    version = reports["android"]["version"]
    match = re.fullmatch(r"(\d+\.\d+\.\d+)-local\.([1-9]\d*)", version)
    pubspec = (ROOT / "pubspec.yaml").read_text(encoding="utf8")
    if (not match or not re.search(r"^version:\s*" + re.escape(match[1]) + r"(?:\+|\s|$)", pubspec, re.M)
            or any(report["version"] != version for report in reports.values())):
        raise ValueError("Local package versions do not match")
    stem = "HuarunWin-" + version
    suffixes = [*(f"android-{abi}.apk" for abi in ABIS), "android-signing.json",
                "windows-amd64-setup.exe", "windows-amd64.zip", "linux-amd64.tar.gz"]
    info = dict(asset_stem=stem, app_version=version, build_number=match[2], update_channel="debug",
                assets=[f"{stem}-{suffix}" for suffix in suffixes] + [stem + ".sha256"])
    packages = directory / "packages"
    check_desktop(packages, stem)
    verify_packages(info, packages)
    (packages / info["assets"][-1]).replace(directory / info["assets"][-1])
    seconds = round(sum(report["seconds"] for report in reports.values()), 2)
    summary = dict(version=version, seconds=seconds, platforms=reports)
    (directory / "benchmark.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"Verified six local packages; total packaging steps: {seconds:.2f}s")


if __name__ == "__main__":
    main()
