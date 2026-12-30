"""Check release payloads without executing, extracting or logging their contents.

Run in a separate step without publishing or signing credentials. DMG and Setup
payloads are checked in the staging directory before packaging, and as raw bytes
after packaging. ZIP/APK and tar archives are also inspected in memory.
"""
from __future__ import annotations

import collections
import gzip
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import tarfile
import zipfile

MAX_ITEM = 384 * 1024**2
MAX_TOTAL = 6 * 1024**3
MAX_MEMBERS = 350_000
MAX_DEPTH = 5
ZIP = (".zip", ".jar", ".apk", ".aar", ".hap", ".aab", ".ipa", ".whl")
TAR = (".tar", ".tar.gz", ".tgz", ".crate")
HOME = re.compile(rb"(?:/(?:users|home)/|\\users\\+)([\w.@\x80-\xff-][\w.@ \x80-\xff-]{0,95})(?=[/\\])")
BUILD_USERS = {b"runner", b"runneradmin", b"shared", b"public"}
STORE = re.compile(r"(?i)(?:\.(?:key|p12|pfx|pkcs12|jks|keystore)$|(?:^|/)(?:\.env(?:\..*)?|key\.properties|id_rsa|id_ed25519)$)")
TOKEN = re.compile(rb"gh[pousr]_[a-zA-Z0-9]{36}|github_pat_[a-zA-Z0-9_]{50}|https://api\.telegram\.org/bot[0-9]{6,15}:[\w-]{30}")
KEY = re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----\s+[A-Za-z0-9+/]{32}")
PASSWORD = re.compile(rb"""(?:store|key)_?password["']?\s*[:=]\s*["']([^"'\0\r\n]{1,512})["']""")
# Pinned third-party sources ship upstream test keys, malformed compression
# corpora and example paths. Only these exact bytes at these source paths
# were reviewed. A changed dependency is always checked again.
REVIEWED = json.loads(Path(__file__).with_name("reviewed_sources.json").read_text(encoding="utf-8"))


# Pin complete CodeView records from the upstream driver, including their
# identifiers, age and terminating NUL. Never exempt the containing executable.
DRIVER_RECORDS = {
    "0d54ba130dec1badb51652472b82c45e99d6745a7d78c9432e52578e51ff5646",
    "5e284fef9d5fd79fc5263c9cd7eb08619b10f6ada68ac8cd9cd30fe0509fe489",
    "e913e68731fd326a42e88fb3401b5d32f63ee48feed83b8e5daa8b83b395223f",
}
# Two adjacent Go strings in the compiled core happen to resemble a path.
CORE_STRINGS = {
    "ac3574961225be842357d9e109d7773bdc2334518df9c788506cb6267cdad2fd",
    "2f95ba39d1f4cf8f0b23f1fe8f7b990bac481bad97c52a12c33d403c2e117936",
}
WIDE = tuple(s.encode("utf-16-le") for s in ("/home/", "/users/", "\\users\\", "-----begin ",
                                          "ghp_", "gho_", "ghs_", "ghu_", "ghr_", "github_pat_",
                                          "password", "api.telegram.org/bot"))


def reviewed_record(name, data, raw, match):
    if name.endswith("flclashcore.exe"):
        start = match.start() - 2 - 24
        end = data.find(b"\0", match.end(), match.end() + 512)
        if start >= 0 and end != -1 and hashlib.sha256(data[start:end+1]).hexdigest() in DRIVER_RECORDS:
            return True
    if name.endswith(("flclashcore", "libconcord.so", ".apk", ".tar")) and match.start() >= 4:
        fragment = raw[match.start()-4:match.end()+5]
        return hashlib.sha256(fragment).hexdigest() in CORE_STRINGS
    return False


def inspect_content(data: bytes, name="", wide=True):
    raw = data.lower()
    if wide and b"\0" in data:
        # The LE marker also locates BE text one byte into an ASCII run.
        for marker in WIDE:
            offset = raw.find(marker[:-1])
            while offset != -1:
                end = offset + 2048
                for start, codec in ((offset, "utf-16-le"), (offset - 1, "utf-16-be")):
                    if start >= 0:
                        start -= min(start // 2, 50) * 2
                        text = data[start:end].decode(codec, errors="replace")
                        yield from inspect_content(text.encode("utf-8"), wide=False)
                offset = raw.find(marker[:-1], end - 1024)
    if b"/users/" in raw or b"/home/" in raw or b"\\users\\" in raw:
        for match in HOME.finditer(raw):
            if match[1] not in BUILD_USERS and not reviewed_record(name, data, raw, match):
                yield "home-directory"
                break
    if b"-----BEGIN " in data and KEY.search(data):
        yield "key-material"
    if (b"gh" in data or b"github_pat_" in data or b"api.telegram.org/bot" in data) and TOKEN.search(data):
        yield "access-token"
    if b"password" in raw:
        for match in PASSWORD.finditer(raw):
            if not re.fullmatch(rb"\$\{[a-z_0-9]+\}|<[^>]{1,64}>|\*+", match[1]):
                yield "signing-password"
                break


def relative(path: str):
    name = path.replace("\\", "/")
    if not name or name.startswith("/") or ".." in name.split("/") or re.match(r"^[a-zA-Z]:", name):
        raise ValueError("unsafe path")
    return PurePosixPath(name).as_posix()


class BudgetedGzip(gzip.GzipFile):
    """Bound tar headers and padding too, even for archives full of empty files."""
    def read(self, size=-1):
        if size < 0 or size > MAX_ITEM or self.tell() + size > MAX_TOTAL:
            raise ValueError("gzip limit")
        return super().read(size)


class Review:
    def __init__(self):
        self.files = self.size = self.members = 0
        self.findings = collections.Counter()
        self.reviewed = 0

    def reserve(self, size: int):
        self.members += 1
        self.size += size
        if self.members > MAX_MEMBERS or not 0 <= size <= MAX_ITEM or self.size > MAX_TOTAL:
            raise ValueError("size limit")

    def examine(self, name, payload, depth=0, source=None):
        self.files += 1
        name = relative(name)
        lower = name.lower()
        rules = set(inspect_content(name.encode("utf-8")))
        if STORE.search(name):
            rules.add("restricted-file")
        if depth == 2 and isinstance(source, str):
            key = source + "!" + name
            if key in REVIEWED and hashlib.sha256(payload).hexdigest() == REVIEWED[key]:
                self.reviewed += 1
                return
        rules.update(inspect_content(payload, lower))
        if rules:
            self.findings.update(rules)
        if depth == 1 and source and name in REVIEWED and hashlib.sha256(payload).hexdigest() == REVIEWED[name]:
            self.reviewed += 1
            return
        if depth > MAX_DEPTH:
            raise ValueError("nesting limit")
        if lower.endswith(ZIP) or payload.startswith(b"PK\x03\x04"):
            self.zip(payload, depth + 1, source)
        elif lower.endswith(TAR) or payload[257:263] in (b"ustar\x00", b"ustar "):
            bundle = depth == 0 and lower.endswith("-proxy-source.tar.gz")
            if source and depth == 1 and name.startswith("proxy-source/FlClash-"):
                bundle = name
            self.tar(payload, depth + 1, bundle, lower.endswith((".gz", ".tgz", ".crate")))
        elif lower.endswith((".7z", ".rar", ".tar.xz", ".tar.bz2", ".tar.zst")):
            raise ValueError("unsupported archive")

    def zip(self, data, depth, source):
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            seen = set()
            for info in archive.infolist():
                name = relative(info.filename)
                if name in seen or info.flag_bits & 1 or info.orig_filename != info.filename:
                    raise ValueError("unsafe ZIP")
                seen.add(name)
                self.reserve(info.file_size)
                body = archive.read(info)
                if len(body) != info.file_size or (info.is_dir() and body):
                    raise ValueError("invalid ZIP size")
                self.examine(name, body, depth, source)
            if not seen:
                raise ValueError("empty ZIP")

    def tar(self, data, depth, source, compressed):
        buf = io.BytesIO(data)
        stream = BudgetedGzip(fileobj=buf, mode="rb") if compressed else buf
        with stream, tarfile.open(fileobj=stream, mode="r|") as archive:
            seen = set()
            for item in archive:
                name = relative(item.name)
                if name in seen:
                    raise ValueError("duplicate tar member")
                seen.add(name)
                self.reserve(item.size)
                if item.isfile():
                    with archive.extractfile(item) as inp:
                        body = inp.read()
                    if len(body) != item.size:
                        raise ValueError("incomplete tar member")
                elif item.issym() or item.islnk():
                    body = item.linkname.encode("utf-8")
                elif item.isdir():
                    body = b""
                else:
                    raise ValueError("special tar member")
                self.examine(name, body, depth, source)
            if not seen:
                raise ValueError("empty tar")
            # Read the gzip trailer and verify the CRC.
            while stream.read(1024**2):
                pass

    def path(self, path: Path):
        if path.is_symlink():
            raise ValueError("unexpected link")
        if path.is_dir():
            root = path.resolve()
            self.walk(root, root)
        else:
            self.file(path, path.name)

    def walk(self, path, root):
        for child in path.iterdir():
            name = child.relative_to(root).as_posix()
            if child.is_symlink():
                target = os.readlink(child)
                if os.path.isabs(target) or root not in child.resolve(strict=True).parents:
                    raise ValueError("link outside staging tree")
                self.reserve(len(target))
                self.findings.update(inspect_content((name + "\0" + target).encode("utf-8")))
            elif child.is_dir():
                self.reserve(0)
                self.walk(child, root)
            else:
                self.file(child, name)

    def file(self, path, name):
        info = path.stat()
        if not stat.S_ISREG(info.st_mode):
            raise ValueError("special file")
        self.reserve(info.st_size)
        data = path.read_bytes()
        if info.st_size != len(data):
            raise ValueError("file changed")
        self.examine(name, data)


def main(args):
    review = Review()
    try:
        for arg in args:
            before = review.files
            review.path(Path(arg))
            if review.files == before:
                raise ValueError("empty input")
        if not review.files:
            raise ValueError("missing input")
    except Exception as error:
        print(f"Privacy check incomplete ({type(error).__name__}).", file=sys.stderr)
        return 2
    if review.findings:
        summary = ", ".join(f"{rule}={count}" for rule, count in sorted(review.findings.items()))
        print(f"Privacy check blocked publication ({summary}).", file=sys.stderr)
        return 1
    print(f"Privacy check passed ({review.files} entries, {review.reviewed} reviewed source entries).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
