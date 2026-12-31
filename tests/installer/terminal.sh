#!/usr/bin/env bash
# The terminal installer has to do and say what it did before there was a window: terminal.sh [--record]
# golden/ was recorded with the install.sh from before the graphical installer.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
script=/mnt/umbra/install.sh; [[ "${1:-}" != --record ]] || script="${2:-/mnt/umbra/install.sh}"

one() { # one <name> <what to pretend> <options>
  local box="$work/$1"; "$here/box.sh" --new "$box"; : > "$box/fake/nopass"
  (cd "$box/fake" && eval "$2"); mkdir -p "$box/home/.config/niri" "$box/home/.config/fish"; echo mine > "$box/home/.config/niri/config.kdl"; echo mine > "$box/home/.config/fish/config.fish"
  if [[ -z "${4:-}" ]]; then "$here/box.sh" "$box" bash "$script" ${3:-} > "$work/$1.out" 2>&1 < /dev/null
  # typed into a terminal
  else "$here/box.sh" "$box" script -qec "bash $script ${3:-}" /dev/null <<< "$4" > "$work/$1.out" 2>&1; fi
  { echo "exit $?"; cat "$work/$1.out"; echo "--- asked for"; cat "$box/fake/calls"; echo "--- in home"; (cd "$box/home" && find . \( -type l -printf '%p -> %l\n' \) -o \( -type f -printf '%p\n' \) | sort); } |
    sed -E "s/[0-9]{8}_[0-9]{6}/DATE/g; s/$(id -un)/USER/g; s/$(id -gn)/USER/g; s/tmp\.[A-Za-z0-9]{10}/TMP/g; s/installer 5[.0-9]*/installer VERSION/; /\.before-umbra/d" > "$work/$1.txt"
}
renice -n 19 $$ > /dev/null
room() { while [[ $(jobs -rp | wc -l) -ge 2 ]]; do wait -n; done; } # two at a time
room; one plain "" &
room; one update "" --update &
room; one yes "echo gdm.service > login" --yes &
room; one themes "echo /usr/bin/fish > shell" --themes &
room; one offline ": > offline" --yes &
room; one broken "echo niri > broken" --yes &
room; one optional "echo cava > broken" --yes &
room; one help "" --help &
room; one full "echo 1500 > free" --yes &
room; one typed "echo gdm.service > login" "" $'n\ny\nn' &
wait
bad=0
for f in "$work"/*.txt; do
  name="$(basename "$f")"
  if [[ "${1:-}" == --record ]]; then cp "$f" "$here/golden/$name"; elif ! diff -u "$here/golden/$name" "$f"; then echo "terminal: $name is different"; bad=1; fi
done
exit $bad
