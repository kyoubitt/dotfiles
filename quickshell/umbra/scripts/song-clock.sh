#!/usr/bin/env bash
# song-clock.sh PLAYER: says once where a playing song is, exactly: "microseconds  milliseconds since 1970".
# With "now" it says at once what the player says. A player that only tells whole seconds is watched until the second changes; at that moment it is exact.
ask() { set -- $(busctl --user --timeout=1 get-property "$1" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player Position 2>/dev/null); pos=${2:-}; now=${EPOCHREALTIME/[.,]/}; }
ask "$1"; [[ $pos ]] || exit 1
first=$pos
if [[ ${2:-} != now ]] && (( pos % 1000000 == 0 )); then
    for ((i = 0; i < 120; i++)); do
        ask "$1"; [[ $pos ]] || exit 1
        (( pos != first )) && break
        sleep 0.008
    done
    (( pos == first )) && exit 1        # it stands still
fi
echo "$pos $((now / 1000))"
