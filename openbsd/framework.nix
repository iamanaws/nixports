{ pkgs, ports }:
let
  inherit (pkgs) lib;
  libtool = pkgs.buildPackages.callPackage ./pkgs/libtool.nix { };
  rules = pkgs.runCommand "openbsd-make-rules" { } ''
    cp -R ${pkgs.openbsd.source}/share/mk "$out"
  '';
  make = pkgs.openbsd.mkDerivation {
    path = "usr.bin/make";
    buildInputs = [ pkgs.openbsd.libutil ];
    makeFlags = [
      "HOSTCC=cc"
      "LIBUTIL="
      "LDSTATIC="
    ];
    postPatch = ''
      substituteInPlace usr.bin/make/pathnames.h --replace-fail '"/usr/share/mk"' '"${rules}"'
    '';
    doCheck = true;
    checkTarget = "regress";
  };
  buildRules = pkgs.runCommand "nixports-make-rules" { } ''
    mkdir "$out"
    patch -o "$out/ports.mk" ${ports}/infrastructure/mk/bsd.port.mk ${./headless.patch}
    substituteInPlace "$out/ports.mk" --replace-fail 'LIBTOOL ?= /usr/bin/libtool' 'LIBTOOL ?= ${lib.getExe libtool}'
    cp ${./bsd.port.mk} "$out/bsd.port.mk"
    substitute ${rules}/bsd.port.mk "$out/bsd.port.base.mk" \
      --replace-fail ${lib.escapeShellArg "\${PORTSDIR}/infrastructure/mk/bsd.port.mk"} "$out/ports.mk"
  '';
in
pkgs.writeShellScriptBin "port-make" ''
  set -eu
  origin=$1
  shift
  exec ${lib.getExe' make "make"} -m ${buildRules} -m ${rules} -C "${ports}/$origin" \
    "_PERLSCRIPT=${lib.getExe pkgs.perl} -I${pkgs.openbsd.source}/usr.sbin/pkg_add ${ports}/infrastructure/bin" \
    PORTSDIR=${ports} PKGPATH="$origin" MAKECONF=/dev/null MAKE_JOBS=1 DEBUG_PACKAGES= "$@"
''
