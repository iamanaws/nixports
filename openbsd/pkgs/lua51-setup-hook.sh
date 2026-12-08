addLua51Modules() {
    if [[ -d "$1/share/lua/5.1" ]]; then
        export LUA_PATH="${LUA_PATH:-;};$1/share/lua/5.1/?.lua;$1/share/lua/5.1/?/init.lua"
    fi
    if [[ -d "$1/lib/lua/5.1" ]]; then
        export LUA_CPATH="${LUA_CPATH:-;};$1/lib/lua/5.1/?.so"
    fi
}

addEnvHooks "$hostOffset" addLua51Modules
