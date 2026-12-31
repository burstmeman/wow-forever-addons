"""Lightweight weekly check for new full Blizzard client builds.

This does not fetch UI source, run tests, bump versions, create a release PR,
or publish anything. It only opens one tracking issue per addon/flavor/build.
The normal compatibility gates run when a PR or release is prepared.
"""
import json
import re

from addons import ROOT, curseforge_targets, inside, registry, version_parts
from next_release import GitHub
from wow_versions import fetch_live_builds

FLAVORS = {88568: "Forever", 517: "Retail", 79434: "MoP Classic"}


def build_parts(build):
    if not isinstance(build, str) or not re.fullmatch(r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.[1-9][0-9]*", build):
        raise ValueError(f"Invalid full WoW build: {build!r}")
    patch, number = build.rsplit(".", 1)
    return (*version_parts(patch), int(number))


def candidates(addon, lock, latest):
    if lock.get("schema") != 1:
        raise ValueError("Invalid compatibility lock schema")
    pairs = curseforge_targets(addon["release"]["curseforge"])
    targets = dict(pairs)
    if len(pairs) != len(targets):
        raise ValueError("Version watcher requires exactly one target version per client")
    keys = {str(key) for key in targets}
    profiles = lock.get("profiles", {})
    if set(latest) != keys or set(profiles) != keys or not set(targets) <= FLAVORS.keys():
        raise ValueError("Build snapshot and lock must cover the configured client targets")
    result = []
    for key in sorted(targets):
        old, new = profiles[str(key)]["build"], latest[str(key)]
        if build_parts(new) <= build_parts(old):
            continue  # unchanged or CDN lag; never propose a downgrade
        marker = f"<!-- wow-client-build:{addon['name']}:{key}:{new} -->"
        title = f"chore({addon['name']}): review {FLAVORS[key]} {new} compatibility"
        body = (
            f"{marker}\n\n"
            f"Blizzard's live version service reports a new **{FLAVORS[key]}** build.\n\n"
            f"- Last reviewed API contract build: `{old}`\n"
            f"- Newly observed build: `{new}`\n"
            f"- Currently configured release target: `{targets[key]}`\n\n"
            "This is a version notification, not evidence of an API break. No release was created.\n"
            "When preparing the next release, run the live API-contract and packaged headless compatibility gates; "
            "review and refresh the contract lock only if relevant source changed.\n"
        )
        result.append({"title": title, "body": body, "marker": marker})
    return result


def existing_issues(api):
    # The Issues API includes PRs and closed issues. Read all pages, not only
    # search-indexed or open issues, to make closing an issue durable dedupe.
    page = 1
    while True:
        items = api.call(f"/issues?state=all&per_page=100&page={page}")
        if not isinstance(items, list):
            raise ValueError("Unexpected GitHub issues response")
        for item in items:
            if "pull_request" not in item:
                yield item
        if len(items) < 100:
            return
        page += 1


def create_missing(api, notices):
    if not notices:
        print("No newer client builds observed")
        return []
    issues = list(existing_issues(api))
    created = []
    for notice in notices:
        if any(issue.get("title") == notice["title"] or notice["marker"] in (issue.get("body") or "") for issue in issues):
            print(f"Already tracked: {notice['title']}")
            continue
        issue = api.call("/issues", "POST", {"title": notice["title"], "body": notice["body"]})
        created.append(issue)
        issues.append(issue)  # dedupe this run as well
        print(f"Created tracking issue: {issue['html_url']}")
    return created


def main():
    notices = []
    for addon in registry():
        if not addon.get("tests", {}).get("compatibility"):
            continue
        lock = json.loads(inside(ROOT / addon["path"], "tests/wow_contracts.json").read_text(encoding="utf-8"))
        latest = fetch_live_builds(addon["release"]["curseforge"])
        print(f"{addon['name']}: {json.dumps(latest, sort_keys=True)}")
        notices.extend(candidates(addon, lock, latest))
    create_missing(GitHub(), notices)


if __name__ == "__main__":
    main()
