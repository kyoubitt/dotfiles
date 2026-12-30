#!/usr/bin/env python3
"""umbra-colours (quickshell/plugin/colours) has to write exactly what scripts/colors/palette.py writes.
tests/colours.py [TOOL] [HOW MANY WALLPAPERS]: works in a throwaway home; needs wallust, bubblewrap and python-pillow."""
import glob, json, os, shutil, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser('~/.local/lib/umbra/umbra-colours')
MANY = int(sys.argv[2]) if len(sys.argv) > 2 else 6
pics = sorted(p for p in glob.glob(R + '/wallpapers/**/*', recursive=True) if p.lower().endswith(('jpg', 'png', 'webp', 'jpeg')))
themes = sorted(glob.glob(R + '/quickshell/umbra/themes/*.json'))
jobs = [(p, '', '') for p in pics[::max(1, len(pics) // MANY)]] + [(pics[i], t, '') for i, t in enumerate(themes)] + [(pics[0], '', '#ff0044'), (pics[1], themes[0], '22cc88'), ('/nowhere.png', themes[1], '')]
keys = ['background', 'onBackground', 'surface', 'surfaceDim', 'onSurface', 'primary', 'onPrimary'] + [f'term{i}' for i in range(16)]
bad = 0
for picture, theme, accent in jobs:
    said = []
    with tempfile.TemporaryDirectory() as d:
        for name, tool in (('old', ['python3', R + '/quickshell/umbra/scripts/colors/palette.py']), ('new', [TOOL])):
            h = f'{d}/{name}'; state = h + '/.local/state/quickshell/user/generated'
            for f in ('.config/starship', '.config/zathura', '.cache/wallust', state): os.makedirs(os.path.join(h, f))
            shutil.copytree(R + '/wallust', h + '/.config/wallust')
            open(state + '/material_colors.scss', 'w').write(''.join(f'${k}: #123456;\n' for k in keys))
            json.dump({'primary': '#123456', 'on_primary': '#123456', 'error': '#ff0000'}, open(state + '/colors.json', 'w'), indent=2)
            env = {k: v for k, v in os.environ.items() if not k.startswith('XDG_')} | {'HOME': h, 'PYTHONDONTWRITEBYTECODE': '1'}
            # no terminals in there: wallust would recolour the open ones
            run = lambda *a: subprocess.run(['bwrap', '--dev-bind', '/', '/', '--tmpfs', '/dev/pts', *tool, *a], capture_output=True, text=True, env=env).stdout
            said.append(run('make', '--image', picture, *(['--theme', theme] if theme else []), *(['--accent', accent] if accent else [])) + run('fill') + run('terminal', '--image', picture, '--tall', '1080'))
        off = [] if said[0] == said[1] and said[0] else ['printed']
        for where, _, files in os.walk(d + '/old'):
            for f in files:
                a = os.path.join(where, f); b = a.replace(d + '/old', d + '/new', 1)
                a, b = ([l for l in open(p, errors='replace').read().split('\n') if '"wallpaper"' not in l] if os.path.exists(p) else None for p in (a, b))
                if a != b: off.append(f)
    if off: bad += 1; print('  ✗', os.path.basename(picture), os.path.basename(theme), accent, 'differs in', ', '.join(off))
print(f'{len(jobs)} palettes, {bad} different'); sys.exit(bad > 0)
