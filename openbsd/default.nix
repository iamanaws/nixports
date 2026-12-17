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
  mkMetadata =
    subpackages:
    import ./metadata.nix {
      inherit pkgs framework subpackages;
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
  luaModule = {
    makeArgs = [ "NIXPORTS_MODULES=lang/lua" ];
    nativeBuildInputs = [ pkgs.buildPackages.pkg-config ];
    runtimePorts = [ "lang/lua/5.1" ];
  };
  installedLuaModule = luaModule // {
    preCheck = ''export LUA_CPATH="$out/lib/lua/5.1/?.so;''${LUA_CPATH:-;}"'';
  };
  locale = pkgs.openbsd.mkDerivation { path = "usr.bin/locale"; };
  portsCmake = pkgs.buildPackages.cmake.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      patch -p0 --fuzz=0 < ${stable.tree}/devel/cmake/patches/patch-Source_cmGeneratorTarget_cxx
      substituteInPlace Source/cmGeneratorTarget.cxx \
        --replace-fail 'cmStateEnums::SHARED_LIBRARY' 'cm::TargetType::SHARED_LIBRARY'
    '';
  });
  overrides = byPortPath {
    lua-lpeg = luaModule;
    lua-compat53 = luaModule;
    lua-bitop = installedLuaModule;
    lua-libmpack = installedLuaModule // {
      runtimePorts = luaModule.runtimePorts ++ [ "devel/libmpack/main" ];
    };
    par = import ./pkgs/par;
    pigz = {
      buildInputs = [ pkgs.zlib ];
      nativeCheckInputs = with pkgs.buildPackages; [
        which
        ncompress
      ];
    };
    sl.buildInputs = [ pkgs.ncurses ];
    uthash.nativeCheckInputs = [ pkgs.buildPackages.perl ];
    unibilium.nativeBuildInputs = [ pkgs.buildPackages.perl ];
    gperf = {
      nativeBuildInputs = [ pkgs.buildPackages.texinfo ];
      makeArgs = [ "CXXFLAGS+=-std=c++14" ];
    };
    "lang/lua/5.1" = {
      setupHook = ./pkgs/lua51-setup-hook.sh;
      buildInputs = [
        pkgs.libedit
        pkgs.ncurses
      ];
      postPatch = ''
        substituteInPlace src/Makefile --replace-fail '-ledit -lcurses' '-ledit -lncurses'
        substituteInPlace src/luaconf.h \
          --replace-fail '<readline/readline.h>' '<editline/readline.h>' \
          --replace-fail '#include <readline/history.h>' ""
      '';
    };
    tree-sitter.makeArgs = [ "LOCALBASE=\${PREFIX}" ];
    libutf8proc = {
      dependencies = {
        "devel/cmake/core" = portsCmake;
        "devel/ninja" = pkgs.buildPackages.ninja;
      };
      localTools = [ portsCmake ];
      makeArgs = [ "NIXPORTS_MODULES=devel/cmake" ];
    };
    neovim = import ./pkgs/neovim.nix {
      inherit locale;
      inherit (pkgs)
        lib
        cmake
        ninja
        pkg-config
        makeWrapper
        libiconv
        libuv
        intltool
        python3Packages
        ;
    };
    vim = import ./pkgs/vim.nix {
      inherit (pkgs)
        lib
        libiconv
        ncurses
        gnutar
        ;
      inherit locale;
      inherit (pkgs.buildPackages) autoconf pkg-config makeWrapper;
    };
  };
  gettext = pkgs.callPackage ./pkgs/gettext.nix {
    inherit mkPort mkMetadata;
    inherit (stable) ports;
    libiconv = providers."converters/libiconv" or pkgs.libiconv;
    xz = providers."archivers/xz" or pkgs.xz;
  };
  inherit (gettext) subpackages;
  byOrigin = lib.genAttrs tested packageFor;
  interpreters = byPortPath { inherit (pkgs) bash; };
  providers = byPortPath dependencyProviders;
  systemProviders = {
    "devel/gmake" = pkgs.buildPackages.gnumake;
    "security/libsodium" = pkgs.libsodium;
  };
  minimumVersion = builtins.match "[^:]+->=([^:]+):([^:]+)";
  dependencyPath =
    dep:
    let
      minimum = minimumVersion dep;
    in
    if minimum == null then dep else builtins.elemAt minimum 1;
  resolve =
    origin: dep:
    let
      specified = dependencyPath dep;
      parts = builtins.match "([^,]+),(-[^,]+)" specified;
      path =
        if
          parts != null && (stable.ports.${builtins.head parts}.subpackage or null) == builtins.elemAt parts 1
        then
          builtins.head parts
        else
          specified;
    in
    providers.${specified} or providers.${path} or overrides.${origin}.dependencies.${path}
      or systemProviders.${path} or interpreters.${path} or (
        if builtins.hasAttr path stable.ports then
          packageFor path
        else
          throw "nixports: port '${origin}' has an unsupported dependency '${dep}'"
      );
  packageFor = origin: subpackages.${origin} or (singlePackageFor origin);
  singlePackageFor =
    origin:
    let
      port = stable.ports.${origin} or (throw "nixports: no entry for port '${origin}' in the catalog");
      pname = (builtins.parseDrvName port.fullName).name;
      extra = overrides.${origin} or { };
      runtime = lib.subtractLists (extra.registrationDependencies or [ ]) (port.run or [ ]);
      isSelf = dep: dep == origin || dep == "${port.fullName}:${origin}";
      testDeps = builtins.filter (dep: !isSelf dep) (port.test or [ ]);
      runtimePorts = extra.runtimePorts or [ ];
      unsupportedRuntime = lib.subtractLists (
        builtins.attrNames interpreters ++ builtins.attrNames (extra.dependencies or { }) ++ runtimePorts
      ) (map dependencyPath runtime);
      dependencies = lib.unique ((port.libraries or [ ]) ++ (port.build or [ ]) ++ testDeps ++ runtime);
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
          lookup =
            dep:
            let
              package = inputs.${dep} or inputs.${argument dep};
              minimum = minimumVersion dep;
            in
            assert lib.assertMsg (
              minimum == null || lib.versionAtLeast package.version (builtins.head minimum)
            ) "nixports: '${origin}' requires '${dep}', found version '${package.version}'";
            package;
        in
        assert lib.assertMsg (
          unknown == [ ]
        ) "nixports: unknown dependency overrides for '${origin}': ${lib.concatStringsSep ", " unknown}";
        mkPort (
          (removeAttrs extra [
            "dependencies"
            "runtimePorts"
            "registrationDependencies"
          ])
          // {
            inherit pname origin port;
            testAfterInstall = builtins.any isSelf (port.test or [ ]);
            checkedMetadata = mkMetadata { } [ origin ];
            buildInputs = lib.unique (
              map lookup (
                (port.libraries or [ ])
                ++ builtins.filter (dep: builtins.elem (dependencyPath dep) runtimePorts) runtime
              )
              ++ extra.buildInputs or [ ]
            );
            runtimeInputs = map lookup runtime;
            nativeBuildInputs = map lookup (port.build or [ ]) ++ extra.nativeBuildInputs or [ ];
            nativeCheckInputs = map lookup testDeps ++ extra.nativeCheckInputs or [ ];
          }
        );
    in
    assert lib.assertMsg (
      !(port ? subpackage)
    ) "nixports: port '${origin}' uses unsupported subpackage '${port.subpackage}'";
    assert lib.assertMsg (unsupportedRuntime == [ ])
      "nixports: unsupported runtime dependencies of '${origin}': ${lib.concatStringsSep ", " unsupportedRuntime}";
    lib.makeOverridable build defaults;
  regularPackages = lib.mapAttrs' (origin: lib.nameValuePair (baseNameOf origin)) byOrigin;
  packages = regularPackages // lib.mapAttrs' (_: pkg: lib.nameValuePair pkg.pname pkg) subpackages;
  catalogs = import ./catalog.nix {
    inherit (stable) ports;
    inherit pkgs packageFor;
    subpackageOrigins = builtins.attrNames subpackages;
  };
  reproducible =
    name: package:
    let
      checkName = "${name}-reproducible";
    in
    lib.nameValuePair checkName (
      package.overrideAttrs {
        name = checkName;
        args = [
          "-e"
          ./tests/reproducible.sh
          package.builder
        ]
        ++ package.args;
        inherit (pkgs.buildPackages) coreutils;
        nixStore = lib.getExe' pkgs.buildPackages.nix "nix-store";
        cmp = lib.getExe' pkgs.buildPackages.diffutils "cmp";
      }
    );
in
{
  inherit (catalogs) catalog byName;
  packages = packages // tools;
  checks = lib.mapAttrs' reproducible (regularPackages // { gettext = packages.gettext-tools; }) // {
    gettext = pkgs.callPackage ./tests/gettext.nix {
      inherit (packages)
        gettext-runtime
        gettext-tools
        libtextstyle
        vim
        ;
    };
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
    par-pledge = pkgs.callPackage ./pkgs/par/test.nix { inherit (packages) par; };
  };
}
