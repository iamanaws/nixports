{
  pkgs,
  framework,
  portsHash,
}:
origins:
pkgs.runCommand "openbsd-ports-metadata.json"
  {
    nativeBuildInputs = [
      framework
      pkgs.jq
    ];
  }
  ''
    for origin in ${pkgs.lib.escapeShellArgs origins}; do
      port-make "$origin" IGNORE_IS_FATAL=Yes "show=MULTI_PACKAGES FULLPKGNAME LIB_DEPENDS BUILD_DEPENDS TEST_DEPENDS RUN_DEPENDS ROACH_SITES ROACH_URL DIST_SUBDIR ALL_DISTFILES" > fields
      jq -Rn --arg origin "$origin" '
        def words: split(" ") | map(select(length > 0));
        if input != "-" then error("nixports: unsupported subpackages in " + $origin) else
        {key: $origin, value: {
          fullName: input, libraries: (input | words), build: (input | words),
          test: (input | words), run: (input | words), sites: (input | words), remoteFile: input,
          distSubdir: input, archives: (input | words)
        } | with_entries(select(.value != [] and .value != ""))} end' < fields >> entries
    done
    jq -sS --arg hash "${portsHash}" '{portsHash: $hash, ports: from_entries}' entries > "$out"
  ''
