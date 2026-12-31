#!/usr/bin/env bash
# The way to another wallpaper and to other colours.
#   switchwall.sh --image FILE [--mode dark|light]     this picture or video, and its colours
#   switchwall.sh --noswitch [--theme NAME] [--mode …]  only the colours, once more
# palette.py makes one palette of the picture (or the theme) and the accent you picked, matugen makes the shell's shades from
# its accent, and then every app gets its own file: terminals.sh, apps.py, and the smaller ones at the end.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cache="${XDG_CACHE_HOME:-$HOME/.cache}"
made="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated"
settings="${XDG_CONFIG_HOME:-$HOME/.config}/umbra-shell/config.json"
remembered="$cache/umbra/palettes"

# One at a time. Every call leaves its number; whoever waited and is no longer the last one has nothing to do, unless it
# brings another picture. -o: what is started from here doesn't hold the lock.
turn="${XDG_RUNTIME_DIR:-/tmp}/umbra-colours-turn"
if [[ -z "$UMBRA_COLOURS_TURN" ]]; then
    export UMBRA_COLOURS_TURN="$$ $([[ " $* " == *" --noswitch "* ]] && echo colours || echo picture)"
    echo "$UMBRA_COLOURS_TURN" > "$turn"
    exec flock -o "$turn.lock" bash "$0" "$@"
fi
last="$(cat "$turn" 2> /dev/null)"
if [[ -n "$last" && "$last" != "$UMBRA_COLOURS_TURN" && ("$UMBRA_COLOURS_TURN" == *colours || "$last" == *picture) ]]; then exit 0; fi

# the quick one (quickshell/plugin/colours), or the same in Python
quick="$HOME/.local/lib/umbra/umbra-colours"
palette() { if [[ -x "$quick" ]]; then "$quick" "$@"; else python3 "$here/palette.py" "$@"; fi; }
setting() { jq -r "$1" "$settings" 2> /dev/null; }
wants() { [[ "$(setting ".appearance.wallpaperTheming.$1")" != false ]]; }

picture="" mode="" theme="" keep=""
while (($#)); do
    case "$1" in
        --image) picture="$2"; shift ;;
        --mode) mode="$2"; shift ;;
        --theme) theme="$2"; shift ;;
        --noswitch) keep=1 ;;
        *) echo "switchwall.sh: what is $1?" >&2; exit 2 ;;
    esac
    shift
done
[[ -z "$keep" ]] || picture="$(setting '.background.wallpaperPath // ""')"
[[ -f "$picture" ]] || { echo "switchwall.sh: no picture at '$picture'" >&2; exit 1; }

# A video wallpaper is a still of its first picture, and the shell plays the video over it (modules/bars/WallpaperVideo.qml).
# So colours, lock screen, login and glass only ever see a picture. The same name as in services/Wallpapers.qml.
video=""
if [[ -z "$keep" && "${picture,,}" =~ \.(mp4|webm|mkv)$ ]]; then
    video="$picture"
    picture="$cache/umbra/video-stills/$(printf '%s' "$video" | md5sum | cut -d' ' -f1).jpg"
    if [[ ! -s "$picture" || "$video" -nt "$picture" ]]; then
        mkdir -p "${picture%/*}"
        if ! ffmpeg -v error -y -i "$video" -frames:v 1 -q:v 2 "${picture%.jpg}.part.jpg" < /dev/null || ! mv -f "${picture%.jpg}.part.jpg" "$picture"; then
            notify-send -a "Wallpaper switcher" "Can't use this video" "${video##*/} could not be read."
            exit 1
        fi
    fi
fi

# ---- the picture
if [[ -z "$keep" ]]; then
    if new="$(jq --arg picture "$picture" --arg video "$video" '.background += {wallpaperPath: $picture, videoPath: $video, thumbnailPath: ""}' "$settings")" && [[ -n "$new" ]]; then
        (umask 077; printf '%s\n' "$new" > "$settings.tmp") && mv "$settings.tmp" "$settings"
    fi
    # awww shows it while the shell is not there: after signing in, and after a crash
    if command -v awww > /dev/null; then
        # not in ~/.cache/awww: awww clears out that folder
        mkdir -p "$HOME/.local/state/umbra"
        echo "$picture" > "$HOME/.local/state/umbra/last-wallpaper"
        # the step decides how long it takes, not the duration: 25 pictures, a bit under half a second
        nice -n 19 awww img "$picture" -t fade --transition-step 10 --transition-fps 60 &
    fi
fi

# ---- the palette
# dark unless light was picked: a fresh install has no preference yet
[[ "$mode" == dark || "$mode" == light ]] || mode="$([[ "$(gsettings get org.gnome.desktop.interface color-scheme 2> /dev/null)" == *light* ]] && echo light || echo dark)"
# a theme picked in Settings > Look (themes/NAME.json) wins over the picture's own colours, a picked accent over both
[[ -n "$theme" ]] || theme="$(setting '.bars.theme // ""')"
themefile="$here/../../themes/$theme.json"
[[ "$theme" =~ ^[a-z-]+$ && -f "$themefile" ]] || themefile=""
own="$(setting '.colours.accent // ""')"
[[ "$own" =~ ^#?[A-Fa-f0-9]{6}$ ]] || own=""
own="${own#\#}"

# matugen's scheme. A picture with little colour gets a quiet one; that is found out beside the rest, so nothing waits for it.
scheme="$(setting '.appearance.palette.type // "auto"')"
if [[ -n "$themefile$own" ]]; then scheme=scheme-tonal-spot
elif [[ ! "$scheme" =~ ^scheme-[a-z-]+$ ]]; then scheme=""; exec {guess}< <(python3 "$here/apps.py" scheme "$picture"); fi

accent="$(palette make --image "$picture" ${themefile:+--theme "$themefile"} ${own:+--accent "$own"})"
[[ "$accent" =~ ^#[A-Fa-f0-9]{6}$ ]] || accent=""

gsettings set org.gnome.desktop.interface color-scheme "prefer-$mode"
gsettings set org.gnome.desktop.interface gtk-theme "$([[ "$mode" == dark ]] && echo adw-gtk3-dark || echo adw-gtk3)"
wants enableAppsAndShell || exit 0

[[ -n "$scheme" ]] || read -r scheme <&"$guess"
mkdir -p "$made" "$remembered"
if [[ -n "$accent" ]]; then
    matugen color hex "$accent" --mode "$mode" --type "${scheme:-scheme-tonal-spot}"
    # the names `palette fill` looks for; it puts the colours in
    for name in background onBackground surface surfaceDim onSurface primary onPrimary term{0..15}; do echo "\$$name: #000000;"; done > "$made/material_colors.scss"
    palette fill
    # kept for the next time: the shell shows these at once and the rest follows (services/Palettes.qml)
    if [[ -n "$themefile" ]]; then key="$theme"; else key="$(printf '%s' "$picture" | md5sum | cut -d' ' -f1)"; fi
    key+="${own:+-$own}"
    cp "$cache/wallust/colors.json" "$remembered/$key.json"
    cp "$made/colors.json" "$remembered/$key.m3.json"
    echo "$key" > "$remembered/now"
else
    # without wallust the terminals stay as they are
    matugen image "$picture" --prefer "$(setting '.appearance.palette.prefer // "saturation"')" --mode "$mode" --type "${scheme:-scheme-tonal-spot}"
fi

# ---- the apps
kinds=()
wants enableQtApps && kinds+=(kde)
wants enableVesktop && kinds+=(discord)
((${#kinds[@]})) && python3 "$here/apps.py" "${kinds[@]}" &

# window border, fastfetch's eclipse, Thunar and the login screen
(
    if [[ -x "$quick" ]]; then palette border "$HOME/.config/niri/config.kdl" && niri msg action load-config-file > /dev/null 2>&1
    else "$HOME/.config/niri/scripts/sync-colors.sh"; fi
    [[ ! -f "$HOME/.config/fastfetch/logo.py" ]] || python3 "$HOME/.config/fastfetch/logo.py" 2> /dev/null
    [[ -x "$HOME/.config/wallust/sync-thunar-theme.sh" ]] && "$HOME/.config/wallust/sync-thunar-theme.sh"
    [[ ! -f "$HOME/.config/scripts/browser.sh" ]] || bash "$HOME/.config/scripts/browser.sh" "$picture"
    if [[ -f "$HOME/.config/scripts/theme-sync.sh" ]]; then
        source "$HOME/.config/scripts/theme-sync.sh"
        update_sddm_theme "$picture"
    fi
) &
"$here/apply-brave-theme.sh" &
# the boot menu, once umbra-boot follow was run
[[ ! -x "$HOME/.local/bin/umbra-boot" ]] || "$HOME/.local/bin/umbra-boot" sync > /dev/null 2>&1 &
"$here/terminals.sh"
