#!/usr/bin/env bash
# The real window with the real install.sh, in the box and on a screen nobody sees: window.sh [name]...
# Pictures land in $UMBRA_PICTURES when that is set. SIZE=1920x1080 for another size.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
command -v gamescope > /dev/null || { echo "gamescope is not installed, skipped"; exit 0; }
[[ $# -gt 0 ]] || set -- $(grep -oE '^    [a-z]+: \[' "$here/window/play.js" | tr -d ' :[')
size="${SIZE:-1280x768}"
renice -n 19 $$ > /dev/null # one window at a time and last in line: more at once has brought a laptop down
one() {
  local box="$work/$1"; "$here/box.sh" --new "$box"; echo "${SLOW:-0.012}" > "$box/fake/slow"; : > "$box/fake/sparse"
  mkdir -p "$box/home/.config/niri" "$box/home/.config/fish"; echo mine > "$box/home/.config/niri/config.kdl"
  # the app as it is, plus the hand
  # shellcheck disable=SC2016
  UMBRA_BOX="--dev-bind /dev/dri /dev/dri --tmpfs /dev/shm --setenv UMBRA_PLAY $1 --setenv QT_QPA_PLATFORM xcb --setenv QT_FORCE_STDERR_LOGGING 1" timeout 170 "$here/box.sh" "$box" bash -c '
    cp /mnt/umbra/tests/installer/window/* /mnt/umbra/installer/ui/
    sed -i "s|^    HoverHandler|    Hand { win: win }\n&|" /mnt/umbra/installer/ui/Installer.qml
    sed -i "s|width: 1280; height: 768;|width: $1; height: $2;|" /mnt/umbra/installer/ui/Installer.qml
    mkdir -p /tmp/.X11-unix; gamescope --backend headless -W "$1" -H "$2" -w "$1" -h "$2" -- /mnt/umbra/installer/open > /mnt/fake/open 2>&1
    cat ~/.cache/umbra-installer/window.log >> /mnt/fake/open' _ "${size%x*}" "${size#*x}" > "$box/fake/box" 2>&1
  ! grep -aq "has crashed" "$box/fake/open" || echo "it crashed" >> "$box/fake/wrong"
  if [[ "$(cat "$box/fake/result" 2> /dev/null)" == ok && ! -e "$box/fake/wrong" ]]; then echo "ok $1"; else echo "WRONG $1: $(cat "$box/fake/result" "$box/fake/wrong" 2> /dev/null)"; touch "$work/bad"; tail -5 "$box/fake/box"; fi
  grep -aE 'WARN|ERROR|\.qml' "$box/fake/open" | grep -vE 'QStandardPaths|dbus|Vulkan|gamescope|built against|Launching config|Mipmap' | sort | uniq -c | sort -rn | head -12
  if [[ -n "${UMBRA_KEEP:-}" ]]; then mkdir -p "$UMBRA_KEEP"; rm -rf "${UMBRA_KEEP:?}/$1"; cp -r "$box" "$UMBRA_KEEP/$1"; fi
  if [[ -n "${UMBRA_PICTURES:-}" ]]; then mkdir -p "$UMBRA_PICTURES"; for f in "$box"/fake/*.png; do [[ ! -e "$f" ]] || cp "$f" "$UMBRA_PICTURES/$1-$(basename "$f")"; done; fi
}
for name in "$@"; do while [[ $(jobs -rp | wc -l) -ge 1 ]]; do wait -n; done; one "$name" > "$work/$name.out" 2>&1 & done; wait
for name in "$@"; do cat "$work/$name.out"; done
[[ ! -e "$work/bad" ]]
