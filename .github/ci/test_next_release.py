"""Test version increments, generated choices, and the version-PR release boundary."""
import copy
import json
from pathlib import Path
import tempfile
import urllib.error
import unittest
from unittest.mock import patch

import yaml

import addons
import next_release as next_release


class FakeAPI:
    repo = "owner/repo"

    def __init__(self):
        self.files, self.branches, self.tags, self.releases, self.dispatches = {}, {}, {}, {}, []
        self.commits = 0
        self.addon = {"name": "Example", "path": "Example", "manifest": "Example.toc", "status": "release", "release": {"files": ["*.toc"]}}
        self.pr = None

    def text(self, path, ref, optional=False):
        if path == "addons.yml":
            return self.files.get(path, yaml.safe_dump({"schema": 1, "addons": [self.addon]})) if ref == "d" * 40 else yaml.safe_dump({"schema": 1, "addons": [self.addon]})
        if path == "Example/Example.toc":
            if "curseforge" in self.addon["release"]:
                if ref == "d" * 40:
                    return self.files[path]
                return "## Interface: 120107\r\n## Version: 1.2.8\r\n"
            return "## Author: burstmeman\r\n## Version: " + ("1.2.9" if ref == "d" * 40 else "1.2.8") + "\r\nMain.lua\r\n"
        if path == "release-requests/Example.json":
            return self.files[path]
        raise AssertionError(path)

    def optional(self, path):
        if path.startswith("/git/ref/heads/"):
            return self.branches.get(path.removeprefix("/git/ref/heads/"))
        if path.startswith("/git/ref/tags/"):
            return self.tags.get(path.removeprefix("/git/ref/tags/"))
        if path.startswith("/releases/tags/"):
            return self.releases.get(path.removeprefix("/releases/tags/").replace("%2F", "/"))
        raise AssertionError(path)

    def call(self, path, method="GET", payload=None):
        if path.startswith("/releases/tags/"):
            found = self.optional(path)
            if found:
                return found
            raise urllib.error.HTTPError("https://api.github.com" + path, 404, "Not Found", {}, None)
        if path.startswith("/releases?per_page="):
            return list(self.releases.values())
        if path == "/branches/main":
            return {"commit": {"sha": "a" * 40, "commit": {"tree": {"sha": "c" * 40}}}}
        if path == "/git/trees":
            self.files = {f["path"]: f["content"] for f in payload["tree"]}
            return {"sha": "e" * 40}
        if path == "/git/commits":
            self.commits += 1
            assert "Co-authored-by" not in payload["message"]
            assert payload["message"] == "chore(Example): release 1.2.9"
            return {"sha": "b" * 40}
        if path == "/git/refs":
            target = self.branches if payload["ref"].startswith("refs/heads/") else self.tags
            target[payload["ref"].split("/", 2)[2]] = {"object": {"type": "commit", "sha": payload["sha"]}}
            return {}
        if path == "/pulls" and method == "POST":
            assert payload["head"] == "release/Example/1.2.9"
            assert payload["title"] == "chore(Example): release 1.2.9"
            self.pr = {"number": 1, "state": "open", "html_url": "https://github.com/owner/repo/pull/1", "merged": False,
                "user": {"login": "github-actions[bot]"}, "base": {"ref": "main"},
                "head": {"ref": payload["head"], "sha": "b" * 40, "repo": {"full_name": self.repo}}, "merge_commit_sha": "d" * 40}
            return self.pr
        if path.startswith("/pulls?state=all"):
            return [self.pr] if self.pr else []
        if path == "/pulls/1":
            return self.pr
        if path.startswith("/compare/"):
            return {"files": [{"filename": p, "sha": next_release.blob_sha(c)} for p, c in self.files.items()]}
        if path == "/releases":
            assert payload["draft"] is True
            self.releases[payload["tag_name"]] = {"id": 1, **payload}
            return {"id": 1}
        if path == "/actions/workflows/release.yml/dispatches":
            self.dispatches.append(payload)
            return None
        raise AssertionError((path, method))


class NextReleaseTests(unittest.TestCase):
    def setUp(self):
        self.api = FakeAPI()
        self.patch = patch.object(next_release, "registry", return_value=[self.api.addon])
        self.patch.start()
        self.addCleanup(self.patch.stop)

    def prepare(self):
        return next_release.create_request(self.api, "Example", "patch", "Fixed popup input.")

    def auto_config(self):
        self.api.addon["tests"] = {"command": ["python", "tests/run.py"]}
        self.api.addon["release"]["curseforge"] = {
            "project_id": 1, "keep_versions": 2,
            "targets": [{"game_version_type_id": 517, "game_versions": ["12.1.7"]}],
        }

    def test_refresh_skips_registry_update_when_versions_current(self):
        self.auto_config()
        with patch.object(next_release, "fetch_live_versions", return_value={"517": "12.1.7"}):
            next_release.create_request(self.api, "Example", "patch", refresh=True)
        self.assertEqual(self.api.commits, 1)
        self.assertNotIn("addons.yml", self.api.files)
        self.assertNotIn("live_versions", json.loads(self.api.files["release-requests/Example.json"]))

    def test_version_refresh_creates_reproducible_release(self):
        self.auto_config()
        with patch.object(next_release, "fetch_live_versions", return_value={"517": "12.1.8"}) as fetch:
            next_release.create_request(self.api, "Example", "patch", refresh=True)
            next_release.create_request(self.api, "Example", "patch", refresh=True)
        fetch.assert_called_once()
        self.assertIn("## Interface: 120108, 120107", self.api.files["Example/Example.toc"])
        self.assertEqual(addons.parse_config(self.api.files["addons.yml"])[0]["release"]["curseforge"]["targets"][0]["game_versions"], ["12.1.8", "12.1.7"])
        self.api.pr["merged"] = True
        with patch.object(next_release, "fetch_live_versions", side_effect=AssertionError("Must not fetch on finalize")):
            next_release.finalize(self.api, {"number": 1})
        self.assertEqual(self.api.tags["Example/v1.2.9"]["object"]["sha"], "d" * 40)

    def test_failed_version_fetch_creates_no_branch(self):
        self.auto_config()
        with patch.object(next_release, "fetch_live_versions", side_effect=ValueError("Invalid response")), self.assertRaises(ValueError):
            next_release.create_request(self.api, "Example", "patch", refresh=True)
        self.assertEqual(self.api.branches, {})

    def test_next_versions(self):
        self.assertEqual(next_release.next_version("1.2.8", "patch"), "1.2.9")
        self.assertEqual(next_release.next_version("1.2.8", "minor"), "1.3.0")
        self.assertEqual(next_release.next_version("1.2.8", "major"), "2.0.0")
        for version, bump in (("01.2.3", "patch"), ("1.2.3-beta.1", "patch"), ("1.2", "patch"), ("1.2.3", "custom")):
            with self.subTest(version=version, bump=bump), self.assertRaises(ValueError):
                next_release.next_version(version, bump)

    def test_only_versions_and_request_metadata_change(self):
        self.prepare()
        self.assertEqual(set(self.api.files), {"Example/Example.toc", "release-requests/Example.json"})
        self.assertEqual(self.api.files["Example/Example.toc"], "## Author: burstmeman\r\n## Version: 1.2.9\r\nMain.lua\r\n")
        intent = json.loads(self.api.files["release-requests/Example.json"])
        self.assertEqual(intent["tag"], "Example/v1.2.9")
        self.assertEqual(self.api.tags, {})
        self.assertEqual(self.api.dispatches, [])

    def test_repeated_button_press_reuses_open_pr(self):
        first = self.prepare()
        second = self.prepare()
        self.assertEqual(first["number"], second["number"])
        self.assertEqual(self.api.commits, 1)

    def test_denied_pr_creation_resumes_existing_branch(self):
        original = self.api.call
        def denied(path, method="GET", payload=None):
            if path == "/pulls" and method == "POST":
                raise urllib.error.HTTPError("https://api.github.com/repos/owner/repo/pulls", 403, "Forbidden", {}, None)
            return original(path, method, payload)
        with patch.object(self.api, "call", side_effect=denied), self.assertRaisesRegex(SystemExit, "Allow GitHub Actions"):
            self.prepare()
        self.assertEqual(self.api.commits, 1)
        self.assertIsNone(self.api.pr)
        pr = self.prepare()
        self.assertEqual(pr["state"], "open")
        self.assertEqual(self.api.commits, 1, "retry must not rewrite the existing branch")

    def test_modified_or_cancelled_branch_is_not_resumed(self):
        self.prepare()
        self.api.pr["state"] = "closed"
        with self.assertRaisesRegex(ValueError, "cancelled"):
            self.prepare()
        self.api.pr = None
        self.api.files["Example/Main.lua"] = "unrelated changes"
        with self.assertRaisesRegex(ValueError, "modified"):
            self.prepare()

    def test_resume_after_main_advances_keeps_original_base(self):
        self.prepare()
        self.api.pr = None
        original = self.api.call
        def advanced(path, method="GET", payload=None):
            result = original(path, method, payload)
            if path == "/branches/main":
                result["commit"]["sha"] = "f" * 40
            return result
        with patch.object(self.api, "call", side_effect=advanced):
            self.prepare()
        intent = json.loads(self.api.files["release-requests/Example.json"])
        self.assertEqual(intent["base_sha"], "a" * 40)
        self.assertEqual(self.api.commits, 1)

    def test_orphan_branch_must_match_requested_notes(self):
        self.prepare()
        self.api.pr = None
        with self.assertRaisesRegex(ValueError, "different request"):
            next_release.create_request(self.api, "Example", "patch", "Different notes")

    def test_merge_creates_tag_and_dispatches_publication(self):
        self.prepare()
        self.api.pr["merged"] = True
        next_release.finalize(self.api, {"number": 1})
        self.assertEqual(self.api.tags["Example/v1.2.9"]["object"]["sha"], "d" * 40)
        self.assertEqual(self.api.dispatches, [{"ref": "main", "inputs": {"tag": "Example/v1.2.9", "publish": "true"}}])
        self.assertTrue(self.api.releases["Example/v1.2.9"]["draft"])
        next_release.finalize(self.api, {"number": 1})
        self.assertEqual(len(self.api.releases), 1)

    def test_extra_code_cannot_be_auto_released(self):
        self.prepare()
        self.api.pr["merged"] = True
        self.api.files["Example/Main.lua"] = "unexpected code"
        with self.assertRaisesRegex(ValueError, "beyond"):
            next_release.finalize(self.api, {"number": 1})
        self.assertEqual(self.api.tags, {})
        self.assertEqual(self.api.dispatches, [])

    def test_non_bot_fork_and_unmerged_requests_fail(self):
        self.prepare()
        original = copy.deepcopy(self.api.pr)
        for mutation in (lambda p: None, lambda p: p.update(merged=True, user={"login": "someone"}),
                         lambda p: p.update(merged=True, head={**p["head"], "repo": {"full_name": "other/repo"}})):
            self.api.pr = copy.deepcopy(original)
            mutation(self.api.pr)
            with self.assertRaises(ValueError):
                next_release.finalize(self.api, {"number": 1})

    def test_refuses_to_move_an_existing_tag(self):
        self.prepare()
        self.api.pr["merged"] = True
        self.api.tags["Example/v1.2.9"] = {"object": {"type": "commit", "sha": "f" * 40}}
        with self.assertRaisesRegex(ValueError, "different commit"):
            next_release.finalize(self.api, {"number": 1})

    def test_dropdown_matches_registry(self):
        addons.sync_release_choices(check=True)

    def test_dropdown_generation_and_staleness_detection(self):
        with tempfile.TemporaryDirectory() as directory:
            workflow = Path(directory) / "workflow.yml"
            workflow.write_text("        # BEGIN ADDON CHOICES\n          - Old\n        # END ADDON CHOICES\n", encoding="utf-8")
            entries = [{"name": "One"}, {"name": "Two"}]
            with self.assertRaisesRegex(ValueError, "stale"):
                addons.sync_release_choices(entries, workflow, check=True)
            addons.sync_release_choices(entries, workflow)
            addons.sync_release_choices(entries, workflow, check=True)
            self.assertIn("          - Two\n", workflow.read_text())


if __name__ == "__main__":
    unittest.main()
