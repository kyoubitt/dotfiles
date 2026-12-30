#!/usr/bin/env bash
# LibreWolf, Firefox and Zen in Umbra's look: browser.sh [picture]. Copies browser/*.css into their profiles (they do not follow links for the
# new tab page) and puts the picture, far out of focus, behind that page. A profile with a look of its own stays as it is. Runs with every wallpaper; the browser shows it the next
# time it starts. It only reads these files when user.js tells it to.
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
    prefs=('user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);')
    if [[ "$list" == */zen/* || "$list" == */.zen/* ]]; then
      cp "$here/zen/userChrome.css" "$chrome/"
      prefs+=('user_pref("zen.urlbar.replace-newtab", false);')      # a new tab is a page with a search bar, not only a box that goes away
      prefs+=('user_pref("browser.newtabpage.activity-stream.feeds.topsites", true);' 'user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);' 'user_pref("browser.newtabpage.activity-stream.default.sites", "");')      # under it your own sites, no paid ones
    fi
    if [[ -f "$HOME/.cache/wallust/browser.css" ]]; then cp "$HOME/.cache/wallust/browser.css" "$chrome/umbra-colours.css"; else : > "$chrome/umbra-colours.css"; fi
    for pref in "${prefs[@]}"; do grep -qsxF "$pref" "$profile/user.js" || printf '%s\n' "$pref" >> "$profile/user.js"; done
    [[ -f "$picture" ]] || continue
    if [[ -z "$small" ]]; then
      small="$(mktemp --suffix=.jpg)"
      magick "${picture}[0]" -resize '480x300^' -blur 0x34 -resize 400% -quality 88 "$small" 2> /dev/null || exit 0
    fi
    cp "$small" "$chrome/wallpaper.jpg"
  done < <(sed -n 's/^Path=//p' "$list")
done
