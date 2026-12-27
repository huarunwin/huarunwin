import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import check_flclash as check


class FlClashReviewTests(unittest.TestCase):
    def test_review_requires_one_pair_of_full_revisions(self):
        url = "https://github.com/huarunwin/FlClash/compare/" + "a" * 40 + "..." + "b" * 40 + ")"
        self.assertEqual(check.reviewed_pins(url), ("a" * 40, "b" * 40))
        for invalid in ("", url[:-2] + ")", url + url):
            with self.assertRaises(ValueError):
                check.reviewed_pins(invalid)

    @patch("check_flclash.git", return_value="other")
    def test_unreviewed_pin_is_rejected(self, git):
        with self.assertRaisesRegex(ValueError, "submodule pin"):
            check.verify("upstream", "reviewed")

    @patch("check_flclash.git", side_effect=["fork", "fork", " M lib/file.dart"])
    def test_uncommitted_adaptations_are_rejected(self, git):
        with self.assertRaisesRegex(ValueError, "Unreviewed changes"):
            check.verify("upstream", "fork")

    @patch("check_flclash.git", side_effect=["fork", "fork", "", "unexpected"])
    def test_android_build_and_fork_must_use_the_same_concord(self, git):
        with self.assertRaisesRegex(ValueError, "concord pin"):
            check.verify("upstream", "fork")

    @patch("check_flclash.git")
    def test_candidate_reports_shared_paths_and_requires_review_even_without_overlap(self, git):
        for path in ("shared", "new"):
            with self.subTest(path=path), tempfile.TemporaryDirectory() as tmp, patch.object(check, "ROOT", Path(tmp)):
                git.side_effect = ["candidate", path, "shared", "false", "abc1234 feat(core): new feature",
                                   "+++ b/CHANGELOG.md\n+Added support", "pin change", "stat"]
                with self.assertRaisesRegex(ValueError, "new features"):
                    check.report_candidate("upstream", "fork", "candidate")
                report = (Path(tmp) / "build/proxy/flclash-review-candidate.txt").read_text()
                self.assertIn(f"Also adapted: {int(path == 'shared')}", report)
                self.assertIn("feat(core): new feature", report)
                self.assertIn("Added support", report)
                self.assertIn("pin change", report)

    def test_embedded_guards_reject_bare_helper_constants_and_ca_drift(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fork = root / "third_party/FlClash"
            ca_bytes = b"test-ca-bundle"
            digest = hashlib.sha256(ca_bytes).hexdigest()
            (root / "assets/proxy").mkdir(parents=True)
            (root / "assets/proxy/ca-certificates.crt").write_bytes(ca_bytes)
            (root / "tool").mkdir(parents=True)
            (root / "tool/build_proxy_android.py").write_text(f'CA_SHA256 = "{digest}"\n', encoding="utf-8")
            (fork / "plugins/setup/setup_hooks/lib/src").mkdir(parents=True)
            (fork / "plugins/setup/setup_hooks/lib/src/embedded.dart").write_text(
                f"const _expectedCa =\n    '{digest}';\n",
                encoding="utf-8",
            )
            (fork / "lib/common").mkdir(parents=True)
            (fork / "lib/common/constant.dart").write_text(
                "const helperSocketPath = '/run/flclash/helper.sock';\n",
                encoding="utf-8",
            )
            (fork / "lib/core").mkdir(parents=True)
            (fork / "lib/core/privilege.dart").write_text(
                "final sock = activeHelperSocket;\n",
                encoding="utf-8",
            )
            check.verify_embedded_guards(root=root, fork=fork)

            (fork / "lib/core/privilege.dart").write_text(
                "final sock = helperSocketPath;\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(ValueError, "activeHelper\\*"):
                check.verify_embedded_guards(root=root, fork=fork)

            (fork / "lib/core/privilege.dart").write_text(
                "final sock = activeHelperSocket;\n",
                encoding="utf-8",
            )
            (fork / "plugins/setup/setup_hooks/lib/src/embedded.dart").write_text(
                "const _expectedCa =\n    '" + "0" * 64 + "';\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(ValueError, "CA bundle digest mismatch"):
                check.verify_embedded_guards(root=root, fork=fork)
