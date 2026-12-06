#!/usr/bin/env bash
set -euo pipefail

if [[ ! -c /dev/kvm || ! -w /dev/kvm ]]; then
  echo 'The OpenBSD builder needs access to /dev/kvm' >&2
  exit 1
fi

nix flake check --no-update-lock-file --option allow-import-from-derivation false
catalog=$(nix build --no-update-lock-file --no-link --print-out-paths .#port-metadata)
cmp openbsd/metadata.json "$catalog"

nix eval --no-update-lock-file --json .#checks.x86_64-openbsd --apply builtins.attrNames |
  jq -er '.[] | ".#checks.x86_64-openbsd.\(.)"' |
  xargs -r -d '\n' nix run --no-update-lock-file --inputs-from . nix-openbsd#with-builder -- \
    nix build --no-update-lock-file --no-link --print-build-logs --option allow-import-from-derivation false
