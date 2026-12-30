#!/bin/sh
# What umbra-key (quickshell/plugin/key) does, for when it could not be built; install.sh puts this in its place. A key from niri
# goes to the shell through the FIFO it listens to; if it is not listening, through IPC. Usage: key.sh <switcher|screenshot> <word>
f="$XDG_RUNTIME_DIR/umbra-$1"
if [ -p "$f" ] && timeout 0.3 sh -c 'printf "%s\n" "$1" > "$2"' sh "$2" "$f"; then
    exit 0
fi
exec "$HOME/.config/scripts/umbra" ipc "$1" "$2"
