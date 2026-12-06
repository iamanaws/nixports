{
  pkgs,
  packages,
  grapheme,
}:
pkgs.runCommandCC "openbsd-ports-installed"
  {
    strictDeps = true;
    nativeBuildInputs = [ packages.samurai ];
    buildInputs = [ packages.uthash ];
  }
  ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    ${pkgs.lib.getExe packages.neofetch} --config none --kernel_shorthand off distro kernel > system-info
    grep -F OpenBSD system-info

    cat > example.c <<'C'
    #include <uthash.h>
    struct entry { int key; UT_hash_handle hh; };
    int main(void) {
        struct entry item = { .key = 42 }, *table = NULL, *found;
        HASH_ADD_INT(table, key, &item);
        HASH_FIND_INT(table, &item.key, found);
        HASH_DEL(table, &item);
        return found != &item || table != NULL;
    }
    C
    cat > build.ninja <<'NINJA'
    rule cc
      command = cc $in -o $out
    build example: cc example.c
    NINJA
    samu
    ./example

    ${pkgs.lib.getExe packages.pigz} -c example.c > example.gz
    ${pkgs.lib.getExe' packages.pigz "unpigz"} -c example.gz | cmp example.c -

    dynamic=$(${pkgs.lib.getExe' pkgs.nativeToolchain.llvm "llvm-readelf"} -d ${pkgs.lib.getExe packages.lchat})
    grep -F 'libgrapheme.so.' <<< "$dynamic"
    grep -F '${pkgs.lib.getLib grapheme}/lib' <<< "$dynamic"
    status=0
    ${pkgs.lib.getExe packages.lchat} -h 2> usage || status=$?
    test "$status" -eq 1
    grep -F 'lchat [-aeh]' usage

    TERM=xterm LINES=24 COLUMNS=40 timeout 30 ${pkgs.lib.getExe packages.sl} -l > frames
    grep -aq '@' frames
    touch "$out"
  ''
