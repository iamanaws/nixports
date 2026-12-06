{
  lib,
  stdenv,
  fetchurl,
  framework,
  symlinkJoin,
  ports,
  jq,
}:
{
  pname,
  port,
  checkedMetadata,
  origin,
  nativeBuildInputs ? [ ],
  buildInputs ? [ ],
  runtimeInterpreters ? [ ],
  nativeCheckInputs ? [ ],
  postPatch ? "",
  installCheckPhase ? null,
}:
let
  programs = port.programs or [ ];
  prefixes = lib.unique (
    lib.concatMap (package: [
      (lib.getDev package)
      (lib.getLib package)
    ]) buildInputs
  );
  localBase =
    if prefixes == [ ] then
      "/var/empty"
    else if builtins.length prefixes == 1 then
      builtins.head prefixes
    else
      symlinkJoin {
        name = "${pname}-dependencies";
        paths = prefixes;
      };
  distfileCount = port.distfileCount or (builtins.length (port.archives or [ ]));
  archive =
    if distfileCount == 1 then
      builtins.head port.archives
    else
      throw "nixports: port '${origin}' requires ${toString distfileCount} distfiles; only single-distfile ports are supported";
  archivePath = lib.optionalString (port ? distSubdir) "${port.distSubdir}/" + archive;
  portPhase = hook: target: ''
    runHook pre${hook}
    port-make ${origin} -f ${./phases.mk} IGNORE_IS_FATAL=Yes WRKDIR="$TMPDIR" WRKDIST="$PWD" \
      WRKSRC="$PWD" WRKBUILD="$PWD" WRKINST= PREFIX="$out" LOCALBASE=${localBase} \
      PORTPATH="$PATH" 'SETENV=env -u MAKEFLAGS' _INSTALL=install INSTALL_COPY= INSTALL_STRIP= \
      _EXTRA_ENV= nixports-${target}
    runHook post${hook}
  '';
in
stdenv.mkDerivation (
  {
    inherit
      pname
      nativeCheckInputs
      postPatch
      ;
    version = (builtins.parseDrvName port.fullName).version;
    buildInputs = buildInputs ++ runtimeInterpreters;
    strictDeps = true;
    env = lib.optionalAttrs (buildInputs != [ ]) {
      NIX_LDFLAGS = lib.concatMapStringsSep " " (package: "-rpath ${lib.getLib package}/lib") buildInputs;
    };
    src = fetchurl {
      name = archive;
      urls = [
        "mirror://openbsd/distfiles/${archivePath}"
      ]
      ++ map (site: site + port.remoteFile) (port.sites or [ ]);
      hash = port.hash or (throw "nixports: no SHA256 for '${archivePath}' in '${origin}/distinfo'");
    };
    nativeBuildInputs = [ framework ] ++ nativeBuildInputs;
    patches = map (name: "${ports}/${origin}/patches/${name}") (port.patches or [ ]);
    prePatch = ''
      ${lib.getExe jq} --arg port ${lib.escapeShellArg origin} --slurpfile expected ${
        builtins.toFile "port.json" (
          builtins.toJSON (
            removeAttrs port [
              "subpackage"
              "hash"
              "programs"
              "patches"
            ]
          )
        )
      } -e \
        '.ports[$port] == $expected[0]' ${checkedMetadata} >/dev/null || {
        echo "nixports: catalog metadata for '${origin}' differs from the pinned CVS tree" >&2
        exit 1
      }
    '';
    patchFlags = [ "-p0" ];
    configurePhase = portPhase "Configure" "configure";
    buildPhase = portPhase "Build" "build";
    doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    checkPhase = portPhase "Check" "test";
    preInstall = ''mkdir -p "$out/bin" "$out/include" "$out/man/man1"'';
    installPhase = portPhase "Install" "install";
    doInstallCheck = installCheckPhase != null && stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    meta = {
      platforms = lib.platforms.openbsd;
    }
    // lib.optionalAttrs (builtins.elem pname programs || builtins.length programs == 1) {
      mainProgram = if builtins.elem pname programs then pname else builtins.head programs;
    };
  }
  // lib.optionalAttrs (installCheckPhase != null) { inherit installCheckPhase; }
)
