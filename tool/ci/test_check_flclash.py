import io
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

    @patch("sys.stdout", new_callable=io.StringIO)
    @patch("check_flclash.git")
    def test_candidate_reports_conflicts_and_requires_review_even_without_overlap(self, git, output):
        for path in ("shared", "new"):
            git.side_effect = ["candidate", path, "shared", "commits", "stat"]
            with self.assertRaisesRegex(ValueError, "new features"):
                check.report_candidate("upstream", "fork", "candidate")
            self.assertEqual(output.getvalue().splitlines()[-1], "shared" if path == "shared" else "(none)")
