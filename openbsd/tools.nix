{
  pkgs,
  ports,
  database,
}:
{
  port-metadata = pkgs.runCommand "openbsd-ports-metadata.json" { } ''
    ${pkgs.lib.getExe pkgs.buildPackages.python3} ${./export-metadata.py} ${database}/share/sqlports ${ports.narHash} ${database.narHash} ${ports} > "$out"
  '';
}
