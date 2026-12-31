#!/usr/bin/env python3
"""Draws the pictures of the boot screen and of the boot menu: render.py [colour, e.g. ffa620] [folder] [wallpaper]
Needs python-pillow, python-numpy and Google Sans Flex. umbra-boot calls it with your wallpaper and its colour.
Everything is drawn for a screen 1080 high; umbra.script fits it to the real one. Light is kept as colour with
transparency, so it can fade and lie over other light."""
import glob, os, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont
light = np.array([int((sys.argv[1] if len(sys.argv) > 1 else "ffa620").lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)], float)
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "umbra")
paper = sys.argv[3] if len(sys.argv) > 3 else ""
os.makedirs(out, exist_ok=True)
R = 216                                    # the eclipse
SMALL = 96                                 # the ring the power menu closes to (quickshell/umbra/modules/bars/Eclipse.qml)
PARTS = 24                                 # pieces the ring closes in
START = -45                                # where it starts and ends, in degrees: the upper right, as in Umbra's sign
FONT = "/usr/share/fonts/TTF/GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf"
white = light + (255 - light) * .45
glow = light * max(1, 225 / max(light.max(), 1))      # a dark colour still has to shine
hot = glow + (255 - glow) * .82
rng = np.random.default_rng(1)
pool, jobs = ThreadPoolExecutor(), []      # packing the pictures is what takes the time
ONLY = os.environ.get("UMBRA_ONLY")        # umbra-boot sync: just this picture
def store(im, name):
    if not ONLY or name == ONLY: jobs.append(pool.submit(im.save, f"{out}/{name}.png", optimize=True))

def grid(w, h, cx=None, cy=None, ss=1):    # pixels from the middle, and how far
    y, x = np.mgrid[0:h * ss, 0:w * ss].astype(np.float32)
    x = (x + .5) / ss - (w / 2 if cx is None else cx); y = (y + .5) / ss - (h / 2 if cy is None else cy)
    return x, y, np.hypot(x, y)

def down(a, ss):
    return a.reshape(a.shape[0] // ss, ss, a.shape[1] // ss, ss, -1).mean((1, 3))

def smooth(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def rgba(rgb):                             # light on black -> colour and transparency
    a = np.clip(rgb.max(2), 0, 255)
    return np.clip(rgb / np.maximum(a, 1e-6)[..., None] * 255, 0, 255), a

def save(name, col, a):
    a = np.clip(a + (rng.random(a.shape) - .5) * (a > .2), 0, 255).round()     # no bands in the dark
    col = np.where(a[..., None] > 0, col, 0)
    store(Image.fromarray(np.dstack([col, a]).round().astype("uint8"), "RGBA"), name)

# ---- the ring: a thin white-hot line, its colour bleeding outwards
def line(d, k=1.0):
    o = d - R; far = np.where(o > 0, 15, 4) * k
    return np.exp(-(o / (1.5 * k)) ** 2)[..., None] * hot + (np.exp(-np.abs(o) / far) * .55 + np.exp(-(o / (4 * k)) ** 2) * .35)[..., None] * glow
BOX = 2 * R + 128
x, y, d = grid(BOX, BOX, ss=2)
col, a = rgba(down(line(d) * smooth(R + 62, R + 34, d)[..., None], 2))
save("ring", col, a)
# its pieces, each drawn over the one before. They overlap a little, and the lower one is made stronger there by just as
# much as the upper one hides, so together they are the whole ring again
x, y, d = grid(BOX, BOX)
turn = (np.degrees(np.arctan2(y, x)) - START) % 360; one = 360 / PARTS; soft = 2.5
for i in range(PARTS):
    t = (turn - (i + .5) * one + 180) % 360 - 180
    w = np.clip((one / 2 + soft - np.abs(t)) / (2 * soft), 0, 1)
    under = np.zeros_like(t, bool)
    if i < PARTS - 1: under |= t > 0
    if i == 0: under |= t < 0                  # the last piece lies over the first
    pa = a * np.where(under, w / np.maximum(1 - (1 - w) * a / 255, 1e-3), w)
    m = np.radians(START + (i + .5) * one); l, o = round(BOX / 2 + R * np.cos(m)) - 80, round(BOX / 2 + R * np.sin(m)) - 80
    pad = np.pad(np.dstack([col, pa]), ((80, 80), (80, 80), (0, 0)))[o + 80:o + 240, l + 80:l + 240]      # 160 x 160 round its place
    save(f"part-{i}", pad[..., :3], pad[..., 3])

# the light at its end: a small star, and the long flash across the screen when the ring closes
x, y, d = grid(220, 220)
star = np.exp(-(d / 5) ** 2)[..., None] * 255 + (np.exp(-d / 13) * .75 + np.exp(-(d / 34) ** 2) * .28)[..., None] * glow
for q in (0, 90): star += (np.exp(-np.abs(x if q else y) / 1.1) * np.exp(-np.abs(y if q else x) / 22) * .7)[..., None] * hot
save("star", *rgba(star * smooth(110, 60, d)[..., None]))
x, y, d = grid(1500, 90)
save("flare", *rgba((np.exp(-(np.abs(y) / (1 + 2.2 * np.exp(-np.abs(x) / 160))) ** 1.3) * np.exp(-np.abs(x) / 230) * smooth(750, 400, np.abs(x)))[..., None] * hot
    + (np.exp(-np.abs(y) / 9) * np.exp(-np.abs(x) / 200) * .35 * smooth(45, 20, np.abs(y)) * smooth(750, 400, np.abs(x)))[..., None] * glow))

# ---- the corona. Three pictures of the same waves, each a third of a wave further round: fading them in turn, like the coils
# of a motor, makes the light flow round the ring without a single picture being turned
C = 1000
x, y, d = grid(C, C); ang = np.arctan2(y, x); o = np.maximum(d / R - 1, 0)
fall = (np.exp(-o / .085) * .50 + np.exp(-o / .30) * .42 + np.exp(-o / .62) * .10) * smooth(C / 2 - 2, C / 2 - 170, d) * smooth(R - 1.5, R + 1.5, d)
waves = [(n, rng.uniform(0, 2 * np.pi), rng.uniform(-.7, .7), s) for n, s in ((2, .40), (3, .50), (5, .50), (8, .46), (13, .40), (21, .32), (34, .24), (55, .15), (89, .08))]
reach = .20 + .80 * smooth(.0, .6, o)          # calm at the ring, rays further out
tint = smooth(.0, .5, o)[..., None]; colour = (glow * .72 + hot * .28) * (1 - tint) + glow * tint
for k in range(3):
    s = 1 + sum(p * np.cos(n * ang + f + w * o - 2 * np.pi * k / 3) for n, f, w, p in waves) * reach
    save(f"corona-{k}", *rgba((fall * np.clip(s, 0, 3) * .78)[..., None] * colour))
# the moon in front of it
K = 4; s = 2 * R; m = Image.new("L", (s * K, s * K)); ImageDraw.Draw(m).ellipse((0, 0, s * K - 1, s * K - 1), fill=255)
moon = Image.new("RGBA", (s, s), (0, 0, 0, 255)); moon.putalpha(m.resize((s, s), Image.LANCZOS)); store(moon, "moon")

# ---- the small ring the power menu ends with, in the same place
x, y, d = grid(440, 440, ss=3); d /= SMALL
im = np.interp(d, [1.0, 1.0001, 1.3, 1.375, 1.875], [0, .5, .22, .13, 0])[..., None] * light
im[d < 1] = 0
rim = np.abs(d - 1) < .0175; im[rim] = im[rim] * .45 + light * .55
q = np.degrees(np.arctan2(y, x)); arc = (np.abs(d - 1) < .045) & (q > -78) & (q < -12)
for t in np.radians((-78, -12)): arc |= np.hypot(x / SMALL - np.cos(t), y / SMALL - np.sin(t)) < .045
im[arc] = white
save("eclipse", *rgba(down(im, 3)))

# ---- the wallpaper, dark and soft
W, H = 1920, 1080; tall = 0                # tall: the real height of the screen, 0 when it is not known
for f in sorted(glob.glob("/sys/class/drm/*/modes")):       # the shape of the screen, so nothing gets stretched
    try: w, h = map(int, open(f).readline().split("x")); W = round(H * min(max(w / h, 1.2), 3.6) / 2) * 2; tall = h; break
    except ValueError: pass
def wall(w, h, small=1):
    """The wallpaper filling w x h, drawn 1/small as large."""
    Image.MAX_IMAGE_PIXELS = None
    im = Image.open(paper); im.draft("RGB", (w, h)); im = im.convert("RGBA") if im.mode in ("P", "LA", "PA") else im
    if im.mode == "RGBA": im = Image.alpha_composite(Image.new("RGBA", im.size, (0, 0, 0, 255)), im)
    im = im.convert("RGB"); k = max(w / im.width, h / im.height); cw, ch = w / k, h / k
    return im.resize((w // small, h // small), Image.BOX if small > 1 else Image.LANCZOS, ((im.width - cw) / 2, (im.height - ch) / 2, (im.width + cw) / 2, (im.height + ch) / 2))
def scene(w, h, soft):
    """The same, blurred; soft is for a height of 1080. Bright ones are taken down so that text stays readable."""
    try:
        im = wall(w, h, 3)
        im = ImageEnhance.Color(im.filter(ImageFilter.GaussianBlur(soft * h / 1080 / 3))).enhance(1.15)
        a = np.asarray(im.resize((w, h), Image.BICUBIC), np.float32)
        a = a * min(.62, 96 / max(np.percentile(a @ [.299, .587, .114], 97), 1))
    except Exception:                      # no wallpaper, or none that can be read: a breath of its colour in the dark
        x, y, d = grid(w, h); a = np.exp(-(d / h / .55) ** 2)[..., None] * glow * .14 + glow * .03
    x, y, d = grid(w, h); return a * (1 - .45 * smooth(.35, 1.05, d / np.hypot(w, h) * 2))[..., None]
def grain(a): return np.clip(a + rng.random(a.shape[:2] + (1,)) - .5, 0, 255).round().astype("uint8")
back = scene(W // 3, H // 3, 26)           # stored small: it is soft anyway
store(Image.fromarray(grain(back), "RGB"), "back")
# the part of it that lights up first, round the ring
x, y, d = grid(W // 3, H // 3); near = smooth(690, 200, d * 3); burst = near[..., None] ** 3 * glow * .16
keep = slice((W // 3 - 460) // 2, (W // 3 + 460) // 2)
save("near", np.clip(back + burst, 0, 255)[:, keep], (near * 255)[:, keep])

# ---- words
def word(name, text, size=17, alpha=217, **axis):
    f = ImageFont.truetype(FONT, size); pick = {"Weight": 450, "Roundness": 100, **axis}
    names = [(n["name"].decode() if isinstance(n["name"], bytes) else n["name"], n["default"]) for n in f.get_variation_axes()]
    f.set_variation_by_axes([pick.get(n, v) for n, v in names])
    im = Image.new("RGBA", (round(f.getlength(text)) + 8, round(size * 1.35) + 8))
    ImageDraw.Draw(im).text((4, 4), text, font=f, fill=(255, 255, 255, alpha))
    if name: store(im, name)
    return im
word("title", "Umbra", 40, 240, Weight=500); word("off-in", "Bye", 26, 235, Weight=500); word("again-in", "Be right back", 26, 235, Weight=500)
for name, text in {"off": "Bye", "again": "Be right back", "wait": "Still waiting on something. Press Esc to see what",
    "work": "Installing updates. Keep it plugged in"}.items(): word(name, text)
pill = Image.new("RGBA", (300 * K, 48 * K)); g = ImageDraw.Draw(pill)
g.rounded_rectangle((K, K, 299 * K, 47 * K), 23 * K, fill=(255, 255, 255, 24), outline=(*map(int, glow), 190), width=int(1.5 * K)); store(pill.resize((300, 48), Image.LANCZOS), "field")
dot = Image.new("RGBA", (12 * K, 12 * K)); ImageDraw.Draw(dot).ellipse((K, K, 11 * K, 11 * K), fill=(255, 255, 255, 235)); store(dot.resize((12, 12), Image.LANCZOS), "dot")

# ---- the boot menu: the wallpaper, a card of dark glass on it, and the eclipse at the top of the card. Limine puts its list
# in the middle of the screen by itself and the countdown in the last row but one, so the card is measured from its rows.
# Too small a screen, one with very small letters, or one we know nothing about: an eclipse from the lower edge and no card
CELL, MARGIN = 32, 120                     # a row of letters and term_margin in umbra-boot, in real pixels
try: sharp = np.asarray(wall(W, H), np.float32) if 752 <= tall <= 1600 else None
except Exception: sharp = None
if sharp is not None:
    s = H / tall; rows = (tall - 2 * MARGIN) // CELL; first = MARGIN + (tall - 2 * MARGIN) % CELL / 2
    top, end, half = (MARGIN - 40) * s, (first + (rows - 1) * CELL + 36) * s, 412 * s      # room for 47 letters
    x, y, d = grid(W, H, W / 2, (top + end) / 2)
    q = np.hypot(np.maximum(np.abs(x) - half + 36, 0), np.maximum(np.abs(y) - (end - top) / 2 + 36, 0)) - 36       # how far from the card
    soft = np.asarray(Image.fromarray(sharp.astype("uint8")).resize((W // 4, H // 4), Image.BOX).filter(ImageFilter.GaussianBlur(9)).resize((W, H), Image.BICUBIC), np.float32)
    dark = light / max(light.max(), 1) * 13 + 5                       # what the panels of the shell are made of, a breath of the colour in it
    menu = sharp * (1 - .30 * np.exp(-np.maximum(q, 0) / 26) * (q > 0))[..., None]
    menu += (soft * .26 + dark * .74 - menu) * np.clip(.5 - q, 0, 1)[..., None]
    r = min(98, (rows - 16) * 8 + 50) * s; x, y, d = grid(W, H, W / 2, top + r + 44 * s); o = (d - r) / s
    turn = np.clip(np.cos(np.arctan2(y, x) + np.radians(45)), 0, 1)                         # brightest at the upper right, like the small one
    ring = np.exp(-(o / (1.2 + 1.3 * turn ** 4)) ** 2)[..., None] * (glow * .5 + hot * .6 * turn[..., None] ** 3)
    ring += (np.exp(-np.maximum(o, 0) / 12) * (.16 + .30 * turn ** 2) * smooth(-1, 1, o) * smooth(40, 24, o))[..., None] * glow
    menu = menu * smooth(-1, 1, o)[..., None]; menu += (255 - menu) / 255 * np.minimum(ring, 255)
    im = Image.fromarray(grain(menu), "RGB"); name = word("", "Umbra", round(r * .38), 240, Weight=500)
    im.paste(name, (round((W - name.width) / 2), round(top + r + 44 * s - name.height / 2)), name); store(im, "menu")
else:
    x, y, d = grid(W, H, W / 2, 1330); r = 640; far = (d - r) / r
    side = np.clip(np.cos(np.arctan2(y, x) + np.radians(68)), 0, 1)
    edge = np.exp(-((d - r) / (1.3 + 2.6 * side ** 6)) ** 2)[..., None] * (glow * .45 + hot * .8 * side[..., None] ** 4)
    o = np.maximum(far, 0); air = ((np.exp(-o / .035) * .34 + np.exp(-o / .16) * .22) * (.30 + .70 * side ** 2) * smooth(-1, 1, d - r))[..., None] * glow
    menu = scene(W, H, 42)
    menu *= 1 - .22 * np.exp(-((x / W / .42) ** 2 + ((y + 1330 - 440) / 420) ** 2))[..., None]     # a little darker behind the list
    menu *= smooth(r - 1, r + 1, d)[..., None]
    store(Image.fromarray(grain(menu + (255 - menu) / 255 * np.minimum(edge + air, 255)), "RGB"), "menu")
open(f"{out}/card", "w").write(str(tall if sharp is not None else ""))      # umbra-boot: with a card the name is in the picture
# the letters Limine will use (menu.font, made by font.c), side by side for umbra-boot preview
try:
    dots = np.unpackbits(np.fromfile(os.path.join(os.path.dirname(os.path.abspath(__file__)), "umbra/menu.font"), np.uint8).reshape(256, 32, 1), axis=2)
    strip = np.repeat(dots.transpose(1, 0, 2).reshape(32, -1), 2, 1) * 255
    store(Image.fromarray(np.dstack([np.full(strip.shape + (3,), 255, np.uint8), strip.astype(np.uint8)]), "RGBA"), "letters")
except (OSError, ValueError): pass
for j in jobs: j.result()                  # a picture that could not be written stops umbra-boot
