#!/usr/bin/env bash
set -euo pipefail

if [[ $# -gt 1 || ($# -eq 1 && $1 != --full) ]]; then
    echo "Usage: $0 [--full]" >&2
    exit 2
fi
if [[ ! -c /dev/kvm || ! -w /dev/kvm ]]; then
    echo 'The OpenBSD builder needs access to /dev/kvm' >&2
    exit 1
fi

nix flake check --no-update-lock-file --option allow-import-from-derivation false
catalog=$(nix build --no-update-lock-file --no-link --print-out-paths .#port-metadata)
cmp openbsd/metadata.json "$catalog"

nix build --no-update-lock-file --no-link .#ports-tree
export NIX_VM_CORES="${NIX_VM_CORES:-$(nproc)}"

nix eval --no-update-lock-file --option allow-import-from-derivation false --json \
    .#checks.x86_64-openbsd --apply 'builtins.mapAttrs (_: check: check.drvPath)' |
    jq -er --arg suite "${1:-}" '(if $suite == "--full" then .[] else ."samurai-smoke" end) + "^out"' |
    xargs -r -d '\n' nix run --no-update-lock-file --inputs-from . nix-openbsd#with-builder -- \
        nix build --no-update-lock-file --no-link --print-build-logs --option allow-import-from-derivation false
