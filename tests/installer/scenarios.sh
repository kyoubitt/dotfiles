#!/usr/bin/env bash
# What the window relies on, played in the box, two at a time: scenarios.sh [name]...
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
[[ $# -gt 0 ]] || set -- fresh without update offline full password optional required halfway restore
renice -n 19 $$ > /dev/null
for name in "$@"; do
  while [[ $(jobs -rp | wc -l) -ge 2 ]]; do wait -n; done
  "$here/box.sh" --new "$work/$name"
  { timeout 120 "$here/box.sh" "$work/$name" python3 -I /mnt/umbra/tests/installer/drive.py "$name" > "$work/$name.out" 2>&1 || echo "$name" >> "$work/bad"; } &
done
wait
for name in "$@"; do cat "$work/$name.out"; done
[[ ! -e "$work/bad" ]]
