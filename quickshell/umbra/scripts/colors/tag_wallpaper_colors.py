#!/usr/bin/env python3
"""The wallpapers under a folder, one line each, for the picker:
path, main colour, brightness (0 to 100), changed (seconds), all its colours (up to three), width, height, image or video.

A pixel counts by how colourful it is, so a grey picture with a little blue in it is not simply "Blue". The small preview of
the picker is read instead of the original when there is one. Results are kept in ~/.cache/quickshell/wallpaper_color_tags.json
until the file changes; a picture that could not be read is tried again the next time."""
import colorsys, hashlib, json, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor

VERSION = 2                                    # raise it when the colours are worked out differently
IMAGES, VIDEOS = ('.png', '.jpg', '.jpeg', '.webp'), ('.mp4', '.webm', '.mkv')
CACHE = os.environ.get('XDG_CACHE_HOME', os.path.expanduser('~/.cache'))
TAGS = CACHE + '/quickshell/wallpaper_color_tags.json'
THUMBS = os.path.expanduser('~/.cache/umbra/wallpaper-thumbs/')
# where each colour ends on the wheel, in degrees
WHEEL = ((14, 'Red'), (42, 'Orange'), (68, 'Yellow'), (160, 'Green'), (195, 'Teal'), (250, 'Blue'), (292, 'Purple'), (345, 'Pink'), (361, 'Red'))


def name_of(degrees):
    return next(n for end, n in WHEEL if degrees < end)


def colours_of(pixels):
    """(r, g, b) from 0 to 255 -> (its colours, strongest first, brightness)"""
    weight, on, bright = {}, 0, 0.0
    for r, g, b in pixels:
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        bright += v
        if s * v > .14:
            on += 1
            n = name_of(h * 360)
            weight[n] = weight.get(n, 0) + s * v
    light = int(bright / len(pixels) * 100)
    if on < .07 * len(pixels):
        return ['Monochrome'], light
    total = sum(weight.values())
    best = sorted(weight, key=weight.get, reverse=True)[:3]
    return [n for i, n in enumerate(best) if i == 0 or weight[n] / total >= .18], light


def small(img):
    raw = img.convert('RGB').resize((64, 36)).tobytes()
    return list(zip(raw[::3], raw[1::3], raw[2::3]))


def read(path):
    """[colours, brightness, width, height], or None when it cannot be read"""
    try:
        from PIL import Image
        thumb = THUMBS + hashlib.md5(path.encode()).hexdigest() + '.jpg'
        if path.lower().endswith(VIDEOS):
            said = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height', '-of', 'csv=p=0:s=x', path],
                                  capture_output=True, text=True, timeout=20).stdout
            w, h = map(int, said.strip().split('x')[:2])
            raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-frames:v', '1', '-vf', 'scale=64:36', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
                                 capture_output=True, timeout=30).stdout
            pixels = list(zip(raw[::3], raw[1::3], raw[2::3]))
            if len(pixels) != 64 * 36: return None
            return [*colours_of(pixels), w, h]
        with Image.open(path) as img:
            w, h = img.size
            try:
                if os.path.getmtime(thumb) < os.path.getmtime(path): raise OSError
                with Image.open(thumb) as t: pixels = small(t)
            except OSError:                    # not made yet, or being made right now
                img.draft('RGB', (128, 128)); pixels = small(img)
        return [*colours_of(pixels), w, h]
    except Exception:
        return None


def main(root):
    try:
        kept = json.load(open(TAGS))
        kept = kept['files'] if kept.get('version') == VERSION else {}
    except (OSError, ValueError, KeyError, AttributeError):
        kept = {}
    found, todo = [], []
    for where, _, files in os.walk(root):
        for f in sorted(files):
            if f.startswith('.') or not f.lower().endswith(IMAGES + VIDEOS): continue
            path = os.path.join(where, f)
            try: st = os.stat(path)
            except OSError: continue
            mark = f'{st.st_mtime_ns}:{st.st_size}'
            found.append((path, mark, int(st.st_mtime)))
            if kept.get(path, [None])[0] != mark: todo.append((path, mark))
    if todo:
        with ProcessPoolExecutor(min(os.cpu_count() or 4, len(todo), 8)) as pool:
            for (path, mark), got in zip(todo, pool.map(read, [p for p, _ in todo], chunksize=4)):
                kept.pop(path, None)
                if got: kept[path] = [mark, *got]
    for path, _, when in found:
        _, colours, light, w, h = kept.get(path) or (0, ['Monochrome'], 50, 0, 0)
        print(path, colours[0], light, when, ','.join(colours), w, h, 'video' if path.lower().endswith(VIDEOS) else 'image', sep='\t')
    here = {p for p, _, _ in found}
    gone = [p for p in kept if p not in here and p.startswith(root.rstrip('/') + '/')]
    if todo or gone:
        for p in gone: del kept[p]
        try:
            os.makedirs(os.path.dirname(TAGS), exist_ok=True)
            with open(TAGS + '.tmp', 'w') as f: json.dump({'version': VERSION, 'files': kept}, f)
            os.replace(TAGS + '.tmp', TAGS)
        except OSError: pass


if __name__ == '__main__':
    if len(sys.argv) < 2: sys.exit(1)
    main(sys.argv[1])
