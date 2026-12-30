"""Weekly version notifications never create duplicate issues or release PRs."""
import unittest
from pathlib import Path

import yaml

from wow_version_watch import candidates, create_missing, build_parts

ROOT = Path(__file__).resolve().parents[2]


class FakeGitHub:
    def __init__(self, pages=()):
        self.pages = list(pages)
        self.calls = []

    def call(self, path, method="GET", payload=None):
        self.calls.append((path, method, payload))
        if method == "GET":
            return self.pages.pop(0)
        if path != "/issues" or method != "POST":
            raise AssertionError("Unexpected mutation")
        return {**payload, "html_url": "https://github.com/example/repo/issues/1"}


class WatchTests(unittest.TestCase):
    def setUp(self):
        self.addon = {"name": "CompactAddonButtons", "release": {"curseforge": {"project_id": 1,
            "targets": [{"game_version_type_id": 88568, "game_versions": ["1.60.1"]},
                        {"game_version_type_id": 517, "game_versions": ["12.1.7"]}]}}}
        self.lock = {"schema": 1, "profiles": {"88568": {"build": "1.60.1.71619"}, "517": {"build": "12.1.7.71586"}}}

    def test_only_newer_full_builds_create_candidates(self):
        self.assertEqual(candidates(self.addon, self.lock, {"88568": "1.60.1.71619", "517": "12.1.7.71585"}), [])
        notices = candidates(self.addon, self.lock, {"88568": "1.60.1.71620", "517": "12.1.8.71587"})
        self.assertEqual(len(notices), 2)
        self.assertIn("1.60.1.71620", notices[1]["title"])
        self.assertIn("12.1.8.71587", notices[0]["marker"])
        self.assertGreater(build_parts("12.1.10.2"), build_parts("12.1.9.9999"))
        with self.assertRaises(ValueError):
            candidates(self.addon, self.lock, {"88568": "1.60.1.71620"})

    def test_no_candidates_does_not_call_github(self):
        api = FakeGitHub()
        self.assertEqual(create_missing(api, []), [])
        self.assertEqual(api.calls, [])

    def test_closed_issue_marker_deduplicates_across_pages(self):
        notice, = candidates(self.addon, self.lock, {"88568": "1.60.1.71620", "517": "12.1.7.71586"})
        first = [{"title": f"Unrelated {number}", "body": None} for number in range(100)]
        api = FakeGitHub([first, [{"title": "Renamed", "body": notice["marker"], "state": "closed"}]])
        self.assertEqual(create_missing(api, [notice]), [])
        self.assertEqual(len(api.calls), 2)
        self.assertTrue(all(call[1] == "GET" for call in api.calls))

    def test_same_title_and_repeated_candidates_do_not_duplicate(self):
        notice, = candidates(self.addon, self.lock, {"88568": "1.60.1.71620", "517": "12.1.7.71586"})
        api = FakeGitHub([[{"title": notice["title"], "body": "", "pull_request": {}}]])
        self.assertEqual(len(create_missing(api, [notice, notice])), 1)
        self.assertEqual(sum(call[1] == "POST" for call in api.calls), 1)
        api = FakeGitHub([[{"title": notice["title"], "state": "open"}]])
        self.assertEqual(create_missing(api, [notice]), [])
        self.assertEqual(len(api.calls), 1)

    def test_watcher_is_weekly_and_cannot_write_contents(self):
        watch = yaml.load((ROOT / ".github/workflows/client-versions.yml").read_text(), Loader=yaml.BaseLoader)
        self.assertEqual(watch["on"]["schedule"], [{"cron": "23 7 * * 1"}])
        self.assertEqual(watch["jobs"]["watch"]["permissions"], {"contents": "read", "issues": "write"})
        self.assertEqual(watch["jobs"]["watch"]["if"], "github.ref == 'refs/heads/main'")
        self.assertFalse(any("secrets." in str(step) for step in watch["jobs"]["watch"]["steps"]))
        for step in watch["jobs"]["watch"]["steps"]:
            if "uses" in step:
                self.assertRegex(step["uses"], r"^[\w-]+/[\w-]+@[0-9a-f]{40}$")
            if step.get("uses", "").startswith("actions/checkout@"):
                self.assertEqual(step["with"]["persist-credentials"], "false")
        self.assertEqual(watch["jobs"]["watch"]["steps"][-1]["run"], "python .github/ci/wow_version_watch.py")
        for name in ("ci.yml", "next-release.yml"):
            data = yaml.load((ROOT / ".github/workflows" / name).read_text(), Loader=yaml.BaseLoader)
            self.assertNotIn("schedule", data["on"])
