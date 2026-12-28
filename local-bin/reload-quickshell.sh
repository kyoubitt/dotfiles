#!/usr/bin/env bash
# Restarts the shell, and says so if it doesn't come back. Same as: umbra restart
log="$HOME/.cache/quickshell-umbra.log"
"$HOME/.config/niri/scripts/shell.sh" restart
for _ in {1..60}; do
  grep -qs 'Configuration Loaded' "$log" && exit 0
  grep -qs 'Failed to load' "$log" && break
  sleep 0.25
done
echo "The shell did not start, see $log" >&2
exit 1
