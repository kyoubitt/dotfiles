#!/bin/bash
# Every check. The tests get a throwaway home, so your settings and trash are never touched.
set -u; cd "$(dirname "$0")/.."; home=$(mktemp -d /tmp/eclipse-tests.XXXX); trap 'rm -rf "$home"' EXIT
mkdir -p "$home"/{.config,.cache,.local/share,.local/state}
cargo test --profile quick --no-run --message-format short 2>&1 | grep -vE '^ *(Compiling|Finished)' ; [ "${PIPESTATUS[0]}" = 0 ] || exit 1
exe=$(cargo test --profile quick --no-run --message-format json 2>/dev/null | grep -o '"executable":"[^"]*"' | tail -1 | cut -d'"' -f4)
env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME HOME="$home" timeout 150 "$exe" "$@" 2>&1 | grep -vE '\.\.\. ok$'
