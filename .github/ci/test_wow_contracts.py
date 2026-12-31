"""Compatibility gate regression tests: drift, missing evidence and false-green runs."""
import copy
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from addons import registry
from wow_contracts import check, inventory, normalize_lua, read_contract
from wow_sim import assert_result, stage
from wow_versions import parse_live_build, parse_live_version


class ContractTests(unittest.TestCase):
    def test_build_not_just_interface(self):
        rows = "Region!STRING:0|VersionsName!String:0\nus|1.60.1.71619\n"
        self.assertEqual(parse_live_build(rows, "us"), "1.60.1.71619")
        self.assertEqual(parse_live_version(rows, "us"), "1.60.1")

    def test_contract_ignores_whitespace_but_not_secret_signature(self):
        self.assertEqual(normalize_lua('Name = "GetFrameStrata", --a comment'), normalize_lua('Name="GetFrameStrata",'))
        self.assertNotEqual(normalize_lua('SecretArguments="NotAllowed"'), normalize_lua('SecretArguments="AllowedWhenUntainted"'))

    def test_live_build_can_advance_only_if_contract_and_inventory_match(self):
        base = {"schema": 1, "inventory": {"methods": ["GetFrameStrata"]}, "profiles": {"517": {
            "build": "12.1.7.1234", "revision": "a" * 40, "contract": {"api": {"GetFrameStrata": {"signature": ["digest"]}}, "xml": {}, "implementation": {}}}}}
        observed = copy.deepcopy(base)
        observed["profiles"]["517"].update(build="12.1.7.1235", revision="b" * 40)
        check(base, observed)
        observed["profiles"]["517"]["contract"]["api"]["GetFrameStrata"]["signature"] = ["new-secret-digest"]
        with self.assertRaisesRegex(ValueError, "GetFrameStrata"):
            check(base, observed)
        observed = copy.deepcopy(base)
        observed["inventory"]["methods"].append("NewAPI")
        with self.assertRaisesRegex(ValueError, "inventory changed"):
            check(base, observed)

    def test_lock_inventory_matches_runtime(self):
        addon = next(a for a in registry() if a.get("tests", {}).get("compatibility"))
        root = Path(__file__).resolve().parents[2] / addon["path"]
        lock = json.loads((root / "tests/wow_contracts.json").read_text())
        self.assertEqual(lock["inventory"], inventory(addon))
        self.assertEqual(set(lock["profiles"]), {"88568", "517", "79434"})

    def test_missing_source_fails(self):
        with tempfile.TemporaryDirectory() as temp:
            with self.assertRaisesRegex(ValueError, "Missing generated"):
                read_contract(Path(temp), "Mainline", {"methods": ["GetName"], "templates": [], "globals": [], "events": []})


class HeadlessTests(unittest.TestCase):
    def test_result_must_pass_all_and_no_addon_errors(self):
        assert_result("3 tests, \x1b[32m3 passed\x1b[0m, 0 failed", 0, "CompactAddonButtons", 3)
        for log, code in (("0 tests, 0 passed, 0 failed", 0), ("3 tests, 2 passed, 1 failed", 0),
                          ("3 tests, 3 passed, 0 failed", 1), ("Lua error: addon=CompactAddonButtons\n3 tests, 3 passed, 0 failed", 0), ("", 0)):
            with self.subTest(log=log), self.assertRaises(ValueError):
                assert_result(log, code, "CompactAddonButtons", 3)

    def test_stage_rejects_escape(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            archive = root / "bad.zip"
            with zipfile.ZipFile(archive, "w") as z:
                z.writestr("CompactAddonButtons/../escape", "bad")
            with self.assertRaises(ValueError):
                stage({"path": "CompactAddonButtons"}, archive, root / "CompactAddonButtons")
            self.assertFalse((root / "escape").exists())
