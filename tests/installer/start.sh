#!/usr/bin/env bash
# setup.sh in the box: a window, a text console, no window possible, no repo yet, and an old package list
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT; bad=0
box() { # box <name> <what to pretend> <command>: what it said, then the calls
  "$here/box.sh" --new "$work/$1"; : > "$work/$1/fake/nopass"; (cd "$work/$1" && eval "$2")
  timeout 60 "$here/box.sh" "$work/$1" bash -c "PATH=/home/test/fakes:\$PATH; $3" > "$work/$1.out" 2>&1 < /dev/null; echo "exit $?" >> "$work/$1.out"; cat "$work/$1/fake/calls" >> "$work/$1.out"
}
has() { grep -qF -- "$2" "$work/$1.out" || { echo "start: $1 has no \"$2\""; tail -20 "$work/$1.out"; bad=1; }; }
hasnt() { ! grep -qF -- "$2" "$work/$1.out" || { echo "start: $1 has \"$2\""; tail -20 "$work/$1.out"; bad=1; }; }
# a window that opens, or doesn't
opens='mkdir home/fakes; printf "#!/bin/bash\necho quickshell \$* >> /mnt/fake/calls\necho ready > \$UMBRA_READY; sleep 0.3\n" > home/fakes/quickshell; printf "#!/bin/bash\necho cage \$* >> /mnt/fake/calls\nshift 2; exec \"\$@\"\n" > home/fakes/cage; chmod +x home/fakes/*'
fails="$opens"'; printf "#!/bin/bash\necho \"[ERROR] no graphics card found\"; exit 1\n" > home/fakes/cage'
box desktop "$opens" 'WAYLAND_DISPLAY=x /mnt/umbra/setup.sh' &
box console "$opens" '/mnt/umbra/setup.sh' &
box fallback "$fails" '/mnt/umbra/setup.sh' &
box there "$opens; printf 'quickshell\n' >> fake/installed" 'DISPLAY=:9 /mnt/umbra/setup.sh' &
box offline "$opens; : > fake/offline" 'cp /mnt/umbra/setup.sh ~; bash ~/setup.sh' &
wait
has desktop "exit 0"; has desktop "sudo pacman -S --needed --noconfirm quickshell"; has desktop "quickshell -p"; hasnt desktop cage; hasnt desktop "-Syu"
has console "sudo pacman -S --needed --noconfirm quickshell cage"; has console "cage -s -- quickshell -p"; has console "exit 0"
has fallback "could not open: [ERROR] no graphics card found"; has fallback "Umbra is installed"
has there "exit 0"; hasnt there "sudo"
has offline "Is there internet?"; has offline "exit 1"

# without the repo, with the real git and this repo as the server: everything but the wallpapers, and those later
git clone -q --bare --no-local --single-branch "$here/../.." "$work/server" 2> /dev/null || git clone -q --bare "$here/../.." "$work/server"
git -C "$work/server" config uploadpack.allowFilter true; git -C "$work/server" config uploadpack.allowAnySHA1InWant true
( export HOME="$work/new"; mkdir -p "$HOME"; repo="$HOME/.dotfiles-umbra"
  git clone --quiet --filter=blob:none --no-checkout "file://$work/server" "$repo" && git -C "$repo" sparse-checkout set --no-cone '/*' '!/wallpapers/' && git -C "$repo" checkout --quiet
  [[ -f "$repo/install.sh" && ! -e "$repo/wallpapers" ]] || { echo "start: the clone without wallpapers is wrong"; exit 1; }
  echo "start: $(du -sm "$repo" | cut -f1) MB without the wallpapers, $(du -sm "$repo/.git" | cut -f1) of it downloaded"
  [[ "$(git -C "$repo" config --get core.sparseCheckout)" == true ]] && git -C "$repo" sparse-checkout disable 2> /dev/null && [[ "$(find "$repo/wallpapers" -type f | wc -l)" -gt 200 && "$(git -C "$repo" config --get core.sparseCheckout)" != true ]] || { echo "start: the wallpapers don't come afterwards"; exit 1; }
) || bad=1
[[ $bad -eq 0 ]] && echo "ok start"
exit $bad
