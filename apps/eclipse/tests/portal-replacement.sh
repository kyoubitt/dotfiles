#!/bin/sh
# Run with: sh tests/portal-replacement.sh target/debug/eclipse
# Use a private bus so the real desktop never receives these requests.
exec dbus-run-session -- sh -eus -- "$1" <<'TEST'
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cp "$1" "$dir/eclipse"
export ECLIPSE_TEST_LOG="$dir/log"
"$dir/eclipse" --portal &
pid=$!
trap 'kill "$pid" 2>/dev/null || :; wait "$pid" || :; rm -rf "$dir"' EXIT
name=org.freedesktop.impl.portal.desktop.eclipse
gdbus wait --session --timeout 5 "$name"

# Replace the executable before the first request. The stub avoids opening a GUI.
cat > "$dir/new" <<'STUB'
#!/bin/sh
echo "$1" >> "$ECLIPSE_TEST_LOG"
echo file:///tmp/example
STUB
chmod +x "$dir/new"
mv "$dir/new" "$dir/eclipse"
result=$(gdbus call --session --dest "$name" --object-path /org/freedesktop/portal/desktop \
    --method org.freedesktop.impl.portal.FileChooser.OpenFile /test/request app '' Test '{}')
echo "$result"
echo "$result" | grep -Fq 'file:///tmp/example'
grep -Fxq -- '--chooser' "$ECLIPSE_TEST_LOG"
gdbus call --session --dest "$name" --object-path /org/freedesktop/FileManager1 \
    --method org.freedesktop.FileManager1.ShowFolders "['file:///tmp']" ''
for i in $(seq 1 50); do
    if grep -Fxq /tmp "$ECLIPSE_TEST_LOG"; then exit 0; fi
    sleep 0.1
done
echo 'ShowFolders did not launch the replacement' >&2
exit 1
TEST
