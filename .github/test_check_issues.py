"""Offline CLI regressions for the implementation dependency gate."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

GATE = Path(__file__).resolve().with_name("check_issues.py")
REPO = "example/player"
ISSUES = f"https://api.github.com/repos/{REPO}/issues"
ACCEPTANCE = "## Acceptance criteria\n\n- [ ] Return opens the selected entry's menu once."
DEPENDENCIES = "issues/23/dependencies/blocked_by?per_page=100"
FILES = "pulls/98/files?per_page=100"

# Reproduce gh api's single-object and --paginate --slurp output shapes.
FAKE_GH = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path

_, command, endpoint, *flags = sys.argv
prefix = "repos/" + os.environ["GH_REPO"] + "/"
if command != "api" or not endpoint.startswith(prefix):
    sys.exit("Unexpected gh request")
data = json.loads(Path("responses.json").read_text())[endpoint[len(prefix):]]
if isinstance(data, dict) and "on_reread" in data:
    marker = Path("read")
    if marker.exists():
        data = data["on_reread"]
    marker.touch()
if data is None:
    sys.exit("Dependency API unavailable")
if isinstance(data, list):
    if "--paginate" not in flags:
        data = data[:1]
    if "--slurp" not in flags:
        data = data[0]
print(json.dumps(data))
"""


class GateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        (self.root / "python3").symlink_to(sys.executable)
        gh = self.root / "gh"
        gh.write_text(FAKE_GH)
        gh.chmod(0o700)
        self.child = dict(number=23, state="open", parent_issue_url=f"{ISSUES}/17", body=ACCEPTANCE)
        self.responses = {
            "issues/17": dict(number=17, state="open", title="Spec: Playlist navigation"),
            "issues/23": self.child,
            DEPENDENCIES: [[dict(number=19, state="closed")]],
        }

    def check(self, *args, error=None):
        (self.root / "read").unlink(missing_ok=True)
        (self.root / "responses.json").write_text(json.dumps(self.responses))
        result = subprocess.run(
            [sys.executable, str(GATE), *args], cwd=self.root, timeout=15,
            env={"PATH": str(self.root),
                 "GH_REPO": REPO, "PR_HEAD": "reviewed"},
            text=True, capture_output=True,
        )
        self.assertEqual(result.returncode, 1 if error else 0, result.stdout + result.stderr)
        if error:
            self.assertNotIn("Traceback", result.stderr)
            self.assertIn("Cannot verify implementation tickets", result.stderr)
            self.assertIn(error, result.stderr)
        return result.stdout

    def pull_request(self, body, *, head="reviewed", pages=None, reported_count=None):
        if pages is None:
            pages = [[{"filename": "Sources/Player.swift"}]]
        if reported_count is None:
            reported_count = sum(len(page) for page in pages)
        self.responses["pulls/98"] = dict(
            head={"sha": head}, body=body, changed_files=reported_count,
        )
        self.responses[FILES] = pages

    def test_dispatch_stops_on_a_later_page_of_native_blockers(self):
        self.responses[DEPENDENCIES].append([dict(number=21, state="open")])
        self.check("--spec", "17", "23", error="#23 blocked by #21")

    def test_dispatch_allows_a_linked_child_with_closed_dependencies(self):
        self.child["issue_dependencies_summary"] = {"blocked_by": 0, "total_blocked_by": 1}
        self.assertIn("unblocked tickets [23]", self.check("--spec", "17", "23"))

    def test_ordinary_issue_cannot_stand_in_for_a_spec(self):
        self.responses["issues/17"].update(title="Playlist navigation", body=ACCEPTANCE)
        self.check("--spec", "17", "23", error="#17 needs a spec title")

    def test_only_an_open_issue_can_be_a_ticket(self):
        for fields in ({"state": "closed"}, {"pull_request": {"number": 23}}):
            with self.subTest(fields=fields):
                self.responses["issues/23"] = dict(self.child, **fields)
                self.check("--spec", "17", "23", error="#23 must be an open issue")

    def test_wrong_native_parent_cannot_be_overridden_by_text(self):
        self.child.update(parent_issue_url=f"{ISSUES}/18", body="Part of #17\n" + ACCEPTANCE)
        self.check("--spec", "17", "23", error="#23 does not belong to spec #17")

    def test_parent_must_be_unambiguous_and_outside_examples(self):
        del self.child["parent_issue_url"]
        for prefix, reason in [
            ("~~~\nPart of #17\n~~~", "has no parent"),
            ("Part of #17\nPart of #18", "Conflicting parent"),
        ]:
            with self.subTest(prefix=prefix):
                self.child["body"] = prefix + "\n" + ACCEPTANCE
                self.check("--spec", "17", "23", error=reason)

    def test_empty_acceptance_section_is_not_evidence(self):
        for empty in ["<!-- fill in -->", "- [ ]", "12. [x]", "1) [ ]", "Blocked by: #19",
                      "Part of #17", "## Notes\nUnrelated text"]:
            with self.subTest(empty=empty):
                self.child["body"] = "## Acceptance criteria\n" + empty
                self.check("--spec", "17", "23", error="#23 needs acceptance criteria")

    def test_written_parent_and_grouped_criteria_with_real_behavior(self):
        del self.child["parent_issue_url"]
        self.child["body"] = ("Part of #17\n## Acceptance criteria\n### macOS\n"
                              "1. [ ] Part of the Playlist remains visible.")
        self.check("--spec", "17", "23")

    def test_fenced_comment_cannot_hide_a_written_blocker(self):
        self.child["body"] += "\n~~~\n<!--\n~~~\nBlocked by: #21"
        self.responses["issues/21"] = {"state": "open"}
        self.check("--spec", "17", "23", error="#23 blocked by #21")
        self.responses["issues/21"]["state"] = "closed"
        self.check("--spec", "17", "23")

    def test_inconsistent_summary_stops_dispatch(self):
        self.child["issue_dependencies_summary"] = {"blocked_by": 1, "total_blocked_by": 2}
        self.check("--spec", "17", "23", error="Inconsistent dependency list")

    def test_dependency_api_failure_is_not_an_empty_list(self):
        self.responses[DEPENDENCIES] = None
        self.check("--spec", "17", "23", error="Dependency API unavailable")

    def test_design_references_cannot_authorize_a_product_pr(self):
        self.pull_request("First native detail changes from #96 and #97.")
        self.check("--pr", "98", error="Provide one 'Spec:")

    def test_full_local_issue_urls_work_alongside_design_links(self):
        url = f"https://github.com/{REPO}/issues/"
        self.pull_request(f"Spec: {url}17\nCloses {url}23.\nDesign #97")
        self.assertIn("unblocked tickets [23]", self.check("--pr", "98"))

    def test_missing_or_hidden_ticket_is_rejected(self):
        for body in [None, "Spec: #17", "Spec: #17\n<!-- Closes #23 -->",
                     "Spec: #17\n~~~\nCloses #23\n~~~"]:
            with self.subTest(body=body):
                self.pull_request(body)
                self.check("--pr", "98", error="Provide one 'Spec:")

    def test_one_blocked_ticket_stops_the_whole_pr(self):
        self.pull_request("Spec: #17\nCloses #23\nImplements: #24")
        self.responses["issues/24"] = dict(self.child, number=24)
        self.responses["issues/24/dependencies/blocked_by?per_page=100"] = [
            [dict(number=21, state="open")]
        ]
        self.check("--pr", "98", error="#24 blocked by #21")

    def test_pure_design_and_retro_need_no_ticket(self):
        for path in ["design/Collection.html", ".github/workflows/ci.yml"]:
            with self.subTest(path=path):
                self.pull_request(None, pages=[[{"filename": path}]])
                self.assertIn("No app, package or test changes", self.check("--pr", "98"))

    def test_later_page_of_test_changes_requires_a_ticket(self):
        self.pull_request("Design only", pages=[
            [{"filename": f"design/{index}.html"} for index in range(100)],
            [{"filename": "Tests/Fixture.json"}],
        ])
        self.check("--pr", "98", error="Provide one 'Spec:")

    def test_moving_a_product_file_into_docs_is_not_exempt(self):
        moved = dict(filename="docs/old.txt", previous_filename="Apps/data.txt")
        self.pull_request(None, pages=[[moved]])
        self.check("--pr", "98", error="Provide one 'Spec:")

    def test_incomplete_file_list_cannot_exempt_a_pr(self):
        self.pull_request(None, pages=[[dict(filename="docs/one.md")]], reported_count=2)
        self.check("--pr", "98", error="Incomplete pull request file list")

    def test_body_or_head_change_during_pagination_requires_a_retry(self):
        for change in ({"body": ""}, {"head": {"sha": "new"}}):
            with self.subTest(change=change):
                self.pull_request("Spec: #17\nCloses #23")
                pr = self.responses["pulls/98"]
                pr["on_reread"] = dict(pr, **change)
                self.check("--pr", "98", error="Pull request changed while reading files")

    def test_stale_head_cannot_pass_with_valid_links(self):
        self.pull_request("Spec: #17\nCloses #23", head="different")
        self.check("--pr", "98", error="Pull request head changed")


if __name__ == "__main__":
    unittest.main()
