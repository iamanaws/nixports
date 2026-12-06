# nixports

Build OpenBSD ports with Nix

Try neofetch on amd64 OpenBSD:

```sh
nix run .#neofetch
```

Build it from Linux with an OpenBSD VM:

```sh
nix run --inputs-from . nix-openbsd#with-builder -- nix build .#packages.x86_64-openbsd.neofetch
```

See [development](docs/development.md) for host configuration, dependencies
and ports updates. The [roadmap](docs/roadmap.md) lists unsupported ports features.
