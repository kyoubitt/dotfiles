#!/usr/bin/env bash
# Builds and runs the tests in a throwaway folder. Once as you, and once more with a 4 MB drive to fill up, which only
# this script can see.
set -eu
here=$(cd "$(dirname "$0")" && pwd) work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cd "$work" && qmake6 "$here/tests.pro" > /dev/null && make -j"$(nproc)" 2>&1 | grep -E 'error|warning' || true
export QT_FORCE_STDERR_LOGGING=1
./fsx_test "$@"
mkdir small && unshare -rm bash -c 'mount -t tmpfs -o size=4m none small && FSX_SMALL="$PWD/small" ./fsx_test fullDrive'
