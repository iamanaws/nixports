{
  autoconf,
  pkg-config,
  libiconv,
  ncurses,
  lib,
  gnutar,
  makeWrapper,
  locale,
}:
{
  makeArgs = [
    "NIXPORTS_CONFIGURE_ARGS=--with-tlib=ncurses"
    # The terminal screen-dump test needs a short temporary directory.
    "TEST_ENV+=TMPDIR=/tmp TMP=/tmp TEMP=/tmp"
  ];
  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];
  nativeCheckInputs = [ gnutar ];
  postPatch = ''
    substituteInPlace src/configure.ac \
      --replace-fail 'printf("%d", sodium_init());' 'return sodium_init();'
    substituteInPlace src/locale.c \
      --replace-fail '(char_u *)"locale -a"' '(char_u *)"${lib.getExe' locale "locale"} -a"'
    substituteInPlace runtime/autoload/tar.vim \
      --replace-fail 'let g:tar_cmd= "gtar"' 'let g:tar_cmd= "tar"'
  '';
  preCheck = ''
    export TERM=xterm TERMINFO=${ncurses}/share/terminfo
    export HOME="$NIX_BUILD_TOP/home"
    mkdir -p "$HOME"
    # These four tests download plugins from vim.org.
    export TEST_SKIP_PAT='^Test_glvs_default_tar_xz(\|^Test_glvs_default_vba_gz(\|^Test_glvs_default_vim_bz2(\|^Test_glvs_default_vmb('
    # Vim's typeahead tests need an open stdin throughout the suite.
    mkfifo "$HOME/stdin"
    exec 0<>"$HOME/stdin"
  '';
  buildInputs = [
    libiconv
    ncurses
  ];
  dependencies = {
    # Vim requires Autoconf 2.71 or later. Nix supplies the executable directly.
    "devel/metaauto" = autoconf;
    "devel/autoconf/2.71" = autoconf;
  };
  postInstall = ''
    wrapProgram "$out/bin/vim" --prefix PATH : "${lib.makeBinPath [ gnutar ]}"
  '';
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/vim" --version > vim-version
    grep -F '+sodium' vim-version
    "$out/bin/vim" -Nu NONE -i NONE -n -es edited -c "call setline(1, 'OpenBSD')" -c wq
    grep -Fx OpenBSD edited
    test -f "$out/share/vim/vimfiles/syntax/openbsd.vim"
    runHook postInstallCheck
  '';
}
