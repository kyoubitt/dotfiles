#!/bin/bash
# BAT0 on most laptops, BAT1 on some
bat="$(ls -d /sys/class/power_supply/BAT* 2> /dev/null | head -n 1)"
[[ -n "$bat" ]] || exit 0
notified_20=0
notified_10=0
notified_5=0

while true; do
  battery_status=$(cat "$bat/status" 2>/dev/null)
  battery_level=$(cat "$bat/capacity" 2>/dev/null)

  if [ "$battery_status" = "Discharging" ]; then
    if [ "$battery_level" -eq 20 ] && [ "$notified_20" -eq 0 ]; then
      notify-send -u critical "Battery 20%" "Connect charger"
      notified_20=1
    fi

    if [ "$battery_level" -eq 10 ] && [ "$notified_10" -eq 0 ]; then
      notify-send -u critical "Battery 10%" "Connect charger now"
      notified_10=1
    fi

    if [ "$battery_level" -eq 5 ] && [ "$notified_5" -eq 0 ]; then
      notify-send -u critical "Battery 5%" "System will shutdown"
      notified_5=1
    fi
  fi

  if [ "$battery_status" = "Charging" ] || [ "$battery_level" -gt 21 ]; then
    notified_20=0
    notified_10=0
    notified_5=0
  fi

  sleep 60
done
