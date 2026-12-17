{
  pkgs,
  formatter,
  pythonTarget,
}:
let
  inherit (pkgs) lib;
  source = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      (lib.fileset.fileFilter (file: file.hasExt "nix" || file.hasExt "py" || file.hasExt "sh") ../.)
      ../.github/workflows
    ];
  };
  check =
    name: nativeBuildInputs: script:
    pkgs.runCommand "nixports-${name}" { inherit nativeBuildInputs; } ''
      export HOME="$TMPDIR"
      cp -r ${source} src
      chmod -R u+w src
      cd src
      ${script}
      touch "$out"
    '';
in
{
  format = check "format" [ formatter ] "treefmt --ci --walk filesystem";
  lint =
    check "lint"
      (with pkgs; [
        deadnix
        statix
        ruff
        pyright
        python3
        shellcheck
        actionlint
      ])
      ''
        deadnix --fail
        statix check .
        ruff check --no-cache --target-version ${pythonTarget} --extend-select UP
        echo '{"reportDeprecated":"error"}' > pyrightconfig.json
        pyright --pythonpath ${lib.getExe pkgs.python3}

        # Declare the inputs supplied by stdenv and the reproducibility check.
        sed -i '1i declare hostOffset' openbsd/pkgs/lua51-setup-hook.sh
        sed -i '1i declare coreutils nixStore cmp' openbsd/tests/reproducible.sh
        shopt -s globstar dotglob
        for script in **/*.sh; do
          bash -n "$script"
          shellcheck -s bash -ax -P SCRIPTDIR "$script"
        done
        actionlint .github/workflows/*.yml
      '';
}
