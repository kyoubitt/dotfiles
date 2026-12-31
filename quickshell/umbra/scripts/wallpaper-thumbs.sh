#!/usr/bin/env bash
# Thumbnails for the wallpaper picker, so it never has to decode the original (up to 13 MB each).
# Prints the hash of every thumbnail that exists (first) or gets made (as it is made), the current
# wallpaper first. ~/.cache/umbra/wallpaper-thumbs/<md5 of the path>.jpg, 1100x620 at most.
src="${1:-$HOME/Pictures/Wallpapers}"
cur="${2:-}"
out="$HOME/.cache/umbra/wallpaper-thumbs"
mkdir -p "$out"

hash() { printf '%s' "$1" | md5sum | cut -d' ' -f1; }
make() {
  local f="$1" h t
  h="$(hash "$f")"; t="$out/.$h.$$.jpg"         # moved into place when it is whole
  case "${f,,}" in
    *.mp4 | *.webm | *.mkv) nice -n 19 ffmpeg -v error -y -i "$f" -frames:v 1 -vf "scale=1100:620:force_original_aspect_ratio=decrease" -q:v 3 "$t" < /dev/null 2> /dev/null ;;
    *) nice -n 19 vipsthumbnail "$f" -s 1100x620 -o "$t[Q=82]" 2> /dev/null || nice -n 19 magick "$f[0]" -thumbnail 1100x620 -quality 82 "$t" 2> /dev/null ;;
  esac
  if [[ -s "$t" ]] && mv -f "$t" "$out/$h.jpg"; then echo "$h"; else rm -f "$t"; fi
}
export -f hash make
export out

# one look at all of them in one go: a process per picture took a second each time the picker opened.
# The slash matters: ~/Pictures/Wallpapers is a link into the repo, and a bare link is not entered.
exec 4>&1
mapfile -d '' -t todo < <(python3 - "${src%/}/" "$cur" "$out" 3>&1 >&4 << 'PY'
import hashlib, os, sys
src, cur, out = sys.argv[1:]
have, todo = [], []
for where, _, files in os.walk(src):
    for f in files:
        if f.startswith('.') or not f.lower().endswith(('.png', '.jpg', '.jpeg', '.webp', '.mp4', '.webm', '.mkv')): continue
        p = os.path.join(where, f); h = hashlib.md5(os.fsencode(p)).hexdigest()
        try: made, new = os.stat(f'{out}/{h}.jpg'), os.stat(p).st_mtime_ns
        except OSError: todo.append(p); continue
        have.append(h) if made.st_size and made.st_mtime_ns >= new else todo.append(p)
if have: print(*have, sep='\n', flush=True)
todo.sort(key=lambda p: p != cur)
with os.fdopen(3, 'wb') as f: f.write(b''.join(os.fsencode(p) + b'\0' for p in todo))
PY
)

if (( ${#todo[@]} > 0 )); then
  printf '%s\0' "${todo[@]}" | xargs -0 -P3 -n1 bash -c 'make "$0"'
fi
exit 0
