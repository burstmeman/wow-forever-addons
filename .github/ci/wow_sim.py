"""Run the packaged addon's integration tests with pinned headless profiles.

The simulator is independent of the unit-test mock. Retail's published image
contains the upstream-verified UI cache; Forever/Mists use separately pinned
release binaries and verified mirror inventories. Their engine build may lag
live Blizzard; wow_contracts.py is a separate required live contract gate.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

from addons import ROOT, inside, registry
from release import prepare, toc_version
from wow_contracts import MIRROR

SIM_REVISION = "6afb435391f6ab049be769338fa7709d4fe72106"
SIM_VERSION = "v0.1.43"
RETAIL_IMAGE = "ghcr.io/osso/wow-ui-sim@sha256:68c012ac2f20900ba7b5db30ac4a522e615b52430cea5876fd1c0cb594829fa6"
NATIVE = {
    "forever": ("wowforever", "1.60.1.70707", "aff0d8cd53bf4d9ef1c1dd2786b94461a276fb16",
                "82c77ef148d18f46101bdc9e301db44b76b6bc6b85e400376e53790b4ca83b1e", "55e3e3846c9dc112f4a593d2d854ba78f210739e5ada9a176785883b4d735264"),
    "mists": ("mists", "5.5.4.71317", "ed79d945e8ae1d939ff3823170436f665a317092",
              "a523acdcfe36f76d91c50ebbdd6bfd7f635ecc065d5e2b47880568cd3c36bd38", "68b2f5cb89f6aff7f5eb43b248f61e0ed38f7e4a6621e035c8deb4922516b7ad"),
}
# Published Linux binaries use glibc 2.43 and ICU 78, newer than Ubuntu's
# runner. Extract checksum-pinned Debian snapshot packages into a private
# directory; never replace system libraries. patchelf is a runner prerequisite.
LIBS = (
    ("a4073da1021b237291f91513e2ad724626cc6859/libc6_2.44-7_amd64.deb",
     "cc840db481ca03b3f9f124e099248c39ffc77355b81fffc194f9a8333badc0a0"),
    ("e3ddcfe3b196b54688e2db817299f4a6e674d88d/libicu78_78.3-3_amd64.deb",
     "0ce8bf54dc37b470281583c0e7d8208e85454fcd76cf980a7fab12fa536eed6e"),
)


def download(url, path, sha, limit=350 * 1024 * 1024):
    for attempt in range(3):
        h = hashlib.sha256()
        count = 0
        try:
            with urllib.request.urlopen(url, timeout=90) as response, path.open("wb") as out:
                while chunk := response.read(1024 * 1024):
                    count += len(chunk)
                    if count > limit:
                        raise ValueError(f"Download exceeds size limit: {path.name}")
                    h.update(chunk)
                    out.write(chunk)
            break
        except (urllib.error.URLError, TimeoutError) as error:
            path.unlink(missing_ok=True)
            if attempt == 2 or (isinstance(error, urllib.error.HTTPError) and error.code not in {429, 500, 502, 503, 504}):
                raise
            time.sleep(2 ** attempt)
        except Exception:
            path.unlink(missing_ok=True)
            raise
    if h.hexdigest() != sha:
        path.unlink(missing_ok=True)
        raise ValueError(f"Checksum mismatch: {path.name}")


def native_setup(name, work):
    profile, version, revision, archive_sha, manifest_sha = NATIVE[name]
    asset = f"wow-ui-sim-{SIM_VERSION}-{name}-linux-x86_64"
    archive = work / (asset + ".tar.gz")
    download(f"https://github.com/Osso/wow-ui-sim/releases/download/{SIM_VERSION}/{archive.name}", archive, archive_sha)
    with tarfile.open(archive, "r:gz") as bundle:
        bundle.extractall(work, filter="data")
    archive.unlink()
    sim = work / asset
    libroot = work / "libs"
    libroot.mkdir()
    for path, sha in LIBS:
        deb = work / Path(path).name
        download("https://snapshot.debian.org/file/" + path, deb, sha, limit=100 * 1024 * 1024)
        subprocess.run(["dpkg-deb", "-x", str(deb), str(libroot)], check=True)
        deb.unlink()
    libs = libroot / "usr/lib/x86_64-linux-gnu"
    binary = sim / "wow-sim"
    subprocess.run(["patchelf", "--set-interpreter", str(libs / "ld-linux-x86-64.so.2"), "--set-rpath", str(libs), str(binary)], check=True)
    # Use the exact mirror build for the selected emulator profile. The
    # upstream manifest must be complete before telling the simulator it is.
    manifest_file = work / "ui-files.txt"
    download(f"https://raw.githubusercontent.com/Osso/wow-ui-sim/{SIM_REVISION}/data/blizzard-ui-files/{profile}.txt",
             manifest_file, manifest_sha, limit=2 * 1024 * 1024)
    source = work / "ui"
    subprocess.run(["git", "init", "-q", str(source)], check=True)
    subprocess.run(["git", "-C", str(source), "remote", "add", "origin", MIRROR], check=True)
    subprocess.run(["git", "-C", str(source), "fetch", "--depth=1", "--filter=blob:none", "origin", revision], check=True)
    subprocess.run(["git", "-C", str(source), "sparse-checkout", "init", "--cone"], check=True)
    subprocess.run(["git", "-C", str(source), "sparse-checkout", "set", "Interface/AddOns"], check=True)
    subprocess.run(["git", "-C", str(source), "checkout", "-q", "FETCH_HEAD"], check=True)
    if subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip() != revision or (source / "version.txt").read_text().strip() != version:
        raise ValueError("Simulator source identity mismatch")
    cache = work / "cache"
    dest = cache / "wow-ui-sim/blizzard-ui" / profile / "AddOns"
    dest.parent.mkdir(parents=True)
    shutil.copytree(source / "Interface/AddOns", dest)
    missing = [line for line in manifest_file.read_text().splitlines() if line and not inside(dest, line).is_file()]
    if missing:
        raise ValueError(f"Incomplete emulator UI manifest: {missing[:10]}")
    (dest / ".wow-ui-sim-blizzard-ui-provenance").write_text(f"profile={profile}\nversion={version}\nsource=gethe-pinned-mirror\ngethe_revision={revision}\nmanifest_sha256={manifest_sha}\nfallback=none\n")
    (dest / ".wow-ui-sim-blizzard-ui-complete").touch()
    config, data = work / "config", work / "data"
    config.mkdir()
    data.mkdir()
    # Keep runner credentials and the user's actual saved variables away from
    # the simulator. The only writable data directories are this fresh run.
    env = {"PATH": os.environ["PATH"], "HOME": str(work), "XDG_CACHE_HOME": str(cache),
           "XDG_CONFIG_HOME": str(config), "XDG_DATA_HOME": str(data), "LD_LIBRARY_PATH": str(libs)}
    return binary, sim / "Interface/AddOns", env


def stage(addon, archive, directory):
    directory.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as bundle:
        seen = set()
        for entry in bundle.infolist():
            if entry.is_dir() or not entry.filename.startswith(directory.name + "/") or entry.filename in seen:
                raise ValueError("Unexpected or duplicate entry in compatibility archive")
            seen.add(entry.filename)
            dest = inside(directory.parent, entry.filename)
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(bundle.read(entry))
    spec = inside(ROOT / addon["path"], "tests/headless_spec.lua")
    (directory / "tests").mkdir()
    shutil.copyfile(spec, directory / "tests/headless_spec.lua")


def assert_result(log, returncode, addon, expected):
    clean = re.sub(r"\x1b\[[0-9;]*m", "", log)
    matches = re.findall(r"(\d+) tests,\s*(\d+) passed,\s*(\d+) failed", clean)
    if returncode or not matches or tuple(map(int, matches[-1])) != (expected, expected, 0):
        raise ValueError(f"{addon}: simulator did not pass all {expected} tests (exit {returncode})")
    if re.search(rf"(?:addon={re.escape(addon)}\b|Lua error:[^\n]*{re.escape(addon)}[/\\])", clean, re.I):
        raise ValueError(f"{addon}: simulator reported an addon Lua error")


def run_profile(addon, archive, profile, work):
    expected = len(re.findall(r'^test\(', (ROOT / addon["path"] / "tests/headless_spec.lua").read_text(), re.M))
    if not expected:
        raise ValueError("No headless integration tests registered")
    if profile == "retail":
        directory = work / addon["name"]
        stage(addon, archive, directory)
        mount = f"{directory}:/app/Interface/AddOns/{addon['name']}:ro"
        command = ["docker", "run", "--rm", "--network", "none", "-v", mount, RETAIL_IMAGE,
                   "--no-saved-vars", "--addons-path", "/app/Interface/AddOns", "run-tests", addon["name"]]
        env = None
    else:
        binary, root, env = native_setup(profile, work)
        stage(addon, archive, root / addon["name"])
        command = [str(binary), "--no-saved-vars", "--addons-path", str(root), "run-tests", addon["name"]]
    result = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=240)
    print(result.stdout)
    assert_result(result.stdout, result.returncode, addon["name"], expected)
    print(f"{profile}: {expected}/{expected} headless tests passed against packaged runtime")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--addon", required=True)
    parser.add_argument("--output", type=Path, help="Use already built release artifact; otherwise build a preview")
    parser.add_argument("--profile", choices=["retail", *NATIVE], action="append")
    args = parser.parse_args()
    addon = next(a for a in registry() if a["name"] == args.addon)
    if not addon.get("tests", {}).get("compatibility"):
        print(f"{args.addon}: headless compatibility gate not configured")
        return
    with tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        output = args.output or work / "package"
        if not args.output:
            prepare(f"{args.addon}/v{toc_version(addon)}", output, check_git=False)
        info = json.loads((output / "release.json").read_text())
        archive = inside(output, info["archive"])
        if info["addon"] != args.addon or hashlib.sha256(archive.read_bytes()).hexdigest() != info["sha256"]:
            raise ValueError("Compatibility artifact identity/hash mismatch")
        for profile in args.profile or ["retail", *NATIVE]:
            with tempfile.TemporaryDirectory(dir=work) as profile_work:
                run_profile(addon, archive, profile, Path(profile_work))


if __name__ == "__main__":
    main()
