{
  lib,
  locale,
  cmake,
  ninja,
  pkg-config,
  makeWrapper,
  libiconv,
  libuv,
  intltool,
  python3Packages,
}:
{
  dependencies = {
    "devel/libuv" = libuv;
    "devel/cmake/core" = cmake;
    "devel/ninja" = ninja;
    "textproc/intltool" = intltool;
    "editors/py-neovim" = python3Packages.pynvim;
    "lang/python/3" = python3Packages.python;
  };
  runtimePorts = [
    "devel/libmpack/lua"
    "devel/libmpack/main"
    "devel/lpeg"
    "devel/lua-compat53"
    "lang/lua/5.1"
  ];
  # pkg_add runs these two PLIST tags when updating a shared desktop prefix.
  registrationDependencies = [
    "devel/desktop-file-utils"
    "x11/gtk+4,-guic"
  ];
  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];
  buildInputs = [ libiconv ];
  localTools = [
    cmake
    intltool
  ];
  makeArgs = [
    "NIXPORTS_MODULES=devel/cmake lang/lua textproc/intltool lang/python"
    # The embedded LuaJIT generator traps with OpenBSD branch protection.
    "EMBED_LUAJIT=No"
    "MODLUA_LIBDIR=\${LOCALBASE}/lib"
    # Record the Lua library's own store path in the executable.
    # ThinLTO derives local symbol names from absolute source filenames.
    "NIXPORTS_CONFIGURE_ARGS=-DENABLE_LTO=OFF -DLUA_LIBRARY=`realpath \${LOCALBASE}/lib/liblua\${MODLUA_VERSION}.so.\${MODLUA_VERSION}`"
    "MODPY_BIN=${lib.getExe python3Packages.python}"
  ];
  postPatch = ''
    # luv includes __FILE__ in its diagnostics.
    export NIX_CFLAGS_COMPILE+=" -ffile-prefix-map=$PWD=."
    substituteInPlace src/nvim/os/lang.c \
      --replace-fail 'get_cmd_output("locale -a"' 'get_cmd_output("${lib.getExe' locale "locale"} -a"'
  '';
  preCheck = ''
    # The Python provider's stderr can hide the RPC exception checked by py3eval.
    export NVIM_PYTHON_LOG_FILE="$TMPDIR/pynvim"
  '';
  postInstall = ''
    wrapProgram "$out/bin/nvim" \
      --set-default LUA_PATH ';;' --suffix-unchecked LUA_PATH ';' "$LUA_PATH" \
      --set-default LUA_CPATH ';;' --suffix-unchecked LUA_CPATH ';' "$LUA_CPATH"
  '';
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    cat > check.lua <<'LUA'
    assert(require("mpack") and require("lpeg") and require("luv"))
    for _, name in ipairs({"c", "lua", "query", "vim", "vimdoc", "markdown", "markdown_inline"}) do
      assert(vim.treesitter.language.add(name))
    end
    local tree = vim.treesitter.get_string_parser("return 42", "lua"):parse()[1]
    assert(tree:root():type() == "chunk")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {"OpenBSD"})
    vim.cmd("write edited")
    LUA
    env -u LUA_PATH -u LUA_CPATH "$out/bin/nvim" --headless -u NONE -i NONE -l check.lua
    grep -Fx OpenBSD edited
    runHook postInstallCheck
  '';
}
