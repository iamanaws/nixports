{
  lib,
  stdenv,
  fetchurl,
  framework,
  symlinkJoin,
  ports,
  jq,
  linkFarm,
}:
{
  pname,
  port,
  checkedMetadata,
  origin,
  nativeBuildInputs ? [ ],
  buildInputs ? [ ],
  runtimeInputs ? [ ],
  nativeCheckInputs ? [ ],
  postPatch ? "",
  preCheck ? "",
  installCheckPhase ? null,
  testAfterInstall ? false,
  setupHook ? null,
  makeArgs ? [ ],
  localTools ? [ ],
  postInstall ? "",
}:
let
  programs = port.programs or [ ];
  prefixes =
    localTools
    ++ lib.unique (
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
      throw "nixports: unsupported distfile layout for '${origin}' (${toString distfileCount} files)";
  archivePath = lib.optionalString (port ? distSubdir) "${port.distSubdir}/" + archive;
  args = lib.optional (port ? extract) "FULLDISTDIR=${distdir}" ++ makeArgs;
  portMake = ''
    port-make ${origin} -f ${./phases.mk} IGNORE_IS_FATAL=Yes WRKDIR="$NIX_BUILD_TOP" WRKDIST="$PWD" \
      WRKINST= PREFIX="$out" LOCALBASE=${localBase} \
      PORTPATH="$PATH" GMAKE=make 'SETENV=env -u MAKEFLAGS' _INSTALL=install INSTALL_COPY= INSTALL_STRIP= \
      _EXTRA_ENV= ${lib.escapeShellArgs args}'';
  portPhase = hook: target: ''
    runHook pre${hook}
    ${portMake} nixports-${target}
    runHook post${hook}
  '';
  fetchedFiles = lib.mapAttrs (
    name: file:
    fetchurl {
      inherit name;
      inherit (file) hash;
      urls = [
        "mirror://openbsd/distfiles/${lib.optionalString (port ? distSubdir) "${port.distSubdir}/"}${name}"
        file.url
      ];
    }
  ) port.distfiles;
  distdir = linkFarm "${pname}-distfiles" fetchedFiles;
in
stdenv.mkDerivation (
  {
    inherit
      pname
      nativeCheckInputs
      preCheck
      postInstall
      ;
    version = (builtins.parseDrvName port.fullName).version;
    buildInputs = buildInputs ++ runtimeInputs;
    strictDeps = true;
    env = lib.optionalAttrs (buildInputs != [ ]) {
      NIX_LDFLAGS = lib.concatMapStringsSep " " (package: "-rpath ${lib.getLib package}/lib") buildInputs;
    };
    src =
      if port ? extract then
        fetchedFiles.${port.extract}
      else if port ? distfiles then
        distdir
      else
        fetchurl {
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
      ${portMake} nixports-post-extract
      ${lib.getExe jq} --arg port ${lib.escapeShellArg origin} --slurpfile expected ${
        builtins.toFile "port.json" (
          builtins.toJSON (
            (removeAttrs port (
              [
                "subpackage"
                "hash"
                "programs"
                "patches"
              ]
              ++ lib.optionals (port ? distfiles) [
                "distfiles"
                "distfileCount"
                "extract"
              ]
            ))
            // lib.optionalAttrs (port ? distfiles) { archives = builtins.attrNames port.distfiles; }
          )
        )
      } -e \
        '(.ports[$port] | if $expected[0].archives | length > 1 then del(.sites,.remoteFile) | .archives |= sort else . end) == $expected[0]' ${checkedMetadata} >/dev/null || {
        echo "nixports: catalog metadata for '${origin}' differs from the pinned CVS tree" >&2
        exit 1
      }
    '';
    patchFlags = [ "-p0" ];
    postPatch = ''
      ${portMake} nixports-post-patch
    ''
    + postPatch;
    configurePhase = portPhase "Configure" "configure";
    buildPhase = portPhase "Build" "build";
    doCheck = !testAfterInstall && stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    checkPhase = portPhase "Check" "test";
    preInstall = ''mkdir -p "$out/bin" "$out/include" "$out/man/man1"'';
    installPhase = portPhase "Install" "install";
    doInstallCheck =
      (testAfterInstall || installCheckPhase != null)
      && stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    meta = {
      platforms = lib.platforms.openbsd;
    }
    // lib.optionalAttrs (builtins.elem pname programs || builtins.length programs == 1) {
      mainProgram = if builtins.elem pname programs then pname else builtins.head programs;
    };
  }
  // lib.optionalAttrs (port ? extract) {
    preUnpack = ''
      extract=$(port-make ${origin} show=EXTRACT_ONLY)
      if [[ $extract != ${lib.escapeShellArg port.extract} ]]; then
        echo "nixports: unsupported EXTRACT_ONLY for '${origin}': $extract" >&2
        exit 1
      fi
    '';
  }
  // lib.optionalAttrs (port ? distfiles && !(port ? extract)) {
    unpackPhase = ''
      runHook preUnpack
      mkdir source
      sourceRoot=source
      tuples=$(port-make ${origin} WRKDIST=. show=DIST_TUPLE)
      read -ra fields <<< "$tuples"
      for ((i = 0; i < ''${#fields[@]}; i += 5)); do
        site=''${fields[i]}
        owner=''${fields[i+1]}
        project=''${fields[i+2]}
        ref=''${fields[i+3]}
        dir=''${fields[i+4]}
        if [[ $site != github || $dir == /* || /$dir/ == */../* ]]; then
          echo "nixports: unsupported DIST_TUPLE target '$site $dir' in '${origin}'" >&2
          exit 1
        fi
        mkdir -p "source/$dir"
        tar -xf "$src/$owner-$project-$ref.tar.gz" --strip-components=1 -C "source/$dir"
      done
      runHook postUnpack
    '';
  }
  // lib.optionalAttrs (setupHook != null) { inherit setupHook; }
  // lib.optionalAttrs testAfterInstall {
    preInstallCheck = portPhase "Check" "test";
    nativeInstallCheckInputs = nativeCheckInputs;
    installCheckPhase = ''
      runHook preInstallCheck
      runHook postInstallCheck
    '';
  }
  // lib.optionalAttrs (installCheckPhase != null) { inherit installCheckPhase; }
)
