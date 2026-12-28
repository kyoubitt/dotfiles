#!/bin/bash
# Paints niri's focus line with the wallpaper's accent (wallust color4, a bit brighter).
# Without a valid palette it leaves the config alone: an empty colour makes niri reject the whole file.
python3 - "$HOME/.cache/wallust/colors.json" "$HOME/.config/niri/config.kdl" << 'EOF' || exit 0
import json, re, sys

palette, config = sys.argv[1:]
try:
    accent = json.load(open(palette))["colors"]["color4"]
except (OSError, ValueError, KeyError) as e:
    sys.exit(f"[sync-colors] no usable wallust palette, niri config left alone: {e}")
if not re.fullmatch(r"#[0-9a-fA-F]{6}", accent):
    sys.exit(f"[sync-colors] not a colour: {accent!r}, niri config left alone")

rgb = [min(255, int(int(accent[i:i + 2], 16) * 1.3)) for i in (1, 3, 5)]
colour = "#" + "".join(f"{v:02X}" for v in rgb) + "bb"
text = open(config).read()
new = re.sub(r'(?<!in)(active-color) "[^"]*"', rf'\1 "{colour}"', text)
if new != text:
    open(config, "w").write(new)
EOF
niri msg action load-config-file > /dev/null 2>&1 || true
