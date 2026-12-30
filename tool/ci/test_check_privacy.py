"""Synthetic packaging fixtures. No release or signing step runs."""
import contextlib
import hashlib
import io
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import check_privacy as privacy


def zipped(name, body):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, mode="w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(name, body)
    return buffer.getvalue()


def packed(path, data):
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:gz") as archive:
        item = tarfile.TarInfo(path)
        item.size = len(data)
        archive.addfile(item, io.BytesIO(data))
    return buffer.getvalue()


class PrivacyChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def check(self, target, code):
        out = io.StringIO()
        with contextlib.redirect_stderr(out), contextlib.redirect_stdout(out):
            actual = privacy.main([str(target)])
        self.assertEqual(actual, code)
        for marker in (str(target), "fictional", "xxxxx", "aaaaa"):
            self.assertNotIn(marker, out.getvalue())

    def test_paths_in_native_data(self):
        for path in ["/Users/fictional user/work", r"C:\Users\fictional\Documents",
                     r"C:\\Users\\fictional\\sdk", "/home/fictional/tool", "/Users/示例用户/x"]:
            for encoding in ("utf-8", "utf-16-le", "utf-16-be"):
                with self.subTest(encoding=encoding):
                    result = set(privacy.inspect_content(b"\xfe" + path.encode(encoding) + b"\xff"))
                    self.assertIn("home-directory", result)
        for text in (b"/Users/runner/work", b"/home/runner/bin", rb"C:\Users\runneradmin\AppData"):
            self.assertFalse(set(privacy.inspect_content(text)))

    def test_secrets_are_blocked_without_echoing_contents(self):
        samples = [
            b"gh" + b"p_" + b"x" * 36,
            b"github" + b"_pat_" + b"x" * 65,
            b"-----BEGIN " + b"PRIVATE KEY-----\n" + b"a" * 48,
            b'{"storePassword": "fictional value"}',
        ]
        target = self.folder / "untrusted.apk"
        for data in samples:
            target.write_bytes(zipped("nested.jar", zipped("fictional.txt", data)))
            self.check(target, 1)
        self.assertFalse(set(privacy.inspect_content(b'keyPassword="$' + b'{KEY_PASSWORD}"')))

    def test_archives_and_nested_metadata(self):
        target = self.folder / "example.tar.gz"
        for name in ("private.jks", ".env", "identity.p12", "key.properties"):
            target.write_bytes(packed("nested.zip", zipped(name, b"sample")))
            self.check(target, 1)
        target.write_bytes(packed("lib/app.so", b"synthetic executable"))
        self.check(target, 0)
        target.write_bytes(target.read_bytes()[:-4])
        self.check(target, 2)

    def test_only_identical_reviewed_source_in_expected_location(self):
        name = "proxy-source/go/example.zip"
        archive = zipped("fixture.key", b"sample")
        with patch.object(privacy, "REVIEWED", {name: hashlib.sha256(archive).hexdigest()}):
            target = self.folder / "app-proxy-source.tar.gz"
            target.write_bytes(packed(name, archive))
            self.check(target, 0)
            target.write_bytes(packed("elsewhere.zip", archive))
            self.check(target, 1)
            target.write_bytes(packed(name, zipped("changed.key", b"changed")))
            self.check(target, 1)
            other = self.folder / "app-linux.tar.gz"
            other.write_bytes(packed(name, archive))
            self.check(other, 1)

    def test_bounds_and_incomplete_input(self):
        self.check(self.folder, 2)
        target = self.folder / "sample.zip"
        for body in (b"invalid", zipped("../outside", b"abc")):
            target.write_bytes(body)
            self.check(target, 2)
        target.write_bytes(zipped("sub.zip", zipped("note", b"okay")))
        for limit in ("MAX_DEPTH", "MAX_ITEM", "MAX_MEMBERS", "MAX_TOTAL"):
            with patch.object(privacy, limit, 1):
                self.check(target, 2)
        self.check(target, 0)

    def test_bundle_link_boundaries(self):
        (self.folder / "outside").write_bytes(b"fixture")
        app = self.folder / "app"
        app.mkdir()
        (app / "real").write_bytes(b"fixture")
        (app / "link").symlink_to("real")
        self.check(app, 0)
        (app / "escape").symlink_to("../outside")
        self.check(app, 2)

    def test_workflow_gates_each_upload_without_credentials(self):
        workflow = Path(__file__).resolve().parents[2] / ".github/workflows/release.yml"
        lines = workflow.read_text(encoding="utf-8").splitlines()
        uploads = [i for i, line in enumerate(lines) if "- uses: actions/upload-artifact@" in line]
        self.assertEqual(len(uploads), 6)
        publish = lines.index("      - name: Publish verified packages")
        for i in uploads + [publish]:
            self.assertIn(" -IB tool/ci/check_privacy.py ", lines[i-1])
            self.assertNotIn("secrets", "\n".join(lines[i-2:i]))


if __name__ == "__main__":
    unittest.main()
