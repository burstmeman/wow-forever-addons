"""Test deterministic client discovery and compatibility retention."""
import copy
import unittest

from addons import curseforge_targets, validate_interfaces
from wow_versions import parse_live_version, updated_config, updated_manifest


class WowVersionTests(unittest.TestCase):
    def setUp(self):
        self.config = {"project_id": 1, "keep_versions": 2, "targets": [
            {"game_version_type_id": 517, "game_versions": ["12.1.9", "12.1.8"]},
            {"game_version_type_id": 67408, "game_versions": ["1.15.9"]},
        ]}

    def test_parse_exact_region(self):
        text = "Region!STRING:0|VersionsName!String:0\n## seqn = 1\nus|12.1.10.12345\ncn|12.2.0.23456\n"
        self.assertEqual(parse_live_version(text, "us"), "12.1.10")
        self.assertEqual(parse_live_version(text, "cn"), "12.2.0")
        for invalid in ("", "bad", text + "us|12.2.0.23\n", text.replace("12.1.10.12345", "12.1.10"), text + "broken"):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                parse_live_version(invalid, "us")
        with self.assertRaises(ValueError):
            parse_live_version(text, "eu")

    def test_numeric_order_and_retention(self):
        original = copy.deepcopy(self.config)
        updated = updated_config(self.config, {"517": "12.1.10", "67408": "1.15.10"})
        self.assertEqual(updated["targets"][0]["game_versions"], ["12.1.10", "12.1.9"])
        self.assertEqual(updated["targets"][1]["game_versions"], ["1.15.10", "1.15.9"])
        self.assertEqual(self.config, original)
        self.assertEqual(updated_config(updated, {"517": "12.1.8", "67408": "1.15.10"}), updated)

    def test_major_transition_and_invalid_snapshot(self):
        updated = updated_config(self.config, {"517": "13.0.0", "67408": "1.15.9"})
        self.assertEqual(updated["targets"][0]["game_versions"], ["13.0.0"])
        for snapshot in ({"517": "13.0.0"}, {"517": "13.0.0", "67408": "1.15.009"}, {"517": "13.0.0", "67408": "1.15.9", "1": "1.0.0"}):
            with self.assertRaises(ValueError):
                updated_config(self.config, snapshot)

    def test_manifest_updates_only_interface(self):
        addon = {"release": {"curseforge": updated_config(self.config, {"517": "12.1.10", "67408": "1.15.9"})}}
        text = "## Interface: 120109, 120108, 11509\r\n## Version: 1.2.8\r\nMain.lua\r\n"
        expected = "## Interface: 120110, 120109, 11509\r\n## Version: 1.2.8\r\nMain.lua\r\n"
        self.assertEqual(updated_manifest(addon, text), expected)
        validate_interfaces(addon, expected)
        for invalid in ("", text + text):
            with self.assertRaises(ValueError):
                updated_manifest(addon, invalid)

    def test_opt_in_config_validation(self):
        for bad in (0, 6, True, "2"):
            with self.assertRaises(ValueError):
                curseforge_targets({**self.config, "keep_versions": bad})
        for type_id in (1, 517):
            config = copy.deepcopy(self.config)
            config["targets"][1]["game_version_type_id"] = type_id
            with self.assertRaises(ValueError):
                curseforge_targets(config)
