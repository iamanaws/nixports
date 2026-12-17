"""Export the amd64 release catalog from OpenBSD's sqlports database."""

import json
import re
import sqlite3
import sys
from collections import defaultdict
from pathlib import Path


def add_build_fields(port, directory):
    distinfo = directory / "distinfo"
    if "archives" in port and distinfo.is_file():
        archive = Path(port.get("distSubdir", "")) / port["archives"][0]
        digest = re.search(
            rb"^SHA256 \(" + re.escape(bytes(archive)) + rb"\) = (\S+)$", distinfo.read_bytes(), re.MULTILINE
        )
        if digest:
            port["hash"] = "sha256-" + digest[1].decode("ascii")
    plist = directory / "pkg" / ("PLIST" + port.get("subpackage", ""))
    if plist.is_file():
        programs = re.findall(rb"^(?:@bin )?bin/([a-zA-Z0-9_.+-]+)$", plist.read_bytes(), re.MULTILINE)
        if programs:
            port["programs"] = [name.decode("ascii") for name in programs]
    patches = sorted(p.name for p in (directory / "patches").glob("patch-*") if p.is_file())
    if patches:
        port["patches"] = patches


def distfile_sources(files, directory, subdir):
    """Read the local filenames, download URLs and hashes for a distfile group."""
    distinfo = directory / "distinfo"
    if not distinfo.is_file():
        return {}
    hashes = dict(
        re.findall(r"^SHA256 \((.+)\) = (\S+)$", distinfo.read_text(encoding="ascii", errors="replace"), re.MULTILINE)
    )
    sources = {}
    for spec, site in files:
        # OpenBSD writes renamed downloads as local{remote}suffix.
        match = re.fullmatch(r"([^{}]*)\{([^{}]*)\}([^{}]*)", spec)
        if match:
            prefix, path, suffix = match.groups()
            name, remote = prefix + suffix, path + suffix
        else:
            name = remote = spec
        digest = hashes.get(str(Path(subdir or "") / name))
        if not digest:
            return {}
        sources[name] = {"url": site + remote, "hash": "sha256-" + digest}
    return sources


def export(database, ports_hash, database_hash, tree, output):
    db = sqlite3.connect(Path(database).as_uri() + "?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    archives = defaultdict(list)
    github = defaultdict(list)
    test_files = defaultdict(list)
    test_sites = dict(
        db.execute("SELECT PathId, Value FROM Sites WHERE N = '.test' GROUP BY PathId HAVING COUNT(*) = 1")
    )
    tuple_count = dict(db.execute("SELECT PathId, COUNT(*) FROM DistTuple GROUP BY PathId"))
    for row in db.execute("SELECT PathId, Value, SUFX FROM Distfiles WHERE Type = 0 ORDER BY Value"):
        # DISTFILES can spell a download as local{remote}suffix.
        archives[row["PathId"]].append(re.sub(r"\{.*\}", "", row["Value"]))
        if row["SUFX"] == ".github":
            github[row["PathId"]].append((row["Value"], "https://github.com/"))
        if row["SUFX"] == ".test" and row["PathId"] in test_sites:
            test_files[row["PathId"]].append((row["Value"], test_sites[row["PathId"]]))
    debug = {row[0] for row in db.execute("SELECT DISTINCT PathId FROM DebugPackages")}

    print('{\n  "databaseHash": ' + json.dumps(database_hash) + ",", file=output)
    print('  "portsHash": ' + json.dumps(ports_hash) + ',\n  "ports": {', file=output)
    separator = ""
    # print-ports-index selects the canonical entry for each package.
    for row in db.execute("""
        SELECT q.PathId, q.FullPkgPath, FULLPKGNAME, SUBPACKAGE, DIST_SUBDIR, ROACH_URL,
               ROACH_SITES, LIB_DEPENDS, BUILD_DEPENDS, TEST_DEPENDS, RUN_DEPENDS
        FROM PortsQ AS q JOIN Paths AS p USING (PathId)
        WHERE p.FullPkgPath = p.Canonical ORDER BY q.FullPkgPath
    """):
        files = list(dict.fromkeys(archives[row["PathId"]]))
        port = {"fullName": row["FULLPKGNAME"]}
        if row["SUBPACKAGE"] != "-":
            port["subpackage"] = row["SUBPACKAGE"]
        if row["DIST_SUBDIR"]:
            port["distSubdir"] = row["DIST_SUBDIR"]
        if len(files) == 1:
            port["archives"] = files
            port["remoteFile"] = row["ROACH_URL"] or ""
            if row["ROACH_SITES"]:
                port["sites"] = row["ROACH_SITES"].split()
        else:
            port["distfileCount"] = len(files)
        for key, column in (
            ("libraries", "LIB_DEPENDS"),
            ("build", "BUILD_DEPENDS"),
            ("test", "TEST_DEPENDS"),
            ("run", "RUN_DEPENDS"),
        ):
            deps = (row[column] or "").split()
            if key == "build" and row["PathId"] in debug and "devel/dwz" in deps:
                # port-make disables DEBUG_PACKAGES, which adds a dwz build dependency.
                deps.remove("devel/dwz")
            if deps:
                port[key] = deps
        origin = row["FullPkgPath"]
        if "," not in origin:
            directory = Path(tree) / origin
            groups = github[row["PathId"]]
            primary = row["ROACH_URL"]
            if len(files) > 1 and len(files) == len(groups) == tuple_count.get(row["PathId"]):
                sources = distfile_sources(groups, directory, row["DIST_SUBDIR"])
                if sources:
                    port["distfiles"] = sources
            elif (
                test_files[row["PathId"]]
                and len(test_files[row["PathId"]]) + 1 == len(files)
                and primary in files
                and row["ROACH_SITES"]
            ):
                sources = distfile_sources(
                    [(primary, row["ROACH_SITES"].split()[0]), *test_files[row["PathId"]]],
                    directory,
                    row["DIST_SUBDIR"],
                )
                if set(sources) == set(files):
                    port["distfiles"] = sources
                    port["extract"] = primary
            if len(files) == 1 or "distfiles" in port:
                add_build_fields(port, directory)
        output.write(separator + "    " + json.dumps(origin) + ": " + json.dumps(port))
        separator = ",\n"
    print("\n  }\n}", file=output)


if __name__ == "__main__":
    database, ports_hash, database_hash, tree = sys.argv[1:]
    export(database, ports_hash, database_hash, tree, sys.stdout)
