#!/usr/bin/env bash
# Umbra installer. Safe to run again at any time: it only does what is missing.
# What it installs is listed in packages.txt.
set -uo pipefail

VERSION="5.1"
REPO_URL="https://github.com/kyoubitt/dotfiles.git"
CONFIG="$HOME/.config"
STAMP="$(date +%Y%m%d_%H%M%S)"
BACKUP="$HOME/.config_backup_$STAMP"
LOG="$HOME/.cache/umbra-install-$STAMP.log"
LAST_WALLPAPER="$HOME/.local/state/umbra/last-wallpaper"

# Work from the checkout this script is in. Without one (curl | bash) the repo is cloned here:
REPO="$(cd "$(dirname "${BASH_SOURCE[0]:-/nowhere}")" 2> /dev/null && pwd)"
[[ -f "$REPO/quickshell/umbra/shell.qml" ]] || REPO="$HOME/.dotfiles-umbra"

# Linked into ~/.config. Single files where apps keep their own state next to them.
CONFIGS=(
  niri quickshell fish zsh fastfetch ghostty starship zathura wallust matugen scripts
  gtk-3.0/settings.ini gtk-3.0/gtk.css gtk-4.0/settings.ini gtk-4.0/gtk.css qt6ct/qt6ct.conf fontconfig/fonts.conf
)
# CachyOS's fork claims to be quickshell, conflicts with it, and can't run this shell.
FAKE_QUICKSHELL="noctalia-qs"

UPDATE=false ASSUME_YES=false
WANT_FISH=false WANT_SDDM=false WANT_THEMES=false ALL_THEMES=false
SKIP=()             # turned off in the app: optional packages, eclipse and login
WITHOUT="$HOME/.local/state/umbra/without" # remembered here, so an update does not bring them back
NOTES=()            # warnings, listed again at the end
SPINNER="" SUDO_LOOP=""
export GIT_TERMINAL_PROMPT=0 # a repo that isn't there is an error, not a question for a password

# ---------- on screen ----------

FANCY=false BOLD="" RED="" GREEN="" YELLOW="" ACCENT="" OFF=""
if [[ -t 1 && "${TERM:-dumb}" != dumb ]]; then
  FANCY=true BOLD=$'\e[1m' RED=$'\e[31m' GREEN=$'\e[32m' YELLOW=$'\e[33m' ACCENT=$'\e[35m' OFF=$'\e[0m'
fi
TURNING=(◐ ◓ ◑ ◒) DONE=✓ FAILED=✗
# the font of a bare console doesn't have those
[[ "${TERM:-}" != linux ]] || { TURNING=('|' / - "\\") DONE=+ FAILED=x; }

log() { printf '[%(%F %T)T] %s\n' -1 "$*" >> "$LOG"; }
line() { still; printf '  %s%s%s %s\n' "$1" "$2" "$OFF" "$3"; log "$2 $3"; } # line <colour> <sign> <text>

# busy <text>: what is going on now, with a moving sign until the next line
busy() {
  BUSY="$1"
  if ! $FANCY; then line "" · "$1"; return; fi
  still
  log "$1"
  (while kill -0 $$ 2> /dev/null; do
    for sign in "${TURNING[@]}"; do
      printf '\r\e[?7l  %s%s%s %s\e[K\e[?7h' "$ACCENT" "$sign" "$OFF" "$1" # ?7: cut off long text, don't wrap it
      sleep 0.15
    done
  done) &
  SPINNER=$!
}
still() {
  [[ -n "$SPINNER" ]] || return 0
  kill "$SPINNER" 2> /dev/null
  wait "$SPINNER" 2> /dev/null
  SPINNER=""
  printf '\r\e[K\e[?7h'
}

# step <text> <function>: ends with a tick, unless the function had something to warn about
step() {
  local warnings=${#NOTES[@]}
  busy "$1"
  "$2"
  still
  [[ ${#NOTES[@]} -gt $warnings ]] || line "$GREEN" "$DONE" "$1"
}
warn() { NOTES+=("$1"); line "$YELLOW" ! "$1"; ! $FANCY || busy "$BUSY"; }
die() {
  still
  printf '\n  %s%s %s%s\n  Fix that and run this again: it carries on where it stopped.\n  Log: %s\n' "$RED" "$FAILED" "$1" "$OFF" "$LOG" >&2
  log "FATAL: $1"
  exit 1
}

quiet() { log "\$ $*"; "$@" >> "$LOG" 2>&1 < /dev/null; }
try() { quiet "${@:2}" || { warn "$1"; return 1; }; } # try <warning if it fails> <command>
download() { quiet "$@" || { sleep 3; quiet "$@"; } || { sleep 6; quiet "$@"; }; }

# ask <question> <y or n>: that answer is used with --yes and without a terminal
ask() {
  local reply="" choice="y/N"
  [[ "$2" == n ]] || choice="Y/n"
  if ! $ASSUME_YES && { : < /dev/tty; } 2> /dev/null; then read -r -p "  $1 [$choice] " reply < /dev/tty; fi
  [[ "${reply:-$2}" == [Yy]* ]]
}

usage() {
  cat << EOF
Umbra installer $VERSION

  ./install.sh            install everything
  ./install.sh --update   repair or update: only what is missing, no questions
  ./install.sh --yes      install everything, take every default
  ./install.sh --themes   also get the extra GTK themes (Colloid Grey, Rose Pine, Osaka)
  ./install.sh --restore  put the configs back that you had before (--list only shows them)
  ./setup.sh              the same as an app, with a window

For the app (installer/README.md): --check, --plan [answers], --answers <file>

Your old configs are moved to ~/.config_backup_<date>, never deleted.
EOF
}

# ---------- before anything changes ----------

check_machine() {
  [[ $EUID -ne 0 ]] || die "Run this as your normal user, not as root. It asks for your password when needed."
  command -v pacman > /dev/null || die "This needs Arch Linux or something based on it (pacman is missing)."
  local free
  free="$(df -Pm "$HOME" | awk 'NR == 2 {print $4}')"
  [[ "$free" -ge 2000 ]] || die "Only $free MB free, at least 2000 MB is needed."

  echo "  Your password is needed for packages and the login screen."
  if ! sudo -v; then
    # three wrong passwords lock the account for ten minutes, and then the right one is refused as well
    [[ "$(LC_ALL=C faillock --user "$(id -un)" 2> /dev/null | grep -c ' V$')" -lt 3 ]] ||
      die "Your account is locked for a few minutes after too many wrong passwords. The right one is refused until then: wait ten minutes and run this again."
    die "sudo did not accept you."
  fi
  # sudo may be set to ask every time: keep the moving sign from drawing over that
  sudo -n true 2> /dev/null || FANCY=false
  (while kill -0 $$ 2> /dev/null; do sudo -n true; sleep 45; done) > /dev/null 2>&1 8>&- &
  SUDO_LOOP=$!
  [[ "$free" -ge 6000 ]] || NOTES+=("Only $free MB were free, building packages may run out of space")
}

questions() {
  LOGIN_MANAGER="$(basename "$(readlink /etc/systemd/system/display-manager.service)" .service)"
  if $UPDATE; then return; fi
  local shell
  shell="$(basename "$(getent passwd "$(id -un)" | cut -d: -f7)")"
  if [[ "$shell" != fish && "$shell" != zsh ]] && ask "Make fish your terminal shell? (now: $shell)" y; then WANT_FISH=true; fi
  if [[ -n "$LOGIN_MANAGER" && "$LOGIN_MANAGER" != sddm ]] && ask "Your login manager is $LOGIN_MANAGER. Switch to SDDM, which Umbra's login screen is for?" y; then WANT_SDDM=true; fi
  if $ALL_THEMES || ask "Also download the Colloid theme and icons for your apps? (a few minutes)" y; then WANT_THEMES=true; fi
}

# setup.sh leaves them out, so its window opens sooner
no_wallpapers() { [[ "$(git -C "$REPO" config --get core.sparseCheckout 2> /dev/null)" == true ]]; }

get_repo() {
  if [[ ! -f "$REPO/quickshell/umbra/shell.qml" ]]; then
    command -v git > /dev/null || quiet sudo pacman -S --needed --noconfirm git
    [[ ! -e "$REPO" ]] || mv "$REPO" "$REPO.backup.$STAMP"
    busy "Downloading Umbra (it includes the wallpapers)"
    download git clone --depth=1 "$REPO_URL" "$REPO" || die "Could not download $REPO_URL."
  else # git never writes over a file that was changed here, by you or by the colours: then it takes nothing, and that is said
    try "The newest Umbra could not be fetched, so this is still the old one. What is in the way: git -C $REPO pull" git -C "$REPO" pull --ff-only
  fi
  if no_wallpapers; then
    busy "Downloading the wallpapers"
    download git -C "$REPO" sparse-checkout disable || die "Could not download the wallpapers."
  fi
  [[ -f "$REPO/quickshell/umbra/shell.qml" && -f "$REPO/packages.txt" ]] ||
    die "$REPO is older than this installer. If you changed something there, commit it, then run git pull."
}

# ---------- packages ----------

# listed <part>: the names under [part] in packages.txt
listed() { awk -v part="[$1]" '/^\[/ {on = $1 == part; next} on && NF && !/^#/ {print $1}' "$REPO/packages.txt"; }

# by its own name: pacman also answers for another package that provides it
# without what was turned off in the app; and pulseaudio, where someone has it, does the same work and can't be there together with ours
wanted() { grep -vxF -f <(printf '%s\n' "${SKIP[@]:-/}"; ! has_package pulseaudio || echo pipewire-pulse); }
has_package() { [[ "$(pacman -Qq "$1" 2> /dev/null)" == "$1" ]]; }

missing_of() {
  pacman -T "$@" | grep -vx quickshell
  if [[ " $* " == *" quickshell "* ]] && ! has_package quickshell; then echo quickshell; fi
}

read_without() { [[ ! -f "$WITHOUT" ]] || read -ra SKIP < "$WITHOUT" || true; }

make_package() { quiet makepkg -si --noconfirm; }

get_yay() {
  yay --version > /dev/null 2>&1 && return
  busy "Installing yay, for the packages Arch doesn't have"
  quiet sudo pacman -S --needed --noconfirm yay && yay --version > /dev/null 2>&1 && return
  local build
  build="$(mktemp -d)"
  download git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$build/yay" && (cd "$build/yay" && make_package)
  rm -rf "$build"
  yay --version > /dev/null 2>&1
}

span() { :; } # span <from> <how much> <of>: which part of the step comes now, for the app

# install_all <package>...: together first (fast), then one by one, so a broken one can't stop the others. MISSING is what failed.
install_all() {
  local package from_arch from_aur
  mapfile -t MISSING < <(missing_of "$@")
  [[ ${#MISSING[@]} -gt 0 ]] || return 0
  mapfile -t from_arch < <(printf '%s\n' "${MISSING[@]}" | grep -Fxf <(pacman -Slq))
  mapfile -t from_aur < <(printf '%s\n' "${MISSING[@]}" | grep -vFxf <(pacman -Slq))

  local all=$((${#from_arch[@]} + 3 * ${#from_aur[@]})) i=0 # one that is built here takes about as long as three others
  if [[ ${#from_arch[@]} -gt 0 ]]; then
    span 0 ${#from_arch[@]} $all
    busy "Installing ${#from_arch[@]} packages"
    if ! quiet sudo pacman -S --needed --noconfirm "${from_arch[@]}"; then
      busy "That didn't go through in one go. Updating the system, then trying each one"
      try "System update failed, see the log" sudo pacman -Syu --noconfirm
      for package in "${from_arch[@]}"; do
        busy "Installing $package"
        quiet sudo pacman -S --needed --noconfirm "$package" || from_aur+=("$package")
      done
    fi
  fi

  if [[ ${#from_aur[@]} -gt 0 ]] && ! get_yay; then
    warn "yay could not be installed, so these are skipped: ${from_aur[*]}"
    from_aur=()
  fi
  for package in "${from_aur[@]}"; do
    span $((${#from_arch[@]} + 3 * i++)) 3 $all
    busy "Building $package"
    quiet yay -S --needed --noconfirm --ignore "$FAKE_QUICKSHELL" "$package"
  done
  mapfile -t MISSING < <(missing_of "${MISSING[@]}")
}

update_system() { download sudo pacman -Syu --noconfirm || warn "System update failed, continuing with what is there"; }

required_packages() {
  try "base-devel could not be installed, building packages may fail" sudo pacman -S --needed --noconfirm git base-devel
  # rustup without a toolchain breaks every Rust build. Never add rustup itself: it conflicts with rust.
  if command -v rustup > /dev/null && ! rustup default > /dev/null 2>&1; then
    try "Could not set up Rust, some apps may not build" rustup default stable
  fi
  if has_package "$FAKE_QUICKSHELL"; then
    quiet sudo pacman -Rdd --noconfirm "$FAKE_QUICKSHELL" || die "Could not remove $FAKE_QUICKSHELL, which is in the way of the real quickshell."
  fi
  install_all $(listed required)
  [[ ${#MISSING[@]} -eq 0 ]] || die "These are required and could not be installed: ${MISSING[*]}"
}

optional_packages() {
  local reader=""
  # The makers of the readers fprintd knows. Some also make touchpads: then a small package is installed for nothing.
  if grep -qsxE '04f3|05ba|06cb|08ff|10a5|138a|147e|1c7a|27c6|2808' "${USB_DEVICES:-/sys/bus/usb/devices}"/*/idVendor; then reader=fingerprint; fi
  install_all $(listed optional | wanted) $(listed "$reader")
  [[ ${#MISSING[@]} -eq 0 ]] || warn "Not installed (only what they are for is missing): ${MISSING[*]}"
}

# ---------- your files ----------

# what else --restore can put back, noted in the backup folder
note_system() { mkdir -p "$BACKUP" && printf 'shell=%s\nlogin=%s\n' "$(getent passwd "$(id -un)" | cut -d: -f7)" "${LOGIN_MANAGER:-}" > "$BACKUP/.before-umbra"; }

# link <file in the repo> <place>: whatever was there is moved to the backup folder
link() {
  local from="$1" to="$2" kept="$BACKUP/${2#"$HOME"/}"
  [[ -e "$from" ]] || return 0
  [[ "$(readlink "$to")" != "$from" ]] || return 0
  if [[ -e "$to" || -L "$to" ]]; then
    [[ -d "$BACKUP" ]] || note_system
    { mkdir -p "${kept%/*}" && mv -T "$to" "$kept"; } 2>> "$LOG" || { warn "Could not move $to out of the way"; return; }
  fi
  { mkdir -p "${to%/*}" && ln -s "$from" "$to"; } 2>> "$LOG" || warn "Could not link $to"
}

# links: every link that is made, as <file in the repo> <tab> <place>
links() {
  local item data="${XDG_DATA_HOME:-$HOME/.local/share}"
  for item in "${CONFIGS[@]}"; do printf '%s\t%s\n' "$REPO/$item" "$CONFIG/$item"; done
  for item in "$REPO"/local-bin/*; do printf '%s\t%s\n' "$item" "$HOME/.local/bin/${item##*/}"; done
  printf '%s\t%s\n' "$REPO/systemd/user/low-battery-notify.service" "$CONFIG/systemd/user/low-battery-notify.service" \
    "$REPO/wallpapers" "$HOME/Pictures/Wallpapers" \
    "$REPO/cursors/Future-cursors-Black" "$data/icons/Future-cursors-Black" \
    "$REPO/fonts/sumi-maple" "$data/fonts/sumi-maple" # the pointer and the letters
}

link_configs() {
  local from to
  while IFS=$'\t' read -r from to; do link "$from" "$to"; done < <(links)
  local data="${XDG_DATA_HOME:-$HOME/.local/share}"
  quiet fc-cache "$data/fonts"
  if command -v gsettings > /dev/null; then       # GTK apps ask here first
    quiet gsettings set org.gnome.desktop.interface cursor-theme Future-cursors-Black
    quiet gsettings set org.gnome.desktop.interface cursor-size 36
    quiet gsettings set org.gnome.desktop.interface font-name 'Sumi Maple 11'
    quiet gsettings set org.gnome.desktop.interface monospace-font-name 'Sumi Maple 11'
  fi
  # zsh reads ~/.zshrc: add one line to yours, or make one
  if command -v zsh > /dev/null && ! grep -qs 'zsh/config.zsh' "$HOME/.zshrc"; then
    printf '\n# Umbra\nsource "$HOME/.config/zsh/config.zsh"\n' >> "$HOME/.zshrc"
  fi
}

# The shell rewrites this file and it may hold API keys: a copy, not a link, in a folder only you can open.
settings() {
  local config="$CONFIG/umbra-shell/config.json"
  mkdir -p "$CONFIG/umbra-shell" && chmod 700 "$CONFIG/umbra-shell"
  if ! jq -e . "$config" > /dev/null 2>&1; then
    [[ ! -s "$config" ]] || mv "$config" "$config.broken.$STAMP"
    jq --arg home "$HOME" '.background.wallpaperPath = $home + "/Pictures/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg"' \
      "$REPO/umbra-shell/config.json" > "$config" || die "Could not write $config."
  fi
  chmod 600 "$config"

  WALLPAPER="$(cat "$LAST_WALLPAPER" 2> /dev/null)"
  [[ -f "$WALLPAPER" ]] || WALLPAPER="$(jq -r '.background.wallpaperPath // ""' "$config")"
  [[ -f "$WALLPAPER" ]] || WALLPAPER="$HOME/Pictures/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg"
  mkdir -p "${LAST_WALLPAPER%/*}"
  echo "$WALLPAPER" > "$LAST_WALLPAPER"
}

login_screen() {
  try "The login screen was not installed. Try: $REPO/sddm/umbra-login/install.sh" bash "$REPO/sddm/umbra-login/install.sh" "$WALLPAPER" || return
  if [[ -z "$LOGIN_MANAGER" ]]; then try "Could not switch on the login screen: sudo systemctl enable sddm" sudo systemctl enable sddm
  elif [[ "$LOGIN_MANAGER" != sddm ]] && ! { $WANT_SDDM && quiet sudo systemctl enable --force sddm; }; then
    warn "Still using $LOGIN_MANAGER, so Umbra's login screen isn't shown (sudo systemctl enable --force sddm)"
  fi
}

# After the login screen: this colours it too.
colours() {
  quiet bash "$REPO/scripts/link-colours.sh" # btop and mpv: where their colours are
  quiet timeout 90 bash "$CONFIG/quickshell/umbra/scripts/colors/switchwall.sh" --mode dark --image "$WALLPAPER"
  local file state="$HOME/.local/state/quickshell/user"
  for file in "$HOME/.cache/wallust/colors.json" "$state/generated/colors.json" "$CONFIG/ghostty/colors"; do
    [[ -s "$file" ]] || { warn "Some colours were not made (${file##*/}). Pick a wallpaper with Super+W to try again."; return; }
  done
  # the welcome window is for a shell without settings
  [[ -e "$state/first_run.txt" ]] || echo "Set up by install.sh" > "$state/first_run.txt"
}

# Eclipse is in apps/eclipse and built here. A copy you put in yourself, newer than that, is left alone.
file_manager() {
  local source="$REPO/apps/eclipse" app="$HOME/.local/bin/eclipse" build="$HOME/.cache/eclipse-build" new=false
  local portals="$CONFIG/xdg-desktop-portal/niri-portals.conf" standard=/usr/share/xdg-desktop-portal/niri-portals.conf
  [[ -x "$app" ]] || new=true
  if $new || [[ -n "$(find "$source" -type f -newer "$app" -print -quit)" ]]; then
    try "Eclipse, the file manager, could not be built. Thunar still works" env CARGO_TARGET_DIR="$build" bash "$source/install.sh" || return
    rm -rf "$build"
  fi
  ln -sfn eclipse "$HOME/.local/bin/eclipse-files" # what the shell calls it
  $new || return 0
  # Only the first time, so a choice you make later stays
  quiet xdg-mime default eclipse.desktop inode/directory
  # Other apps choose files with it too. This file replaces the standard one, so that is copied first.
  if [[ ! -e "$portals" && -f "$standard" ]]; then
    mkdir -p "${portals%/*}"
    { cat "$standard"; echo 'org.freedesktop.impl.portal.FileChooser=eclipse;gnome;gtk;'; } > "$portals"
  fi
}

window_pictures() {
  try "The parts written in C++ could not be built. The shell works without them, a little slower" bash "$REPO/quickshell/plugin/build.sh" --if-needed
  # Alt+Tab and the screenshot keys go through this one
  local key="$HOME/.local/lib/umbra/umbra-key"
  [[ -x "$key" ]] || { mkdir -p "${key%/*}"; ln -sfn "$REPO/quickshell/umbra/scripts/key.sh" "$key"; }
}

# theme <name> <folder it makes> <git url> <folder with its install.sh> <arguments>...
theme() {
  [[ ! -d "$HOME/$2" ]] || return 0
  local build
  busy "Downloading $1"
  build="$(mktemp -d)"
  { download git clone --depth=1 "$3" "$build/theme" && (cd "$build/theme/$4" && quiet ./install.sh "${@:5}"); } || warn "$1 could not be installed"
  rm -rf "$build"
}

themes() {
  local colloid=https://github.com/vinceliuice/Colloid others=https://github.com/Fausto-Korpsvart
  mkdir -p "$HOME/.themes" "$HOME/.icons"
  theme "Colloid" .themes/Colloid-Dark $colloid-gtk-theme . --libadwaita --tweaks all rimless
  theme "Colloid icons" .icons/Colloid-Dark $colloid-icon-theme . -d "$HOME/.icons" --scheme all --bold
  $ALL_THEMES || return
  theme "Colloid Grey" .themes/Colloid-Grey-Dark $colloid-gtk-theme . --libadwaita --theme grey --tweaks black rimless
  theme "Rose Pine" .themes/Rosepine-Dark-Moon $others/Rose-Pine-GTK-Theme themes --libadwaita --tweaks moon macos
  theme "Osaka" .themes/Osaka-Dark-Solarized $others/Osaka-GTK-Theme themes --libadwaita --tweaks solarized macos
}

services() {
  # The first two need a graphical session: from a text console they start with the next login, also when the installer's window is up there.
  local now=()
  [[ -z "${WAYLAND_DISPLAY:-}" || -n "${UMBRA_KIOSK:-}" ]] || now=(--now)
  quiet systemctl --user daemon-reload
  try "The low battery warning could not be switched on" systemctl --user enable "${now[@]}" low-battery-notify.service
  try "Clipboard history could not be switched on" systemctl --user enable "${now[@]}" cliphist.service
  try "NetworkManager could not be switched on" sudo systemctl enable --now NetworkManager
  if has_package bluez; then try "Bluetooth could not be switched on" sudo systemctl enable --now bluetooth; fi
  if $WANT_FISH; then try "Could not make fish your shell" sudo chsh -s "$(command -v fish)" "$(id -un)"; fi
}

start_shell() {
  try "niri reports a problem in its config: run niri validate" niri validate
  [[ -n "${NIRI_SOCKET:-}" && -n "${WAYLAND_DISPLAY:-}" ]] || return
  local shell_log="$HOME/.cache/quickshell-umbra.log" _
  rm -f "$shell_log" # or the last one's log is read
  quiet "$REPO/niri/scripts/shell.sh" restart
  for _ in {1..60}; do grep -qs 'Configuration Loaded\|Failed to load' "$shell_log" && break; sleep 0.25; done
  grep -qs 'Configuration Loaded' "$shell_log" || warn "The shell did not start: umbra log"
}

finish() {
  printf '\n  %sUmbra is installed%s\n' "$BOLD" "$OFF"
  [[ ${#NOTES[@]} -eq 0 ]] || { printf '\n  %sWorth a look:%s\n' "$YELLOW" "$OFF"; printf '   - %s\n' "${NOTES[@]}"; }
  cat << EOF

  Super+A       launcher      Super+W        wallpapers
  Super+Tab     overview      Super+Shift+E  power
  Super+E       files         Super+Shift+Q  lock

  umbra help          all commands
  umbra doctor        checks everything
  umbra-boot preview  shows the matching boot screens, umbra-boot install puts them in
EOF
  ! command -v fprintd-enroll > /dev/null || echo "  umbra fingerprint   unlock with a finger"
  [[ ! -d "$BACKUP" ]] || echo "  Your old configs: $BACKUP"
  echo "  Log: $LOG"
  [[ -n "${NIRI_SOCKET:-}" ]] || printf '\n  Now restart the computer and pick niri on the login screen.\n'
}

cleanup() { still; [[ -z "$SUDO_LOOP" ]] || kill "$SUDO_LOOP" 2> /dev/null; }

main() {
  local option
  for option in "$@"; do
    case "$option" in
      --update | -u) UPDATE=true ;;
      --yes | -y) ASSUME_YES=true ;;
      --themes) ALL_THEMES=true WANT_THEMES=true ;;
      --help | -h) usage; exit 0 ;;
      --version | -v) echo "$VERSION"; exit 0 ;;
      --check | --plan | --answers | --restore) source "$REPO/installer/engine.sh"; "engine_${option#--}" "${@:2}"; exit ;;
      *) echo "Unknown option: $option" >&2; usage >&2; exit 2 ;;
    esac
  done
  mkdir -p "$HOME/.cache"
  trap cleanup EXIT
  trap 'still; printf "\n  Stopped. Run it again to carry on.\n"; exit 130' INT TERM

  cat << EOF
$ACCENT
     ▄▀▀▀█▄
    ▀     ██    $OFF${BOLD}Umbra$OFF$ACCENT
    ▄     ██    ${OFF}installer $VERSION$ACCENT
     ▀▄▄▄█▀
$OFF
EOF
  check_machine
  questions
  if $UPDATE; then read_without; else rm -f "$WITHOUT"; fi
  step "Files" get_repo
  $UPDATE || step "System update" update_system
  step "What the desktop needs" required_packages
  step "Apps, fonts and extras" optional_packages
  step "Configs" link_configs
  step "Settings" settings
  [[ " ${SKIP[*]} " == *" login "* ]] || step "Login screen" login_screen
  step "Colours from the wallpaper" colours
  [[ " ${SKIP[*]} " == *" eclipse "* ]] || step "File manager" file_manager
  step "Window pictures" window_pictures
  ! $WANT_THEMES || step "Themes and icons" themes
  step "Services" services
  step "Last checks" start_shell
  finish
}

# Everything above is read before anything runs, so updating this file mid-run is safe.
main "$@"
exit
