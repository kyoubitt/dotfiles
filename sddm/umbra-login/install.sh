#!/usr/bin/env bash
# Installs the umbra-login SDDM theme and makes it the login screen (needs sudo once).
# Also gives SDDM your account picture, the one the lock screen shows (Config account.avatar).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dest=/usr/share/sddm/themes/umbra-login
# the colours of your wallpaper, if it was here before
keep="$(mktemp)"; trap 'rm -f "$keep"' EXIT
cat "$dest/theme.conf" > "$keep" 2>/dev/null || true
sudo rm -rf "$dest"
sudo mkdir -p "$dest"
sudo cp -r "$here"/Main.qml "$here"/GlassPane.qml "$here"/GlassText.qml "$here"/Eclipse.qml "$here"/metadata.desktop "$here"/theme.conf "$here"/shaders "$dest"/
if [[ -s "$keep" ]]; then sudo cp "$keep" "$dest/theme.conf"; sudo chmod 644 "$dest/theme.conf"; fi
# theme.conf belongs to you so scripts/theme-sync.sh can recolour it on every wallpaper change
sudo chown "$USER:$(id -gn)" "$dest/theme.conf"
# The login picture. Yours to write, so scripts/theme-sync.sh can replace it when login.followWallpaper is on.
sudo install -d -m 755 -o "$USER" -g "$(id -gn)" /var/cache/sddm-wallust
background="${1:-$here/../../wallpapers/Colours/Pink/blue-ridge-red-sun.png}"
[[ -f "$background" ]] || background="$here/../../wallpapers/Colours/Pink/blue-ridge-red-sun.png"
install -m 644 "$background" /var/cache/sddm-wallust/background.jpg
sudo mkdir -p /etc/sddm.conf.d
printf '[Theme]\nCurrent=umbra-login\n' | sudo tee /etc/sddm.conf.d/theme.conf >/dev/null
# /etc/sddm.conf is read last, so a Current= there wins over the drop-in: point it at this theme too
if [[ -f /etc/sddm.conf ]] && sudo grep -q '^Current=' /etc/sddm.conf; then
  sudo sed -i 's/^Current=.*/Current=umbra-login/' /etc/sddm.conf
fi

avatar="$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.config/umbra-shell/config.json'))).get('account',{}).get('avatar',''))" 2>/dev/null || true)"
if [[ -n "$avatar" && -f "$avatar" ]]; then
  sudo mkdir -p /var/lib/AccountsService/icons /var/lib/AccountsService/users
  sudo install -m 644 "$avatar" "/var/lib/AccountsService/icons/$USER"
  f="/var/lib/AccountsService/users/$USER"
  if sudo test -f "$f"; then
    sudo sed -i '/^Icon=/d' "$f"
    if sudo grep -q '^\[User\]' "$f"; then sudo sed -i "/^\[User\]/a Icon=/var/lib/AccountsService/icons/$USER" "$f"
    else printf '[User]\nIcon=/var/lib/AccountsService/icons/%s\n' "$USER" | sudo tee -a "$f" >/dev/null; fi
  else
    printf '[User]\nIcon=/var/lib/AccountsService/icons/%s\n' "$USER" | sudo tee "$f" >/dev/null
  fi
  echo "account picture installed"
fi
echo "umbra-login is set. Preview any time: sddm-greeter-qt6 --test-mode --theme $dest"
