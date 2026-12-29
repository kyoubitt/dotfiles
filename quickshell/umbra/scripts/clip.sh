#!/bin/bash
# clip.sh: small jobs on a finished video, for the card after a recording and the side panel.
#   look FILE DIR N     length, width and height on one line, then "first" when DIR/0.jpg is there and "all" when
#                       DIR/1.jpg to N.jpg are, spread along the video
#   thumb FILE          prints a cached small picture of it
#   cut FILE FROM TO    a new video with only that stretch; prints its path
#   gif FILE FROM TO    the same as a GIF, 15 pictures a second, 720 wide at most; prints its path
set -eo pipefail
ff() { ffmpeg -nostdin -v error -y "$@"; }
free() { local p="$1.$2" n=2; while [ -e "$p" ]; do p="$1 $n.$2"; n=$((n + 1)); done; printf '%s' "$p"; }
f=$2
case $1 in
look)
    mkdir -p "$3"
    len=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")
    size=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of default=nw=1:nk=1 "$f" | xargs)
    echo "$len $size"
    ff -i "$f" -frames:v 1 -vf scale=480:-2 -q:v 4 "$3/0.jpg"; echo first
    for i in $(seq "$4"); do
        ff -ss "$(LC_ALL=C awk "BEGIN{print $len*($i-0.5)/$4}")" -i "$f" -frames:v 1 -vf scale=480:-2 -q:v 4 "$3/$i.jpg" &
    done
    wait
    echo all;;
thumb)
    d=${XDG_CACHE_HOME:-$HOME/.cache}/umbra/videos; mkdir -p "$d"
    p=$d/$(printf '%s' "$f$(stat -c %Y "$f")" | md5sum | cut -c1-32).jpg
    [ -s "$p" ] || ff -ss 0.5 -i "$f" -frames:v 1 -vf scale=320:-2 -q:v 5 "$p" || true
    [ -s "$p" ] || ff -i "$f" -frames:v 1 -vf scale=320:-2 -q:v 5 "$p"
    echo "$p";;
cut)
    o=$(free "${f%.*} cut" mp4)
    ff -ss "$3" -to "$4" -i "$f" -c:v libx264 -preset veryfast -crf 18 -c:a aac -movflags +faststart -f mp4 "$o.part" && mv "$o.part" "$o" || { rm -f "$o.part"; exit 1; }
    echo "$o";;
gif)
    o=$(free "${f%.*}" gif)
    ff -ss "$3" -to "$4" -i "$f" -filter_complex "fps=15,scale='min(720,iw)':-2:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" -f gif "$o.part" && mv "$o.part" "$o" || { rm -f "$o.part"; exit 1; }
    echo "$o";;
*) exit 2;;
esac
