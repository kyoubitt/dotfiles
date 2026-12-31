#!/usr/bin/env bash
# Checks everything that can be checked without a desktop: ./tests/check.sh
# The same runs on GitHub for every push (.github/workflows/check.yml).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
bad=0
fail() { printf '  ✗ %s\n' "$*"; bad=1; }
step() { printf '%s\n' "$*"; }
files() { find . \( -path ./.git -o -path ./wallpapers -o -path ./.enola \) -prune -o -type f "$@" -print0; }

step "Shell scripts"
while IFS= read -r -d '' f; do
  case "$(head -c 40 "$f" | head -1)" in
    *bash*) bash -n "$f" || fail "$f" ;;
    '#!/bin/sh'* | *'env sh') sh -n "$f" || fail "$f" ;;
  esac
done < <(files \( -name '*.sh' -o -path './local-bin/*' -o -path './scripts/*' -o -name umbra-audio \))

step "Python"
while IFS= read -r -d '' f; do
  python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])' "$f" || fail "$f"
done < <(files -name '*.py')

step "JSON"
while IFS= read -r -d '' f; do jq empty "$f" || fail "$f"; done < <(files -name "*.json" -not -path "./matugen/templates/*")

step "QML"
qmllint="$(command -v qmllint6 || command -v /usr/lib/qt6/bin/qmllint || command -v qmllint)"
if [[ -n "$qmllint" ]]; then
  # only what stops a file from loading: the linter can't see Quickshell's own types
  out="$(files -name '*.qml' | xargs -0 -P "$(nproc)" -n 25 "$qmllint" 2>&1 | grep -iE 'syntax\]|syntax error|expected token|failed to parse')"
  [[ -z "$out" ]] || fail "$out"
  while read -r dir; do
    # every file a qmldir names has to be there
    while read -r f; do [[ -e "$dir/$f" ]] || fail "$dir/qmldir names $f, which is missing"; done < <(grep -oE '[A-Za-z0-9_/.-]+\.(qml|js)$' "$dir/qmldir")
  done < <(find quickshell/umbra -name qmldir -printf '%h\n')
else step "  · qmllint is not installed, skipped"; fi

step "niri"
if command -v niri > /dev/null; then niri validate -c niri/config.kdl > /dev/null 2>&1 || { niri validate -c niri/config.kdl; fail niri/config.kdl; }
else step "  · niri is not installed, skipped"; fi

step "Packages"
# a name and what it is for on every line, under a heading, and no name twice
out="$(awk '/^#/ || !NF {next} /^\[/ {part = $0; seen[part]++; next}
  !part || NF < 2 || names[$1]++ {print "packages.txt:" FNR ": " $0}
  END {n = split("[required] [optional] [fingerprint]", need, " "); for (i = 1; i <= n; i++) if (!seen[need[i]]) print "packages.txt has no " need[i]}' packages.txt)"
[[ -z "$out" ]] || fail "$out"

step "Wallpaper picker"
python3 tests/wallpapers.py > /dev/null || { python3 tests/wallpapers.py; fail tests/wallpapers.py; }

step "README and credits"
while read -r f; do [[ -e "$f" ]] || fail "README.md or CREDITS.md points to $f, which is missing"; done < <(grep -hoE '\]\([^)#:]+\)|src="[^":]+"' README.md CREDITS.md | sed -E 's/^\]\(|\)$|^src="|"$//g')

[[ $bad -eq 0 ]] && echo "All good" || echo "Something is wrong, see ✗ above"
exit $bad
