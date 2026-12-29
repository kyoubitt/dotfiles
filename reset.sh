#!/usr/bin/env bash
# Start over: puts Umbra's settings, state and caches aside, then installs again. Nothing is deleted.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
aside="$HOME/.umbra-reset-$(date +%Y%m%d_%H%M%S)"

read -r -p "Reset all Umbra settings? The old ones go to $aside [y/N] " reply
[[ "$reply" =~ ^[Yy]$ ]] || exit 0

for item in .config/umbra-shell .local/state/quickshell .cache/quickshell .cache/wallust .cache/umbra .local/state/umbra/last-wallpaper; do
  if [[ -e "$HOME/$item" ]]; then
    mkdir -p "$aside/${item%/*}"
    mv "$HOME/$item" "$aside/$item"
  fi
done
exec bash "$here/install.sh"
