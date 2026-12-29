#!/usr/bin/env python3
"""One palette for everything.

palette.py make [--image P | --theme F] [--accent #RRGGBB]
    wallust reads the picture (or a theme file is taken as it is), a picked accent replaces its accent, and any colour that
    would be hard to read on the background is lightened until it is not. wallust then writes that palette into every app's
    colour file (wallust/wallust.toml) and the open terminals. Prints the accent.
palette.py fill
    The Material shades (matugen, generate_colors_material.py) are made from that accent; here they get the exact accent,
    background, text and sixteen terminal colours, so nothing is merely similar.
palette.py terminal [--image P] [--tall N] [--plain]
    Ghostty's colour file, printed. Unless it is plain it is tuned: washed-out colours get stronger, red looks red and green
    green, the window is as see-through as the wallpaper allows, every colour can be read on the brightest part that shines
    through, and the text follows the height of the screen. The open terminals get the same colours (material_colors.scss).
"""
import argparse, colorsys, json, math, os, re, subprocess, sys, tempfile

HOME = os.path.expanduser('~')
CACHE = os.environ.get('XDG_CACHE_HOME', HOME + '/.cache')
STATE = os.environ.get('XDG_STATE_HOME', HOME + '/.local/state') + '/quickshell/user/generated'
CONF = os.environ.get('XDG_CONFIG_HOME', HOME + '/.config') + '/wallust'
NOW = CACHE + '/wallust/colors.json'

rgb = lambda h: [int(h.lstrip('#')[i:i + 2], 16) / 255 for i in (0, 2, 4)]
hexa = lambda c: '#' + ''.join(f'{round(max(0, min(1, v)) * 255):02X}' for v in c)


def light(h):
    r, g, b = (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb(h))
    return .2126 * r + .7152 * g + .0722 * b


def contrast(a, b):
    x, y = sorted((light(a), light(b)), reverse=True)
    return (x + .05) / (y + .05)


def readable(c, bg, need):
    """the same colour, moved away from the background only as far as reading needs"""
    up = light(bg) < .18
    h, l, s = colorsys.rgb_to_hls(*rgb(c))
    while contrast(c, bg) < need and 0 < l < 1:
        l = max(0, min(1, l + (.01 if up else -.01)))
        c = hexa(colorsys.hls_to_rgb(h, l, s))
    return c


def polish(p, accent):
    bg, col = p['special']['background'], p['colors']
    fg = p['special']['foreground'] = readable(p['special']['foreground'], bg, 7)
    if accent:
        col['color4'] = col['color12'] = accent
    for i in (1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14):
        col[f'color{i}'] = readable(col[f'color{i}'], bg, 4.5)
    for i in range(1, 7):                      # wallust gives both rows the same colours: the bright row really is brighter
        a, b = f'color{i}', f'color{i + 8}'
        if col[a].lower() == col[b].lower() and i != 4:
            h, l, s = colorsys.rgb_to_hls(*rgb(col[a]))
            col[b] = hexa(colorsys.hls_to_rgb(h, min(.92, l + .1) if light(bg) < .18 else max(.08, l - .1), s))
    col['color7'], col['color15'] = readable(col['color7'], bg, 7), readable(col['color15'], bg, 7)
    col['color8'] = readable(col['color8'], bg, 4)
    p['special']['cursor'] = fg
    return p


def make(a):
    with tempfile.TemporaryDirectory() as t:
        if a.theme:
            p = json.load(open(a.theme))
            # the terminal keeps the theme's own sixteen, the accent is the shell's
            p = {'wallpaper': a.image or '', 'alpha': '100', 'special': p['special'], 'colors': p['colors']}
        else:
            os.mkdir(t + '/templates')
            toml = re.sub(r'(?ms)^\[templates\].*', '', open(CONF + '/wallust.toml').read())
            open(t + '/wallust.toml', 'w').write(toml + f'\n[templates]\nj = {{ src = "wallust-colors.json", dst = "{t}/out.json" }}\n')
            open(t + '/templates/wallust-colors.json', 'w').write(open(CONF + '/templates/wallust-colors.json').read())
            r = subprocess.run(['wallust', '-d', t, '-s', '-q', 'run', a.image], capture_output=True, text=True)
            if r.returncode or not os.path.exists(t + '/out.json'):
                sys.exit(f'[palette] wallust could not read the picture, colours left alone: {r.stderr.strip()[-300:]}')
            p = json.load(open(t + '/out.json'))
        p = polish(p, '#' + a.accent.lstrip('#') if a.accent else '')
        json.dump(p, open(t + '/umbra.json', 'w'))
        for d in (os.path.dirname(NOW), os.path.dirname(CONF) + '/btop/themes'):
            os.makedirs(d, exist_ok=True)
        r = subprocess.run(['wallust', '-q', 'cs', '-f', 'pywal', t + '/umbra.json'], capture_output=True, text=True)
        if r.returncode:
            sys.exit(f'[palette] wallust could not write the colour files: {r.stderr.strip()[-300:]}')
    print(p['colors']['color4'])


def fill():
    p = json.load(open(NOW)); col = p['colors']; bg, fg, accent = p['special']['background'], p['special']['foreground'], col['color4']
    ink = max((bg, fg, '#000000', '#FFFFFF'), key=lambda c: (contrast(c, accent) >= 4.5, c in (bg, fg), contrast(c, accent)))
    f = STATE + '/material_colors.scss'
    if os.path.exists(f):
        s = open(f).read()
        new = {f'term{i}': col[f'color{i}'] for i in range(16)}
        new |= {'term0': bg, 'term7': fg, 'background': bg, 'onBackground': fg, 'surface': bg, 'surfaceDim': bg, 'onSurface': fg, 'primary': accent, 'onPrimary': ink}
        for k, v in new.items():
            s = re.sub(rf'(?m)^\${k}: .*$', f'${k}: {v};', s)
        open(f, 'w').write(s)
    f = STATE + '/colors.json'
    if os.path.exists(f):
        c = json.load(open(f)); c |= {'primary': accent, 'on_primary': ink}
        open(f + '.new', 'w').write(json.dumps(c, indent=2)); os.replace(f + '.new', f)


def lch(h):
    r, g, b = (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb(h))
    l, m, s = (abs(v) ** (1 / 3) for v in (.4122215 * r + .5363325 * g + .0514460 * b, .2119035 * r + .6806995 * g + .1073970 * b, .0883025 * r + .2817188 * g + .6299787 * b))
    L, x, y = .2104543 * l + .7936178 * m - .0040720 * s, 1.9779985 * l - 2.4285922 * m + .4505937 * s, .0259040 * l + .7827718 * m - .8086758 * s
    return L, math.hypot(x, y), math.degrees(math.atan2(y, x)) % 360


def unlch(L, c, h):
    """back to #RRGGBB, with less colour where the screen cannot show that much"""
    while True:
        x, y = c * math.cos(math.radians(h)), c * math.sin(math.radians(h))
        l, m, s = (L + .3963378 * x + .2158038 * y) ** 3, (L - .1055613 * x - .0638542 * y) ** 3, (L - .0894842 * x - 1.2914855 * y) ** 3
        v = (4.0767417 * l - 3.3077116 * m + .2309699 * s, -1.2684380 * l + 2.6097574 * m - .3413194 * s, -.0041961 * l - .7034186 * m + 1.7076147 * s)
        if c <= 0 or all(-.001 <= i <= 1.001 for i in v):
            return hexa([12.92 * i if i <= .0031308 else 1.055 * i ** (1 / 2.4) - .055 for i in (max(0, min(1, i)) for i in v)])
        c = max(0, c - .005)


# what these colours mean everywhere: errors, all well, careful. (hue, how far the wallpaper may pull it)
MEANS = {1: (25, 12), 2: (145, 25), 3: (85, 20)}


def stronger(c, i, accent):
    L, strong, hue = lch(c)
    if strong < .02:
        hue = MEANS[i][0] if i in MEANS else lch(accent)[2]
    if i in MEANS:
        home, far = MEANS[i]; off = (hue - home + 180) % 360 - 180
        hue = home + max(-far, min(far, off))
    return unlch(L, max(strong, .11 if i in MEANS else .06), hue)


def shines(image, bg):
    """how solid the window must be for this wallpaper, and the worst background that leaves behind the text"""
    dark = light(bg) < .18
    try:
        from PIL import Image
        im = Image.open(image); im.draft('RGB', (480, 270)); im = im.convert('RGB').resize((48, 27), Image.BOX)
    except Exception:
        return .85, bg
    px = list(im.get_flattened_data() if hasattr(im, 'get_flattened_data') else im.getdata())
    px = sorted((hexa([v / 255 for v in p]) for p in px), key=light, reverse=dark)
    worst = px[len(px) // 20]
    grey = [light(p) for p in px]; mean = sum(grey) / len(grey)
    busy = min(1, (sum((g - mean) ** 2 for g in grey) / len(grey)) ** .5 / .25)
    through = lambda a: hexa([a * x + (1 - a) * y for x, y in zip(rgb(bg), rgb(worst))])
    a = .78 + .06 * busy
    while a < .96 and contrast(through(a), bg) > 1.3:
        a += .01
    return round(a, 2), through(a)


def terminal(a):
    p = json.load(open(NOW)); col = p['colors']; bg, fg = p['special']['background'], p['special']['foreground']
    c = {i: col[f'color{i}'] for i in range(16)}; c[0], c[7] = bg, fg
    extra = []
    if not a.plain:
        solid, behind = shines(a.image, bg)
        for i in (1, 2, 3, 5, 6):                  # 4 is the accent and stays exactly that, as far as it can be read
            c[i], c[i + 8] = stronger(c[i], i, c[4]), stronger(c[i + 8], i, c[4])
        for i in range(1, 16):
            c[i] = readable(c[i], behind, 7 if i in (7, 15) else 4.5)
        fg = c[7]
        extra = [f'background-opacity = {solid}', 'minimum-contrast = 1.5']
        if a.tall:
            extra.append(f'font-size = {11 if a.tall <= 800 else 12 if a.tall <= 1200 else 13 if a.tall <= 1500 else 14}')
    f = STATE + '/material_colors.scss'
    if os.path.exists(f):
        s = open(f).read()
        for i, v in c.items():
            s = re.sub(rf'(?m)^\$term{i}: .*$', f'$term{i}: {v};', s)
        open(f, 'w').write(s)
    print('\n'.join([f'background = {bg[1:]}', f'foreground = {fg[1:]}', f'cursor-color = {fg[1:]}', f'selection-background = {c[8][1:]}', f'selection-foreground = {c[15][1:] if contrast(c[15], c[8]) >= 4.5 else bg[1:]}']
                    + [f'palette = {i}={v[1:]}' for i, v in c.items()] + extra))


if __name__ == '__main__':
    q = argparse.ArgumentParser(); q.add_argument('what', choices=['make', 'fill', 'terminal'])
    q.add_argument('--image', default=''); q.add_argument('--theme', default=''); q.add_argument('--accent', default='')
    q.add_argument('--tall', type=int, default=0); q.add_argument('--plain', action='store_true')
    a = q.parse_args()
    {'make': lambda: make(a), 'fill': fill, 'terminal': lambda: terminal(a)}[a.what]()
