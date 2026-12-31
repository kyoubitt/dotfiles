#!/usr/bin/env bash
# Starts the Umbra installer as an app: ./setup.sh, or without the repo:
#   curl -fsSLO https://raw.githubusercontent.com/kyoubitt/dotfiles/main/setup.sh && bash setup.sh
# It only gets what the window itself needs. When the window can't open, the installer in the terminal takes over.
set -uo pipefail

REPO_URL="${UMBRA_URL:-https://github.com/kyoubitt/dotfiles.git}"
say() { printf '  %s\n' "$*"; }
stop() { printf '\n  %s\n' "$*" >&2; exit 1; }
yes_to() { local reply=""; { : < /dev/tty; } 2> /dev/null || return 1; read -r -p "  $1 [Y/n] " reply < /dev/tty; [[ "${reply:-y}" == [Yy]* ]]; }

# get <package>...: what is missing of these
get() {
  local missing; mapfile -t missing < <(pacman -T "$@")
  [[ ${#missing[@]} -gt 0 ]] || return 0
  say "Getting what the window needs: ${missing[*]}"
  say "sudo asks for your password."
  sudo pacman -S --needed --noconfirm "${missing[@]}" && return
  # A package list from weeks ago names files that are gone. Renewing only the list can break Arch, so it is all or nothing.
  say "" "That didn't work. Often the system is too far behind, and has to be updated first."
  yes_to "Update the whole system now?" && sudo pacman -Syu --needed --noconfirm "${missing[@]}"
}

main() {
  [[ $EUID -ne 0 ]] || stop "Run this as your normal user, not as root. It asks for your password when it needs it."
  command -v pacman > /dev/null || stop "pacman is missing. Umbra is for Arch Linux and distros based on it."
  command -v sudo > /dev/null || stop "sudo is missing. As root: pacman -S sudo"

  # This file's own checkout, or the usual place
  local here repo="$HOME/.dotfiles-umbra" why="" screen=(quickshell)
  here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]:-.}")")" && pwd)"
  if [[ -f "$here/installer/open" && -f "$here/packages.txt" ]]; then repo="$here"
  elif [[ ! -f "$repo/install.sh" ]]; then
    [[ ! -e "$repo" ]] || stop "$repo is there, but isn't Umbra. Move it away first."
    get git || stop "git could not be installed."
    say "Getting Umbra, for now without the wallpapers"
    # the wallpapers are most of it: they come while it installs, with everything else
    { git clone --quiet --filter=blob:none --no-checkout "$REPO_URL" "$repo.new" && git -C "$repo.new" sparse-checkout set --no-cone '/*' '!/wallpapers/' && git -C "$repo.new" checkout --quiet; } ||
      { rm -rf "$repo.new"; stop "Could not download $REPO_URL. Is there internet? For Wi-Fi: nmtui"; }
    mv "$repo.new" "$repo"
  elif [[ ! -f "$repo/installer/open" ]]; then git -C "$repo" pull --ff-only --quiet; fi
  [[ -f "$repo/installer/open" ]] || stop "$repo is from before this installer. Update it with: git -C $repo pull"

  [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || screen+=(cage)
  if ! get "${screen[@]}"; then why="its packages could not be installed"
  elif [[ ${#screen[@]} == 1 ]]; then
    say "Opening the installer"
    why="$("$repo/installer/open")" && exit 0
  else
    why="$("$repo/installer/open" kiosk)" && exit 0
  fi

  printf '\n  The window could not open: %s\n  So it goes on here in the terminal.\n' "${why:-no reason was given}"
  exec bash "$repo/install.sh"
}
main "$@"
exit
