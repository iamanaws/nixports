"""Export the amd64 release catalog from OpenBSD's sqlports database."""

import json
import re
import sqlite3
import sys
from collections import defaultdict
from pathlib import Path


def add_build_fields(port, directory):
    archive = Path(port.get("distSubdir", "")) / port["archives"][0]
    distinfo = directory / "distinfo"
    if distinfo.is_file():
        digest = re.search(rb"^SHA256 \(" + re.escape(bytes(archive)) + rb"\) = (\S+)$",
                           distinfo.read_bytes(), re.MULTILINE)
        if digest:
            port["hash"] = "sha256-" + digest[1].decode("ascii")
    plist = directory / "pkg/PLIST"
    if plist.is_file():
        programs = re.findall(rb"^(?:@bin )?bin/([a-zA-Z0-9_.+-]+)$", plist.read_bytes(), re.MULTILINE)
        if programs:
            port["programs"] = [name.decode("ascii") for name in programs]
    patches = sorted(p.name for p in (directory / "patches").glob("patch-*") if p.is_file())
    if patches:
        port["patches"] = patches


def export(database, ports_hash, database_hash, tree, output):
    db = sqlite3.connect(Path(database).as_uri() + "?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    archives = defaultdict(list)
    for row in db.execute("SELECT PathId, Value FROM Distfiles WHERE Type = 0 ORDER BY Value"):
        # DISTFILES can spell a download as local{remote}suffix.
        archives[row["PathId"]].append(re.sub(r"\{.*\}", "", row["Value"]))
    debug = {row[0] for row in db.execute("SELECT DISTINCT PathId FROM DebugPackages")}

    print('{\n  "databaseHash": ' + json.dumps(database_hash) + ',', file=output)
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
        if len(files) == 1 and "," not in origin and "subpackage" not in port:
            add_build_fields(port, Path(tree) / origin)
        output.write(separator + "    " + json.dumps(origin) + ": " + json.dumps(port))
        separator = ",\n"
    print("\n  }\n}", file=output)


if __name__ == "__main__":
    export(*sys.argv[1:], sys.stdout)
