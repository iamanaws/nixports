{
  lib,
  callPackage,
  nix,
  python3,
  signify,
  writeShellScriptBin,
}:
let
  exportPorts = callPackage ./cvs-export.nix { };
  source = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ./update-stable.py
      ../flake.lock
      ./export-metadata.py
      ./metadata.json
      ./openbsd-80-pkg.pub
    ];
  };
in
writeShellScriptBin "update-openbsd" ''
  export PATH=${
    lib.makeBinPath [
      nix
      exportPorts
      signify
    ]
  }:"$PATH"
  exec ${lib.getExe python3} ${source}/openbsd/update-stable.py "$@"
''
