"""Fail closed when the live client source or used WoW interface contract drifts.

The upstream mirror is inspected as data, never executed. A locked contract is
per flavor; a shared Interface number or an emulator version is not evidence
for a new Blizzard build. This is intentionally a regression detector, not a
Lua type checker or a certification of native secure execution.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

from addons import ROOT, curseforge_targets, inside, registry
from security import runtime_files, tokens
from wow_versions import fetch_live_builds

MIRROR = "https://github.com/Gethe/wow-ui-source.git"
PROFILES = {88568: ("forever", "Mainline"), 517: ("live", "Mainline"), 79434: ("classic", "Classic")}
SOURCE_DIRS = ("Blizzard_APIDocumentationGenerated", "Blizzard_Menu", "Blizzard_SharedXML",
               "Blizzard_SharedXMLBase", "Blizzard_Fonts_Shared", "Blizzard_Minimap", "Blizzard_GameTooltip")
# Native functions that have no public generated documentation in these builds.
# Runtime smoke tests exercise these; do not infer a native signature from a
# similarly named function in a different API namespace.
RUNTIME_ONLY = {"CreateFrame", "hooksecurefunc", "AddLine", "SetOwner"}
EXTERNAL = {"GetButtonList", "GetMinimapButton", "LibStub", "GetMinimapShape"}
MIXINS = {"CreateRadio", "GenerateMenu", "SetupMenu", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor"}
OPTIONAL = {"issecretvalue", "canaccesstable", "HasAccessConstraints", "HasAnySecretAspect", "HasSecretValues",
            "HasAnyForbiddenAspects", "IsAnchoringRestricted", "IsAnchoringSecret", "IsForbidden",
            "HasFixedFrameLevel", "HasFixedFrameStrata", "SetFixedFrameLevel", "SetFixedFrameStrata"}
LUA = {"ipairs", "pairs", "type", "tostring", "tonumber", "unpack", "select", "print", "math", "table", "string", "tinsert", "_G"}
GLOBALS_ONLY = {"UIParent", "Minimap", "MinimapBackdrop", "GameTooltip", "UISpecialFrames"}
# Generated API tables contain entries at this indentation; a trailing \r is
# normalized by read_text. Restrict matches to public function/event records.
ENTRY = re.compile(r'^\t\t\{\n(.*?)^\t\t\},?\s*$', re.M | re.S)
NAME = re.compile(r'\b(?:Name|LiteralName)\s*=\s*"([A-Za-z_][A-Za-z0-9_]*)"')
KIND = re.compile(r'\bType\s*=\s*"(?:Function|Event)"')


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def normalize_lua(text):
    return json.dumps([(kind, value) for kind, value, _ in tokens(text)], separators=(",", ":"), ensure_ascii=False)


def inventory(addon):
    methods, templates, events, globals_used = set(), set(), set(), set()
    allowlist = set(re.findall(r'"([A-Za-z_][A-Za-z0-9_]*)"', (ROOT / ".github/ci/luacheckrc").read_text())) - LUA
    for path in runtime_files(addon):
        stream = [(kind, value) for kind, value, _ in tokens(path.read_text(encoding="utf-8-sig"))]
        for i, (kind, value) in enumerate(stream):
            if kind == "name" and value in allowlist:
                globals_used.add(value)
            if kind == "name" and re.fullmatch(r"[A-Z]\w*", value) and i and stream[i - 1][1] == ":" and i + 1 < len(stream) and stream[i + 1][1] == "(":
                methods.add(value)
            if kind == "string" and (value.endswith("Template") or value.startswith("GameFont") or value == "UIPanelCloseButton"):
                templates.add(value)
            if kind == "string" and re.fullmatch(r"(?:PLAYER|ADDON)_[A-Z_]+", value):
                events.add(value)
            if kind == "string" and value in OPTIONAL:
                methods.add(value)
    return {"methods": sorted(methods), "templates": sorted(templates), "events": sorted(events), "globals": sorted(globals_used)}


def read_contract(addons, family, used):
    wanted = set(used["methods"] + used["events"] + used["globals"]) - RUNTIME_ONLY - EXTERNAL - MIXINS - GLOBALS_ONLY
    result = {name: {} for name in sorted(wanted)}
    docs = addons / "Blizzard_APIDocumentationGenerated"
    if not docs.is_dir():
        raise ValueError("Missing generated Blizzard API documentation")
    for path in sorted(docs.glob("*.lua")):
        text = path.read_text(encoding="utf-8-sig")
        for entry in ENTRY.finditer(text):
            block = entry[1]
            if not KIND.search(block):
                continue
            for name in set(NAME.findall(block)) & wanted:
                key = path.name + ":" + NAME.search(block)[1]
                result[name].setdefault(key, []).append(digest(normalize_lua(block)))
    for name in sorted(wanted - OPTIONAL):
        if not result[name]:
            raise ValueError(f"No public contract record found for {name}")
    xml = {}
    for directory in SOURCE_DIRS[1:]:
        for path in sorted((addons / directory).rglob("*.xml")):
            if (family == "Mainline" and "Classic" in path.parts) or (family == "Classic" and "Mainline" in path.parts):
                continue
            text = path.read_text(encoding="utf-8-sig")
            names = set(re.findall(r'\bname="([^"$]+)"', text)) & set(used["templates"])
            for name in names:
                xml.setdefault(name, {})[path.relative_to(addons).as_posix()] = digest(text)
    missing = set(used["templates"]) - set(xml)
    if missing:
        raise ValueError(f"No selected client XML definition found: {sorted(missing)}")
    # The menu and backdrop are implemented by Lua mixins, not native API docs.
    # Lock their actual implementation and selected related UI definitions.
    impl = {}
    for directory in ("Blizzard_Menu", "Blizzard_Minimap", "Blizzard_GameTooltip"):
        for path in sorted((addons / directory).rglob("*.lua")):
            if (family == "Mainline" and "Classic" in path.parts) or (family == "Classic" and "Mainline" in path.parts):
                continue
            impl[path.relative_to(addons).as_posix()] = digest(normalize_lua(path.read_text(encoding="utf-8-sig")))
    for path in sorted((addons / "Blizzard_SharedXML").rglob("Backdrop.lua")):
        impl[path.relative_to(addons).as_posix()] = digest(normalize_lua(path.read_text(encoding="utf-8-sig")))
    if not any("DropdownButton.lua" in p for p in impl) or not any("Backdrop.lua" in p for p in impl):
        raise ValueError("Missing menu/backdrop mixin source")
    return {"api": result, "xml": xml, "implementation": impl}


def git(path, *args):
    return subprocess.check_output(["git", "-C", str(path), *args], text=True).strip()


def checkout_source(path, branch):
    path.mkdir()
    git(path, "init", "-q")
    git(path, "remote", "add", "origin", MIRROR)
    git(path, "fetch", "--depth=1", "--filter=blob:none", "origin", f"refs/heads/{branch}")
    git(path, "sparse-checkout", "init", "--cone")
    git(path, "sparse-checkout", "set", *(f"Interface/AddOns/{name}" for name in SOURCE_DIRS))
    git(path, "checkout", "-q", "FETCH_HEAD")
    return path


def snapshot(addon, sources=None, builds=None):
    used = inventory(addon)
    config = addon["release"]["curseforge"]
    targets = dict(curseforge_targets(config))
    if set(targets) != set(PROFILES) or len(curseforge_targets(config)) != len(PROFILES):
        raise ValueError("Compatibility gate requires exactly one version each of Forever, Retail and Mists")
    builds = fetch_live_builds(config) if builds is None else builds
    result = {"schema": 1, "inventory": used, "profiles": {}}
    with tempfile.TemporaryDirectory() as temp:
        for type_id, (branch, family) in PROFILES.items():
            source = Path(sources) / branch if sources else checkout_source(Path(temp) / branch, branch)
            version = (source / "version.txt").read_text().strip()
            if version != builds[str(type_id)] or version.rsplit(".", 1)[0] != targets[type_id]:
                raise ValueError(f"{branch}: registry={targets[type_id]}, CDN={builds[str(type_id)]}, mirror={version}; refusing unverified client build")
            result["profiles"][str(type_id)] = {"build": version, "revision": git(source, "rev-parse", "HEAD"),
                "contract": read_contract(source / "Interface/AddOns", family, used)}
    return result


def check(expected, observed):
    if expected.get("schema") != 1 or observed["inventory"] != expected.get("inventory"):
        raise ValueError("Runtime API inventory changed; review and refresh the contract lock")
    if set(expected.get("profiles", {})) != set(observed["profiles"]):
        raise ValueError("Locked profiles do not match registry")
    changes = []
    for key, current in observed["profiles"].items():
        old = expected["profiles"][key]["contract"]
        for section, values in current["contract"].items():
            previous = old[section]
            for name in sorted(set(previous) | set(values)):
                if previous.get(name) != values.get(name):
                    changes.append(f"{PROFILES[int(key)][0]} {section}: {name}")
        print(f"{PROFILES[int(key)][0]}: observed {current['build']} ({current['revision']})")
    if changes:
        raise ValueError("Client contract drift requires review:\n" + "\n".join(changes))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["snapshot", "verify"])
    parser.add_argument("--addon", required=True)
    parser.add_argument("--sources", type=Path, help="Use exact local mirror checkouts, still verify live builds")
    args = parser.parse_args()
    addon = next(a for a in registry() if a["name"] == args.addon)
    lock = inside(ROOT / addon["path"], "tests/wow_contracts.json")
    if args.action == "verify" and not addon.get("tests", {}).get("compatibility"):
        print(f"{addon['name']}: client contract gate not configured")
        return
    if args.action == "verify" and not lock.is_file():
        raise ValueError("Missing required client contract lock")
    actual = snapshot(addon, sources=args.sources)
    if args.action == "snapshot":
        lock.write_text(json.dumps(actual, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    else:
        check(json.loads(lock.read_text(encoding="utf-8")), actual)


if __name__ == "__main__":
    main()
