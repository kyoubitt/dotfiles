#!/usr/bin/env bash
# Umbra installer. Safe to run again at any time: it only does what is missing.
set -Euo pipefail

readonly VERSION="4.0"
readonly REPO_URL="https://github.com/kyoubitt/dotfiles.git"
readonly CONFIG_DIR="$HOME/.config"
readonly STAMP="$(date +%Y%m%d_%H%M%S)"
readonly BACKUP_DIR="$HOME/.config_backup_$STAMP"
readonly LOG_FILE="$HOME/.cache/umbra-install-$STAMP.log"
readonly DEFAULT_WALLPAPER="$HOME/Pictures/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg"

# Work from the checkout this script is in. Without one (curl | bash) the repo is cloned here:
DOTDIR="$(cd "$(dirname "${BASH_SOURCE[0]:-/nowhere}")" 2> /dev/null && pwd || true)"
[[ -f "$DOTDIR/quickshell/umbra/shell.qml" ]] || DOTDIR="$HOME/.dotfiles-umbra"

# ---------- packages ----------

# The desktop does not work without these. Nothing in ~/.config is touched until they are there.
readonly CORE=(
  niri quickshell awww matugen jq sddm wallust
  kirigami qt6-declarative qt6-svg qt6-5compat qt6-multimedia qt6-wayland
  python python-pillow python-numpy python-materialyoucolor
  ttf-material-symbols-variable-git
)
# One of these failing only costs the feature it is for.
readonly EXTRA=(
  fastfetch ghostty kitty starship fish thunar zathura zathura-pdf-mupdf
  polkit-gnome gnome-keyring libsecret networkmanager libnotify
  ffmpeg imagemagick libvips unzip bc curl eza dust mission-center minizip
  hyprpicker grim slurp wf-recorder gst-plugin-pipewire gst-plugins-bad gst-plugins-ugly python-gobject wl-clipboard cliphist ydotool
  wireplumber pavucontrol brightnessctl cava playerctl
  swayidle wlsunset ddcutil translate-shell zenity xwayland-satellite
  xdg-desktop-portal-gnome xdg-desktop-portal-gtk
  qt6ct kvantum
  inter-font ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols
  maplemono-nf-cn ttf-roboto-flex ttf-gabarito-git ttf-google-sans-flex-variable
)
# CachyOS's fork claims to be quickshell, conflicts with it, and can't run this shell.
readonly BANNED_QUICKSHELL="noctalia-qs"

readonly CONFIG_FOLDERS=(niri quickshell fish zsh fastfetch ghostty starship zathura wallust matugen scripts)
# Single files: apps keep their own state next to these.
readonly CONFIG_FILES=(
  gtk-3.0/settings.ini gtk-3.0/gtk.css gtk-4.0/settings.ini gtk-4.0/gtk.css
  qt6ct/qt6ct.conf fontconfig/fonts.conf
)

# ---------- options ----------

UPDATE=false
ASSUME_YES=false
WANT_SHELL=keep
WANT_THEMES=true
WANT_LOGIN=true
SUDO_PID=""
FAILED=()
NOTES=()

# ---------- output ----------

readonly B=$'\033[1m' DIM=$'\033[2m' RED=$'\033[31m' GREEN=$'\033[32m' YELLOW=$'\033[33m' MAGENTA=$'\033[35m' NC=$'\033[0m'

log() { printf '[%(%F %T)T] %s\n' -1 "$*" >> "$LOG_FILE"; }
step() { printf '\n%s%s◐ %s%s\n' "$B" "$MAGENTA" "$1" "$NC"; log "== $1"; }
ok() { printf '  %s✓%s %s\n' "$GREEN" "$NC" "$1"; log "ok: $1"; }
info() { printf '  %s·%s %s\n' "$DIM" "$NC" "$1"; log "$1"; }
warn() { printf '  %s!%s %s\n' "$YELLOW" "$NC" "$1"; log "WARNING: $1"; NOTES+=("$1"); }
die() {
  printf '\n  %s✗ %s%s\n' "$RED" "$1" "$NC" >&2
  printf '  Fix that and run this again: it carries on where it stopped.\n  Log: %s\n' "$LOG_FILE" >&2
  log "FATAL: $1"
  exit 1
}
quiet() { log "\$ $*"; "$@" >> "$LOG_FILE" 2>&1 < /dev/null; }
retry() { local n; for n in 1 2 3; do quiet "$@" && return 0; sleep $((n * 2)); done; return 1; }

# ask "question" default(y/n): the default is used without a terminal and with --yes
ask() {
  local reply=""
  if [[ "$ASSUME_YES" == false ]] && { : < /dev/tty; } 2> /dev/null; then
    read -r -p "  $1 [$([[ $2 == y ]] && echo Y/n || echo y/N)] " reply < /dev/tty || true
  fi
  [[ "${reply:-$2}" =~ ^[Yy] ]]
}

usage() {
  cat << EOF
Umbra installer $VERSION

  ./install.sh            install everything
  ./install.sh --update   repair or update an existing setup: missing packages, links,
                          login screen, services. No system upgrade, no questions.
  ./install.sh --yes      install everything, take every default
  ./install.sh --help

Uses this checkout, or clones $REPO_URL to ~/.dotfiles-umbra.
Your old configs are moved to ~/.config_backup_<date>, never deleted.
EOF
}

# ---------- checks ----------

preflight() {
  step "Checking this machine"
  [[ $EUID -ne 0 ]] || die "Run this as your normal user, not as root. It asks for your password when needed."
  command -v pacman > /dev/null || die "This needs Arch Linux or something based on it (pacman is missing)."

  local free
  free="$(df -Pm "$HOME" | awk 'NR == 2 {print $4}')"
  [[ "$free" -ge 2000 ]] || die "Only $free MB free, at least 2000 MB is needed."
  [[ "$free" -ge 6000 ]] || warn "Only $free MB free, building packages may run out of space"

  printf '  Your password is needed for packages and the login screen.\n'
  if ! sudo -v; then
    # three wrong passwords lock the account for ten minutes, and then the right one is refused as well
    [[ "$(LC_ALL=C faillock --user "$(id -un)" 2> /dev/null | grep -c ' V$')" -lt 3 ]] ||
      die "Your account is locked for a few minutes after too many wrong passwords. The right one is refused until then: wait ten minutes and run this again."
    die "sudo did not accept you."
  fi
  (while kill -0 $$ 2> /dev/null; do sudo -n true 2> /dev/null; sleep 45; done) &
  SUDO_PID=$!
  ok "$(. /etc/os-release && echo "$NAME"), $((free / 1024)) GB free"
}

questions() {
  $UPDATE && return 0
  step "Two questions, then it runs by itself"
  local current
  current="$(basename "$(getent passwd "$(id -un)" | cut -d: -f7)")"
  if [[ "$current" != fish && "$current" != zsh ]] && ask "Make fish your terminal shell? (now: $current)" y; then WANT_SHELL=fish; fi
  ask "Also download the GTK and icon themes the theme menu uses? (a few minutes)" y || WANT_THEMES=false
}

# ---------- packages ----------

has_package() { pacman -Qq 2> /dev/null | grep -qx -- "$1"; }

missing_of() {
  local package
  for package in "$@"; do
    # -T also accepts another package that provides it, which must not count for quickshell
    if [[ "$package" == quickshell ]]; then has_package quickshell || echo "$package"
    else pacman -T "$package" > /dev/null 2>&1 || echo "$package"; fi
  done
}

install_yay() {
  command -v yay > /dev/null && yay --version > /dev/null 2>&1 && return 0
  info "Installing yay, for the packages Arch doesn't ship"
  quiet sudo pacman -S --needed --noconfirm yay && yay --version > /dev/null 2>&1 && return 0
  local build
  build="$(mktemp -d)"
  retry git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$build/yay" &&
    (cd "$build/yay" && quiet makepkg -si --noconfirm)
  rm -rf "$build"
  yay --version > /dev/null 2>&1
}

# Together first (fast), then one by one, so a single broken package can't stop the others.
install_packages() {
  local missing=() repo=() aur=() package
  mapfile -t missing < <(missing_of "$@")
  [[ ${#missing[@]} -eq 0 ]] && return 0
  for package in "${missing[@]}"; do
    if pacman -Si "$package" > /dev/null 2>&1; then repo+=("$package"); else aur+=("$package"); fi
  done

  if [[ ${#repo[@]} -gt 0 ]]; then
    info "Installing ${#repo[@]}: ${repo[*]}"
    if ! quiet sudo pacman -S --needed --noconfirm "${repo[@]}"; then
      info "That didn't go through in one go. Refreshing the system, then trying each one"
      quiet sudo pacman -Syu --noconfirm || warn "System update failed, see the log"
      for package in "${repo[@]}"; do
        quiet sudo pacman -S --needed --noconfirm "$package" || aur+=("$package")
      done
    fi
  fi

  if [[ ${#aur[@]} -gt 0 ]]; then
    if install_yay; then
      for package in "${aur[@]}"; do
        info "Building $package"
        quiet yay -S --needed --noconfirm --ignore "$BANNED_QUICKSHELL" "$package" || log "failed: $package"
      done
    else
      warn "yay could not be installed, so these are skipped: ${aur[*]}"
    fi
  fi
  mapfile -t missing < <(missing_of "${missing[@]}")
  FAILED+=("${missing[@]}")
  return 0
}

# The makers of the readers fprintd knows. Some also make touchpads: then a small package is installed for nothing.
has_fingerprint_reader() {
  cat "${USB_DEVICES:-/sys/bus/usb/devices}"/*/idVendor 2> /dev/null | grep -qxE '04f3|05ba|06cb|08ff|10a5|138a|147e|1c7a|27c6|2808'
}

packages() {
  if ! $UPDATE; then
    step "Updating the system"
    if retry sudo pacman -Syu --noconfirm; then ok "Up to date"; else warn "System update failed, continuing with what is there"; fi
  fi
  step "Installing packages"
  quiet sudo pacman -S --needed --noconfirm git base-devel || warn "base-devel could not be installed, building packages may fail"
  # rustup without a toolchain breaks every Rust build. Never add rustup itself: it conflicts with rust.
  if ! has_package wallust && command -v rustup > /dev/null && ! rustup default > /dev/null 2>&1; then
    quiet rustup default stable || warn "Could not set up Rust, wallust may not build"
  fi
  if has_package "$BANNED_QUICKSHELL"; then
    info "Replacing $BANNED_QUICKSHELL with the real quickshell"
    quiet sudo pacman -Rdd --noconfirm "$BANNED_QUICKSHELL" || die "Could not remove $BANNED_QUICKSHELL."
  fi

  install_packages "${CORE[@]}"
  [[ ${#FAILED[@]} -eq 0 ]] || die "These are required and could not be installed: ${FAILED[*]}"
  ok "Everything the shell needs"
  local extra=("${EXTRA[@]}")
  if has_fingerprint_reader; then extra+=(fprintd); fi
  install_packages "${extra[@]}"
  if [[ ${#FAILED[@]} -eq 0 ]]; then ok "Everything else"; else warn "Not installed (their feature is missing, the rest works): ${FAILED[*]}"; fi
}

# ---------- files ----------

get_repo() {
  step "Getting the files"
  if [[ -f "$DOTDIR/quickshell/umbra/shell.qml" ]]; then
    # Your own edits live in this folder too: update only a clean checkout, never delete it.
    if [[ -z "$(git -C "$DOTDIR" status --porcelain 2> /dev/null || echo x)" ]] && quiet git -C "$DOTDIR" pull --ff-only; then
      ok "Up to date: $DOTDIR"
    else
      ok "Using $DOTDIR as it is"
    fi
  else
    command -v git > /dev/null || quiet sudo pacman -S --needed --noconfirm git
    [[ ! -e "$DOTDIR" ]] || mv "$DOTDIR" "$DOTDIR.backup.$STAMP"
    info "Downloading (it includes the wallpapers)"
    retry git clone --depth=1 "$REPO_URL" "$DOTDIR" || die "Could not download $REPO_URL."
    [[ -f "$DOTDIR/quickshell/umbra/shell.qml" ]] || die "The copy on GitHub is older than this installer (no Umbra in it)."
    ok "Downloaded to $DOTDIR"
  fi
}

# link <file in the repo> <place>: whatever was there is moved to the backup folder
link() {
  local src="$1" dst="$2" keep
  [[ -e "$src" ]] || return 0
  [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]] && return 0
  mkdir -p "${dst%/*}" || return 1
  if [[ -e "$dst" || -L "$dst" ]]; then
    keep="$BACKUP_DIR/${dst#"$HOME"/}"
    mkdir -p "${keep%/*}" && mv -T "$dst" "$keep" || return 1
  fi
  ln -s "$src" "$dst"
}

link_everything() {
  step "Linking the configs"
  local item bad=()
  for item in "${CONFIG_FOLDERS[@]}" "${CONFIG_FILES[@]}"; do
    link "$DOTDIR/$item" "$CONFIG_DIR/$item" || bad+=("$item")
  done
  for item in "$DOTDIR"/local-bin/*; do link "$item" "$HOME/.local/bin/${item##*/}" || bad+=("${item##*/}"); done
  link "$DOTDIR/wallpapers" "$HOME/Pictures/Wallpapers" || bad+=(wallpapers)
  # commands of the old names that lead nowhere now
  for item in "$HOME/.local/bin"/*; do
    [[ -L "$item" && ! -e "$item" && "$(readlink "$item")" == "$DOTDIR"/local-bin/* ]] && rm -f "$item"
  done
  [[ ${#bad[@]} -eq 0 ]] || warn "Could not link: ${bad[*]}"
  ok "Configs point to $DOTDIR"
  [[ ! -d "$BACKUP_DIR" ]] || info "What was there before: $BACKUP_DIR"

  # zsh reads ~/.zshrc: add one line to yours, or make one
  if command -v zsh > /dev/null && ! grep -qs 'zsh/config.zsh' "$HOME/.zshrc"; then
    printf '\n# Umbra\nsource "$HOME/.config/zsh/config.zsh"\n' >> "$HOME/.zshrc"
  fi
}

# This shell had other names (carthic, before that zerd): bring its settings, notes and caches along.
migrate_old_names() {
  local base name old new moved=false
  for base in "$HOME/.local/state" "$HOME/.local/share" "$HOME/.cache" "$CONFIG_DIR"; do
    for name in carthic zerda zerd; do # the newest name first: what is already there is never replaced
      for old in "$base/$name" "$base/$name"-*; do
        [[ -e "$old" && ! -L "$old" && "$old" != *-backup ]] || continue
        new="${old##*/}"
        new="$base/umbra${new#"$name"}"
        [[ -e "$new" ]] && continue
        quiet cp -a "$old" "$new" || continue
        moved=true
        [[ "$new" != "$CONFIG_DIR/umbra-shell" ]] || new_look "$new/config.json"
      done
    done
  done
  ! $moved || ok "Settings and notes carried over from the old name"
}

# Once, when old settings are carried over: the bar settings the new look is made for. Everything else stays.
new_look() {
  local config="$1"
  [[ -s "$config" ]] || return 0
  if jq '.login.followWallpaper = true
      | .bars.top.look = "tabs" | .bars.top.height = 36 | .bars.top.clockShowDate = true
      | .bars.sidebars.expanded = ["notifications"]
      | if (.bars.top.layoutHidden // [] | index("workspaces")) and (.bars.top.layoutLeft | type) == "array"
        then .bars.top.layoutHidden -= ["workspaces"] | .bars.top.layoutLeft = (.bars.top.layoutLeft[:1] + ["workspaces"] + .bars.top.layoutLeft[1:])
        else . end' "$config" > "$config.new" 2>> "$LOG_FILE"; then mv "$config.new" "$config"; else rm -f "$config.new"; fi
  chmod 600 "$config"
}

# Our own file manager is small and gets built here. Thunar stays: without this one nothing is missing.
file_manager() {
  step "Umbra Files"
  if [[ -x "$HOME/.local/bin/umbra-files" ]] && [[ -z "$(find "$DOTDIR/apps/files" -newer "$HOME/.local/bin/umbra-files" -type f -print -quit)" ]]; then ok "Already built"
  elif quiet bash "$DOTDIR/apps/files/build.sh"; then ok "Built, find it in the launcher"
  else warn "Umbra Files could not be built, Thunar is still there"; fi
}

settings_and_colours() {
  step "Settings and colours"
  migrate_old_names
  # your settings may hold API keys, and the shell writes them again and again: close the folder, not the file
  mkdir -p "$CONFIG_DIR/umbra-shell" && chmod 700 "$CONFIG_DIR/umbra-shell"
  local config="$CONFIG_DIR/umbra-shell/config.json" wallpaper file
  # A copy, not a link: the shell rewrites it, and your settings may hold API keys.
  if ! jq -e . "$config" > /dev/null 2>&1; then
    mkdir -p "${config%/*}"
    [[ ! -s "$config" ]] || mv "$config" "$config.broken.$STAMP"
    jq --arg w "$DEFAULT_WALLPAPER" '.background.wallpaperPath = $w' "$DOTDIR/umbra-shell/config.json" > "$config" || die "Could not write $config."
    chmod 600 "$config"
    ok "Default settings"
  else
    chmod 600 "$config"
    ok "Your settings are kept"
  fi

  wallpaper="$(cat "$HOME/.cache/awww/last-wallpaper" 2> /dev/null || true)"
  [[ -f "$wallpaper" ]] || wallpaper="$(jq -r '.background.wallpaperPath // ""' "$config")"
  [[ -f "$wallpaper" ]] || wallpaper="$DEFAULT_WALLPAPER"
  mkdir -p "$HOME/.cache/awww"
  printf '%s\n' "$wallpaper" > "$HOME/.cache/awww/last-wallpaper"
  quiet bash "$DOTDIR/scripts/link-colours.sh"      # btop and mpv: where their colours are
  quiet timeout 90 bash "$CONFIG_DIR/quickshell/umbra/scripts/colors/switchwall.sh" --mode dark --image "$wallpaper"
  for file in "$HOME/.cache/wallust/colors.json" "$HOME/.local/state/quickshell/user/generated/colors.json" "$CONFIG_DIR/ghostty/colors"; do
    [[ -s "$file" ]] || { warn "Some colours were not generated (${file##*/}). Pick a wallpaper with Super+W to retry."; return 0; }
  done
  # the welcome window is for a shell without settings
  file="$HOME/.local/state/quickshell/user/first_run.txt"
  [[ -e "$file" ]] || echo "Set up by install.sh" > "$file"
  ok "Colours taken from ${wallpaper##*/}"
}

login_screen() {
  step "Login screen"
  local wallpaper current
  wallpaper="$(cat "$HOME/.cache/awww/last-wallpaper" 2> /dev/null || true)"
  if ! quiet bash "$DOTDIR/sddm/umbra-login/install.sh" "$wallpaper"; then
    warn "The login theme was not installed. Try: $DOTDIR/sddm/umbra-login/install.sh"
    return 0
  fi
  # colour it like the wallpaper now, not at the next wallpaper change
  [[ ! -f "$wallpaper" ]] || quiet timeout 60 bash "$CONFIG_DIR/quickshell/umbra/scripts/colors/switchwall.sh" --mode dark --image "$wallpaper"
  ok "Umbra login theme, following the wallpaper"

  current="$(basename "$(readlink /etc/systemd/system/display-manager.service 2> /dev/null || true)" .service)"
  if [[ -z "$current" ]]; then
    if quiet sudo systemctl enable sddm; then ok "SDDM starts at boot"; else warn "Could not enable SDDM: sudo systemctl enable sddm"; fi
  elif [[ "$current" != sddm ]]; then
    if ! $UPDATE && ask "Your login manager is $current. Switch to SDDM, which this theme is for?" y && quiet sudo systemctl enable --force sddm; then ok "SDDM replaces $current at the next boot"
    else warn "Still using $current as login manager, so the Umbra login screen isn't shown (sudo systemctl enable --force sddm)"; fi
  fi
}

# theme <name> <folder it creates> <git url> <subfolder> <install.sh arguments>...
theme() {
  local name="$1" made="$2" url="$3" sub="$4" dir
  shift 4
  compgen -G "$made" > /dev/null && return 0
  info "Downloading $name"
  dir="$(mktemp -d)" || return 0
  if ! { retry git clone --depth=1 "$url" "$dir/t" && (cd "$dir/t/$sub" && quiet ./install.sh "$@"); }; then warn "The $name theme was not installed (optional)"; fi
  rm -rf "$dir"
}

themes() {
  if $UPDATE || ! $WANT_THEMES; then return 0; fi
  step "GTK and icon themes"
  mkdir -p "$HOME/.themes" "$HOME/.icons"
  theme "Colloid" "$HOME/.themes/Colloid*" https://github.com/vinceliuice/Colloid-gtk-theme . --libadwaita --tweaks all rimless
  theme "Colloid Grey" "$HOME/.themes/Colloid-Grey*" https://github.com/vinceliuice/Colloid-gtk-theme . --libadwaita --theme grey --tweaks black rimless
  theme "Rose Pine" "$HOME/.themes/Rosepine*" https://github.com/Fausto-Korpsvart/Rose-Pine-GTK-Theme themes --libadwaita --tweaks moon macos
  theme "Osaka" "$HOME/.themes/Osaka*" https://github.com/Fausto-Korpsvart/Osaka-GTK-Theme themes --libadwaita --tweaks solarized macos
  theme "Colloid icons" "$HOME/.icons/Colloid*" https://github.com/vinceliuice/Colloid-icon-theme . -d "$HOME/.icons" --scheme all --bold
  ok "Done"
}

services() {
  step "Services"
  local units="$CONFIG_DIR/systemd/user" now=()
  link "$DOTDIR/systemd/user/low-battery-notify.service" "$units/low-battery-notify.service"
  quiet systemctl --user daemon-reload || true
  # They need a graphical session: from a text console they only start with the next login.
  [[ -z "${WAYLAND_DISPLAY:-}" ]] || now=(--now)
  quiet systemctl --user enable "${now[@]}" low-battery-notify.service || warn "The low battery warning could not be enabled"
  quiet systemctl --user enable "${now[@]}" cliphist.service || warn "Clipboard history could not be enabled"
  quiet sudo systemctl enable --now NetworkManager || warn "NetworkManager could not be enabled"
  ! has_package bluez || quiet sudo systemctl enable --now bluetooth || warn "Bluetooth could not be enabled"
  if [[ "$WANT_SHELL" != keep ]]; then
    if quiet sudo chsh -s "$(command -v "$WANT_SHELL")" "$(id -un)"; then ok "$WANT_SHELL is your shell from the next login"; else warn "Could not change your shell to $WANT_SHELL"; fi
  fi
  ok "Battery warning, clipboard history, network"
}

finish() {
  step "Last checks"
  if quiet niri validate; then ok "niri config is valid"; else warn "niri reports a problem in its config: run niri validate"; fi
  if [[ -n "${NIRI_SOCKET:-}" && -n "${WAYLAND_DISPLAY:-}" ]]; then
    quiet "$DOTDIR/niri/scripts/shell.sh" restart
    local _
    for _ in {1..60}; do grep -qs 'Configuration Loaded\|Failed to load' "$HOME/.cache/quickshell-umbra.log" && break; sleep 0.25; done
    if grep -qs 'Configuration Loaded' "$HOME/.cache/quickshell-umbra.log"; then
      ok "Umbra is running"
      # the copies under the old names are not used any more
      local old
      for old in zerd carthic; do
        [[ -d "$DOTDIR/quickshell/$old" && ! -L "$DOTDIR/quickshell/$old" ]] || continue
        mkdir -p "$BACKUP_DIR" && mv "$DOTDIR/quickshell/$old" "$BACKUP_DIR/quickshell-$old"
      done
    else
      warn "The shell did not start: umbra log"
    fi
  fi

  printf '\n%s%s◐ Umbra is installed%s\n' "$B" "$MAGENTA" "$NC"
  if [[ ${#NOTES[@]} -gt 0 ]]; then
    printf '\n  %sWorth a look:%s\n' "$YELLOW" "$NC"
    printf '   - %s\n' "${NOTES[@]}"
  fi
  cat << EOF

  Super+A  launcher        Super+D  left panel      Super+W        wallpapers
  Super+N  right panel     Super+Shift+E  power     Super+Shift+Q  lock

$(command -v fprintd-enroll > /dev/null && echo "  umbra fingerprint lets you unlock with a finger.")
  umbra-boot preview shows the matching boot, shutdown and login screens, umbra-boot install puts them in.
  umbra doctor checks everything, umbra help lists the commands.
  Log: $LOG_FILE
EOF
  [[ -n "${NIRI_SOCKET:-}" ]] || printf '\n  Now reboot and pick niri on the login screen.\n'
}

cleanup() { [[ -z "$SUDO_PID" ]] || kill "$SUDO_PID" 2> /dev/null; }

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --update | -u) UPDATE=true ;;
      --yes | -y) ASSUME_YES=true ;;
      --help | -h) usage; exit 0 ;;
      --version | -v) echo "$VERSION"; exit 0 ;;
      *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done
  mkdir -p "$HOME/.cache"
  : > "$LOG_FILE"
  trap cleanup EXIT
  trap 'echo; echo "Stopped. Run it again to carry on."; exit 130' INT TERM

  printf '\n%s%s  ◐ Umbra%s  %sinstaller %s%s\n' "$B" "$MAGENTA" "$NC" "$DIM" "$VERSION" "$NC"
  preflight
  questions
  get_repo
  packages
  link_everything
  file_manager
  settings_and_colours
  if $WANT_LOGIN; then login_screen; fi
  themes
  services
  finish
}

# Everything above is read before anything runs, so updating this file mid-run is safe.
main "$@"
exit
