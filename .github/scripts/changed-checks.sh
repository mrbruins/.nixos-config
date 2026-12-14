#!/usr/bin/env bash
# Print, as a GitHub Actions matrix `include` list, the flake checks whose
# derivation at HEAD differs from the one at BASE (the first argument).
#
# A check with the same derivation path on both commits builds exactly what it
# built before, so CI skips it. Without a usable BASE (none given, not in the
# clone, or it no longer evaluates) every check is listed.
#
# Both commits are evaluated from `git archive`, so uncommitted changes are
# ignored and both sides are read the same way.
set -euo pipefail

base="${1:-}"
apply='c: builtins.mapAttrs (_: builtins.mapAttrs (_: d: d.drvPath)) c'
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

drv_paths() {
  mkdir "$tmp/$1"
  git archive "$1" | tar -x -C "$tmp/$1"
  nix eval --json "path:$tmp/$1#checks" --apply "$apply"
}

head_drvs="$(drv_paths "$(git rev-parse HEAD)")"
base_drvs='{}'
if [[ -z "$base" || "$base" =~ ^0+$ ]]; then
  echo "No base commit: listing every check" >&2
elif ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  echo "Base $base is not in this clone: listing every check" >&2
elif ! base_drvs="$(drv_paths "$(git rev-parse "$base^{commit}")")"; then
  echo "Base $base does not evaluate: listing every check" >&2
  base_drvs='{}'
fi

jq -cn --argjson head "$head_drvs" --argjson base "$base_drvs" '
  {"aarch64-darwin": "macos-latest", "x86_64-linux": "ubuntu-latest"} as $runners
  | [ $head | to_entries[] | .key as $system | .value | to_entries[]
      | select(.value != ($base[$system][.key]? // null))
      | { host: .key, system: $system,
          runner: ($runners[$system] // error("no runner for \($system)")) } ]'
