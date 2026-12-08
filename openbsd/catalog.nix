{
  pkgs,
  ports,
  packageFor,
  subpackageOrigins,
}:
let
  inherit (pkgs) lib;
  origins = builtins.filter (path: !lib.hasInfix "," path) (builtins.attrNames ports);
  # Listing a category must not evaluate its packages.
  subtree =
    prefix: paths:
    lib.mapAttrs (
      name: group:
      let
        path = prefix + name;
      in
      if builtins.head group == path then packageFor path else subtree (path + "/") group
    ) (lib.groupBy (path: builtins.head (lib.splitString "/" (lib.removePrefix prefix path))) paths);
  catalog = subtree "" origins;
  groups = lib.groupBy (path: (builtins.parseDrvName ports.${path}.fullName).name) (
    origins ++ builtins.filter (lib.hasInfix ",") subpackageOrigins
  );
  originsByName = lib.mapAttrs (
    name: paths:
    if builtins.length paths == 1 then
      builtins.head paths
    else
      throw "nixports: package '${name}' is ambiguous; select a port by origin: ${lib.concatStringsSep ", " paths}"
  ) groups;
  originFor =
    name:
    if lib.hasInfix "/" name then
      name
    else
      originsByName.${name} or (throw "nixports: unknown package '${name}'");
  select =
    name: origin:
    let
      package = packageFor origin;
    in
    assert lib.assertMsg (package.pname == name)
      "nixports: the catalog lists '${name}' at '${origin}', but the ports tree provides '${package.pname}'";
    package;
in
{
  inherit catalog originFor;
  byName =
    lib.genAttrs (lib.unique (map (path: builtins.head (lib.splitString "/" path)) origins)) (
      name: catalog.${name}
    )
    // lib.mapAttrs select originsByName
    // {
      byOrigin = catalog;
    };
}
