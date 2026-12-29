#!/usr/bin/python3
"""record.py FILE screen OUTPUT SOUND | FILE area "x,y WxH" SOUND | FILE window ID SOUND   (SOUND: yes or no)

Records until it gets SIGINT or SIGTERM, then says where the video is. Runs on its own, so a restart of the shell does
not cut a video short: the shell finds it again through $XDG_RUNTIME_DIR/umbra-record.json. The screen and an area go
through wf-recorder. A window comes from niri as a stream of its own, so it can be covered or moved meanwhile.
"""
import json, os, re, signal, subprocess, sys, time

path, mode, target, sound = sys.argv[1:5]
STATE = os.path.join(os.environ.get('XDG_RUNTIME_DIR', '/tmp'), 'umbra-record.json')


def say(title, text, *more):
    return subprocess.run(['notify-send', '-a', 'Screen recording', *more, title, text], capture_output=True, text=True).stdout.strip()


def running():
    try:
        pid = json.load(open(STATE))['pid']
        return b'record.py' in open(f'/proc/{pid}/cmdline', 'rb').read()
    except (OSError, ValueError, KeyError):
        return False


def monitor():
    """What the speakers play, or None without sound."""
    if sound != 'yes':
        return None
    try:
        sink = subprocess.run(['pactl', 'get-default-sink'], capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return None
    return sink + '.monitor' if sink and sink != '@DEFAULT_SINK@' else None


def screen(stop):
    cmd = ['wf-recorder', '-f', path, '-c', 'libx264', '-p', 'preset=veryfast', '-p', 'crf=21', '-x', 'yuv420p']
    if mode == 'area':
        x, y, w, h = map(int, re.findall(r'-?\d+', target))
        cmd += ['-g', f'{x},{y} {w - w % 2}x{h - h % 2}']       # the video format wants even sizes
    else:
        cmd += ['-o', target]
    speakers = monitor()
    if speakers:
        cmd += ['--audio=' + speakers]
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, start_new_session=True)
    while p.poll() is None and not stop:
        time.sleep(.05)
    if p.poll() is None:
        p.send_signal(signal.SIGINT)
    return p.communicate(timeout=20)[1].decode(errors='ignore').strip().split('\n')[-1]


def window(stop):
    import gi
    gi.require_version('Gst', '1.0')
    from gi.repository import Gio, GLib, Gst
    Gst.init(None)
    size = next(w['layout']['window_size'] for w in json.loads(subprocess.check_output(['niri', 'msg', '-j', 'windows'])) if w['id'] == int(target))
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    name = 'org.gnome.Mutter.ScreenCast'
    call = lambda obj, what, args=None: bus.call_sync(name, obj, name + what.rpartition('.')[0], what.rpartition('.')[2], args, None, 0, 5000, None).unpack()
    cast = call('/org/gnome/Mutter/ScreenCast', '.CreateSession', GLib.Variant('(a{sv})', ({},)))[0]
    stream = call(cast, '.Session.RecordWindow', GLib.Variant('(a{sv})', ({'window-id': GLib.Variant('t', int(target)), 'cursor-mode': GLib.Variant('u', 1)},)))[0]
    loop, node, trouble = GLib.MainLoop(), [], []
    bus.signal_subscribe(name, name + '.Stream', 'PipeWireStreamAdded', stream, None, 0, lambda *a: (node.append(a[5].unpack()[0]), loop.quit()))
    call(cast, '.Session.Start')
    GLib.timeout_add(5000, loop.quit)
    loop.run()
    if not node:
        return 'niri did not show the window'
    speakers = monitor()
    mux = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'mpegts', '-i', 'pipe:0',
        *(['-f', 'pulse', '-i', speakers, '-c:a', 'aac', '-shortest'] if speakers else []),
        '-c:v', 'copy', '-movflags', '+faststart', path], stdin=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
    w, h = (v - v % 2 for v in size)                            # a window that changes size is fitted into the first one
    # niri hands over graphics memory: the video unit takes it, or OpenGL where there is none
    take = 'vapostproc ! video/x-raw,format=NV12' if Gst.ElementFactory.find('vapostproc') else 'glupload ! glcolorconvert ! gldownload'
    line = Gst.parse_launch(f'pipewiresrc path={node[0]} do-timestamp=true keepalive-time=100 ! {take} ! videoconvert ! videoscale add-borders=true ! videorate '
        f'! video/x-raw,format=I420,width={w},height={h},framerate=30/1,pixel-aspect-ratio=1/1 ! queue ! x264enc speed-preset=veryfast tune=zerolatency pass=quant quantizer=21 key-int-max=60 '
        f'! h264parse config-interval=1 ! mpegtsmux ! fdsink fd={mux.stdin.fileno()} sync=false')

    def message(_, m):
        if m.type == Gst.MessageType.ERROR:
            trouble.append(m.parse_error()[0].message)
        if m.type in (Gst.MessageType.ERROR, Gst.MessageType.EOS):
            loop.quit()

    line.get_bus().add_signal_watch()
    line.get_bus().connect('message', message)
    line.set_state(Gst.State.PLAYING)
    ended = []

    def look():
        if stop and not ended:
            ended.append(1)
            line.send_event(Gst.Event.new_eos())
            GLib.timeout_add(3000, loop.quit)
        return True

    GLib.timeout_add(50, look)
    bus.signal_subscribe(name, name + '.Session', 'Closed', cast, None, 0, lambda *a: stop.append(1))     # the window was closed
    loop.run()
    line.set_state(Gst.State.NULL)
    mux.stdin.close()
    mux.stdin = None
    err = mux.communicate(timeout=30)[1].decode(errors='ignore').strip().split('\n')[-1]
    try:
        call(cast, '.Session.Stop')
    except GLib.Error:
        pass
    return ' / '.join(x for x in (*trouble[:1], err) if x)


if running():
    sys.exit('already recording')
stop = []
for s in (signal.SIGINT, signal.SIGTERM):
    signal.signal(s, lambda *_: stop.append(1))
os.makedirs(os.path.dirname(path), exist_ok=True)
began = time.time()
with open(STATE + '.new', 'w') as f:
    json.dump({'pid': os.getpid(), 'since': began, 'file': path}, f)
os.replace(STATE + '.new', STATE)
try:
    trouble = (window if mode == 'window' else screen)(stop)
except Exception as e:
    trouble = str(e) or type(e).__name__
finally:
    os.unlink(STATE)
if not os.path.exists(path) or os.path.getsize(path) < 1000:
    print(trouble, file=sys.stderr)
    say('Recording failed', trouble or 'Nothing was recorded', '-u', 'critical')
    sys.exit(1)
sec = int(time.time() - began)
pick = say('Recording saved', f'{os.path.basename(path)}  ({sec // 60}:{sec % 60:02})', '-i', 'video-x-generic', '-A', 'open=Play', '-A', 'folder=Folder')
if pick:
    subprocess.Popen(['xdg-open', path if pick == 'open' else os.path.dirname(path)], start_new_session=True)
