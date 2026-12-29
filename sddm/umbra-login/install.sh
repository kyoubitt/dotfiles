#!/usr/bin/env bash
# Installs the umbra-login SDDM theme and makes it the login screen (needs sudo once): install.sh [wallpaper]
# Also gives SDDM your account picture, the one the lock screen shows (Config account.avatar).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dest=/usr/share/sddm/themes/umbra-login me="$USER" group="$(id -gn)"
keep="$(mktemp)"; trap 'rm -f "$keep"' EXIT
cat "$dest/theme.conf" > "$keep" 2> /dev/null || true          # the colours of your wallpaper, if it was here before
[[ -s "$keep" ]] || cp "$here/theme.conf" "$keep"
sudo rm -rf "$dest"; sudo mkdir -p "$dest"
sudo cp -r "$here"/{*.qml,metadata.desktop,shaders} "$dest"/
# theme.conf and the picture belong to you, so scripts/theme-sync.sh can follow the wallpaper
sudo install -m 644 -o "$me" -g "$group" "$keep" "$dest/theme.conf"
sudo install -d -m 755 -o "$me" -g "$group" /var/cache/sddm-wallust
background="${1:-}"; [[ -f "$background" ]] || background="$here/../../wallpapers/Colours/Pink/blue-ridge-red-sun.png"
install -m 644 "$background" /var/cache/sddm-wallust/background.jpg
sudo mkdir -p /etc/sddm.conf.d
printf '[Theme]\nCurrent=umbra-login\n' | sudo tee /etc/sddm.conf.d/theme.conf > /dev/null
# /etc/sddm.conf is read last, so a Current= there would win
if [[ -f /etc/sddm.conf ]]; then sudo sed -i 's/^Current=.*/Current=umbra-login/' /etc/sddm.conf; fi

avatar="$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.config/umbra-shell/config.json'))).get('account',{}).get('avatar',''))" 2> /dev/null || true)"
if [[ -n "$avatar" && -f "$avatar" ]]; then
  icon="/var/lib/AccountsService/icons/$me" f="/var/lib/AccountsService/users/$me"
  sudo mkdir -p "${icon%/*}" "${f%/*}"; sudo install -m 644 "$avatar" "$icon"
  sudo test -f "$f" || sudo tee "$f" > /dev/null < /dev/null
  sudo grep -q '^\[User\]' "$f" || echo '[User]' | sudo tee -a "$f" > /dev/null
  sudo sed -i -e '/^Icon=/d' -e "/^\[User\]/a Icon=$icon" "$f"
  echo "account picture installed"
fi
echo "umbra-login is set. Preview any time: sddm-greeter-qt6 --test-mode --theme $dest"
