#!/usr/bin/env bash
# box.sh <folder> <command>...: runs a command where it can't change this computer. The system is read-only, home is
# <folder>/home, there is no network and no session, and sudo, pacman and the like are replaced by `stub`.
# box.sh --new <folder>: a fresh one. What the stubs pretend is in <folder>/fake.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${UMBRA_REPO:-$(cd "$here/../.." && pwd)}"
STUBS=(sudo pacman yay makepkg systemctl chsh git cargo curl faillock df gsettings fc-cache niri rustup xdg-mime qmake6 make getent readlink update-desktop-database fish zsh fprintd-enroll)
DANGER=(sudo su pkexec run0 pacman yay paru makepkg systemctl chsh usermod) # not even by their full path

if [[ "${1:-}" == --new ]]; then
  mkdir -p "$2"/{home,fake,bin}
  : > "$2/fake/calls"; echo right-password > "$2/fake/password"; echo /bin/bash > "$2/fake/shell"
  printf '%s\n' git base-devel jq python > "$2/fake/installed"
  awk '/^\[/ {next} NF && !/^#/ {print $1}' "$repo/packages.txt" | grep -vxE 'wallust|python-materialyoucolor|ttf-material-symbols-variable-git|maplemono-nf-cn|ttf-roboto-flex|ttf-gabarito-git|ttf-google-sans-flex-variable' > "$2/fake/repo"
  exit 0
fi
box="$(cd "$1" && pwd)"; shift
put=()
for name in "${STUBS[@]}"; do ln -sfn /mnt/stub "$box/bin/$name"; done
for name in "${DANGER[@]}"; do if [[ -e /usr/bin/$name ]]; then put+=(--ro-bind "$here/stub" "$(readlink -f "/usr/bin/$name")"); fi; done
run=(bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --tmpfs /home --tmpfs /root --tmpfs /var --dir /var/cache/sddm-wallust
  --bind "$box/home" /home/test --tmpfs /mnt --bind "$box/fake" /mnt/fake --overlay-src "$repo" --tmp-overlay /mnt/umbra --ro-bind "$here/stub" /mnt/stub --ro-bind "$box/bin" /mnt/bin
  --ro-bind "$here/stub" /mnt/umbra/quickshell/umbra/scripts/colors/switchwall.sh "${put[@]}"
  --perms 700 --dir /run/user/1000 --unshare-all --die-with-parent --clearenv
  --setenv HOME /home/test --setenv USER test --setenv LANG C.UTF-8 --setenv TERM dumb --setenv USB_DEVICES /mnt/none --setenv XDG_RUNTIME_DIR /run/user/1000 --setenv PATH /mnt/bin:/usr/bin --chdir /home/test)
# nothing runs before this: a real one found first means nothing runs at all
"${run[@]}" bash -c 'for p in "$@"; do f="$(type -P "$p")" && head -c 60 "$f" | grep -q UMBRA-STUB || { echo "$p is the real one, not running anything" >&2; exit 1; }; done' _ sudo pacman yay makepkg systemctl chsh git cargo || exit 99
exec "${run[@]}" ${UMBRA_BOX:-} "$@"
