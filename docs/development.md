# Development

On x86_64 Linux, run `nix fmt` to format Nix, Python and Bash. Run
`nix flake check` to check formatting, lint, Python types and GitHub Actions
workflows. The tools are available in `nix develop`.

## Using ports

Add a port to an OpenBSD host:

```nix
{ inputs, pkgs, ... }:
let
  nixports = inputs.nixports.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  environment.systemPackages = [ nixports.neofetch ];
}
```

Use `override` to supply a dependency, for example
`nixports.neofetch.override { bash = pkgs.bash; }`. If a name is ambiguous,
select its port directory under `byOrigin`. For dependency overrides with
the same name, use their full port paths.

Nixpkgs derivations can use ports in `nativeBuildInputs` and `buildInputs`.
The [installed-package check](../openbsd/tests/installed.nix) uses Samurai
to compile a program against the uthash headers.

Vim builds its translations with `gettext-tools` and links against
`gettext-runtime`. Both come from the OpenBSD gettext port, which also
provides `libtextstyle`. Each subpackage installs the files in its own
packing list.

Neovim uses the port's Lua 5.1 build to run with OpenBSD branch protection.
Plugins that require LuaJIT's `ffi` module are unsupported.

## Updating ports

The release tarball stays fixed. nixports ships changes from OpenBSD's
stable CVS branch in its `openbsd-updates` input. Updating nixports picks
up those fixes. [OpenBSD ports updates](https://www.openbsd.org/faq/ports/ports.html#PortsSecurity)

To take newer fixes while keeping your nixports pin, generate the updates
beside your flake:

```sh
nix run --inputs-from . nixports#update-openbsd -- ./openbsd-updates
```

Keep the generated directory in version control and point nixports at it:

```nix
{
  inputs.openbsd-updates = {
    url = "path:./openbsd-updates";
    flake = false;
  };
  inputs.nixports.inputs.openbsd-updates.follows = "openbsd-updates";
}
```

The updater pins the CVS branch, date and tree hash. It verifies the
signed amd64 package index before reading the stable `sqlports` database.
Builds fetch that CVS export and verify its hash. Each port's
Makefile must agree with its catalog entry. If the published database lags
CVS, pass a matching sqlports package to the updater with `--database`.

## Release catalog

On amd64 Linux and OpenBSD, `nix build .#port-metadata` runs the Python
exporter on the `sqlports` SQLite database. Nix reads the generated JSON
when evaluating packages on either system. Compiling a port uses an OpenBSD
builder.

When updating the OpenBSD release, verify the ports archive against
`SHA256.sig`, update the release inputs, then refresh the catalog and
stable updates:

```sh
nix build .#port-metadata
cp result openbsd/metadata.json
nix run .#update-openbsd
nix flake check
```

The catalog contains every package in the release index. [tested-ports](../openbsd/tested-ports)
selects the ports checked against their Makefiles. Each reproducibility check
builds the port in two fresh directories with the same install prefix and
compares the resulting Nix archives. Flavor selection and other split ports
are tracked in the [roadmap](roadmap.md).

CI compiles Samurai and runs it on OpenBSD. Run `.github/check-openbsd.sh --full`
on a Linux builder with KVM for the full suite.

## Build framework

Nix fetches sources using the port's `distinfo` checksums and applies
its patches. [The phase driver](../openbsd/phases.mk) runs OpenBSD make
and the port's hooks with the Nix store output as the install prefix.
A [local patch](../openbsd/headless.patch) limits the framework's X11
installation check to ports that use X11.
