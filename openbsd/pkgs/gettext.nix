{
  lib,
  mkPort,
  ports,
  mkMetadata,
  jq,
  callPackage,
  linkFarm,
  binutils-unwrapped,
  openbsd,
  perl,
  perlPackages,
  python3,
  gnumake,
  coreutils,
  texinfo,
  ncurses,
  libiconv,
  xz,
}:
let
  mkTemp = callPackage ./mktemp.nix { };
  # libtool uses the GNU nm and objdump command-line syntax.
  libtoolBinutils = linkFarm "libtool-binutils" (
    map
      (name: {
        name = "bin/${name}";
        path = lib.getExe' binutils-unwrapped name;
      })
      [
        "nm"
        "objdump"
      ]
  );
  pkgTools = "${openbsd.source}/usr.sbin/pkg_add";
  origin = "devel/gettext";
  port = ports.${origin};
  parts = {
    "-runtime" = {
      output = "runtime";
      mainProgram = "gettext";
    };
    "-tools" = {
      output = "out";
      mainProgram = "msgfmt";
    };
    "-textstyle".output = "textstyle";
  };
  byOrigin = lib.mapAttrs' (
    selector: spec:
    lib.nameValuePair (if selector == port.subpackage then origin else "${origin},${selector}") (
      spec // { inherit selector; }
    )
  ) parts;
  selectors = lib.mapAttrs (_: spec: spec.selector) byOrigin;
  checkedMetadata = mkMetadata selectors (builtins.attrNames selectors);
  siblings = lib.mapAttrs (path: _: removeAttrs ports.${path} [ "subpackage" ]) (
    removeAttrs selectors [ origin ]
  );
  package =
    (mkPort {
      pname = "gettext";
      inherit origin port checkedMetadata;
      nativeBuildInputs = [
        libtoolBinutils
        perl
        gnumake
        texinfo
        xz
      ];
      buildInputs = [
        libiconv
        ncurses
      ];
      makeArgs = [
        "MAKE_PROGRAM=make"
        "_INSTALL=${lib.getExe' coreutils "install"}"
        "MAKE_JOBS=\${NIX_BUILD_CORES}"
      ];
      postPatch = ''
        # Autoconf runs configure.gnu in preference to configure in each subdirectory.
        for component in gettext-runtime libtextstyle; do
          case $component in
            gettext-runtime) prefix=$runtime ;;
            libtextstyle) prefix=$textstyle ;;
          esac
          cat > "$component/configure.gnu" <<SH
        exec "\$SHELL" ./configure "\$@" --prefix="$prefix" --mandir="$prefix/man" --infodir="$prefix/info"
        SH
        done
        substituteInPlace gettext-tools/autotools/autopoint.in \
          --replace-fail 'dirxz) xz ' 'dirxz) ${lib.getExe' xz "xz"} '
      '';
      postInstall = ''
        export PERL5LIB=${perlPackages.makePerlPath [ mkTemp ]}''${PERL5LIB:+:$PERL5LIB}
        stage="$NIX_BUILD_TOP/subpackages"
        mkdir "$stage"
        ln -s ${pkgTools}/pkg_add "$stage/pkg_create"
        stageOutput() {
          local selector=$1 output=$2
          SUBPACKAGE=$selector port-make devel/gettext PREFIX=/usr/local \
            "PKG_CREATE=${lib.getExe perl} -I${pkgTools} $stage/pkg_create" print-plist > "$stage/$output.plist"
          mv "''${!output}" "$stage/$output"
          mkdir "''${!output}"
        }
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (selector: spec: "stageOutput ${selector} ${spec.output}") parts
        )}
        # Install the packing lists after stdenv's generic output splitting.
        installPackingLists() {
          ${lib.getExe python3} ${../split-plist.py} "$stage" out runtime textstyle
        }
        preFixupHooks+=(installPackingLists)
      '';
    }).overrideAttrs
      {
        outputs = [
          "out"
          "runtime"
          "textstyle"
        ];
        NIX_NO_SELF_RPATH = 1;
        preConfigure = ''
          # OpenBSD libtool resolves -l arguments before it invokes the compiler wrapper.
          export LDFLAGS="-L${lib.getLib ncurses}/lib -L${lib.getLib libiconv}/lib ''${LDFLAGS:-}"
          ${lib.getExe jq} --arg base ${origin} --slurpfile expected ${builtins.toFile "gettext-subpackages.json" (builtins.toJSON siblings)} -e \
            '.ports | del(.[$base]) == $expected[0]' ${checkedMetadata} >/dev/null
        '';
      };
in
{
  subpackages = lib.mapAttrs (
    path: spec:
    let
      output = package.${spec.output};
      packageName = builtins.parseDrvName ports.${path}.fullName;
    in
    output
    // {
      inherit (packageName) version;
      pname = packageName.name;
      meta =
        removeAttrs output.meta [ "mainProgram" ]
        // lib.optionalAttrs (spec ? mainProgram) { inherit (spec) mainProgram; };
    }
  ) byOrigin;
}
