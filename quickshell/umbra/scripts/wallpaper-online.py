#!/usr/bin/env python3
"""Wallpapers from the web for the picker: Wallhaven's safe pictures and Bing's picture of the day.
search JSON         {"q", "colours": [...], "atleast": 2560, "sort": "popular|newest|random", "page": 1, "seed": "", "bing": true, "bare": false}
                    prints a line of JSON per picture, then {"preview": id} as each small picture arrives, {"error": why}, {"part": true} after each site's list and {"end": true, "count"}.
                    "bare" leaves the small pictures to whoever asked (quickshell/plugin/webpictures.cpp)
sharp ID ADDRESS .. the small pictures are too small for the middle of the picker: fetches the real ones, prints {"sharp": id, "file"} for each
download ID ADDRESS prints {"progress": 0..100} and {"file": path}
Nothing is asked for unless the picker's Online side is open. Only the search words and filters are sent."""
import hashlib, io, json, os, sys, time, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

sys.dont_write_bytecode = True
AGENT = {'User-Agent': 'wallpaper-picker/1'}
PREVIEWS = os.path.expanduser('~/.cache/umbra/online/')
OUT = os.path.expanduser('~/Pictures/Wallpapers/Online/')
HOSTS = ('w.wallhaven.cc', 'th.wallhaven.cc', 'www.bing.com')
KEEP, MOST = 500 << 20, 80 << 20              # kept of what was looked at, one picture at most
SORTS = {'popular': 'favorites', 'newest': 'date_added', 'random': 'random'}
# Wallhaven only knows these shades
SHADES = {'Red': 'cc0000', 'Orange': 'ff6600', 'Yellow': 'ffcc33', 'Green': '669900', 'Teal': '66cccc', 'Blue': '0066cc', 'Purple': '663399', 'Pink': 'ea4c88', 'Monochrome': '999999'}


def say(**what): print(json.dumps(what), flush=True)


def fetch(url, most=8 << 20, told=None):
    """only https, only the two sites, wherever it is sent on to"""
    def fine(u):
        p = urllib.parse.urlsplit(u)
        return p.scheme == 'https' and p.hostname in HOSTS + ('wallhaven.cc',)
    if not fine(url): raise ValueError('address')
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=20) as r:
        if not fine(r.url): raise ValueError('address')
        size, got = int(r.headers.get('Content-Length') or 0), bytearray()
        while part := r.read(1 << 16):
            got += part
            if len(got) > most: raise ValueError('size')
            if told and size: told(len(got) * 100 // size)
        if size and len(got) != size: raise OSError('cut off')
        return bytes(got)


def picture(data):
    return '.jpg' if data[:3] == b'\xff\xd8\xff' else '.png' if data[:8] == b'\x89PNG\r\n\x1a\n' else '.webp' if data[:4] == b'RIFF' and data[8:12] == b'WEBP' else ''


def plain(i): return ''.join(c for c in str(i) if c.isalnum() or c in '-_')[:80]


def wallhaven(text):
    """its answer -> our pictures; anything half there is left out"""
    out = []
    for w in json.loads(text).get('data') or []:
        try:
            if w.get('purity') != 'sfw': continue
            out.append({'id': 'wallhaven-' + plain(w['id']), 'name': 'Wallhaven ' + plain(w['id']), 'site': 'Wallhaven', 'url': w['path'], 'small': w['thumbs']['original'],
                        'w': int(w['dimension_x']), 'h': int(w['dimension_y']), 'likes': int(w.get('favorites') or 0)})
        except (KeyError, TypeError, ValueError): pass
    return out


def bing(text):
    out = []
    for w in json.loads(text).get('images') or []:
        try:
            base = 'https://www.bing.com' + w['urlbase']
            out.append({'id': 'bing-' + plain(w['startdate']), 'name': str(w.get('title') or 'Picture of the day'), 'site': 'Bing, ' + '-'.join((w['startdate'][:4], w['startdate'][4:6], w['startdate'][6:8])),
                        'url': base + '_UHD.jpg', 'small': base + '_UHD.jpg&w=1100&h=620&c=4', 'w': 3840, 'h': 2160, 'likes': 0})
        except (KeyError, TypeError): pass
    return out


def address(o, colour):
    ask = {'categories': '110', 'purity': '100', 'ratios': '16x9,16x10', 'sorting': SORTS.get(o.get('sort'), 'favorites'), 'order': 'desc', 'page': int(o.get('page') or 1)}
    ask['atleast'] = {2560: '2560x1440', 3840: '3840x2160'}.get(int(o.get('atleast') or 0), '1920x1080')
    if o.get('q'): ask['q'] = str(o['q'])[:120]
    if colour: ask['colors'] = SHADES[colour]
    if ask['sorting'] == 'random' and o.get('seed'): ask['seed'] = plain(o['seed'])
    return 'https://wallhaven.cc/api/v1/search?' + urllib.parse.urlencode(ask)


def why(e):
    if isinstance(e, urllib.error.HTTPError): return 'busy' if e.code == 429 else 'site'
    return 'offline' if isinstance(e, (urllib.error.URLError, TimeoutError, OSError)) else 'site'


def tidy():
    files = sorted((e.stat().st_mtime, e.stat().st_size, e.path) for e in os.scandir(PREVIEWS))
    total = sum(s for _, s, _ in files)
    for _, s, p in files:
        if total <= KEEP: break
        os.unlink(p); total -= s


def preview(w):
    to = PREVIEWS + w['id'] + '-sharp.jpg'
    if not os.path.exists(to) and w['site'] == 'Wallhaven': to = PREVIEWS + w['id'] + '.jpg'     # Bing's are large enough
    if os.path.exists(to): os.utime(to)
    else:
        data = fetch(w['small'])
        if not picture(data): raise ValueError('picture')
        with open(to + '.part', 'wb') as f: f.write(data)
        os.replace(to + '.part', to)
    try:                                       # for the colours and dark or light
        from PIL import Image
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'colors'))
        from tag_wallpaper_colors import colours_of, small
        with Image.open(to) as img: colours, light = colours_of(small(img))
    except Exception: colours, light = [], 50
    return to, colours, light


def answer(url):
    """the site's list; kept for an hour, the most liked ones for a week, because Wallhaven takes seconds"""
    kept = PREVIEWS + 'q-' + hashlib.md5(url.encode()).hexdigest() + '.json'
    try:
        if time.time() - os.path.getmtime(kept) < (7 * 86400 if 'sorting=favorites' in url else 3600): return open(kept, 'rb').read()
    except OSError: pass
    text = fetch(url)
    json.loads(text)
    with open(kept + '.part', 'wb') as f: f.write(text)
    os.replace(kept + '.part', kept)
    return text


def search(o):
    os.makedirs(PREVIEWS, exist_ok=True)
    colours = [c for c in o.get('colours') or [] if c in SHADES][:4]
    jobs = [(wallhaven, address(o, c)) for c in colours or ['']]
    # Bing has no search: its last days stand in front when nothing was asked for
    if o.get('bing') and not o.get('q') and not colours and int(o.get('page') or 1) == 1:
        jobs.insert(0, (bing, 'https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=8&mkt=en-US'))
    wrong, seen, coming, count = None, set(), {}, 0
    with ThreadPoolExecutor(12) as pool:
        for read, got in [(r, pool.submit(answer, u)) for r, u in jobs]:       # each list is shown as soon as it is there
            try: found = read(got.result())
            except Exception as e: wrong = wrong or why(e); continue
            for w in found:
                if w['id'] in seen: continue
                seen.add(w['id'])
                if read is wallhaven: count += 1
                have = next((OUT + w['id'] + e for e in ('.jpg', '.png', '.webp') if os.path.exists(OUT + w['id'] + e)), '')
                say(**{k: v for k, v in w.items() if k != 'small' or o.get('bare')}, have=have)
                if not o.get('bare'): coming[pool.submit(preview, w)] = w['id']
            say(part=True)
        if wrong and not seen: say(error=wrong)
        say(end=True, count=count)
        for job in as_completed(coming):
            try: file, cs, light = job.result(); say(preview=coming[job], file=file, colours=cs, light=light)
            except Exception: pass
    tidy()


def whole(i, url, told=None):
    """the picture itself; the one already looked at is not fetched again"""
    kept = PREVIEWS + i + '.full'
    try:
        with open(kept, 'rb') as f: data = f.read()
        os.utime(kept)
        return data
    except OSError: pass
    data = fetch(url, MOST, told)
    if not picture(data): raise ValueError('picture')
    os.makedirs(PREVIEWS, exist_ok=True)
    part = f'{kept}.{os.getpid()}.part'
    with open(part, 'wb') as f: f.write(data)
    os.replace(part, kept)
    return data


def sharpen(i, url):
    from PIL import Image
    to = PREVIEWS + i + '-sharp.jpg'
    if os.path.exists(to): os.utime(to)
    else:
        with Image.open(io.BytesIO(whole(i, url))) as img:
            img.draft('RGB', (1100, 620)); img = img.convert('RGB'); img.thumbnail((1100, 1100 * img.height // img.width), Image.LANCZOS)
            img.save(to + '.part', 'JPEG', quality=88)
        os.replace(to + '.part', to)
    return to


def sharp(pairs):
    with ThreadPoolExecutor(3) as pool:
        coming = {pool.submit(sharpen, plain(i), u): i for i, u in pairs}
        for job in as_completed(coming):
            try: say(sharp=coming[job], file=job.result())
            except Exception: pass
    tidy()


def download(i, url):
    i = plain(i)
    os.makedirs(OUT, exist_ok=True)
    last = [-5]
    def told(p):
        if p >= last[0] + 5: last[0] = p; say(progress=p)
    try:
        data = whole(i, url, told)
        end = picture(data)
        with open(OUT + '.' + i + '.part', 'wb') as f: f.write(data)
        os.replace(OUT + '.' + i + '.part', OUT + i + end)
        say(file=OUT + i + end)
    except Exception as e: say(error=why(e)); sys.exit(1)


if __name__ == '__main__':
    if sys.argv[1:2] == ['search']: search(json.loads(sys.argv[2]))
    elif sys.argv[1:2] == ['download']: download(*sys.argv[2:4])
    elif sys.argv[1:2] == ['sharp']: sharp(list(zip(sys.argv[2::2], sys.argv[3::2])))
    else: sys.exit(__doc__)
