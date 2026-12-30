#!/usr/bin/env bash
# LibreWolf, Firefox and Zen in Umbra's look: browser.sh [picture]. Copies browser/*.css into their profiles (they do not follow links for the
# new tab page) and puts the picture behind that page. A profile with a look of its own stays as it is. Runs with every wallpaper; the browser shows it the next
# time it starts. It only reads these files when it is told to, which is the one line in user.js.
set -u
picture="${1:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../browser" && pwd)" || exit 0
small=""
trap '[[ -z "$small" ]] || rm -f "$small"' EXIT
config="${XDG_CONFIG_HOME:-$HOME/.config}"
for list in "$config"/{librewolf/librewolf,mozilla/firefox,zen}/profiles.ini "$HOME"/{.librewolf,.mozilla/firefox,.zen}/profiles.ini; do
  [[ -f "$list" ]] || continue
  while IFS= read -r path; do
    profile="$path"; [[ "$path" == /* ]] || profile="$(dirname "$list")/$path"
    [[ -f "$profile/prefs.js" ]] || continue      # never used
    chrome="$profile/chrome"
    [[ -e "$chrome/umbra-colours.css" || ! ( -e "$chrome/userChrome.css" || -e "$chrome/userContent.css" ) ]] || continue
    mkdir -p "$chrome"
    cp "$here"/*.css "$chrome/"
    [[ "$list" != */zen/* && "$list" != */.zen/* ]] || cp "$here/zen/userChrome.css" "$chrome/"
    if [[ -f "$HOME/.cache/wallust/browser.css" ]]; then cp "$HOME/.cache/wallust/browser.css" "$chrome/umbra-colours.css"; else : > "$chrome/umbra-colours.css"; fi
    pref='user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
    grep -qsxF "$pref" "$profile/user.js" || printf '%s\n' "$pref" >> "$profile/user.js"
    [[ -f "$picture" ]] || continue
    if [[ -z "$small" ]]; then
      small="$(mktemp --suffix=.jpg)"
      magick "${picture}[0]" -resize '2560x1600>' -quality 90 "$small" 2> /dev/null || exit 0
    fi
    cp "$small" "$chrome/wallpaper.jpg"
  done < <(sed -n 's/^Path=//p' "$list")
done
