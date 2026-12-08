# Roadmap

- Build a GNU configure port with a separate build directory.
- Supply the toolchain's startup objects to `bsd.prog.mk` for `tree` and `jdk-ca-certs`.
- Use the libuv port in Neovim once its file watcher, process spawning,
  thread priority and IPv6 multicast tests pass in the OpenBSD builder.
- Select flavors by package name and test `vim--gtk3`.
- Split installed files by packing list. Test the gettext runtime and tools
  as separate dependencies.
- Resolve versioned dependencies and test runtime commands after installation.
- Build an X11 port with its declared libraries and tools.
