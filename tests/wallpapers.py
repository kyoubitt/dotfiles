#!/usr/bin/env python3
"""The wallpaper picker's colours and its reading of the two websites, without a network: tests/wallpapers.py"""
import importlib.util, json, os, sys, tempfile
S = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/quickshell/umbra/scripts/'
sys.dont_write_bytecode = True


def load(path):
    spec = importlib.util.spec_from_file_location(os.path.basename(path)[:-3].replace('-', '_'), S + path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m


tags, net = load('colors/tag_wallpaper_colors.py'), load('wallpaper-online.py')
bad = 0


def same(what, got, want):
    global bad
    if got != want: bad += 1; print(f'  ✗ {what}: {got!r}, not {want!r}')


RED, BLUE, TEAL, GREY = (200, 20, 20), (20, 60, 200), (20, 190, 180), (120, 120, 120)
for name, pixel in (('Red', RED), ('Orange', (230, 130, 20)), ('Yellow', (230, 210, 30)), ('Green', (40, 180, 50)), ('Teal', TEAL), ('Blue', BLUE), ('Purple', (120, 40, 210)), ('Pink', (230, 60, 160)), ('Monochrome', GREY)):
    same(name, tags.colours_of([pixel] * 100)[0], [name])
same('a little blue in a grey picture', tags.colours_of([GREY] * 95 + [BLUE] * 5)[0], ['Monochrome'])
same('two colours, stronger first', tags.colours_of([GREY] * 40 + [RED] * 40 + [BLUE] * 20)[0], ['Red', 'Blue'])
same('a hint of a colour is left out', tags.colours_of([RED] * 95 + [BLUE] * 5)[0], ['Red'])
same('brightness', [tags.colours_of([c] * 9)[1] for c in ((0, 0, 0), (255, 255, 255))], [0, 100])
with tempfile.TemporaryDirectory() as d:
    open(d + '/broken.png', 'w').write('not a picture'); open(d + '/broken.mp4', 'w').write('nor a video')
    same('a file that cannot be read is not remembered', [tags.read(d + '/broken.png'), tags.read(d + '/broken.mp4')], [None, None])

one = {'id': 'ab12', 'purity': 'sfw', 'path': 'https://w.wallhaven.cc/full/ab/wallhaven-ab12.jpg', 'thumbs': {'original': 'https://th.wallhaven.cc/orig/ab/ab12.jpg'}, 'dimension_x': 3840, 'dimension_y': 2160, 'favorites': 7}
got = net.wallhaven(json.dumps({'data': [one, {**one, 'purity': 'nsfw'}, {**one, 'purity': 'sketchy'}, {'id': 'half', 'purity': 'sfw'}]}))
same('only whole and safe pictures', [(w['id'], w['w'], w['likes']) for w in got], [('wallhaven-ab12', 3840, 7)])
same('nothing found', net.wallhaven('{"data": []}'), [])
same('a name cannot leave its folder', net.wallhaven(json.dumps({'data': [{**one, 'id': '../../x'}]}))[0]['id'], 'wallhaven-x')
day = net.bing(json.dumps({'images': [{'startdate': '20261230', 'urlbase': '/th?id=OHR.A_EN-US1', 'title': 'A fort'}, {}]}))
same('picture of the day', [(w['id'], w['name'], w['url']) for w in day], [('bing-20261230', 'A fort', 'https://www.bing.com/th?id=OHR.A_EN-US1_UHD.jpg')])
ask = net.address({'q': 'a&purity=111', 'atleast': 3840, 'sort': 'newest'}, 'Blue')
same('the question', ['purity=100' in ask, 'purity=111' in ask, 'atleast=3840x2160' in ask, 'sorting=date_added' in ask, 'colors=0066cc' in ask], [True, False, True, True, True])
for url in ('http://w.wallhaven.cc/a.jpg', 'https://example.com/a.jpg', 'https://w.wallhaven.cc.example.com/a.jpg', 'file:///etc/passwd'):
    try: net.fetch(url); same(url, 'fetched', 'refused')
    except ValueError as e: same(url, str(e), 'address')
same('kinds of picture', [net.picture(b) for b in (b'\xff\xd8\xff', b'\x89PNG\r\n\x1a\n', b'RIFF0000WEBP', b'<html>')], ['.jpg', '.png', '.webp', ''])
print('wallpapers:', f'{bad} wrong' if bad else 'all right'); sys.exit(bad > 0)
