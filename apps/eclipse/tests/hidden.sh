#!/bin/bash
# Runs a command in a Niri session without a screen: nothing shows up on your desktop, and it has its own
# home, settings and message bus. Needs cage and wlr-randr (from PATH, or a folder in FM_CAGE_ROOT).
#   tests/hidden.sh <folder for home and logs> <command...>
set -eu
here=$(cd "$(dirname "$0")" && pwd); work=$(realpath "$1"); shift
case $work in /tmp/*) ;; *) echo "The test folder has to be under /tmp, not $work"; exit 1;; esac
mkdir -p "$work"/{home/.config,home/.cache,rt,outer}; chmod 700 "$work"/{rt,outer}
root=${FM_CAGE_ROOT:-$HOME/.cache/umbra-work/t/cg/root}; cage=$(command -v cage || echo "$root/usr/bin/cage"); randr=$(command -v wlr-randr || echo "$root/usr/bin/wlr-randr")
[ -x "$cage" ] || { echo "cage is missing: sudo pacman -S --needed cage wlr-randr"; exit 1; }
# Under names of its own, so that cleaning up after some other test session doesn't end this one.
ln -sf "$cage" "$work/screen"; ln -sf "$randr" "$work/size"; cage=$work/screen randr=$work/size
printf '%q ' "$@" > "$work/run"
cat > "$work/inner" <<I
bash "$work/run"; echo \$? > "$work/code"
niri msg action quit --skip-confirmation
I
rm -f "$work/code"
env -u DISPLAY -u WAYLAND_DISPLAY -u NIRI_SOCKET -u DBUS_SESSION_BUS_ADDRESS -u XDG_CONFIG_HOME -u XDG_CACHE_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME \
  XDG_RUNTIME_DIR="$work/outer" LD_LIBRARY_PATH="$root/usr/lib" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 PULSE_SERVER=/nonexistent PIPEWIRE_RUNTIME_DIR=/nonexistent \
  timeout "${LIMIT:-55}" "$cage" -d -- bash -c "
    '$randr' --output HEADLESS-1 --custom-mode ${SIZE:-1920x1080}@60
    unset LD_LIBRARY_PATH; export WAYLAND_DISPLAY='$work/outer/'\$WAYLAND_DISPLAY XDG_RUNTIME_DIR='$work/rt' HOME='$work/home'
    exec dbus-run-session -- niri -c '$here/niri.kdl' -- bash '$work/inner'" > "$work/log" 2>&1 || true
[ -f "$work/code" ] || { echo "The hidden session didn't get to the end:"; tail -20 "$work/log"; exit 1; }
exit "$(cat "$work/code")"
