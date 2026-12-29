"""Validate the architecture of locally cross-compiled desktop bundles."""

import hashlib
import json
from pathlib import Path
import sys


def check_elf(path):
    with path.open("rb") as stream:
        header = stream.read(20)
    if (header[:6] != b"\x7fELF\x02\x01" or header[18:20] != b"\xb7\0"
            or header[16:18] not in (b"\x02\0", b"\x03\0")):
        raise ValueError(f"Expected ARM64 ELF: {path.name}")


def check(platform, bundle):
    if platform == "linux":
        core = "FlClashCore"
        binaries = {bundle / name for name in ("huarunwin", core, "HuarunWinProxyHelper",
                    "libconcord_tsnet.so", "lib/libflutter_linux_gtk.so", "lib/libapp.so",
                    "lib/libnative.so", "lib/libsqlite3.so")}
        binaries.update(bundle.glob("lib/*.so*"))
    elif platform == "windows":
        # package_windows.ps1 checks every PE file, including the native loopback tool.
        core = "FlClashCore.exe"
        binaries = {bundle / "data/app.so"}
        for name in ("native.dll", "sqlite3.dll", "concord_tsnet.dll", "flutter_windows.dll"):
            if not (bundle / name).is_file():
                raise ValueError(f"Missing ARM64 runtime: {name}")
    else:
        raise ValueError("Expected linux or windows")
    for binary in binaries:
        check_elf(binary)
    manifest = json.loads((bundle / "manifest.json").read_text())
    if hashlib.sha256((bundle / core).read_bytes()).hexdigest() != manifest["coreSha256"]:
        raise ValueError("Packaged ARM64 core does not match its manifest")
    print(f"Verified {len(binaries)} ARM64 ELF files and the {platform} core digest")


if __name__ == "__main__":
    check(sys.argv[1], Path(sys.argv[2]))
