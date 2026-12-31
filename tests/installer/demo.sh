#!/usr/bin/env bash
# The real installer on your screen, in the box: it only pretends to install. The password is "umbra".
# demo.sh --install: starts right after the password.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; box="$(mktemp -d)"; trap 'rm -rf "$box"' EXIT
[[ -n "${WAYLAND_DISPLAY:-}" ]] || { echo "This needs a Wayland desktop."; exit 1; }
socket="$WAYLAND_DISPLAY"; [[ "$socket" == /* ]] || socket="$XDG_RUNTIME_DIR/$socket"
"$here/box.sh" --new "$box"; echo umbra > "$box/fake/password"; echo 0.12 > "$box/fake/slow"; : > "$box/fake/sparse"
mkdir -p "$box/home/.config/niri"; echo mine > "$box/home/.config/niri/config.kdl"
start=""
if [[ "${1:-}" == --install ]]; then
  : > "$box/fake/nopass"
  start='sed -i "s|^    HoverHandler|    Timer { interval: 300; repeat: true; running: true; onTriggered: if (App.packages.length > 0 \&\& !App.planning) { stop(); App.install(true) } }\n&|" /mnt/umbra/installer/ui/Installer.qml;'
fi
UMBRA_BOX="--dev-bind /dev/dri /dev/dri --tmpfs /dev/shm --ro-bind $socket /run/user/1000/wayland-0 --setenv WAYLAND_DISPLAY wayland-0 --setenv QT_QPA_PLATFORM wayland" \
  "$here/box.sh" "$box" bash -c "$start exec /mnt/umbra/installer/open"
code=$?; [[ $code == 0 ]] || tail -5 "$box/home/.cache/umbra-installer/window.log"
exit $code
