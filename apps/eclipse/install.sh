#!/bin/bash
# Builds Eclipse and puts it in ~/.local: the program, its launcher entry, its icon and "show in folder" for other apps.
# Doesn't change which file manager opens folders. To make it Eclipse: xdg-mime default eclipse.desktop inode/directory
set -eu; cd "$(dirname "$0")"
[ "$(id -u)" != 0 ] || { echo "Run this as yourself, not as root."; exit 1; }
cargo build --release
built=${CARGO_TARGET_DIR:-target}/release/eclipse
share=${XDG_DATA_HOME:-$HOME/.local/share}; bin=$HOME/.local/bin
mkdir -p "$bin" "$share"/{applications,dbus-1/services,icons/hicolor/scalable/apps}
# Beside the old one and then renamed, so a running Eclipse isn't disturbed
install -m755 "$built" "$bin/.eclipse-new"; mv -f "$bin/.eclipse-new" "$bin/eclipse"
# quotes only for a path that needs them: xdg-open can't read them and opens the browser instead
exe="$bin/eclipse"; [[ "$exe" != *[[:space:]]* ]] || exe="\"$exe\""
sed "s|^Exec=eclipse|Exec=$exe|" assets/eclipse.desktop > "$share/applications/eclipse.desktop"
# Not called just "eclipse": icon themes have one of that name, for the programming tool
install -m644 assets/eclipse.svg "$share/icons/hicolor/scalable/apps/umbra-eclipse.svg"
service=$share/dbus-1/services/org.freedesktop.FileManager1.service
if [ ! -e "$service" ] || grep -q '/eclipse"\? ' "$service"; then
  printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec="%s/eclipse" --portal\n' "$bin" > "$service"
else echo "Another file manager handles \"show in folder\"; left alone: $service"; fi
# The file dialog other apps ask for; it is only used once a portals.conf names it, see README.md
mkdir -p "$share/xdg-desktop-portal/portals"
install -m644 assets/eclipse.portal "$share/xdg-desktop-portal/portals/eclipse.portal"
sed "s|@out@/bin|$bin|" assets/org.freedesktop.impl.portal.desktop.eclipse.service > "$share/dbus-1/services/org.freedesktop.impl.portal.desktop.eclipse.service"
update-desktop-database "$share/applications" 2>/dev/null || true
echo "Eclipse is installed. Start it from the launcher, or with: eclipse"
