{
  description = "Build BSD ports with Nix";

  nixConfig = {
    extra-substituters = [ "https://nixports.cachix.org" ];
    extra-trusted-public-keys = [
      "nixports.cachix.org-1:/2aZhBpQi9ciwElLQ0qAeyDNV/Y09qY2rL6LrNIQKm4="
      "nix-openbsd.cachix.org-1:IbN25q8l3NyIq8L16AWaJ1MNTxZRiYdzO5eYFQv1J+4="
    ];
  };

  inputs = {
    nix-openbsd.url = "github:iamanaws/nix-openbsd/openbsd-8.0-r2";
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    openbsd-updates = {
      url = "path:./openbsd/stable";
      flake = false;
    };
    openbsd-ports = {
      type = "tarball";
      url = "https://cdn.openbsd.org/pub/OpenBSD/8.0/ports.tar.gz";
      narHash = "sha256-1D17CEg5o+cBXv7VBGO0OCXngYm+T9ubPM+2CRg99cw=";
      flake = false;
    };
    openbsd-sqlports = {
      type = "tarball";
      url = "https://cdn.openbsd.org/pub/OpenBSD/8.0/packages/amd64/sqlports-7.55.tgz";
      narHash = "sha256-uDJAJjBDb/zX7FPZ9RRePPnHDZeWSLWJZanDMnWJ1+I=";
      flake = false;
    };
  };
  outputs =
    {
      nix-openbsd,
      nixpkgs,
      openbsd-ports,
      openbsd-sqlports,
      openbsd-updates,
      ...
    }:
    let
      mkOpenBSDPorts =
        args:
        import ./openbsd (
          {
            ports = openbsd-ports;
            database = openbsd-sqlports;
            updates = openbsd-updates;
          }
          // args
        );
      platforms.x86_64-openbsd = mkOpenBSDPorts {
        pkgs = nix-openbsd.legacyPackages.x86_64-openbsd;
      };
    in
    {
      lib = { inherit mkOpenBSDPorts; };
      inherit (nix-openbsd) formatter;
      packages = builtins.mapAttrs (_: platform: platform.packages) platforms // {
        x86_64-linux = import ./openbsd/tools.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          ports = openbsd-ports;
          database = openbsd-sqlports;
          updates = openbsd-updates;
        };
      };
      legacyPackages = builtins.mapAttrs (_: platform: platform.byName) platforms;
      checks = builtins.mapAttrs (_: platform: platform.checks) platforms;
    };
}
