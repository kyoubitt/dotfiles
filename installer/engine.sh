# The app's side of install.sh, which reads this for --check, --plan, --answers and --restore and does the work itself:
# here is only how it talks (one JSON object on a line), how far it is, and how it waits, stops and asks. See README.md.

DIR=""        # the folder of this install: answers, look, events, stop, again
STEP="" PART_FROM=0 PART_MUCH=1 PART_LAST="" PART_TOP=0

# into REPLY, without starting anything: this runs for every line
quote() {
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}" s="${s//$'\n'/\\n}" s="${s//$'\t'/ }"
  REPLY="\"${s//[[:cntrl:]]/}\""
}
# emit <kind> <key> <text>...: a key that ends in = holds a number, true, false or ready JSON
emit() {
  local REPLY out="{\"t\":\"$1\""; shift
  while [[ $# -gt 1 ]]; do
    if [[ "$1" == *= ]]; then out+=",\"${1%=}\":$2"; else quote "$2"; out+=",\"$1\":$REPLY"; fi
    shift 2
  done
  printf '%s}\n' "$out" >&8
  [[ -z "$DIR" ]] || printf '%s}\n' "$out" >> "$DIR/events"
}
yes_no() { if "$@" > /dev/null 2>&1; then echo true; else echo false; fi; }
prepare() { exec 8>&1 > /dev/null; mkdir -p "$HOME/.cache"; export LC_ALL=C.UTF-8; } # our own lines only

# read_answers <file>: known keys with values that fit. It is read as text and never run.
read_answers() {
  local key value
  while IFS='=' read -r key value; do
    case "$key=$value" in
      update=yes) UPDATE=true ;;
      themes=yes) WANT_THEMES=true ;;
      themes=all) WANT_THEMES=true ALL_THEMES=true ;;
      unlock=yes) UNLOCK=true ;;
      orbit=yes | orbit=no) ORBIT="$value" ;;
      glass=clear | glass=frosted | glass=dark) GLASS="$value" ;;
      fish=yes) WANT_FISH=true ;;
      login=yes) WANT_SDDM=true LOGIN=true ;;
      login=no) LOGIN=false ;;
      wallpaper=*) [[ "$value" == *..* || "$value" == /* ]] || PICKED="$value" ;;
      skip=*) [[ "$value" =~ [^a-z0-9@._+\ -] ]] || read -ra SKIP <<< "$value" ;;
    esac
  done < "$1"
}

# ---------- before: what is wrong, and what would happen. Changes nothing ----------

LOCK="${PACMAN_LOCK:-/var/lib/pacman/db.lck}"
package_program() { pgrep -x 'pacman|yay|paru|pamac.*|makepkg|packagekitd' > /dev/null; }
free_mb() { df -Pm "$HOME" | awk 'NR == 2 {print $4}'; }

# good or bad <id> <title> <text> [<what to do> [<command to type>]]
good() { emit check id "$1" state ok title "$2" text "$3"; }
bad() { emit check id "$1" state "${6:-bad}" title "$2" text "$3" fix "${4:-}" command "${5:-}"; }

engine_check() {
  prepare
  if [[ $EUID -ne 0 ]]; then good root "Your user" "You are not root, as it should be."
  else bad root "Your user" "This runs as root." "Log in as your normal user and start it again. It asks for your password when it needs it."; fi

  if command -v pacman > /dev/null; then good arch "Arch Linux" "$(. /etc/os-release 2> /dev/null; echo "${PRETTY_NAME:-Found}")"
  else bad arch "Arch Linux" "pacman is missing, so this isn't Arch Linux or something based on it." "Umbra can only be installed on Arch Linux and distros based on it."; fi

  local host out=""
  for host in archlinux.org aur.archlinux.org github.com; do curl -fsSL -m 10 -o /dev/null "https://$host" 2> /dev/null || out+="${out:+, }$host"; done
  if [[ -z "$out" ]]; then good net "Internet" "Arch, the AUR and GitHub answer."
  else bad net "Internet" "No answer from $out." "Connect to Wi-Fi or plug in a cable, then check again. Wi-Fi in a terminal:" "nmtui"; fi

  local free; free="$(free_mb)"
  if [[ "$free" -ge 6000 ]]; then good space "Free space" "$((free / 1000)) GB free."
  elif [[ "$free" -ge 2000 ]]; then bad space "Free space" "$free MB free. That may not be enough to build everything." "Empty the package cache for more room:" "sudo pacman -Sc" warn
  else bad space "Free space" "Only $free MB free, at least 2000 MB is needed." "Delete something large, or empty the package cache:" "sudo pacman -Sc"; fi

  if ! command -v sudo > /dev/null; then bad sudo "Admin rights" "sudo is not installed." "Log in as root and type:" "pacman -S sudo"
  elif [[ "$(LC_ALL=C faillock --user "$(id -un)" 2> /dev/null | grep -c ' V$')" -ge 3 ]]; then
    bad sudo "Your account" "It is locked for a few minutes after three wrong passwords. Even the right one is refused until then." "Wait ten minutes and check again. Or, as root:" "faillock --user $(id -un) --reset"
  else good sudo "Your account" "Not locked. Your password is asked for once, when you press Install."; fi

  if [[ ! -e "$LOCK" ]]; then good lock "Package manager" "Free to use."
  elif package_program; then bad lock "Package manager" "Another program is installing something." "Let it finish, then check again."
  else bad lock "Package manager" "It was interrupted before, by a crash or a power cut, and left its lock behind." "Nothing is using it now, so it can go. It is removed when the install starts." "" unlock; fi
  emit end
}

# plan of what was not installed yet. The sizes are pacman's own
engine_plan() {
  prepare
  local name rest part="" group="" from to list=() aur=() names sizes login shell motion=true here=false
  [[ ! -f "${1:-}" ]] || read_answers "$1"
  shell="$(basename "$(getent passwd "$(id -un)" | cut -d: -f7)")"
  login="$(basename "$(readlink /etc/systemd/system/display-manager.service)" .service)"
  [[ "$(gsettings get org.gnome.desktop.interface enable-animations 2> /dev/null)" != false ]] || motion=false
  [[ ! -f "$CONFIG/umbra-shell/config.json" || "$(readlink "$CONFIG/quickshell")" != "$REPO/quickshell" ]] || here=true
  emit about version "$VERSION" shell "$shell" login "$login" motion= $motion installed= $here session= "$(yes_no test -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}")" backups= "$(backups | wc -l)" user "$(id -un)"

  local -A gone=(); local required missing
  while read -r name; do gone["$name"]=1; done < <(missing_of $(listed required) $(listed optional))
  while read -r name rest; do
    case "$name" in
      "[required]" | "[optional]") part="$name" group="" ;;
      "[fingerprint]") break ;;
      "##") group="$rest" ;;
      "" | "#"*) ;;
      *)
        required=false missing=false
        [[ "$part" != "[required]" ]] || required=true
        [[ -z "${gone[$name]:-}" ]] || missing=true
        emit package name "$name" for "$rest" group "$group" required= $required missing= $missing ;;
    esac
  done < "$REPO/packages.txt"

  ! $UPDATE || read_without
  mapfile -t names < <(missing_of $(listed required) $(listed optional | wanted))
  mapfile -t list < <(printf '%s\n' "${names[@]}" | grep -Fxf <(pacman -Slq))
  mapfile -t aur < <(printf '%s\n' "${names[@]}" | grep . | grep -vFxf <(pacman -Slq))
  sizes="0 0 0"
  if [[ ${#list[@]} -gt 0 ]]; then
    # with everything they need: <packages> <download> <on disk>, in MB
    mapfile -t names < <(pacman -Sp --print-format '%n' "${list[@]}" 2> /dev/null)
    [[ ${#names[@]} -eq 0 ]] || sizes="${#names[@]} $(LC_ALL=C pacman -Si "${names[@]}" 2> /dev/null | awk '
      function mb(n, u) {return u == "GiB" ? n * 1073.7 : u == "MiB" ? n * 1.0486 : u == "KiB" ? n / 976.6 : n / 1e6}
      /^Name /{once = !seen[$3]++} once && /^Download Size/ {d += mb($4, $5)} once && /^Installed Size/ {i += mb($4, $5)} END {printf "%d %d", d, i}')"
  fi
  read -r rest from to <<< "$sizes"
  local paper=0; ! no_wallpapers || paper="$(sed -n 's/^# bytes //p' "$REPO/installer/previews/list" | awk '{printf "%d", $1 / 1e6}')"
  emit sizes packages= "${rest:-0}" download= "${from:-0}" disk= "${to:-0}" wallpapers= "${paper:-0}" free= "$(free_mb)" aur "${aur[*]}"

  while IFS=$'\t' read -r from to; do
    if [[ -e "$from" && "$(readlink "$to")" != "$from" && (-e "$to" || -L "$to") ]]; then emit move from "${to/#"$HOME"/\~}"; fi
  done < <(links)
  emit end
}

# ---------- installing ----------

# <function in install.sh> | <title> | how much of the moon it covers | required or optional | before or after your choices
STEPS=(
  "get_repo|Files|10|required|apps"
  "update_system|System update|12|optional|apps"
  "required_packages|What the desktop needs|18|required|apps"
  "optional_packages|Apps, fonts and extras|30|optional|apps"
  "file_manager|File manager|12|optional|apps"
  "window_pictures|Window pictures|4|optional|apps"
  "link_configs|Your configs|1|required|look"
  "settings|Settings|1|required|look"
  "login_screen|Login screen|2|optional|look"
  "colours|Colours from the wallpaper|4|optional|look"
  "themes|Themes and icons|4|optional|look"
  "services|Services|1|optional|look"
  "start_shell|Last checks|1|optional|look"
)

halt_if_asked() {
  [[ -n "$DIR" && -e "$DIR/stop" ]] || return 0
  log "Stopped, as asked"
  emit stopped
  exit 4
}

# the same names as in install.sh, for a window instead of a terminal
window_mode() {
  still() { :; }
  line() { log "$2 $3"; }
  busy() { BUSY="$1"; halt_if_asked; log "$1"; emit item step "$STEP" text "$1"; }
  warn() { NOTES+=("$1"); log "! $1"; emit warning step "$STEP" text "$1"; }
  die() {
    log "FATAL: $1"
    rm -f "$DIR/stop"
    emit error step "$STEP" text "$1" cancelled= "$(yes_no test -e "$DIR/cancelled")" log "$LOG"
    exit 3
  }
  span() { PART_FROM="$1/$3" PART_MUCH="$2/$3"; part 0 1; }
  quiet() {
    halt_if_asked
    log "\$ $*"
    case "$1 ${2:-} ${3:-}" in
      "sudo pacman -S"*) follow_pacman "$@" ;;
      "yay -S "*) follow_pacman yay -S --sudoflags -A "${@:3}" ;;
      "git clone "*) follow_git git clone --progress "${@:3}" ;;
      "git -C $REPO") if [[ "${4:-}" == sparse-checkout ]]; then follow_wallpapers "$@"; else "$@" >> "$LOG" 2>&1 < /dev/null; fi ;;
      "env CARGO_TARGET_DIR"*) follow_cargo "$@" ;;
      *) "$@" >> "$LOG" 2>&1 < /dev/null ;;
    esac
  }
  # `makepkg -i` asks for the password again whatever sudo remembers
  make_package() { quiet makepkg --noconfirm && quiet sudo pacman -U --noconfirm ./*.pkg.tar.*; }
  # sudo asks through the window. A function, so the scripts that install.sh starts use it as well
  sudo() { if [[ "${1:-}" == -n ]]; then command sudo "$@"; else command sudo -A "$@"; fi; }
  export -f sudo
  export SUDO_ASKPASS="$REPO/installer/askpass" UMBRA_INSTALL="$DIR"
}

# part <done> <of> [<text>]: how far the running step is, only from things that were counted
part() {
  local now
  now="$(awk "BEGIN {p = $PART_FROM + ($PART_MUCH) * ($2 ? $1 / $2 : 0); printf \"%.3f\", (p > 1 ? 1 : p < $PART_TOP ? $PART_TOP : p)}")"
  [[ "$now ${3:-}" != "$PART_LAST" ]] || return 0
  PART_LAST="$now ${3:-}" PART_TOP="$now" # a second round of the same step starts over, what you see does not
  emit progress step "$STEP" part= "$now" text "${3:-}"
}

what_for() { awk -v name="$1" '/^\[/ {next} $1 == name {$1 = ""; sub(/^ +/, ""); print; exit}' "$REPO/packages.txt"; }

follow_pacman() {
  local row name all=0 got=0 put=0
  "$@" 2>&1 < /dev/null | while IFS= read -r row; do
    printf '%s\n' "$row" >> "$LOG"
    case "$row" in
      "Packages ("*) all="${row#*(}" all="${all%%)*}" got=0 put=0 ;;
      *" downloading...") got=$((got + 1)); [[ $got -gt $all ]] || part $got $((all * 2)) "Downloading $got of $all" ;;
      "installing "*... | "upgrading "*... | "reinstalling "*...)
        name="${row#* }" name="${name%...}" put=$((put + 1))
        [[ $put -gt $all ]] || part $((all + put)) $((all * 2)) "Installing $put of $all"
        emit package step "$STEP" name "$name" for "$(what_for "$name")" ;;
    esac
  done
}

# Anything but pacman may be stopped halfway: watched <command>... runs it and ends it when asked to
watched() {
  "$@" < /dev/null &
  local pid=$!
  while kill -0 $pid 2> /dev/null; do
    if [[ -e "$DIR/stop" ]]; then pkill -P $pid; kill $pid 2> /dev/null; wait $pid 2> /dev/null; halt_if_asked; fi
    ! declare -F while_waiting > /dev/null || while_waiting
    sleep 0.3
  done
  wait $pid
}

follow_git() {
  while_waiting() {
    local percent; percent="$(tail -c 200 "$DIR/git" | grep -oE '[0-9]+%' | tail -1)"
    [[ -z "$percent" ]] || part "${percent%\%}" 100
  }
  : > "$DIR/git"
  watched "$@" 2>> "$DIR/git" >> "$LOG"; local code=$?
  unset -f while_waiting; tr '\r' '\n' < "$DIR/git" | tail -3 >> "$LOG"; rm -f "$DIR/git"
  return $code
}

# git can't say how far this is, but the pictures hardly get smaller on the way: what has arrived is measured
follow_wallpapers() {
  local store before all
  store="$(git -C "$REPO" rev-parse --absolute-git-dir)/objects"; before="$(du -sb "$store" 2> /dev/null | cut -f1)"
  all="$(sed -n 's/^# bytes //p' "$REPO/installer/previews/list")"
  while_waiting() {
    local now; now=$(($(du -sb "$store" 2> /dev/null | cut -f1) - before))
    [[ $now -le 0 || "${all:-0}" -le 0 ]] || part $((now < all ? now : all)) "$all" "$(((now < all ? now : all) / 1000000)) of $((all / 1000000)) MB"
  }
  watched "$@" >> "$LOG" 2>&1; local code=$?
  unset -f while_waiting
  return $code
}

follow_cargo() {
  local all here="$REPO/apps/eclipse"
  (cd "$here" && cargo fetch --locked) >> "$LOG" 2>&1 < /dev/null
  all="$(cd "$here" && cargo tree --offline --prefix none -e normal,build 2> /dev/null | awk '{print $1, $2}' | sort -u | wc -l)"
  : > "$DIR/cargo"
  while_waiting() {
    local now; now="$(grep -c '^ *Compiling ' "$DIR/cargo")"
    [[ $all -eq 0 || $now -eq 0 ]] || part $((now < all ? now : all)) "$all" "$((now < all ? now : all)) of $all parts"
  }
  watched "$@" >> "$DIR/cargo" 2>&1; local code=$?
  unset -f while_waiting; cat "$DIR/cargo" >> "$LOG"; rm -f "$DIR/cargo"
  return $code
}

run_step() { # run_step <function> <title>
  local warnings=${#NOTES[@]} state=ok
  STEP="$1" PART_FROM=0 PART_MUCH=1 PART_LAST="" PART_TOP=0
  halt_if_asked
  emit step id "$1" state start
  busy "$2"
  "$1"
  [[ ${#NOTES[@]} -eq $warnings ]] || state=warned
  [[ $state != ok ]] || echo "$1" >> "$DIR/done"
  emit step id "$1" state $state
}

wanted_step() {
  case "$1" in
    update_system) ! $UPDATE ;;
    themes) $WANT_THEMES ;;
    login_screen) $LOGIN ;;
    file_manager) [[ " ${SKIP[*]} " != *" eclipse "* ]] && { command -v cargo > /dev/null || [[ " ${SKIP[*]} " != *" rust "* ]]; } ;;
  esac
}

# settings() has made the file by now. Without your choices (an update) it stays as it is.
your_look() {
  local config="$CONFIG/umbra-shell/config.json" file="$HOME/Pictures/Wallpapers/$PICKED"
  if [[ -n "$PICKED" && -f "$file" ]]; then WALLPAPER="$file"; echo "$file" > "$LAST_WALLPAPER"; else file=""; fi
  jq --arg orbit "$ORBIT" --arg glass "$GLASS" --arg file "$file" 'if $orbit != "" then .music.on = ($orbit == "yes") else . end | if $glass != "" then .bars.glass.style = $glass else . end | if $file != "" then .background.wallpaperPath = $file else . end' \
    "$config" > "$config.new" && mv "$config.new" "$config" && chmod 600 "$config" || warn "Your glass and wallpaper could not be saved. Set them in Settings"
  # Orbit in the app menu too
  if [[ "$ORBIT" == yes ]]; then quiet bash "$REPO/quickshell/umbra/scripts/music/install-app.sh"; else rm -f "$HOME/.local/share/applications/orbit.desktop"; fi
}

# --answers <folder>/answers. In that folder:
#   answers, look    written by the app: before installing, and while it runs    events    what is said here, also on stdout
#   stop             finish what is running, then stop                           again     optional steps to try once more
engine_answers() {
  local row id title weight need phase list=""
  UNLOCK=false LOGIN=true GLASS="" PICKED="" ORBIT=yes
  [[ -f "${1:-}" ]] || { echo "No answers in ${1:-}" >&2; exit 2; }
  DIR="$(cd "$(dirname "$1")" && pwd)"
  prepare
  trap cleanup EXIT
  trap '' HUP            # the window may close, the package manager goes on
  trap 'emit stopped; exit 4' INT TERM
  read_answers "$1"; [[ ! -f "$DIR/look" ]] || read_answers "$DIR/look"
  rm -f "$DIR/stop" "$DIR/cancelled" "$DIR/again"
  # an update must not bring back what you turned off
  if $UPDATE; then read_without; [[ " ${SKIP[*]} " != *" login "* ]] || LOGIN=false; else mkdir -p "${WITHOUT%/*}"; echo "${SKIP[*]}" > "$WITHOUT"; fi
  window_mode
  shopt -s lastpipe # so follow_pacman can remember how far it is
  for row in "${STEPS[@]}"; do
    IFS='|' read -r id title weight need phase <<< "$row"
    wanted_step "$id" || continue
    list+="${list:+,}{\"id\":\"$id\",\"title\":\"$title\",\"weight\":$weight,\"optional\":$([[ $need == optional ]] && echo true || echo false),\"phase\":\"$phase\"}"
  done
  emit steps list= "[$list]" log "$LOG" backup "$BACKUP" update= $UPDATE

  STEP=password
  check_machine
  emit password state ok
  if $UNLOCK && [[ -e "$LOCK" ]] && ! package_program; then quiet sudo rm -f "$LOCK"; fi
  LOGIN_MANAGER="$(basename "$(readlink /etc/systemd/system/display-manager.service)" .service)"

  for row in "${STEPS[@]}"; do
    IFS='|' read -r id title weight need phase <<< "$row"
    if [[ $phase == look && $id == link_configs ]] && ! $UPDATE; then
      STEP=""
      [[ -f "$DIR/look" ]] || emit waiting
      while [[ ! -f "$DIR/look" ]]; do halt_if_asked; sleep 0.3; done
      read_answers "$DIR/look"
      $LOGIN || echo "${SKIP[*]} login" > "$WITHOUT"
      emit chosen
    fi
    case "$id" in
      # after a crash: a whole system update isn't needed twice on one day
      update_system) if grep -qsx update_system "$DIR/done" && [[ -n "$(find "$DIR/done" -mtime -1)" ]]; then emit step id "$id" state ok; continue; fi ;&
      themes | login_screen | file_manager) wanted_step "$id" || { emit step id "$id" state left; continue; } ;;
    esac
    run_step "$id" "$title"
    [[ $id != settings ]] || $UPDATE || your_look
  done

  # what the app asked to try once more, each one at most as often as it was asked for
  while [[ -s "$DIR/again" ]]; do
    mv "$DIR/again" "$DIR/again.now"
    while read -r id; do
      for row in "${STEPS[@]}"; do [[ "$row" != "$id|"*"|optional|"* ]] || { IFS='|' read -r id title weight need phase <<< "$row"; run_step "$id" "$title"; }; done
    done < "$DIR/again.now"
    rm -f "$DIR/again.now"
  done
  rm -f "$DIR/done"
  emit done backup "$([[ ! -d "$BACKUP" ]] || echo "$BACKUP")" log "$LOG" login= "$(yes_no test -n "$(readlink /etc/systemd/system/display-manager.service)")" session= "$(yes_no test -n "${NIRI_SOCKET:-}")"
  exit 0
}

# ---------- back to the configs from before ----------

backups() { find "$HOME" -maxdepth 1 -type d -name '.config_backup_*' | sort; } # the oldest first: that is from before Umbra
say() { if [[ -n "$DIR$JSON" ]]; then emit "${@:2}"; else echo "  $1"; fi; }

# --restore [<backup folder>] [--list] [--json] [--yes] [--system]
engine_restore() {
  local folder="" only_list=false from to kept shell login now_login aside="$BACKUP" count=0 system=false option
  JSON=""
  for option in "$@"; do
    case "$option" in --list) only_list=true ;; --json) JSON=yes ;; --yes) ASSUME_YES=true ;; --system) system=true ;; -*) usage >&2; exit 2 ;; *) folder="${option%/}" ;; esac
  done
  [[ $EUID -ne 0 ]] || { echo "Run this as your normal user." >&2; exit 1; }
  mkdir -p "$HOME/.cache"
  if [[ -n "$JSON" ]]; then prepare; else exec 8>&1; fi
  if [[ -n "$JSON" && -z "$folder" ]]; then
    while read -r from; do emit backup folder "$from" items= "$(items "$from" | wc -l)"; done < <(backups)
    emit end; exit 0
  fi
  [[ -n "$folder" ]] || folder="$(backups | head -1)"
  [[ -d "$folder" ]] || { say "There is no backup, so there is nothing to put back." error text "There is no backup, so there is nothing to put back."; exit 1; }
  shell="$(sed -n 's/^shell=//p' "$folder/.before-umbra" 2> /dev/null)" login="$(sed -n 's/^login=//p' "$folder/.before-umbra" 2> /dev/null)"
  now_login="$(basename "$(readlink /etc/systemd/system/display-manager.service)" .service)"
  [[ "$shell" != "$(getent passwd "$(id -un)" | cut -d: -f7)" ]] || shell=""
  [[ "$login" != "$now_login" ]] || login=""

  [[ -n "$JSON" ]] || printf '\n  From %s\n\n' "$folder"
  while IFS=$'\t' read -r kept to; do
    count=$((count + 1))
    if [[ "$(readlink "$to")" == "$REPO/"* || (! -e "$to" && ! -L "$to") ]]; then say "${to/#"$HOME"/\~}" back file "${to/#"$HOME"/\~}" aside= false
    else say "${to/#"$HOME"/\~}  (what is there now goes to ${aside/#"$HOME"/\~})" back file "${to/#"$HOME"/\~}" aside= true; fi
  done < <(items "$folder")
  [[ -z "$shell" ]] || say "Your shell: $shell" system what shell value "$shell"
  [[ -z "$login" ]] || say "Your login manager: $login" system what login value "$login"
  if $only_list; then [[ -z "$JSON" ]] || emit end; exit 0; fi
  [[ $count -gt 0 || -n "$shell$login" ]] || { say "Nothing in there to put back." error text "Nothing in there to put back."; exit 0; }
  if [[ -z "$JSON" ]]; then echo; ask "Put these back?" n || exit 0; system=true; fi

  while IFS=$'\t' read -r kept to; do
    if [[ "$(readlink "$to")" == "$REPO/"* ]]; then rm "$to"
    elif [[ -e "$to" || -L "$to" ]]; then
      from="$aside/${to#"$HOME"/}"
      { mkdir -p "${from%/*}" && mv -T "$to" "$from"; } 2>> "$LOG" || { say "! Left alone: $to" warning text "$to could not be moved, so it was left alone"; continue; }
    fi
    { mkdir -p "${to%/*}" && mv -T "$kept" "$to"; } 2>> "$LOG" || say "! Could not put back $to" warning text "$to could not be put back. It is still in $folder"
  done < <(items "$folder")
  # the line install.sh added would point to nothing now
  [[ -e "$CONFIG/zsh/config.zsh" || ! -f "$HOME/.zshrc" ]] || sed -i '/^# Umbra$/d; /^source "\$HOME\/\.config\/zsh\/config\.zsh"$/d' "$HOME/.zshrc"
  if $system && [[ -n "$shell$login" ]]; then
    [[ -z "$JSON" ]] || { export SUDO_ASKPASS="$REPO/installer/askpass" UMBRA_INSTALL="${UMBRA_INSTALL:-}"; sudo() { command sudo -A "$@"; }; }
    if [[ -n "$shell" ]]; then sudo chsh -s "$shell" "$(id -un)" >> "$LOG" 2>&1 || say "! Your shell stays as it is" warning text "Your shell could not be changed"; fi
    if [[ -n "$login" ]]; then sudo systemctl enable --force "$login" >> "$LOG" 2>&1 || say "! Your login manager stays as it is" warning text "Your login manager could not be changed"; fi
  fi
  say "Done. Log out and in again to see it." restored text "Your old configs are back"
  exit 0
}
# items <backup folder>: what can be put back, as <where it is kept> <tab> <where it goes>
items() {
  local from to
  while IFS=$'\t' read -r from to; do
    if [[ -e "$1/${to#"$HOME"/}" || -L "$1/${to#"$HOME"/}" ]]; then printf '%s\t%s\n' "$1/${to#"$HOME"/}" "$to"; fi
  done < <(links)
}
