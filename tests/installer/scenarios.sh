#!/usr/bin/env bash
# What the window relies on, played in the box, all at once: scenarios.sh [name]...
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
[[ $# -gt 0 ]] || set -- fresh without update offline full password optional required halfway restore
for name in "$@"; do
  "$here/box.sh" --new "$work/$name"
  { timeout 120 "$here/box.sh" "$work/$name" python3 -I /mnt/umbra/tests/installer/drive.py "$name" > "$work/$name.out" 2>&1 || echo "$name" >> "$work/bad"; } &
done
wait
for name in "$@"; do cat "$work/$name.out"; done
[[ ! -e "$work/bad" ]]
