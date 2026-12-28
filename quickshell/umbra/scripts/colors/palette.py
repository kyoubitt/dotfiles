#!/usr/bin/env python3
"""One palette for everything.

palette.py make [--image P | --theme F] [--accent #RRGGBB]
    wallust reads the picture (or a theme file is taken as it is), a picked accent replaces its accent, and any colour that
    would be hard to read on the background is lightened until it is not. wallust then writes that palette into every app's
    colour file (wallust/wallust.toml) and the open terminals. Prints the accent.
palette.py fill
    The Material shades (matugen, generate_colors_material.py) are made from that accent; here they get the exact accent,
    background, text and sixteen terminal colours, so nothing is merely similar.
"""
import argparse, colorsys, json, os, re, subprocess, sys, tempfile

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


if __name__ == '__main__':
    q = argparse.ArgumentParser(); q.add_argument('what', choices=['make', 'fill'])
    q.add_argument('--image', default=''); q.add_argument('--theme', default=''); q.add_argument('--accent', default='')
    a = q.parse_args()
    make(a) if a.what == 'make' else fill()
