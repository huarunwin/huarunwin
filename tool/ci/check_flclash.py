"""Check reviewed FlClash pins offline, or report an upstream upgrade for review."""

import argparse
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
MODULE = "third_party/FlClash"
FORK = ROOT / MODULE
SPEC = ROOT / "docs/flclash-adaptation.md"


def git(*args, cwd=FORK):
    return subprocess.check_output(["git", *args], cwd=cwd, text=True).strip()


def reviewed_pins(markdown):
    matches = re.findall(
        r"https://github\.com/huarunwin/FlClash/compare/([a-f0-9]{40})\.\.\.([a-f0-9]{40})\)",
        markdown,
    )
    if len(matches) != 1:
        raise ValueError("Keep one current upstream...fork comparison in docs/flclash-adaptation.md")
    return matches[0]


def changed(before, after):
    return set(git("diff", "--name-only", "--no-renames", before, after, "--").splitlines())


def report_candidate(upstream, fork, candidate):
    revision = git("rev-parse", "--verify", "--end-of-options", candidate + "^{commit}")
    if revision == upstream:
        print("Upstream matches the reviewed baseline.")
        return
    changes = changed(upstream, revision)
    adaptations = changed(upstream, fork)
    print(f"Upstream review required: {upstream} -> {revision}")
    print(git("log", "--oneline", "--no-decorate", f"{upstream}..{revision}", "--"))
    print(git("diff", "--stat", "--submodule=short", upstream, revision, "--"))
    print("Changed files also adapted in the fork:")
    print("\n".join(sorted(changes & adaptations)) or "(none)")
    raise ValueError("Review new features with the user and record decisions before merging.")


def verify(upstream, fork):
    if git("rev-parse", ":" + MODULE, cwd=ROOT) != fork or git("rev-parse", "HEAD") != fork:
        raise ValueError("FlClash checkout, submodule pin and reviewed fork commit must match")
    if git("status", "--porcelain", "--untracked-files=normal"):
        raise ValueError("Unreviewed changes in the FlClash checkout")
    notices = (ROOT / "assets/licenses/flclash.txt").read_text()
    for repo, commit in (("concord-net/FlClash", upstream), ("huarunwin/FlClash", fork),
                         ("concord-net/concord", git("rev-parse", "HEAD:concord")),
                         ("chen08209/prism_ui", git("rev-parse", "HEAD:plugins/prism_ui"))):
        if f"https://github.com/{repo}/tree/{commit}" not in notices.splitlines():
            raise ValueError(f"Missing or stale revision in offline notice for {repo}")
    # Shallow CI checkouts have only the exact reviewed gitlink.
    if git("rev-parse", "--is-shallow-repository") == "false":
        git("merge-base", "--is-ancestor", upstream, fork)
        print(f"Reviewed adaptation touches {len(changed(upstream, fork))} paths (renames counted separately).")
    print(f"FlClash {upstream[:8]} -> {fork[:8]} verified.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", help="Local upstream commit or fetched ref to compare, without merging")
    args = parser.parse_args()
    upstream, fork = reviewed_pins(SPEC.read_text())
    if args.candidate:
        report_candidate(upstream, fork, args.candidate)
    else:
        verify(upstream, fork)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
