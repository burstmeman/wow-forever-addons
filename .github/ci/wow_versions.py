"""Resolve stable Blizzard client builds and generate reviewed version metadata."""
import copy
import re
import urllib.request
import urllib.error
import time

from addons import LIVE_PRODUCTS, curseforge_targets, interface_number, version_parts, validate_interfaces

CDN = "https://us.version.battle.net/v2/products"
INTERFACE = re.compile(r"(?m)^(## Interface:[ \t]*)[^\r\n]+(\r?)$")


def parse_live_build(text, region):
    lines = text.splitlines()
    if not lines:
        raise ValueError("Empty Blizzard version response")
    columns = [column.split("!", 1)[0].lower() for column in lines[0].split("|")]
    if "region" not in columns or "versionsname" not in columns:
        raise ValueError("Unexpected Blizzard version response")
    rows = [line.split("|") for line in lines[1:] if line and not line.startswith("#")]
    if any(len(row) != len(columns) for row in rows):
        raise ValueError("Malformed Blizzard version row")
    matches = [row[columns.index("versionsname")] for row in rows if row[columns.index("region")] == region]
    if len(matches) != 1 or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+", matches[0]):
        raise ValueError(f"No unambiguous Blizzard live version for {region}")
    version = matches[0].rsplit(".", 1)[0]
    version_parts(version)
    return matches[0]


def parse_live_version(text, region):
    return parse_live_build(text, region).rsplit(".", 1)[0]


def fetch_live_builds(config):
    latest = {}
    for type_id, _ in curseforge_targets(config):
        key = str(type_id)
        if key in latest:
            continue
        product, region = LIVE_PRODUCTS[type_id]
        url = f"{CDN}/{product}/versions"
        for attempt in range(3):
            try:
                with urllib.request.urlopen(url, timeout=15) as response:
                    payload = response.read(65537)
                break
            except (urllib.error.URLError, TimeoutError) as error:
                if attempt == 2 or (isinstance(error, urllib.error.HTTPError) and error.code not in {429, 500, 502, 503, 504}):
                    raise
                time.sleep(2 ** attempt)
        if len(payload) > 65536:
            raise ValueError("Blizzard version response exceeds limit")
        latest[key] = parse_live_build(payload.decode("utf-8"), region)
    return latest


def fetch_live_versions(config):
    return {key: build.rsplit(".", 1)[0] for key, build in fetch_live_builds(config).items()}


def updated_config(config, latest):
    """Keep the live patch plus previously declared versions, never guess old patches."""
    pairs = curseforge_targets(config)
    if "keep_versions" not in config or not isinstance(latest, dict) or set(latest) != {str(t) for t, _ in pairs}:
        raise ValueError("Live version snapshot must cover every tracked flavor")
    for value in latest.values():
        version_parts(value)
    result = copy.deepcopy(config)
    for target in result["targets"]:
        current = target["game_versions"]
        observed = latest[str(target["game_version_type_id"])]
        live = version_parts(observed)
        if live <= max(map(version_parts, current)):
            continue  # unchanged or CDN lag: do not downgrade or prune existing support
        # A new major version may introduce breaking APIs. Do not retain retired expansions automatically.
        candidates = {observed, *(v for v in current if version_parts(v)[0] == live[0])}
        target["game_versions"] = sorted(candidates, key=version_parts, reverse=True)[:config["keep_versions"]]
    return result


def updated_manifest(addon, text):
    config = addon["release"]["curseforge"]
    values = list(dict.fromkeys(interface_number(version) for _, version in curseforge_targets(config)))
    if len(INTERFACE.findall(text)) != 1:
        raise ValueError("Expected exactly one ## Interface line")
    result = INTERFACE.sub(lambda m: m[1] + ", ".join(map(str, values)) + m[2], text)
    validate_interfaces(addon, result)
    return result
