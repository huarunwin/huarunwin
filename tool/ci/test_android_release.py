import unittest
from pathlib import Path
import subprocess
import tempfile
from unittest.mock import patch
import zipfile

from android_release import (CA_ASSET, OFFLINE_DOCUMENTS, PROXY_LIBRARIES, ROOT, VERSION_ASSET,
                             certificate_digest,
                             package, property_value, verify_apk, verify_payload, verify_release_libraries)


MANIFEST = """
    E: service (line=1)
      A: android:name(0x01010003)="com.follow.clash.service.VpnService"
      A: android:permission(0x01010006)="android.permission.BIND_VPN_SERVICE"
      A: android:exported(0x01010010)=(type 0x12)0x0
      E: intent-filter
        E: action
          A: android:name(0x01010003)="android.net.VpnService"
"""


def fixture(apk, *, omit=None, machine=183, stale_core=False, abi="arm64-v8a"):
    with zipfile.ZipFile(apk, "w") as archive:
        for name in ("libflutter.so", "libapp.so", *PROXY_LIBRARIES):
            if name != omit:
                archive.writestr(f"lib/{abi}/" + name,
                                 b"\x7fELF\x02\x01" + bytes(12) + machine.to_bytes(2, "little")
                                 + ((ROOT / CA_ASSET).read_bytes() if name == "libconcord.so" and not stale_core else b""))
        for name in (*OFFLINE_DOCUMENTS, CA_ASSET, VERSION_ASSET):
            if name != omit:
                archive.write(ROOT / name, "assets/flutter_assets/" + name)


class AndroidReleaseTests(unittest.TestCase):
    def test_release_checks_all_packaged_libraries_including_plugins(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            apk = root / "app.apk"
            reader = root / "ndk/28.2.13676358/toolchains/llvm/prebuilt/host/bin/llvm-readelf"
            reader.parent.mkdir(parents=True)
            reader.touch()
            fixture(apk)
            with zipfile.ZipFile(apk, "a") as archive:
                archive.writestr("lib/arm64-v8a/libplugin.so", b"plugin")
            with self.assertRaisesRegex(ValueError, "ELF architecture: .*libplugin"):
                verify_payload(apk, "arm64-v8a", MANIFEST)
            good = "  LOAD 0x0 0x4000\n  LOAD 0x4000 0x10000\n"
            with patch("android_release.android_sdk", return_value=root), \
                    patch("android_release.subprocess.check_output", return_value=good) as run:
                verify_release_libraries(apk, "arm64-v8a")
                self.assertEqual(run.call_count, len(PROXY_LIBRARIES) + 3)
                for bad in ["no segments", good + "  LOAD 0x8000 0x1000\n"]:
                    run.side_effect = [good] * (len(PROXY_LIBRARIES) + 2) + [bad]
                    with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, "16 KiB.*libplugin"):
                        verify_release_libraries(apk, "arm64-v8a")

    def test_armv7_allows_4k_plugins_but_keeps_16k_for_core_and_64_bit(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            apk = root / "app.apk"
            reader = root / "ndk/28.2.13676358/toolchains/llvm/prebuilt/host/bin/llvm-readelf"
            reader.parent.mkdir(parents=True)
            reader.touch()
            aligned = "  LOAD 0x0 0x4000\n"
            small = "  LOAD 0x0 0x1000\n"
            with patch("android_release.android_sdk", return_value=root), \
                    patch("android_release.subprocess.check_output") as run:
                fixture(apk, abi="armeabi-v7a")
                run.side_effect = [small, small, aligned, aligned, aligned, small, small]
                verify_release_libraries(apk, "armeabi-v7a")
                run.side_effect = [small, small, small]
                with self.assertRaisesRegex(ValueError, "16 KiB.*libconcord"):
                    verify_release_libraries(apk, "armeabi-v7a")
                run.side_effect = ["  LOAD 0x0 0x800\n"]
                with self.assertRaisesRegex(ValueError, "4 KiB"):
                    verify_release_libraries(apk, "armeabi-v7a")
                fixture(apk, abi="x86_64")
                run.side_effect = [small]
                with self.assertRaisesRegex(ValueError, "16 KiB"):
                    verify_release_libraries(apk, "x86_64")

    def test_optimized_apk_requires_both_flutter_and_app_libraries(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            apk = root / "app.apk"
            with patch("android_release.android_sdk", return_value=root):
                with self.assertRaisesRegex(ValueError, "Android NDK"):
                    verify_release_libraries(apk, "arm64-v8a")
                reader = root / "ndk/28.2.13676358/toolchains/llvm/prebuilt/host/bin/llvm-readelf"
                reader.parent.mkdir(parents=True)
                reader.touch()
                for name in ("libapp.so", "libflutter.so"):
                    fixture(apk, omit=name)
                    with self.subTest(missing=name), self.assertRaisesRegex(ValueError, "Missing"):
                        verify_release_libraries(apk, "arm64-v8a")

    def test_proxy_payload_requires_every_library_and_document_and_a_private_vpn_service(self):
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "app.apk"
            for missing in (*PROXY_LIBRARIES, *OFFLINE_DOCUMENTS, CA_ASSET, VERSION_ASSET):
                fixture(apk, omit=missing)
                with self.subTest(missing=missing), self.assertRaises(ValueError):
                    verify_payload(apk, "arm64-v8a", MANIFEST)
            fixture(apk, stale_core=True)
            with self.assertRaisesRegex(ValueError, "CA bundle"):
                verify_payload(apk, "arm64-v8a", MANIFEST)
            fixture(apk, machine=62)
            with self.assertRaisesRegex(ValueError, "ELF architecture"):
                verify_payload(apk, "arm64-v8a", MANIFEST)
            fixture(apk)
            receiver = MANIFEST.replace("E: service", "E: receiver")
            for manifest in ("", MANIFEST * 2,
                             MANIFEST.replace("com.follow.clash.service.VpnService", "example.Other"),
                             MANIFEST + MANIFEST.replace("com.follow.clash.service.VpnService", "example.Other"),
                             MANIFEST.replace("BIND_VPN_SERVICE", "INTERNET") + receiver,
                             MANIFEST.replace("android.net.VpnService", "example.action") + receiver,
                             MANIFEST.replace(")0x0", ")0xffffffff") + receiver,
                             MANIFEST.replace("BIND_VPN_SERVICE", "INTERNET"),
                             MANIFEST.replace(")0x0", ")0xffffffff")):
                with self.subTest(manifest=manifest), self.assertRaisesRegex(ValueError, "VPN service"):
                    verify_payload(apk, "arm64-v8a", manifest)

    def test_missing_secrets_fail_before_building_or_writing_credentials(self):
        with patch.dict("os.environ", {}, clear=True), patch("android_release.subprocess.run") as run:
            with self.assertRaisesRegex(ValueError, "Configure GitHub signing Secrets"):
                package()
            run.assert_not_called()

    def test_certificate_digest_is_exact_not_a_label_or_partial_digest(self):
        self.assertEqual(certificate_digest(":".join(["AB"] * 32)), "ab" * 32)
        for value in ("", "release", "ab" * 31, "zz" * 32):
            with self.assertRaises(ValueError):
                certificate_digest(value)

    def test_java_properties_cannot_be_injected_by_a_password(self):
        escaped = property_value(" a=b\\c\nstoreFile=other\r\t密")
        self.assertEqual(escaped, "\\ a\\=b\\\\c\\nstoreFile\\=other\\r\\t\\u5bc6")
        self.assertNotIn("\n", escaped)

    def test_debug_channel_accepts_only_its_pinned_debug_certificate(self):
        certificate = "ab" * 32
        signature = (f"Number of signers: 1\nSigner #1 certificate SHA-256 digest: {certificate}\n"
                     "Signer #1 certificate DN: CN=Android Debug, O=Android\n")
        identity = "package: name='win.huarun.huarunwin' versionCode='2042' versionName='0.1.0-pre.42'\n"
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "app.apk"
            fixture(apk)
            for expected, valid in [(certificate, True), ("cd" * 32, False)]:
                with self.subTest(expected=expected), \
                        patch("android_release.sdk_tool", side_effect=Path), \
                        patch("android_release.subprocess.run", side_effect=[
                            subprocess.CompletedProcess([], 0, stdout=signature),
                            subprocess.CompletedProcess([], 0, stdout=identity),
                            subprocess.CompletedProcess([], 0, stdout=MANIFEST),
                            subprocess.CompletedProcess([], 0),
                        ]) as run:
                    if valid:
                        record = verify_apk(apk, "0.1.0-pre.42", 42, expected, "arm64-v8a", channel="debug")
                        self.assertEqual(record["certificateSha256"], certificate)
                        run.assert_called_with(["zipalign", "-c", "-P", "16", "4", str(apk)], check=True)
                    else:
                        with self.assertRaises(ValueError):
                            verify_apk(apk, "0.1.0-pre.42", 42, expected, "arm64-v8a", channel="debug")

    def test_actual_apk_metadata_must_match_certificate_version_and_architecture(self):
        certificate = "ab" * 32
        signature = f"Number of signers: 1\nSigner #1 certificate SHA-256 digest: {certificate}\n"
        identity = "package: name='win.huarun.huarunwin' versionCode='2042' versionName='0.1.0-pre.42'\n"
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "app.apk"
            fixture(apk)
            cases = [
                (signature, identity, "arm64-v8a", True),
                (signature.replace("Signer #1", "V2 Signer:"), identity, "arm64-v8a", True),
                (signature.replace("Signer #1", "V2 Signer:") +
                 f"V3.1 Signer: certificate SHA-256 digest: {certificate}\n", identity, "arm64-v8a", True),
                (signature.replace("Number of signers: 1", "Number of signers: 2"), identity, "arm64-v8a", False),
                (signature.replace(certificate, "cd" * 32), identity, "arm64-v8a", False),
                (signature + "Signer #1 certificate DN: CN=Android Debug\n", identity, "arm64-v8a", False),
                (signature, identity.replace("2042", "2041"), "arm64-v8a", False),
                (signature, identity.replace("0.1.0-pre.42", "0.1.0"), "arm64-v8a", False),
                (signature, identity.replace("win.huarun.huarunwin", "org.example.other"), "arm64-v8a", False),
                (signature, identity.replace("2042", "1042"), "armeabi-v7a", False),
            ]
            for signed, badging, abi, valid in cases:
                with self.subTest(signed=signed, badging=badging, abi=abi), \
                        patch("android_release.sdk_tool", side_effect=Path), \
                        patch("android_release.subprocess.run", side_effect=[
                            subprocess.CompletedProcess([], 0, stdout=signed),
                            subprocess.CompletedProcess([], 0, stdout=badging),
                            subprocess.CompletedProcess([], 0, stdout=MANIFEST),
                            subprocess.CompletedProcess([], 0),
                        ]) as run:
                    if valid:
                        record = verify_apk(apk, "0.1.0-pre.42", 42, certificate, abi)
                        self.assertEqual(record["versionCode"], 2042)
                        self.assertEqual(record["certificateSha256"], certificate)
                        run.assert_called_with(["zipalign", "-c", "-P", "16", "4", str(apk)], check=True)
                    else:
                        with self.assertRaises(ValueError):
                            verify_apk(apk, "0.1.0-pre.42", 42, certificate, abi)


if __name__ == "__main__":
    unittest.main()
