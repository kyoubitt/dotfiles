#!/usr/bin/env bash
# Makes the pictures the installer shows, with the accent Umbra itself takes from each one: make.sh [folder]
# Needs the wallpapers, imagemagick, wallust, python and bwrap: Umbra's colour script also recolours open terminals and
# your configs, so it runs shut away from them.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; to="$(mkdir -p "${1:-$repo/installer/previews}" && cd "${1:-$repo/installer/previews}" && pwd)"
PICKS=(
  Colours/Pink/sunset-lake-chapel.jpg Colours/Blue/nord-lake-mountains-trees.jpg Colours/Yellow/ember-clouds.jpg Colours/Green/fairytale-manor.jpg
  Colours/Purple/purple-field-moon.jpg Colours/Pink/osaka-red-sun-mountains.jpg Colours/Teal/flower-hill-travellers.jpg Colours/Dark/forest-pond-sunset.jpg
  Colours/Orange/glowing-doorway.jpg Colours/Blue/nord-moon-clouds-night.jpg Everforest/Dark/tall-tree-forest.png Colours/Pink/pink-sky-peaks.jpg
  Colours/Yellow/pixel-stacked-tower.jpg Colours/Teal/white-towers-night.png Colours/Light/grey-mountain-ridge.png Colours/Purple/violet-lake-girl.jpg
  Colours/Orange/nord-house-island-water.jpg Colours/Blue/ice-peak-night.jpg Colours/Green/everforest-house-in-woods.png Rose-Pine/Dark/pink-clouds.jpg
  Colours/Dark/sunlit-fortress.jpg Colours/Pink/blue-ridge-red-sun.png Colours/Teal/valley-town-travellers.jpg Colours/Purple/tree-on-the-peak.jpg
)
one() { # <repo> <to> <wallpaper>: its picture, a blurred one for the glass, and a line for the list
  local name accent; name="$(basename "${3%.*}")"
  accent="$(bwrap --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --ro-bind /etc /etc --proc /proc --dev /dev --tmpfs /tmp --tmpfs /home \
    --dir /home/x/.cache/wallust --ro-bind "$1/wallust" /home/x/.config/wallust --ro-bind "$1" /mnt --unshare-all --new-session --clearenv --setenv HOME /home/x --setenv PATH /usr/bin \
    python3 /mnt/quickshell/umbra/scripts/colors/palette.py make --image "/mnt/wallpapers/$3" 2> /dev/null < /dev/null | tail -1)"
  [[ "$accent" =~ ^#[0-9A-Fa-f]{6}$ ]] || { echo "No accent for $3" >&2; return 1; }
  magick "$1/wallpapers/$3[0]" -resize 1280x720^ -gravity center -extent 1280x720 -strip -quality 84 "$2/$name.jpg"
  magick "$2/$name.jpg" -resize 320x180 -blur 0x6 -strip -quality 88 "$2/$name-soft.jpg"
  echo "$accent #$(magick "$2/$name.jpg" -resize 1x1! -depth 8 -format '%[hex:u.p{0,0}]' info:) $3"
}
export -f one
{ echo "# Made by make.sh: accent, average colour, wallpaper. The first one is the default"
  echo "# bytes $(find "$repo/wallpapers" -type f -not -path '*/Online/*' -printf '%s\n' | awk '{s += $1} END {printf "%d", s}')"
  printf '%s\0' "${PICKS[@]}" | xargs -0 -P 6 -I{} bash -c 'one "$@" || exit 255' _ "$repo" "$to" {} > "$to/.list"
  for pick in "${PICKS[@]}"; do grep -F " $pick" "$to/.list"; done; } > "$to/list.new"
rm "$to/.list"; mv "$to/list.new" "$to/list"
