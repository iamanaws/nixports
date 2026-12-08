{
  pkgs,
  framework,
  portsHash,
  subpackages,
}:
origins:
let
  inherit (pkgs) lib;
  readFields =
    if subpackages == { } then
      ''port-make "$origin"''
    else
      ''
        case "$origin" in
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (path: selector: ''
            ${lib.escapeShellArg path}) export SUBPACKAGE=${lib.escapeShellArg selector} ;;
          '') subpackages
        )}
        esac
        port-make "''${origin%%,*}"'';
  suffix = lib.optionalString (subpackages != { }) "$SUBPACKAGE";
  selectorCheck =
    if subpackages == { } then
      ''input != "-"''
    else
      "(input | words | sort) != ${builtins.toJSON (lib.sort builtins.lessThan (builtins.attrValues subpackages))}";
in
pkgs.runCommand "openbsd-ports-metadata.json"
  {
    nativeBuildInputs = [
      framework
      pkgs.jq
    ];
  }
  ''
    for origin in ${lib.escapeShellArgs origins}; do
      ${readFields} IGNORE_IS_FATAL=Yes "show=MULTI_PACKAGES FULLPKGNAME${suffix} LIB_DEPENDS${suffix} BUILD_DEPENDS TEST_DEPENDS RUN_DEPENDS${suffix} ROACH_SITES ROACH_URL DIST_SUBDIR ALL_DISTFILES" > fields
      jq -Rn --arg origin "$origin" '
        def words: split(" ") | map(select(length > 0));
        if ${selectorCheck} then error("nixports: unsupported subpackages in " + $origin) else
        {key: $origin, value: {
          fullName: input, libraries: (input | words), build: (input | words),
          test: (input | words), run: (input | words), sites: (input | words), remoteFile: input,
          distSubdir: input, archives: (input | words)
        } | with_entries(select(.value != [] and .value != ""))} end' < fields >> entries
    done
    jq -sS --arg hash "${portsHash}" '{portsHash: $hash, ports: from_entries}' entries > "$out"
  ''
