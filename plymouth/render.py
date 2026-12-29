#!/usr/bin/env python3
"""Draws the pictures of the boot screen and of the boot menu: render.py [colour, e.g. ffa620] [folder]
Needs python-pillow, python-numpy and Google Sans Flex. umbra-boot calls it with the colour of your wallpaper.
The ring is the one the power menu closes to (quickshell/umbra/modules/bars/Eclipse.qml at radius 96), so the light never leaves the screen."""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
light = np.array([int((sys.argv[1] if len(sys.argv) > 1 else "ffa620").lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)], float)
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "umbra")
os.makedirs(out, exist_ok=True)
R = 96
white = light + (255 - light) * .45
FONT = "/usr/share/fonts/TTF/GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf"

def grid(size, r, cx=None, cy=None, ss=3):
    y, x = np.mgrid[0:size[1] * ss, 0:size[0] * ss].astype(float); x = (x + .5) / ss; y = (y + .5) / ss
    x -= size[0] / 2 if cx is None else cx; y -= size[1] / 2 if cy is None else cy
    return x / r, y / r, np.hypot(x, y) / r

def down(rgb, ss=3):                       # rgb is light on black
    h, w = rgb.shape[0] // ss, rgb.shape[1] // ss
    return rgb.reshape(h, ss, w, ss, 3).mean((1, 3))

def halo(d, strength=1.0):                 # the gradient round the moon
    k = np.interp(d, [1.0, 1.0001, 1.3, 1.375, 1.875], [0, .5, .22, .13, 0]) * strength
    return k[..., None] * light

def eclipse(size, r, cx=None, cy=None, ss=3):
    x, y, d = grid(size, r, cx, cy, ss); px = 1 / r
    im = halo(d)
    im[d < 1] = 0
    rim = np.abs(d - 1) < .0175
    im[rim] = im[rim] * .45 + light * .55
    a = np.degrees(np.arctan2(y, x)); arc = (np.abs(d - 1) < .045) & (a > -78) & (a < -12)
    for t in (-78, -12):                   # round ends
        arc |= np.hypot(x - np.cos(np.radians(t)), y - np.sin(np.radians(t))) < .045
    im[arc] = white
    return down(im, ss)

def save(name, rgb):
    """Light on black, kept as light with transparency: it can fade and lie over other light."""
    rng = np.random.default_rng(1); a = np.clip(rgb.max(2), 0, 255)
    col = rgb / np.maximum(a, 1e-6)[..., None] * 255
    a = np.clip(a + rng.random(a.shape) - .5, 0, 255)                       # no bands in the dark
    Image.fromarray(np.dstack([np.clip(col, 0, 255), a]).round().astype("uint8"), "RGBA").save(f"{out}/{name}.png", optimize=True)

BOX = (440, 440)
save("eclipse", eclipse(BOX, R))
# the sun: a bright disc, whiter in the middle, with a wide glow
x, y, d = grid(BOX, R)
disc = np.clip((1 - d) * R + .5, 0, 1)[..., None] * (light + (255 - light) * np.clip(.75 - .5 * d ** 3, 0, 1)[..., None])
glow = np.clip(1 - (d - 1) / 1.25, 0, 1)[..., None] ** 2.6 * light * .62
save("sun", down(np.where(d[..., None] < 1, disc, glow)))
# the moon: black, a little larger than the sun's disc so no edge of it is left
s = 2 * R + 6; m = Image.new("L", (s * 4, s * 4)); ImageDraw.Draw(m).ellipse((0, 0, s * 4 - 1, s * 4 - 1), fill=255)
moon = Image.new("RGBA", (s, s), (0, 0, 0, 255)); moon.putalpha(m.resize((s, s), Image.LANCZOS)); moon.save(f"{out}/moon.png", optimize=True)

def word(name, text, size=17, alpha=217, weight=450):
    f = ImageFont.truetype(FONT, size)
    axes = f.get_variation_axes(); pick = {"Weight": weight, "Roundness": 100}
    f.set_variation_by_axes([pick.get(a["name"].decode() if isinstance(a["name"], bytes) else a["name"], a["default"]) for a in axes])
    b = f.getbbox(text); im = Image.new("RGBA", (b[2] + 8, size + 14))
    ImageDraw.Draw(im).text((4, 4), text, font=f, fill=(255, 255, 255, alpha)); im.save(f"{out}/{name}.png", optimize=True)
for name, text in {
    "up-1": "Waking up", "up-2": "Getting things ready", "up-3": "Almost there",
    "off-0": "See you soon", "off-1": "Closing your apps", "off-2": "Saving everything", "off-3": "See you soon",
    "again-0": "Back in a second", "again-3": "Back in a second", "wait": "Still waiting on something. Press Esc to see what",
    "work": "Installing updates. Keep it plugged in",
}.items(): word(name, text)
K = 4
pill = Image.new("RGBA", (360 * K, 54 * K)); g = ImageDraw.Draw(pill)
g.rounded_rectangle((K, K, 359 * K, 53 * K), 26 * K, fill=(255, 255, 255, 24), outline=(*map(int, light), 190), width=int(1.5 * K)); pill.resize((360, 54), Image.LANCZOS).save(f"{out}/field.png")
dot = Image.new("RGBA", (12 * K, 12 * K)); ImageDraw.Draw(dot).ellipse((K, K, 11 * K, 11 * K), fill=(255, 255, 255, 235)); dot.resize((12, 12), Image.LANCZOS).save(f"{out}/dot.png")

# the boot menu's picture: a large dim eclipse rising from the lower edge, so the list above it stays easy to read
W, H = 1920, 1080
x, y, d = grid((W, H), 620, 960, 1310, 2)
turn = np.clip(np.cos(np.arctan2(y, x) + np.radians(68)), 0, 1)           # brightest at the upper right, like the small one
edge = np.exp(-((d - 1) / (.0022 + .004 * turn ** 6)) ** 2)[..., None] * (light * .35 + white * .75 * turn[..., None] ** 5)
air = np.where(d < 1, 0, np.exp(-np.maximum(d - 1, 0) / .09) * .30 + np.exp(-np.maximum(d - 1, 0) / .32) * .10)[..., None] * light * (.35 + .65 * turn[..., None] ** 2)
big = down(edge + air, 2)
rng = np.random.default_rng(2)
Image.fromarray(np.clip(big + rng.random((H, W, 1)) - .5, 0, 255).round().astype("uint8"), "RGB").save(f"{out}/menu.png", optimize=True)
