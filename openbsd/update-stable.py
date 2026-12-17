#!/usr/bin/env python3
"""Pin the OpenBSD stable ports tree and refresh its package catalog."""

import argparse
import datetime
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATE_FORMAT = "%Y-%m-%dT%H:%M:%SZ"


def revision_date(tree):
    # CVS preserves file revision times even when the mirror is behind.
    latest = max((root / name).stat().st_mtime for root, _, files in tree.walk() for name in files)
    return datetime.datetime.fromtimestamp(latest, datetime.UTC).strftime(DATE_FORMAT)


def catalog(database, ports_hash, tree):
    output = subprocess.check_output(
        [
            sys.executable,
            ROOT / "export-metadata.py",
            Path(database["storePath"]) / "share/sqlports",
            ports_hash,
            database["hash"],
            tree,
        ]
    )
    return json.loads(output)["ports"]


def save(tree, saved, database, url, branch, date, output):
    updated = catalog(database, saved["portsHash"], tree)
    manifest = {
        "branch": branch,
        "date": date,
        "baseHash": saved["portsHash"],
        "databaseUrl": url,
        "databaseHash": database["hash"],
        "treeHash": subprocess.check_output(["nix", "hash", "path", tree], text=True).strip(),
        "removedPorts": sorted(saved["ports"].keys() - updated.keys()),
        "ports": {k: v for k, v in updated.items() if v != saved["ports"].get(k)},
    }
    output.mkdir(parents=True, exist_ok=True)
    target = output / "updates.json"
    if target.exists() and json.loads(target.read_text()) == manifest:
        return
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        new = Path(tmp) / "updates.json"
        new.write_text(json.dumps(manifest, indent=2) + "\n")
        new.replace(target)


def fetch(url, expected_hash=None, unpack=True):
    command = ["nix", "store", "prefetch-file", "--refresh", "--json", "--name", "source"]
    if unpack:
        command.append("--unpack")
    if expected_hash:
        command.extend(["--expected-hash", expected_hash])
    return json.loads(subprocess.check_output([*command, url]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path, default=Path("openbsd/stable"))
    parser.add_argument("--date", help="CVS cutoff in UTC (YYYY-MM-DDTHH:MM:SSZ)")
    parser.add_argument("--database", help="URL of a matching amd64 sqlports package")
    parser.add_argument("--database-hash", help="expected unpacked sqlports hash")
    args = parser.parse_args()
    date = args.date or datetime.datetime.now(datetime.UTC).strftime(DATE_FORMAT)
    datetime.datetime.strptime(date, DATE_FORMAT)
    saved = json.loads((ROOT / "metadata.json").read_text())
    pins = json.loads((ROOT.parent / "flake.lock").read_text())["nodes"]
    release = pins["openbsd-ports"]["locked"]
    if release["narHash"] != saved["portsHash"]:
        parser.error("regenerate the release catalog before updating stable ports")
    base = Path(fetch(release["url"], saved["portsHash"])["storePath"])
    branch = (base / "CVS/Tag").read_text().strip().removeprefix("T")
    if not re.fullmatch(r"OPENBSD_\d+_\d+", branch):
        parser.error(f"unexpected release branch: {branch}")
    url = args.database
    if url:
        database = fetch(url, args.database_hash)
    else:
        release_url = pins["openbsd-sqlports"]["locked"]["url"]
        directory = release_url.rsplit("/", 1)[0].replace("/packages/", "/packages-stable/")
        key = ROOT / ("openbsd-" + branch.removeprefix("OPENBSD_").replace("_", "") + "-pkg.pub")
        with tempfile.TemporaryDirectory() as tmp:
            signed = Path(tmp) / "SHA256.sig"
            sums = Path(tmp) / "SHA256"
            with urllib.request.urlopen(directory + "/SHA256.sig", timeout=60) as response:
                signed.write_bytes(response.read())
            subprocess.run(["signify", "-Ve", "-p", key, "-x", signed, "-m", sums], check=True)
            matches = re.findall(r"^SHA256 \((sqlports-[0-9][^/()]+\.tgz)\) = (\S+)$", sums.read_text(), re.MULTILINE)
        if len(matches) != 1:
            parser.error("could not identify the stable sqlports package; provide --database")
        name, checksum = matches[0]
        url = directory + "/" + name
        package = fetch(url, "sha256-" + checksum, unpack=False)
        database = fetch(Path(package["storePath"]).as_uri(), args.database_hash)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        print(f"Exporting {branch} at {date}", file=sys.stderr)
        subprocess.run(["export-ports", branch, date], cwd=work, check=True)
        tree = work / "ports"
        save(tree, saved, database, url, branch, args.date or revision_date(tree), args.output)


if __name__ == "__main__":
    main()
