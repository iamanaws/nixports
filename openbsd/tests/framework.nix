{ pkgs, framework }:
pkgs.runCommand "check-openbsd-ports-framework" { nativeBuildInputs = [ framework ]; } ''
  # The upstream GNU module contributes its configure method during evaluation.
  port-make converters/libiconv 'show=CONFIGURE_STYLE' | grep -w gnu
  port-make editors/vim -f ${../phases.mk} -n nixports-configure >vim.log
  grep -F autoconf vim.log
  if port-make devel/samurai -f ${../phases.mk} CONFIGURE_STYLE=unsupported nixports-configure >configure.log 2>&1; then
    exit 1
  fi
  grep -F 'unsupported build settings' configure.log || { cat configure.log; exit 1; }

  cat > extract.mk <<'MAKE'
  do-extract: ; @false
  .include "${../phases.mk}"
  MAKE
  if port-make devel/samurai -f "$PWD/extract.mk" nixports-configure >extract.log 2>&1; then
    exit 1
  fi
  grep -F 'do-extract' extract.log
  grep -F 'unsupported hooks' extract.log

  if port-make devel/samurai WANTLIB=X11 X11BASE=/absent show=FULLPKGNAME >x11.log 2>&1; then
    exit 1
  fi
  grep -F 'requires correctly installed X11' x11.log || { cat x11.log; exit 1; }
  touch "$out"
''
