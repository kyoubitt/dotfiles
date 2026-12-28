#!/bin/bash
# Mod+Q. Normally niri closes the focused window itself: nothing in between that can be busy or restarting.
# Only when "ask before closing" is on (closeConfirm.enabled) does the shell get asked, and niri steps in when the
# shell cannot be reached. One path or the other, never both, so a second window is never closed by accident.
conf="${XDG_CONFIG_HOME:-$HOME/.config}/umbra-shell/config.json"
if [[ "$(jq -r '.closeConfirm.enabled // false' "$conf" 2>/dev/null)" == true ]] \
    && timeout 1 "$HOME/.config/scripts/umbra" ipc closeConfirm trigger >/dev/null 2>&1; then
    exit 0
fi
exec niri msg action close-window
