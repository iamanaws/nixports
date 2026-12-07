{
  pkgs,
  ports,
  database,
  updates,
  dependencyProviders ? { },
  metadataFile ? ./metadata.json,
}:
assert pkgs.lib.assertMsg (
  pkgs.stdenv.hostPlatform.system == "x86_64-openbsd"
) "nixports: expected an x86_64-openbsd package set, got '${pkgs.stdenv.hostPlatform.system}'";
let
  inherit (pkgs) lib;
  framework = import ./framework.nix {
    inherit pkgs;
    ports = stable.tree;
  };
  mkMetadata = import ./metadata.nix {
    inherit pkgs framework;
    portsHash = ports.narHash;
  };
  saved = builtins.fromJSON (builtins.readFile metadataFile);
  stable = import ./stable.nix {
    inherit pkgs updates;
    release = ports;
    catalog = saved;
  };
  tested = lib.splitString "\n" (lib.removeSuffix "\n" (builtins.readFile ./tested-ports));
  tools = import ./tools.nix {
    inherit
      pkgs
      ports
      database
      updates
      stable
      ;
  };
  mkPort = pkgs.callPackage ./mk-port.nix {
    inherit framework;
    ports = stable.tree;
  };
  byPortPath = attrs: lib.mapAttrs' (name: lib.nameValuePair (catalogs.originFor name)) attrs;
  overrides = byPortPath {
    par = import ./par;
    pigz = {
      buildInputs = [ pkgs.zlib ];
      nativeCheckInputs = with pkgs.buildPackages; [
        which
        ncompress
      ];
    };
    sl.buildInputs = [ pkgs.ncurses ];
    uthash.nativeCheckInputs = [ pkgs.buildPackages.perl ];
  };
  byOrigin = lib.genAttrs tested packageFor;
  interpreters = byPortPath { bash = pkgs.bash; };
  providers = byPortPath dependencyProviders;
  resolve =
    origin: dep:
    providers.${dep} or interpreters.${dep} or (lib.attrByPath (lib.splitString "/" dep)
      (throw "nixports: port '${origin}' has an unsupported dependency '${dep}'")
      catalogs.catalog
    );
  packageFor =
    origin:
    let
      port = stable.ports.${origin} or (throw "nixports: no entry for port '${origin}' in the catalog");
      pname = (builtins.parseDrvName port.fullName).name;
      extra = overrides.${origin} or { };
      runtime = port.run or [ ];
      dependencies = lib.unique (
        (port.libraries or [ ]) ++ (port.build or [ ]) ++ (port.test or [ ]) ++ runtime
      );
      grouped = lib.groupBy baseNameOf dependencies;
      argument = dep: if builtins.length grouped.${baseNameOf dep} == 1 then baseNameOf dep else dep;
      defaults = builtins.listToAttrs (
        map (dep: lib.nameValuePair (argument dep) (resolve origin dep)) dependencies
      );
      build =
        inputs:
        let
          unknown = lib.subtractLists (builtins.attrNames defaults ++ dependencies) (
            builtins.attrNames inputs
          );
          lookup = dep: inputs.${dep} or inputs.${argument dep};
        in
        assert lib.assertMsg (
          unknown == [ ]
        ) "nixports: unknown dependency overrides for '${origin}': ${lib.concatStringsSep ", " unknown}";
        mkPort (
          extra
          // {
            inherit pname origin port;
            checkedMetadata = mkMetadata [ origin ];
            buildInputs = map lookup (port.libraries or [ ]) ++ extra.buildInputs or [ ];
            runtimeInterpreters = map lookup runtime;
            nativeBuildInputs = map lookup (port.build or [ ]);
            nativeCheckInputs = map lookup (port.test or [ ]) ++ extra.nativeCheckInputs or [ ];
          }
        );
    in
    assert lib.assertMsg (
      !(port ? subpackage)
    ) "nixports: port '${origin}' uses unsupported subpackage '${port.subpackage}'";
    assert lib.assertMsg (builtins.all (dep: builtins.hasAttr dep interpreters) runtime)
      "nixports: unsupported runtime dependencies of '${origin}': ${lib.concatStringsSep ", " (lib.subtractLists (builtins.attrNames interpreters) runtime)}";
    lib.makeOverridable build defaults;
  packages = lib.mapAttrs' (origin: lib.nameValuePair (baseNameOf origin)) byOrigin;
  catalogs = import ./catalog.nix {
    inherit (stable) ports;
    inherit pkgs packageFor;
  };
  reproducible =
    name: package:
    let
      # A distinct derivation makes Nix build the same recipe twice.
      second = package.overrideAttrs (old: {
        env = old.env // {
          NIXPORTS_REBUILD = "1";
        };
      });
      checkName = "${name}-reproducible";
    in
    lib.nameValuePair checkName (
      pkgs.runCommand checkName
        {
          nativeBuildInputs = [
            pkgs.nix
            pkgs.perl
          ];
          first = package;
          inherit second;
        }
        ''
          nix-store --dump ${package} > first.nar
          # Store paths embedded by the package (such as pkg-config prefixes) differ between derivations.
          nix-store --dump "$second" | perl -pe 's/\Q$ENV{second}\E/$ENV{first}/g' > second.nar
          cmp first.nar second.nar
          touch "$out"
        ''
    );
in
{
  inherit (catalogs) catalog byName;
  packages = packages // tools;
  checks = lib.mapAttrs' reproducible packages // {
    samurai-smoke = packages.samurai.overrideAttrs {
      doInstallCheck = true;
      installCheckPhase = ''
        runHook preInstallCheck
        printf '%s\n' 'rule hello' '  command = echo OpenBSD > $out' 'build greeting: hello' > smoke.ninja
        "$out/bin/samu" -f smoke.ninja greeting
        grep -Fx OpenBSD greeting
        runHook postInstallCheck
      '';
    };
    framework = import ./tests/framework.nix { inherit pkgs framework; };
    metadata = pkgs.runCommand "check-ports-metadata" { } ''
      cmp ${metadataFile} ${tools.port-metadata}
      ${lib.getExe' pkgs.sqlite "sqlite3"} -readonly ${database}/share/sqlports \
        'SELECT FullPkgPath FROM PortsQ WHERE PathId IN (SELECT Canonical FROM _Paths) ORDER BY FullPkgPath' > origins
      ${lib.getExe pkgs.jq} -r '.ports | keys[]' ${metadataFile} | diff -u origins -
      touch "$out"
    '';
    installed = import ./tests/installed.nix {
      inherit pkgs packages;
      grapheme = resolve "lchat" (catalogs.originFor "libgrapheme");
    };
    par-pledge = pkgs.callPackage ./par/test.nix { inherit (packages) par; };
  };
}
