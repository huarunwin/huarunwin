import hashlib
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_proxy_android as core


class AndroidCoreCacheTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.output = self.root / "out"
        self.source = self.root / "source"
        self.source.mkdir()
        self.reader = self.root / "llvm-readelf"
        self.archive = self.root / "cache/fixture-arm64-v8a.zip"
        self.abi = "arm64-v8a"
        self.header = b"\x7fELF\x02\x01" + bytes(10) + b"\x03\0\xb7\0"
        for name in core.LIBRARIES:
            (self.source / name).write_bytes(self.header + name.encode())
        self.hashes = {name: core.digest(self.source / name) for name in core.LIBRARIES}

    def restore(self):
        return core.restore(self.archive, self.output, self.reader, self.abi)

    @patch("build_proxy_android.subprocess.check_output", return_value="  LOAD 0x0 0x4000\n")
    def test_miss_then_reuse_and_verify_all_three_libraries(self, readelf):
        self.assertFalse(self.restore())
        core.save(self.archive, self.source, self.hashes)
        self.assertTrue(self.restore())
        self.assertEqual(readelf.call_count, 3)
        self.assertEqual({p.name: core.digest(p) for p in self.output.iterdir()}, self.hashes)

    @patch("build_proxy_android.subprocess.check_output", return_value="  LOAD 0x0 0x4000\n")
    def test_corrupt_or_relabelled_entry_never_overwrites_output(self, readelf):
        self.output.mkdir()
        sentinel = self.output / core.LIBRARIES[0]
        sentinel.write_bytes(b"previous")
        core.save(self.archive, self.source, {**self.hashes, core.LIBRARIES[-1]: "bad"})
        self.assertFalse(self.restore())
        core.save(self.archive, self.source, self.hashes)
        self.archive = self.archive.rename(self.archive.with_name("other-arm64-v8a.zip"))
        self.assertFalse(self.restore())
        self.archive.write_bytes(b"truncated")
        self.assertFalse(self.restore())
        self.assertEqual(sentinel.read_bytes(), b"previous")
        self.assertEqual(list(self.output.iterdir()), [sentinel])

    @patch("build_proxy_android.subprocess.check_output")
    def test_wrong_architecture_and_4k_alignment_are_rejected(self, readelf):
        core.save(self.archive, self.source, self.hashes)
        readelf.return_value = "  LOAD 0x0 0x1000\n"
        self.assertFalse(self.restore())
        readelf.return_value = "  LOAD 0x0 0x4000\n"
        for abi in ("armeabi-v7a", "x86_64"):
            self.abi = abi
            self.assertFalse(self.restore())
        self.assertFalse(self.output.exists())

    @patch("build_proxy_android.subprocess.check_output", return_value="fixture version")
    def test_cache_key_tracks_native_inputs_but_ignores_flutter_ui(self, version):
        jni = self.root / "jni"
        jni.mkdir()
        (self.root / ".cargo").mkdir()
        inputs = [jni / "Cargo.lock", jni / "lib.rs", self.root / ".cargo/config.toml",
                  self.root / "source.properties"]
        for path in inputs:
            path.write_text("old")

        def key():
            return core.fingerprint(self.root, self.root)

        with patch.object(core, "JNI", jni), patch.object(core, "ROOT", self.root):
            initial = key()
            (self.root / "main.dart").write_text("new")
            self.assertEqual(initial, key())
            for path in inputs:
                path.write_text("changed")
                self.assertNotEqual(initial, key())
                path.write_text("old")
            with patch.object(core, "CONCORD", "changed"):
                self.assertNotEqual(initial, key())
            with patch.dict(os.environ, {"RUSTFLAGS": "new flags"}):
                self.assertNotEqual(initial, key())
            version.return_value = "updated toolchain"
            self.assertNotEqual(initial, key())
            with patch.object(core, "CA_SHA256", hashlib.sha256(b"wrong").hexdigest()):
                with self.assertRaisesRegex(ValueError, "CA bundle"):
                    key()
