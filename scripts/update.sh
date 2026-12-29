#!/usr/bin/env bash
# Bump LichtFeld Studio to the newest release, and the nixpkgs pin along with it.
#
#   scripts/update.sh                  act only if there is a new release
#   BUMP_NIXPKGS=1 scripts/update.sh   also move the nixpkgs pin without one
#
# The pin only moves if nothing but this flake's own packages would be compiled,
# so CUDA and the other dependencies keep coming from the binary caches.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

nix_() {
  nix --extra-experimental-features 'nix-command flakes' --accept-flake-config "$@"
}
api() {
  curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "https://api.github.com/$1"
}
pinned() { grep -oP 'github:NixOS/nixpkgs/\K[0-9a-f]{40}' flake.nix; }

current=$(grep -oP '^  version = "\K[^"]+' package.nix)
# The repository also publishes model weights as releases; keep only vX.Y.Z tags.
latest=$(api 'repos/MrNeRF/LichtFeld-Studio/releases?per_page=100' |
  jq -r '.[] | select((.draft or .prerelease) | not) | .tag_name | select(test("^v[0-9.]+$")) | ltrimstr("v")' |
  sort -V | tail -n1)
[[ -n $latest ]] || { echo "no release found" >&2; exit 1; }

released=
if [[ $(printf '%s\n%s\n' "$current" "$latest" | sort -V | tail -n1) != "$current" ]]; then
  released=1
  echo "LichtFeld Studio: $current -> $latest"
  hash=$(nix_ run "github:NixOS/nixpkgs/$(pinned)#nurl" -- --hash --submodules \
    https://github.com/MrNeRF/LichtFeld-Studio "v$latest")
  sed -i "s|^  version = \"$current\";|  version = \"$latest\";|" package.nix
  # The first hash after the repository name is the application source.
  sed -i "/repo = \"LichtFeld-Studio\";/,/hash = /s|hash = \"[^\"]*\"|hash = \"$hash\"|" package.nix
fi

if [[ -n $released || ${BUMP_NIXPKGS:-} == 1 ]]; then
  old=$(pinned)
  new=$(api repos/NixOS/nixpkgs/commits/nixos-unstable | jq -r .sha)
  if [[ $new != "$old" ]]; then
    cp flake.nix flake.nix.bak
    cp flake.lock flake.lock.bak
    sed -i "s|$old|$new|" flake.nix
    nix_ flake lock
    ok=
    if plan=$(nix_ build --dry-run .# 2>&1); then
      uncached=$(sed -n '/will be built:$/,/^[^ ]/p' <<<"$plan" | grep '\.drv$' |
        grep -vE -- '-(lichtfeld-studio[^/]*|args-[0-9.]+|rmlui-[0-9.]+|source|no-vcpkg\.cmake)\.drv$' || true)
      if [[ -z $uncached ]]; then
        ok=1
      else
        echo "keeping the old pin, these are not cached yet:"
        echo "$uncached"
      fi
    else
      echo "keeping the old pin, $new does not evaluate:"
      tail -n 20 <<<"$plan"
    fi
    if [[ -n $ok ]]; then
      echo "nixpkgs: $old -> $new"
      rm flake.nix.bak flake.lock.bak
    else
      mv flake.nix.bak flake.nix
      mv flake.lock.bak flake.lock
    fi
  fi
fi
