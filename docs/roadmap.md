# Roadmap

- Build a GNU configure port with a separate build directory.
- Supply the toolchain's startup objects to `bsd.prog.mk` for `tree` and `jdk-ca-certs`.
- Build a CMake port using the ports module's hooks and tools.
- Select flavors by package name. Test terminal Vim and `vim--gtk3`.
- Split installed files by packing list. Test the gettext runtime and tools
  as separate dependencies.
- Resolve versioned dependencies and test runtime commands after installation.
- Build an X11 port with its declared libraries and tools.
