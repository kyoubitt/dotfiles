#!/usr/bin/env bash
# Checks everything that can be checked without a desktop: ./tests/check.sh [--all]
# The same runs on GitHub for every push (.github/workflows/check.yml).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
all="${1:-}" # --all: also every walk through the installer's window, some minutes longer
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
done < <(files \( -name '*.sh' -o -path './local-bin/*' -o -path './scripts/*' -o -name umbra-audio -o -path './installer/open' -o -path './installer/run' -o -path './installer/askpass' -o -path './tests/installer/stub' \))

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

# the settings are only there for a file that brings them in: without it a whole list or property is silently empty
while read -r f; do grep -qE '^import qs\.modules\.common( |$)' "$f" || fail "$f uses Config.options without: import qs.modules.common"; done < <(grep -rlE '(^|[^.A-Za-z])Config\.options' quickshell/umbra --include='*.qml' | grep -vE '/modules/common/[^/]+$')

step "niri"
if command -v niri > /dev/null; then niri validate -c niri/config.kdl > /dev/null 2>&1 || { niri validate -c niri/config.kdl; fail niri/config.kdl; }
else step "  · niri is not installed, skipped"; fi

step "Packages"
# a name and what it is for on every line, under a heading, and no name twice
out="$(awk '/^#/ || !NF {next} /^\[/ {part = $0; seen[part]++; next}
  !part || NF < 2 || names[$1]++ {print "packages.txt:" FNR ": " $0}
  END {n = split("[required] [optional] [fingerprint]", need, " "); for (i = 1; i <= n; i++) if (!seen[need[i]]) print "packages.txt has no " need[i]}' packages.txt)"
[[ -z "$out" ]] || fail "$out"

! grep -nE '^ *command *=' ghostty/config || fail "ghostty/config starts a shell of its own: a new install may not have it"

step "Wallpaper picker"
python3 tests/wallpapers.py > /dev/null || { python3 tests/wallpapers.py; fail tests/wallpapers.py; }

step "Installer"
# each preview has its pictures, and a wallpaper that is really there
while read -r _ _ file; do
  name="$(basename "${file%.*}")"
  [[ -f "installer/previews/$name.jpg" && -f "installer/previews/$name-soft.jpg" ]] || fail "installer/previews has no pictures of $name"
  [[ ! -d wallpapers || -f "wallpapers/$file" ]] || fail "installer/previews/list names $file, which is missing"
done < <(grep -E '^#[0-9A-Fa-f]{6} ' installer/previews/list)
[[ ! -d wallpapers ]] || [[ "$(git ls-files -z wallpapers | xargs -0 stat -c %s | awk '{s += $1} END {printf "%d", s}')" == "$(sed -n 's/^# bytes //p' installer/previews/list)" ]] || fail "The wallpapers have changed: run installer/previews/make.sh"
# the rest runs in a closed box (tests/installer/box.sh), where nothing can reach this computer
if command -v bwrap > /dev/null && command -v script > /dev/null && bwrap --ro-bind / / --unshare-all true 2> /dev/null; then
  names=(terminal.sh scenarios.sh start.sh window.sh) out="$(mktemp -d)"
  for name in "${names[@]}"; do
    walks=(); [[ $name != window.sh || "$all" == --all ]] || walks=(ask still)
    tests/installer/$name "${walks[@]}" > "$out/$name" 2>&1 || { cat "$out/$name"; fail "tests/installer/$name"; } # one after the other
  done
  rm -rf "$out"
else step "  · bubblewrap can't run here, so installing wasn't tried out"; fi

step "README and credits"
while read -r f; do [[ -e "$f" ]] || fail "README.md or CREDITS.md points to $f, which is missing"; done < <(grep -hoE '\]\([^)#:]+\)|src="[^":]+"' README.md CREDITS.md | sed -E 's/^\]\(|\)$|^src="|"$//g')

[[ $bad -eq 0 ]] && echo "All good" || echo "Something is wrong, see ✗ above"
exit $bad
