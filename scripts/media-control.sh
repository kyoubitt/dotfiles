#!/bin/bash

set -euo pipefail

readonly VOLUME_STEP=0.05
readonly BRIGHTNESS_STEP=5
readonly MAX_VOLUME=1.0
readonly NOTIFICATION_TIMEOUT=1000
readonly SHOW_TEXT=false

parse_volume() {
  local vol=${1#* } muted=${1##* }
  vol=${vol%% *}
  echo "$((${vol%%.*} * 100 + ${vol#*.}))" "$muted"
}

notify() {
  # The shell's OSD pill (modules/bars/Osd.qml) replaces the banners. It hears volume and mic
  # changes from PipeWire; brightness is changed outside the shell, so tell it directly.
  [[ "$1" == "Brightness" ]] && { "$HOME/.config/scripts/umbra" ipc osd display brightness "$3" >/dev/null 2>&1 & }
  return 0
  local body=""
  [[ "$SHOW_TEXT" == true ]] && body="$4"
  notify-send --app-name="$1" --expire-time="$NOTIFICATION_TIMEOUT" --transient \
    --hint="string:x-canonical-private-synchronous:$2" \
    --hint="string:x-dunst-stack-tag:$2" \
    --hint="int:value:$3" "$body" &
}

# The shell moves the level itself, smoothly while a key is held (services/LevelKeys.qml). Without it: by hand, below.
glide() { [[ "$("$HOME/.config/scripts/umbra" ipc keys "$1" "$2" 2> /dev/null)" == ok ]]; }

volume_up() {
  glide volume 1 && return
  wpctl set-mute @DEFAULT_SINK@ 0
  local output=$(wpctl get-volume @DEFAULT_SINK@)
  read -r vol _ <<< "$(parse_volume "$output")"
  wpctl set-volume @DEFAULT_SINK@ "$(awk -v v="$vol" -v s="$VOLUME_STEP" -v m="$MAX_VOLUME" 'BEGIN {r=v/100+s; print (r>m)?m:r}')"
  output=$(wpctl get-volume @DEFAULT_SINK@)
  read -r vol _ <<< "$(parse_volume "$output")"
  notify "Volume" "volume" "$vol" "${vol}%"
}

volume_down() {
  glide volume -1 && return
  wpctl set-volume @DEFAULT_SINK@ "${VOLUME_STEP}-"
  local output=$(wpctl get-volume @DEFAULT_SINK@)
  read -r vol _ <<< "$(parse_volume "$output")"
  notify "Volume" "volume" "$vol" "${vol}%"
}

volume_mute() {
  wpctl set-mute @DEFAULT_SINK@ toggle
  local output=$(wpctl get-volume @DEFAULT_SINK@)
  read -r vol muted <<< "$(parse_volume "$output")"
  [[ "$muted" == "[MUTED]" ]] && notify "Volume Mute" "volume" 0 "Muted" || notify "Volume" "volume" "$vol" "${vol}%"
}

mic_mute() {
  wpctl set-mute @DEFAULT_SOURCE@ toggle
  [[ "$(wpctl get-volume @DEFAULT_SOURCE@)" == *"[MUTED]"* ]] && notify "Microphone" "microphone" 0 "Muted" || notify "Microphone" "microphone" 100 "Unmuted"
}

brightness_up() {
  glide brightness 1 && return
  local max=$(brightnessctl max)
  brightnessctl -q set "${BRIGHTNESS_STEP}%+"
  notify "Brightness" "brightness" "$(($(brightnessctl get) * 100 / max))" ""
}

brightness_down() {
  glide brightness -1 && return
  local max=$(brightnessctl max)
  brightnessctl -q set "${BRIGHTNESS_STEP}%-"
  notify "Brightness" "brightness" "$(($(brightnessctl get) * 100 / max))" ""
}

music_notify() {
  local meta=$(playerctl metadata --format '{{title}}|{{artist}}' 2> /dev/null) || return
  exec notify-send --app-name="Music Player" --expire-time="$NOTIFICATION_TIMEOUT" \
    --transient --hint="string:x-dunst-stack-tag:music_notif" "${meta%%|*}" "${meta#*|}"
}

next_track() { playerctl next && sleep 0.5 && music_notify; }
prev_track() { playerctl previous && sleep 0.5 && music_notify; }
play_pause() { playerctl play-pause && sleep 0.5 && music_notify; }

case "${1:-}" in
  volume_up | volume_down | volume_mute | mic_mute | brightness_up | brightness_down | next_track | prev_track | play_pause) "$1" ;;
  *)
    echo "Usage: $0 {volume_up|volume_down|volume_mute|mic_mute|brightness_up|brightness_down|next_track|prev_track|play_pause}" >&2
    exit 1
    ;;
esac

