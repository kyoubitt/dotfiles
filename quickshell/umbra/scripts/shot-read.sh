#!/bin/bash
# shot-read.sh: what is written in a picture. Everything happens on this computer.
#   text FILE   copies the text; prints "ok" or "guess" (the language is not installed) and the text, or "none", or "missing"
#   code FILE   prints what a QR code or barcode says, nothing when there is none
set -u
f=$2
case $1 in
text)
    command -v tesseract > /dev/null || { echo missing; exit; }
    have=$(tesseract --list-langs 2> /dev/null | tail -n +2)
    case ${LANG:-} in de*) own=deu;; fr*) own=fra;; es*) own=spa;; it*) own=ita;; pt*) own=por;; nl*) own=nld;; pl*) own=pol;; ru*) own=rus;; uk*) own=ukr;; tr*) own=tur;; sv*) own=swe;; ja*) own=jpn;; ko*) own=kor;; zh*) own=chi_sim;; af*) own=afr;; *) own=eng;; esac
    with="" how=ok
    for l in $own eng; do grep -qx "$l" <<< "$have" && [[ "+$with+" != *"+$l+"* ]] && with+="${with:++}$l"; done
    if [ -z "$with" ]; then how=guess; with=$(grep -vx 'osd\|equ' <<< "$have" | head -3 | paste -sd+); fi
    [ -n "$with" ] || { echo missing; exit; }
    # letters of a screen are small, and often light on dark: larger, grey and dark on light reads best
    read -r w h mean < <(magick "$f" -format '%w %h %[fx:mean]\n' info:) || { echo none; exit; }
    big=100; [ "$w" -lt 2600 ] && big=200; [ "$w" -lt 900 ] && big=300
    dark=(); LC_ALL=C awk "BEGIN{exit !($mean < 0.5)}" && dark=(-negate)
    way=3; [ "$h" -lt 140 ] && way=6
    text=$(magick "$f" -alpha off -colorspace gray "${dark[@]}" -resize "$big%" -normalize -bordercolor white -border 20 -depth 8 pgm:- | OMP_THREAD_LIMIT=2 tesseract - - -l "$with" --psm $way 2> /dev/null | sed 's/[[:space:]]*$//' | cat -s)
    text="${text#"${text%%[![:space:]]*}"}"
    [[ "$text" =~ [[:alnum:]] ]] || { echo none; exit; }
    printf '%s' "$text" | wl-copy > /dev/null 2>&1
    printf '%s\n%s\n' "$how" "$text";;
code)
    command -v zbarimg > /dev/null || exit 0
    timeout 5 zbarimg -q --raw --nodbus "$f" 2> /dev/null | head -c 2000;;
esac
exit 0
