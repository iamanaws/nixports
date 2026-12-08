{
  lib,
  runCommandCC,
  gettext-runtime,
  gettext-tools,
  libtextstyle,
  vim,
}:
runCommandCC "check-gettext-subpackages"
  {
    strictDeps = true;
    exportReferencesGraph = [
      "vim-closure"
      vim
      "runtime-closure"
      gettext-runtime
    ];
    nativeBuildInputs = [ gettext-tools ];
    buildInputs = [
      gettext-runtime
      libtextstyle
    ];
  }
  ''
    test "$(command -v msgfmt)" = "${lib.getExe gettext-tools}"
    test ! -e ${gettext-runtime}/bin/msgfmt
    test ! -e ${gettext-tools}/include/libintl.h
    test ! -e ${libtextstyle}/include/libintl.h
    cat > example.po <<'PO'
    msgid ""
    msgstr "Content-Type: text/plain; charset=UTF-8\n"

    msgid "hello"
    msgstr "bonjour"
    PO
    mkdir -p locale/fr/LC_MESSAGES
    msgfmt -o locale/fr/LC_MESSAGES/example.mo example.po
    cat > example.c <<'C'
    #include <libintl.h>
    #include <locale.h>
    #include <stdio.h>
    #include <textstyle.h>
    int main(void) {
        setlocale(LC_ALL, "");
        bindtextdomain("example", "locale");
        puts(dgettext("example", "hello"));
        return _libtextstyle_version != _LIBTEXTSTYLE_VERSION;
    }
    C
    cc example.c -o example -lintl -ltextstyle \
      -Wl,-rpath,${gettext-runtime}/lib -Wl,-rpath,${libtextstyle}/lib
    export LC_ALL=en_US.UTF-8 LANGUAGE=fr
    ./example | grep -Fx bonjour
    TEXTDOMAINDIR="$PWD/locale" ${lib.getExe gettext-runtime} -d example hello | grep -Fx bonjour
    LD_TRACE_LOADED_OBJECTS=1 ${vim}/bin/.vim-wrapped > linkage
    grep -F '${gettext-runtime}/lib/libintl.so.' linkage
    test -s vim-closure && test -s runtime-closure
    if grep -Fx '${gettext-tools}' vim-closure runtime-closure; then
      echo "gettext-tools was retained by a runtime consumer" >&2
      exit 1
    fi
    touch "$out"
  ''
