#!/usr/bin/env python3
"""Draws the eclipse fastfetch shows, in the wallpaper's accent: logo.py [colour] [file]. Needs python-pillow and python-numpy."""
import json, os, sys
import numpy as np
from PIL import Image
cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
try: colour = sys.argv[1] if len(sys.argv) > 1 else json.load(open(cache + "/wallust/colors.json"))["colors"]["color4"]
except (OSError, ValueError, KeyError): colour = "#ffa620"
out = sys.argv[2] if len(sys.argv) > 2 else cache + "/umbra/fetch.png"
c = np.array([int(colour.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)], float)
c *= 255 / max(c.max(), 1)                                     # as bright as it gets, the hue stays
white = c + (255 - c) * .8
N, SS = 440, 2
y, x = (np.mgrid[0:N * SS, 0:N * SS] + .5) / SS - N / 2
R = 114; d = np.hypot(x, y) / R; a = np.arctan2(y, x)
# the corona: long streamers at the sides, short ones at the poles, finer rays between them
rng = np.random.default_rng(7)
rays = sum(np.cos(k * a + p) * w for k, p, w in zip((2, 3, 5, 7, 11, 17, 23, 31), (.5, 1.1, 2.6, .3, 4.0, 1.9, 5.2, .8), (.34, .16, .15, .12, .09, .07, .05, .04)))
reach = .20 + .13 * np.clip(rays + .55, 0, 2)
corona = np.where(d < 1, 0, .62 * np.exp(-np.maximum(d - 1, 0) / reach) + .34 * np.exp(-np.maximum(d - 1, 0) / .05))
corona *= np.clip((1.92 - d) / .35, 0, 1)                       # gone before the picture ends
turn = np.clip(np.cos(a + .82), 0, 1)                          # brightest at the upper right
rim = np.exp(-((d - 1.004) / (.010 + .020 * turn ** 10)) ** 2) * (.5 + .5 * turn ** 3)
bx, by = np.cos(-.82) * 1.01, np.sin(-.82) * 1.01              # the last bead of sunlight
b = np.hypot(x / R - bx, y / R - by)
bead = np.exp(-(b / .055) ** 2) + .42 * np.exp(-b / .13)
u, v = (x / R - bx), (y / R - by)
bead += .5 * (np.exp(-np.abs(v) / .008 - np.abs(u) / .20) + np.exp(-np.abs(u) / .008 - np.abs(v) / .20))
rgb = corona[..., None] * c + rim[..., None] * white + bead[..., None] * (c + (255 - c) * .93)
alpha = np.clip(rgb.max(2), 0, 255); col = rgb / np.maximum(rgb.max(2), 1e-6)[..., None] * 255
moon = np.clip((1 - d) * R + .5, 0, 1)                         # black, also on a see-through terminal
alpha = np.maximum(alpha, moon * 255); col = np.where((moon > 0)[..., None], rgb.clip(0, 255), col)
im = np.dstack([col, alpha]).reshape(N, SS, N, SS, 4).mean((1, 3))
os.makedirs(os.path.dirname(out), exist_ok=True)
Image.fromarray(np.clip(im, 0, 255).round().astype("uint8"), "RGBA").save(out + ".new", "PNG"); os.replace(out + ".new", out)
