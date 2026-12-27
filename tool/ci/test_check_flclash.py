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
