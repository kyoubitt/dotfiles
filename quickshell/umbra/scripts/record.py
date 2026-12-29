#!/usr/bin/python3
"""record.py FILE.mp4 '{"mode": "screen" | "area" | "window", "target": OUTPUT | "x,y WxH" | ID, ...}'

More keys, all optional: computer, mic (sound from the speakers, from the microphone), pointer, fps, quality (small, good,
best), and for an area with the pointer hidden the screen it is on: output, ox, oy, scale.
Records until SIGINT or SIGTERM; SIGUSR1 pauses and goes on. Every stretch between two pauses is a file of its own, joined
at the end. It runs by itself, so a restart of the shell does not cut a video short: the shell finds it through
$XDG_RUNTIME_DIR/umbra-record.json, and what came out of it in umbra-record-last.json. The screen and an area go through
wf-recorder. A window, or anything without the pointer, comes from niri as a stream.
"""
import json, os, re, signal, subprocess, sys, time

path, want = sys.argv[1], json.loads(sys.argv[2])
mode, target = want['mode'], str(want['target'])
fps = max(10, min(120, int(want.get('fps', 30))))
CRF = {'small': 28, 'best': 16}.get(want.get('quality'), 21)
RUN = os.environ.get('XDG_RUNTIME_DIR', '/tmp')
STATE, LAST = os.path.join(RUN, 'umbra-record.json'), os.path.join(RUN, 'umbra-record-last.json')
stop, pause = [], []                                            # filled by the signals


def put(file, what):
    with open(file + '.new', 'w') as f:
        json.dump(what, f)
    os.replace(file + '.new', file)


def running():
    try:
        pid = json.load(open(STATE))['pid']
        return b'record.py' in open(f'/proc/{pid}/cmdline', 'rb').read()
    except (OSError, ValueError, KeyError):
        return False


def ask(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ''


class Sound:
    """What to listen to. The speakers, with the microphone if wanted, go through a small source of our own that is gone when
    we are: it hears exactly what the speakers play, also behind the equaliser."""
    def __init__(self):
        self.name, self.mixer = None, None
        sink = ask('pactl', 'get-default-sink') if want.get('computer') else ''
        mic = ask('pactl', 'get-default-source') if want.get('mic') else ''
        if mic.endswith('.monitor') or mic.startswith('@'):     # there is no microphone
            mic = ''
        if sink.startswith('@'):
            sink = ''
        if sink:
            self.name = f'umbra_mix_{os.getpid()}'
            self.mixer = subprocess.Popen(['pw-loopback', '-n', self.name,
                '--capture-props', f'node.name={self.name}_in node.autoconnect=false audio.position=[FL FR]',
                '--playback-props', f'media.class=Audio/Source node.name={self.name} node.description="Umbra recording" audio.position=[FL FR] priority.session=1'],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(40):
                if f'{self.name}_in:input_FR' in ask('pw-link', '-i') and self.name in ask('pactl', 'list', 'short', 'sources'):
                    break
                time.sleep(.05)
            outs = ask('pw-link', '-o').split('\n')
            for node, tag in ((sink, 'monitor_'), (mic, 'capture_')):
                ports = [o for o in outs if o.startswith(f'{node}:{tag}')]
                for side in ('FL', 'FR'):
                    for p in [o for o in ports if o.endswith(side)] or [o for o in ports if not o.endswith(('FL', 'FR'))][:1]:
                        ask('pw-link', p, f'{self.name}_in:input_{side}')
        elif mic:
            self.name = mic

    def close(self):
        if self.mixer:
            self.mixer.terminate()
            self.mixer.wait(3)


def screen(part, sound):
    cmd = ['wf-recorder', '-y', '-f', part, '-c', 'libx264', '-p', 'preset=veryfast', '-p', f'crf={CRF}', '-x', 'yuv420p', '-r', str(fps), '-D']
    if mode == 'area':
        x, y, w, h = map(int, re.findall(r'-?\d+', target))
        cmd += ['-g', f'{x},{y} {w - w % 2}x{h - h % 2}']       # the video format wants even sizes
    else:
        cmd += ['-o', target]
    if sound:
        cmd += ['--audio=' + sound, '-C', 'aac']
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, start_new_session=True)
    while p.poll() is None and not stop and not pause:
        time.sleep(.03)
    if p.poll() is None:
        p.send_signal(signal.SIGINT)
    elif not stop and not pause:
        stop.append(1)                                          # it gave up by itself
    try:
        return p.communicate(timeout=20)[1].decode(errors='ignore').strip().split('\n')[-1]
    except subprocess.TimeoutExpired:
        p.kill()
        return 'The recorder did not finish'


def stream(part, sound):
    import gi
    gi.require_version('Gst', '1.0')
    from gi.repository import Gio, GLib, Gst
    Gst.init(None)
    even = lambda v: int(v) - int(v) % 2
    cut = ''
    if mode == 'window':
        w, h = map(even, next(w['layout']['window_size'] for w in json.loads(subprocess.check_output(['niri', 'msg', '-j', 'windows'])) if w['id'] == int(target)))
        what, args = 'RecordWindow', ({'window-id': GLib.Variant('t', int(target)), 'cursor-mode': GLib.Variant('u', 1 if want.get('pointer', True) else 0)},)
        kind = '(a{sv})'
    else:
        out = target if mode == 'screen' else want['output']
        full = json.loads(subprocess.check_output(['niri', 'msg', '-j', 'outputs']))[out]
        full = full['modes'][full['current_mode']]
        w, h = even(full['width']), even(full['height'])
        if mode == 'area':
            k = want.get('scale', 1)
            x, y, aw, ah = (round(v) for v in map(float, re.findall(r'-?\d+', target)))
            x, y, aw, ah = round((x - want.get('ox', 0)) * k), round((y - want.get('oy', 0)) * k), even(aw * k), even(ah * k)
            cut = f'! compositor background=black sink_0::xpos={-x} sink_0::ypos={-y} ! video/x-raw,width={aw},height={ah} '
            w, h = aw, ah
        what, args = 'RecordMonitor', (out, {'cursor-mode': GLib.Variant('u', 0)})
        kind = '(sa{sv})'
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    name = 'org.gnome.Mutter.ScreenCast'
    call = lambda obj, what, args=None: bus.call_sync(name, obj, name + what.rpartition('.')[0], what.rpartition('.')[2], args, None, 0, 5000, None).unpack()
    cast = call('/org/gnome/Mutter/ScreenCast', '.CreateSession', GLib.Variant('(a{sv})', ({},)))[0]
    stream = call(cast, '.Session.' + what, GLib.Variant(kind, args))[0]
    loop, node, trouble = GLib.MainLoop(), [], []
    bus.signal_subscribe(name, name + '.Stream', 'PipeWireStreamAdded', stream, None, 0, lambda *a: (node.append(a[5].unpack()[0]), loop.quit()))
    call(cast, '.Session.Start')
    GLib.timeout_add(5000, loop.quit)
    loop.run()
    if not node:
        stop.append(1)
        return 'niri did not show it'
    mux = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'mpegts', '-i', 'pipe:0',
        *(['-f', 'pulse', '-i', sound, '-c:a', 'aac', '-shortest'] if sound else []),
        '-c:v', 'copy', part], stdin=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
    # niri hands over graphics memory: the video unit takes it, or OpenGL where there is none
    take = 'vapostproc ! video/x-raw,format=BGRx' if Gst.ElementFactory.find('vapostproc') else 'glupload ! glcolorconvert ! gldownload'
    line = Gst.parse_launch(f'pipewiresrc name=frames path={node[0]} keepalive-time=100 ! {take} {cut}! videoconvert ! videoscale add-borders=true ! videorate '
        f'! video/x-raw,format=I420,width={w},height={h},framerate={fps}/1,pixel-aspect-ratio=1/1 ! queue ! x264enc speed-preset=veryfast tune=zerolatency pass=quant quantizer={CRF} key-int-max={fps * 2} '
        f'! h264parse config-interval=1 ! mpegtsmux ! fdsink fd={mux.stdin.fileno()} sync=false')

    def message(_, m):
        if m.type == Gst.MessageType.ERROR:
            trouble.append(m.parse_error()[0].message)
            stop.append(1)                                      # what is on its way still gets written: look() ends it
        elif m.type == Gst.MessageType.EOS:
            loop.quit()

    line.get_bus().add_signal_watch()
    line.get_bus().connect('message', message)
    line.use_clock(Gst.SystemClock.obtain())

    def stamp(_, info):
        # niri gives every frame the same time, which makes a video of one still picture: the time it arrives is the right one
        now = line.get_clock().get_time() - line.get_base_time()
        try:
            info.get_buffer().pts = now
        except Exception:                                       # gst-python is installed and wants to be asked
            with info.writable_object() as frame:
                frame.pts = now
        return Gst.PadProbeReturn.OK

    source = line.get_by_name('frames').get_static_pad('src')
    source.add_probe(Gst.PadProbeType.BUFFER, stamp)
    line.set_state(Gst.State.PLAYING)
    ended = []

    def look():
        if (stop or pause) and not ended:
            ended.append(1)
            source.push_event(Gst.Event.new_eos())              # the source itself does not answer to this
            GLib.timeout_add(3000, loop.quit)
        return True

    GLib.timeout_add(50, look)
    closed = bus.signal_subscribe(name, name + '.Session', 'Closed', cast, None, 0, lambda *a: stop.append(1))     # the window was closed
    loop.run()
    bus.signal_unsubscribe(closed)                              # ending it ourselves is not the window closing
    line.set_state(Gst.State.NULL)
    mux.stdin.close()
    mux.stdin = None
    err = mux.communicate(timeout=30)[1].decode(errors='ignore').strip().split('\n')[-1]
    try:
        call(cast, '.Session.Stop')
    except GLib.Error:
        pass
    return ' / '.join(x for x in (*trouble[:1], err) if x)


def join(parts):
    """The stretches become one video, without recording anything twice."""
    lst = os.path.join(RUN, f'umbra-record-{os.getpid()}.txt')
    with open(lst, 'w') as f:
        for p in parts:
            f.write("file '" + p.replace("'", "'\\''") + "'\n")
    half = path[:-4] + '.part.mp4'
    r = subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', lst, '-c', 'copy', '-movflags', '+faststart', half], capture_output=True, text=True)
    os.unlink(lst)
    if r.returncode:
        return r.stderr.strip().split('\n')[-1] or 'The parts could not be joined'
    os.replace(half, path)
    for p in parts:
        os.unlink(p)
    return ''


def flip(*_):
    if pause:
        pause.clear()
    else:
        pause.append(1)


if running():
    sys.exit('already recording')
for s in (signal.SIGINT, signal.SIGTERM):
    signal.signal(s, lambda *_: stop.append(1))
signal.signal(signal.SIGUSR1, flip)
os.makedirs(os.path.dirname(path), exist_ok=True)
folder, name = os.path.split(path)
info = {'pid': os.getpid(), 'file': path, 'mode': mode, 'target': target, 'computer': bool(want.get('computer')), 'mic': bool(want.get('mic'))}
before, parts, trouble, sound = 0.0, [], '', None
take = stream if mode == 'window' or not want.get('pointer', True) else screen
try:
    sound = Sound()
    while not stop:
        began = time.time()
        put(STATE, {**info, 'since': began, 'before': before, 'state': 'on'})
        part = os.path.join(folder, f'.{name[:-4]}-{len(parts) + 1}.mkv')
        trouble = take(part, sound.name)
        before += time.time() - began
        if os.path.exists(part) and os.path.getsize(part) > 1000:
            parts.append(part)
        elif os.path.exists(part):
            os.unlink(part)
        if pause and not stop:
            put(STATE, {**info, 'since': 0, 'before': before, 'state': 'paused'})
        while pause and not stop:
            time.sleep(.05)
    put(STATE, {**info, 'since': 0, 'before': before, 'state': 'saving'})
    if parts:
        trouble = join(parts)
except Exception as e:
    trouble = str(e) or type(e).__name__
finally:
    if sound:
        sound.close()
    good = os.path.exists(path) and os.path.getsize(path) > 1000
    if not good and parts and os.path.exists(parts[0]):
        trouble = f'{trouble}. What was recorded is still in {folder}, as hidden files'
    put(LAST, {'file': path, 'ok': good, 'why': '' if good else trouble or 'Nothing was recorded', 'at': time.time()})
    if os.path.exists(STATE):
        os.unlink(STATE)
if not good:
    print(trouble, file=sys.stderr)
    sys.exit(1)
