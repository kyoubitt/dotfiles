#!/usr/bin/env bash
# Runs once when niri starts.

# password prompts for admin actions
/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 &

# wallpaper daemon, then the last wallpaper as soon as it answers
awww-daemon &
(
  for _ in {1..50}; do awww query > /dev/null 2>&1 && break; sleep 0.1; done
  wall="$(cat ~/.cache/awww/last-wallpaper 2> /dev/null)"
  [[ -f "$wall" ]] || wall="$HOME/Pictures/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg"
  awww img "$wall" -t fade --transition-duration 2 --transition-fps 30
) &

# bar, panels, popups, launcher, lock screen, power menu
"$(dirname "$(readlink -f "$0")")/shell.sh" start
