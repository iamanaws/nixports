{
  pkgs,
  ports,
  database,
  updates,
  stable ? import ./stable.nix {
    inherit pkgs updates;
    release = ports;
  },
}:
{
  ports-tree = stable.tree;
  port-metadata = pkgs.runCommand "openbsd-ports-metadata.json" { } ''
    ${pkgs.lib.getExe pkgs.buildPackages.python3} ${./export-metadata.py} ${database}/share/sqlports ${ports.narHash} ${database.narHash} ${ports} > "$out"
  '';
  update-openbsd = pkgs.callPackage ./updater.nix (
    pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isOpenBSD { inherit (pkgs.openbsd) signify; }
  );
}
