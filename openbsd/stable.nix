{
  pkgs,
  release,
  updates,
  catalog ? builtins.fromJSON (builtins.readFile ./metadata.json),
}:
let
  pin = builtins.fromJSON (builtins.readFile (updates + "/updates.json"));
  exportPorts = pkgs.buildPackages.callPackage ./cvs-export.nix { };
in
assert pkgs.lib.assertMsg (
  release.narHash == pin.baseHash && catalog.portsHash == pin.baseHash
) "nixports: the stable updates must match the pinned ports release";
{
  ports = removeAttrs catalog.ports pin.removedPorts // pin.ports;
  tree =
    pkgs.runCommand "openbsd-stable-ports"
      {
        outputHash = pin.treeHash;
        outputHashMode = "recursive";
      }
      ''
        ${pkgs.lib.getExe exportPorts} ${pkgs.lib.escapeShellArg pin.branch} ${pkgs.lib.escapeShellArg pin.date}
        mv ports "$out"
      '';
}
