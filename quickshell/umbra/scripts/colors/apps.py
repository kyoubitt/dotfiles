#!/usr/bin/env python3
"""The wallpaper's colours for apps with a format of their own. Called by switchwall.sh.

apps.py kde            KDE's and Qt's: ~/.config/kdeglobals and the Darkly colour scheme
apps.py discord        Vesktop's theme: refact0r's system24 (https://github.com/refact0r/system24) in these colours
apps.py scheme FILE    the matugen scheme that suits a picture, printed
"""
import colorsys, json, os, re, subprocess, sys

HOME = os.path.expanduser('~')
CONFIG = os.environ.get('XDG_CONFIG_HOME', HOME + '/.config')
rgb = lambda h: [int(h.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)]
hexa = lambda c: '#%02x%02x%02x' % tuple(max(0, min(255, round(v))) for v in c)
mix = lambda a, b, part: hexa(x + (y - x) * part for x, y in zip(rgb(a), rgb(b)))


def lighter(c, by):
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in rgb(c)))
    return hexa(255 * v for v in colorsys.hls_to_rgb(h, max(0, min(1, l + by)), s))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + '.new', 'w') as f:
        f.write(text)
    os.replace(path + '.new', path)


def shades():
    """matugen's; background and text are the palette's own, if both were made from the same accent"""
    m = json.load(open(os.environ.get('XDG_STATE_HOME', HOME + '/.local/state') + '/quickshell/user/generated/colors.json'))
    try:
        p = json.load(open(os.environ.get('XDG_CACHE_HOME', HOME + '/.cache') + '/wallust/colors.json'))
        if p['colors']['color4'].lower() == m['primary'].lower():
            return m, p['special']['background'], p['special']['foreground']
    except (OSError, KeyError, ValueError):
        pass
    return m, m['background'], m['on_background']


# ---- KDE. The groups and keys are those of its colour schemes (KColorScheme).
def kde():
    m, bg, fg = shades()
    accent, ink = m['primary'], m['on_primary']
    shift = lambda c, by: hexa(v + by for v in rgb(c))
    raised, sunk, faint = shift(bg, 20), shift(bg, -20), shift(fg, -60)

    def group(normal, other, signs):
        return {'BackgroundNormal': normal, 'BackgroundAlternate': other, 'DecorationFocus': accent, 'DecorationHover': accent, 'ForegroundNormal': fg, 'ForegroundActive': fg,
                'ForegroundInactive': faint, 'ForegroundLink': accent, 'ForegroundVisited': accent, 'ForegroundNegative': signs[0], 'ForegroundNeutral': signs[1], 'ForegroundPositive': signs[2]}
    chosen = {k: accent if k[0] != 'F' else ink for k in group(bg, bg, 'xyz')}

    def scheme(signs, window, inactive):
        """inactive: how a window without the focus is dimmed"""
        g = {'ColorEffects:Disabled': dict(Color=bg, ColorAmount=0.5, ColorEffect=3, ContrastAmount=inactive[0], ContrastEffect=0, IntensityAmount=0, IntensityEffect=0),
             'ColorEffects:Inactive': dict(ChangeSelectionColor='true', Color=sunk, ColorEffect=inactive[1], ColorAmount=inactive[2], ContrastAmount=inactive[3], ContrastEffect=0, Enable=inactive[4], IntensityAmount=inactive[5], IntensityEffect=0),
             'Colors:Selection': chosen,
             'WM': dict(activeBackground=bg, activeBlend=inactive[6] or fg, activeForeground=fg, inactiveBackground=bg, inactiveBlend=faint, inactiveForeground=faint)}
        for name, normal, other in (('Button', bg, raised), ('Tooltip', bg, raised), ('View', bg, bg), ('Window', bg, window), ('Complementary', bg, sunk)):
            g['Colors:' + name] = group(normal, other, signs)
        return g

    icons = subprocess.run(['gsettings', 'get', 'org.gnome.desktop.interface', 'icon-theme'], capture_output=True, text=True).stdout.strip().strip("'") or 'Adwaita'
    signs = ('#ff6b6b', '#ffa94d', '#69db7c')
    now = scheme(signs, bg, (0, 0, 0.025, 0.1, 'false', 0, ''))
    now |= {'Colors:Header': group(bg, bg, signs), 'Colors:Header][Inactive': group(bg, bg, signs), 'Colors:Menu': group(bg, raised, signs),
            'General': {'ColorScheme': 'Darkly'}, 'Icons': {'Theme': icons}, 'KDE': {'widgetStyle': 'Darkly'}}
    save(CONFIG + '/kdeglobals', now)

    file = scheme(('218,68,83', '246,116,0', '36,173,89'), raised, (0.5, 3, 0.4, 0.4, 'true', -0.2, '255,255,255'))
    file['Colors:Complementary'] |= {'ForegroundNegative': '237,21,21', 'ForegroundNeutral': '201,206,59', 'ForegroundPositive': '17,209,22'}
    file |= {'General': {'ColorScheme': 'Darkly', 'Name': 'Darkly', 'shadeSortColumn': 'true'}, 'KDE': {'contrast': 0}}
    write(HOME + '/.local/share/color-schemes/Darkly.colors', ini({g: {k: ','.join(map(str, rgb(v))) if str(v).startswith('#') else v for k, v in e.items()} for g, e in file.items()}))


def ini(groups):
    return '\n'.join(f'[{name}]\n' + ''.join(f'{k}={v}\n' for k, v in sorted(keys.items())) for name, keys in sorted(groups.items()))


def save(path, new):
    """what programs have put there themselves (fonts, the file window) stays"""
    old, at = {}, None
    if os.path.exists(path):
        for line in open(path, errors='replace').read().split('\n'):
            head = re.fullmatch(r'\[(.+)\]', line.strip())
            if head:
                at = old.setdefault(head[1], {})
            elif at is not None and '=' in line:
                k, v = line.split('=', 1); at[k] = v
    for name, keys in new.items():
        old[name] = {**old.get(name, {}), **keys}
    write(path, ini(old))


# ---- Discord. system24 takes its settings and colours from variables; theme/system24.theme.css there says what they do.
OPTIONS = {
    'font': "'Oxanium'", 'code-font': "'Oxanium'", 'gap': '12px', 'divider-thickness': '4px', 'border-thickness': '2px', 'border-hover-transition': '0.2s ease', 'animations': 'on',
    'list-item-transition': '0.2s ease', 'dms-icon-svg-transition': '0.4s ease', 'top-bar-height': '36px', 'top-bar-button-position': 'off', 'top-bar-title-position': 'off',
    'subtle-top-bar-title': 'off', 'custom-window-controls': 'off', 'window-control-size': '14px', 'custom-dms-icon': 'off', 'dms-icon-svg-size': '90%', 'dms-icon-color-before': 'var(--text-0)',
    'dms-icon-color-after': 'var(--text-0)', 'custom-dms-background': 'color', 'dms-background-color': 'var(--accent-2)', 'background-image': 'off', 'transparency-tweaks': 'off',
    'remove-bg-layer': 'off', 'panel-blur': 'off', 'blur-amount': '0px', 'small-user-panel': 'on', 'unrounding': 'off', 'custom-spotify-bar': 'on', 'ascii-titles': 'off', 'ascii-loader': 'off',
    'panel-labels': 'off', 'label-color': 'var(--text-4)', 'label-font-weight': '500'}


def discord():
    m, _, _ = shades()
    accent, second, third, bad, text, quiet, line = (m[k].lower() for k in ('primary', 'secondary', 'tertiary', 'error', 'on_surface', 'on_surface_variant', 'outline'))
    clear = lambda c, a: 'rgba({}, {}, {}, {:.2f})'.format(*rgb(c), a)
    fade = lambda c, off: f'linear-gradient(to right, color-mix(in hsl, {c}, transparent {off}%) 40%, transparent)'
    v = {'colors': 'on', 'text-0': m['on_primary'], 'text-1': text, 'text-2': mix(text, quiet, .2), 'text-3': mix(text, quiet, .4), 'text-4': quiet, 'text-5': line,
         'bg-4': m['surface'], 'bg-3': m['surface_container_low'], 'bg-2': m['surface_container'], 'bg-1': m['surface_container_high'], 'bg-floating': m['surface_container_highest'],
         'message-hover': clear(accent, .08), 'hover': clear(accent, .1), 'active': clear(accent, .2), 'active-2': clear(accent, .3),
         'mention': fade(accent, 70), 'mention-hover': fade(accent, 85), 'reply': fade(quiet, 85), 'reply-hover': fade(quiet, 92),
         'online': third, 'dnd': bad, 'idle': second, 'streaming': lighter(third, .1), 'offline': quiet, 'accent-new': accent,
         'button-border': clear(line, .12), 'border-light': clear(line, .15), 'border': clear(line, .3), 'border-hover': accent}
    v |= {f'accent-{i}': lighter(accent, by) for i, by in enumerate((.1, 0, -.05, -.1, -.15), 1)}
    v |= {f'brand-{i}': lighter(accent, by) for i, by in ((360, .08), (400, .04), (500, 0), (560, -.06), (600, -.12))}
    for name, c in (('red', bad), ('green', third), ('blue', second), ('yellow', lighter(mix(accent, third, .3), .05)), ('purple', mix(accent, second, .5)), ('orange', mix(accent, bad, .3))):
        v |= {f'{name}-{i}': lighter(c, by) for i, by in enumerate((.15, .08, 0, -.08, -.15), 1)}
    block = lambda of: ''.join(f'    --{k}: {x};\n' for k, x in of.items())
    css = ('/**\n * @name Umbra\n * @description system24 in the colours of the wallpaper. Written again with every wallpaper.\n * @author refact0r (system24), Umbra (colours)\n'
           ' * @source https://github.com/refact0r/system24\n */\n\n/* a copy of your own beside this file works without the internet */\n'
           "@import url('system24.local.css');\n@import url('https://refact0r.github.io/system24/build/system24.css');\n"
           "@import url('https://fonts.googleapis.com/css2?family=Oxanium:wght@300;400;500;600;700&display=swap');\n\n"
           f'body {{\n    font-weight: 400;\n    letter-spacing: -0.02ch;\n{block(OPTIONS)}}}\n\n:root, :root:root, body, #app-mount {{\n{block(v)}}}\n')
    # a folder of Vesktop's that is there already, else the usual one
    there = [d for d in (CONFIG + '/vesktop/themes', CONFIG + '/Vesktop/themes') if os.path.isdir(d)] or [CONFIG + '/vesktop/themes']
    for d in there:
        write(d + '/system24.theme.css', css)


# ---- how colourful a picture is: Hasler and Süsstrunk, "Measuring colourfulness in natural images" (2003)
def scheme(path):
    try:
        from PIL import Image, ImageChops, ImageStat
        im = Image.open(path).convert('RGB')
        r, g, b = im.resize((max(1, im.width // 4), max(1, im.height // 4)), Image.NEAREST).split()
        s = ImageStat.Stat(Image.merge('RGB', (d := ImageChops.difference(r, g), ImageChops.difference(ImageChops.add(r, g, 2), b), d)))
        much = (s.stddev[0] ** 2 + s.stddev[1] ** 2) ** .5 + .3 * (s.mean[0] ** 2 + s.mean[1] ** 2) ** .5
    except (OSError, ValueError, ImportError):
        much = 100
    print('scheme-neutral' if much < 40 else 'scheme-tonal-spot')


if __name__ == '__main__':
    if sys.argv[1:2] == ['scheme']:
        scheme(sys.argv[2])
    else:
        for what in sys.argv[1:]:
            {'kde': kde, 'discord': discord}[what]()
