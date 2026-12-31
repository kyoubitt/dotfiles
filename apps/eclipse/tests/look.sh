#!/bin/bash
# Pictures of the window in a hidden session: tests/look.sh <folder under /tmp> <wallpaper> <program> [scene...]
# Uses a throwaway home with copies of a few wallpapers. Scenes: grid menu list home favourites compact split info tree main half narrow settings tabs order pins bar wallpaper terminal speed closing tui button
set -eu; cd "$(dirname "$0")/.."; out=$(realpath -m "$1"); wall=$2; bin=$(realpath "$3"); shift 3; h=$out/home
if [ ! -d "$h/Pictures" ]; then
  mkdir -p "$h"/{.config/eclipse,.cache/wallust,.local/share,Desktop,Documents/{Letters,Taxes},Downloads,Music,Pictures/{Dark,Light},Videos,Projects/{website,slab/{src,tests,assets}}}
  cp ~/.config/user-dirs.dirs "$h/.config/" 2>/dev/null || true; cp ~/.cache/wallust/colors.json "$h/.cache/wallust/" 2>/dev/null || true
  p=$h/Projects/slab; for f in Cargo.lock:48200 Cargo.toml:1100 main.rs:3400 README.md:5200 LICENSE:1100 release.tar.zst:6300000 song.flac:22000000 talk.mp4:3180000 manual.pdf:812000; do truncate -s "${f#*:}" "$p/${f%:*}"; done
  find -L ~/Pictures/Wallpapers -maxdepth 4 -type f \( -name '*.png' -o -name '*.jpg' \) -size -9M | sort | awk 'NR%5==1' | head -26 | xargs -d '\n' cp -t "$h/Pictures/"
  printf '# Website\n\nA small page about cranes.\n\n- index.html\n- style.css\n' > "$h/Projects/website/notes.md"
  printf '["%s","%s"]' "$h/Projects/slab" "$h/Pictures/Dark" > "$h/.config/eclipse/pins.json"
  mkdir -p "$h/.local/state/eclipse"; first=$(\ls "$h/Pictures" | grep png | sed -n 2p)
  printf '["%s","%s","%s","%s"]' "$h/Projects/website" "$h/Projects/slab/src" "$h/Pictures/$first" "$h/Projects/slab/manual.pdf" > "$h/.local/state/eclipse/bookmarks.json"
fi
# A pretend Umbra, set to the look named in UMBRA (clear, frosted, dark)
rm -rf "$h/.config/umbra-shell"
if [ -n "${UMBRA:-}" ]; then
  # Stands in for Umbra's own command, so nothing outside changes
  mkdir -p "$h/.config/scripts"; printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/umbra-asked"\n' "$out" > "$h/.config/scripts/umbra"; chmod +x "$h/.config/scripts/umbra"
  mkdir -p "$h/.config/umbra-shell" "$h/.local/state/umbra"; t=0.55; [ "$UMBRA" = dark ] && t=1
  echo "{\"bars\":{\"glass\":{\"style\":\"$UMBRA\"}}}" > "$h/.config/umbra-shell/config.json"; echo "{\"shade\":\"${SHADE:-#332314}\",\"tint\":$t}" > "$h/.local/state/umbra/glass.json"
fi
cat > "$out/shots" <<S
export PATH="$PATH"
awww-daemon >/dev/null 2>&1 & wall=\$!; sleep .7; awww img "$wall" -t none; sleep .5
mkfifo "$out/hands" 2>/dev/null; python3 "$PWD/tests/hands.py" < "$out/hands" > "$out/hands.log" 2>&1 & hands=\$!; exec 7> "$out/hands"
do_() { printf '%s\n' "\$@" >&7; sleep .5; }
shot() { sleep \${2:-.6}; grim "$out/\$1.png"; }
want() { [ -z "$*" ] || [[ " $* " == *" \$1 "* ]]; }
go() { do_ "key ctrl+l"; sleep .4; do_ "key ctrl+a" "text \$1" "key enter"; sleep .6; }
"$bin" "$h/Pictures" > "$out/app.log" 2>&1 & app=\$!; sleep 1.5; niri msg action set-column-width 1872; sleep .5; do_ "key ctrl+2"
want grid && { do_ "key home" "key right" "key right"; shot grid 1.5; }
want menu && { do_ "move 620 420" "down 2" "up 2"; shot menu; do_ "key esc"; }
want list && { go "$h/Projects/slab"; do_ "key ctrl+1" "key down" "key down"; shot list; do_ "key ctrl+2"; }
want home && { go "$h"; shot home; }
want favourites && { go eclipse:bookmarks; shot favourites; go "$h"; }
want compact && { go "$h/Projects/slab"; do_ "key ctrl+3" "key down"; shot compact; do_ "key ctrl+2"; }
want split && { go "$h/Projects/slab"; do_ "key f3"; go "$h/Pictures"; do_ "key right"; do_ "key right"; do_ "key right"; shot split 1.2; do_ "key f6"; do_ "key ctrl+1"; do_ "key down"; shot split-list 1; do_ "key f6"
  do_ "move 1580 222" "down 1"; do_ "move 1300 342"; do_ "move 700 800"; shot drag .3; do_ "up 1"; shot dragged 1; do_ "key f6"; do_ "key ctrl+2"; do_ "key f3"; }
want info && { go "$h/Pictures"; do_ "key f11"; do_ "key end"; shot info 1.5; go "$h/Projects/website"; do_ "key home"; shot info-text 1; go "$h/Projects/slab"; shot info-folder 1; do_ "key f3"; go "$h/Pictures"; do_ "key end"; shot everything 1.5; do_ "key f3" "key f11"; }
want tree && { go "$h/Projects/slab/src"; do_ "key f7"; shot tree 1.5; do_ "key f7"; }
want main && { do_ "move 234 87" "down 1" "up 1"; shot main; do_ "key esc"; }
want tabs && { shot tab-one; do_ "key ctrl+t"; go "$h/Music"; do_ "key ctrl+t"; go "$h/Projects/slab"; shot tabs 1
  do_ "move 650 38" "down 1" "move 600 38" "move 400 40"; do_ "move 200 40"; shot tab-drag .2; do_ "up 1"; shot tab-dropped 1; do_ "move 450 38" "down 2" "up 2"; shot tab-menu 1; do_ "key esc"
  for i in 1 2 3 4 5 6 7 8; do do_ "key ctrl+t"; done; niri msg action set-column-width 936; shot tabs-many 1; niri msg action set-column-width 1872; sleep .5; }
want order && { do_ "move 110 456" "down 1" "move 110 444" "move 110 390"; do_ "move 110 340"; shot order-drag .1; do_ "move 110 140"; do_ "move 110 100"; do_ "up 1"; shot order-dropped 1; cat "$h/.config/eclipse/settings.json" > "$out/order.json"; }
want pins && { go "$h/Pictures"; do_ "key ctrl+t"; go "$h/Projects/slab"; do_ "key ctrl+t"; go "$h/Music"; do_ "move 120 38" "down 2" "up 2"; shot pin-menu 1; do_ "move 205 149" "down 1" "up 1"; do_ "move 200 38" "down 2" "up 2"; sleep .5; do_ "move 285 149" "down 1" "up 1" "move 900 600"; shot pins 1; cat "$h/.config/eclipse/settings.json" > "$out/pins.json"; }
want bar && { go "$h/Pictures"; do_ "key ctrl+shift+p"; shot bar 1; do_ "text new"; shot bar-new 1; do_ "key down" "key enter"; shot bar-ran 1; do_ "key esc"; do_ "key ctrl+shift+p" "text appear" "key enter"; shot bar-settings 1.5; }
want wallpaper && { go "$h/Pictures"; do_ "move 720 160" "down 2" "up 2"; shot wallpaper 1; do_ "move 800 408" "down 1" "up 1"; shot wallpaper-set .8; }
want closing && { for f in Documents Music Videos Projects/slab Projects/website; do do_ "key ctrl+t"; go "$h/\$f"; done; do_ "move 1239 45"; shot closing-0 1; for i in 1 2 3 4; do do_ "down 1" "up 1"; shot closing-\$i .1; done; do_ "move 900 600"; shot closing-away 1; }
want speed && { ticks() { awk '{print \$14+\$15}' /proc/\$1/stat; }; n=\$(pgrep -f "^niri .*$out/inner" | head -1); go "$h/Pictures"; a=\$(ticks \$app); b=\$(ticks \$n); for i in \$(seq 1 400); do printf 'move %d 500\\n' \$((400 + i * 3)) >&7; sleep .016; done; sleep .5; echo "$UMBRA: eclipse \$((\$(ticks \$app) - a)) ticks, \$(cat /proc/\$n/comm) \$((\$(ticks \$n) - b)) ticks" > "$out/speed"; }
want terminal && { mkdir -p "$h/.config/ghostty"; cp "$HOME/.config/ghostty/config" "$h/.config/ghostty/" 2>/dev/null; cp "$HOME/.zshrc" "$h/" 2>/dev/null; ln -sfn "$HOME/.local/share/fonts" "$h/.local/share/fonts"; go "$h/Projects/slab"; do_ "key f4"; sleep 1.5; do_ "text ls -la --color" "key enter"; shot term 1; go_() { do_ "move 90 415" "down 1" "up 1"; }; go_; shot term-follow 2
  do_ "move 900 850" "down 1" "up 1" "text cd ../Music" "key enter"; shot term-moved 2; do_ "text top" "key enter"; shot term-top 1.5; niri msg action close-window; shot term-ask 1; do_ "key esc" "move 900 850" "down 1" "up 1" "key q"; do_ "key f4"; shot term-hidden 1; }
want tui && { mkdir -p "$h/.config/ghostty"; cp "$HOME/.config/ghostty/config" "$HOME/.config/ghostty/colors" "$h/.config/ghostty/" 2>/dev/null; ln -sfn "$HOME/.local/share/fonts" "$h/.local/share/fonts"; niri msg action close-window; sleep .5
  ghostty --gtk-single-instance=false -e "$bin" -t "$h/Pictures" > "$out/ghostty.log" 2>&1 & gh=\$!; sleep 3; niri msg action set-column-width 1872; sleep 1; do_ "key j" "key j" "key j" "key j" "key j"; shot tui-picture 1.5; do_ "key space" "key space" "key t"; go_t() { do_ "key b"; }; go_t; shot tui-places 1; do_ "key esc" "key h" "key g"; do_ "key f1"; shot tui-keys 1; do_ "key esc"; go_t; do_ "key end" "key enter"; shot tui-text 1; do_ "key 1"; do_ "key shift+d"; shot tui-ask 1; do_ "key n"; do_ "key q" "key q"; sleep 1; ls "$h/Pictures" | wc -l > "$out/tui-left"; kill \$gh 2>/dev/null; }
want button && { go "$h/Projects/slab"; do_ "move 1805 88"; do_ "down 2" "up 2"; shot button-menu 1; do_ "key esc" "move 1805 88" "down 1" "up 1"; sleep 1.5; do_ "text $bin -t" "key enter"; shot button-inside 2; do_ "key j" "key j" "key q"; shot button-after 1; do_ "move 1805 88" "down 2" "up 2"; do_ "move 1770 200" "down 1" "up 1"; shot button-version 4; niri msg windows > "$out/windows"; }
want half && { niri msg action set-column-width 936; shot half 1; }
want narrow && { niri msg action set-column-width 468; shot narrow 1; niri msg action set-column-width 1872; sleep .5; }
want settings && { do_ "key ctrl+,"; shot settings 1; niri msg windows > "$out/windows"; }
kill \$app \$wall \$hands; exec 7>&-; wait \$wall
S
sed -i 's/"key ctrl+,"/"key ctrl+comma"/' "$out/shots"
tests/hidden.sh "$out" bash "$out/shots"; cat "$out/app.log"
