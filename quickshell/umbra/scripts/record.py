#!/usr/bin/python3
"""record.py FILE.mp4 '{"mode": "screen" | "area" | "window", "target": OUTPUT | "x,y WxH" | ID, ...}'

More keys, all optional: computer, mic (sound from the speakers, from the microphone), micName (which one), levels (how loud
each is, 0 to 1), pointer, fps, quality (small, good, very, best), output, ox, oy, scale (the screen an area is on) and box.
record.py --sound '{"computer": 1, "mic": 0.5}' changes the levels of the recording that is running.
record.py --replay FOLDER '{...}' keeps the last seconds of a screen (`length`) in memory, and nothing on the disk until it reads
"save" on its input; "length N" changes how much. It says how it is doing in lines of JSON and ends with its input.
Records until SIGINT or SIGTERM; SIGUSR1 pauses and goes on. Every stretch between two pauses is a file of its own, joined
at the end. It runs by itself, so a restart of the shell does not cut a video short: the shell finds it through
$XDG_RUNTIME_DIR/umbra-record.json, and what came out of it in umbra-record-last.json. The screen and an area go through
wf-recorder. A window, or anything without the pointer, comes from niri as a stream.
The graphics chip makes the video where it can, which leaves the processor almost idle. After the first recording a short
trial finds out: half a second is recorded and held against a picture of the screen, because some set-ups give it upside down.
"""
import fcntl, glob, json, os, re, shutil, signal, subprocess, sys, threading, time

RUN = os.environ.get('XDG_RUNTIME_DIR', '/tmp')
STATE, LAST = os.path.join(RUN, 'umbra-record.json'), os.path.join(RUN, 'umbra-record-last.json')
LEVELS = os.path.join(RUN, 'umbra-record-levels.json')
REPLAY = os.path.join(RUN, 'umbra-replay.json')
CHIP = os.path.join(os.environ.get('XDG_CACHE_HOME') or os.path.expanduser('~/.cache'), 'umbra', 'record-chip.json')


def put(file, what):
    with open(file + '.new', 'w') as f:
        json.dump(what, f)
    os.replace(file + '.new', file)


def loud(mixer, levels):
    """Sets how loud each sound is in the video. A slider's half sounds half as loud, as with every volume."""
    c, m = (max(0.0, min(1.0, float(levels.get(k, 1)))) ** 3 for k in ('computer', 'mic'))
    p = ' '.join(f'"{n}:Gain 1" {c:.5f} "{n}:Gain 2" {m:.5f}' for n in ('left', 'right'))
    subprocess.run(['pw-cli', 'set-param', mixer, 'Props', f'{{ params = [ {p} ] }}'], capture_output=True, timeout=3)
    put(LEVELS, levels)


if sys.argv[1] == '--sound':
    for file in (STATE, REPLAY):
        try:
            now = json.load(open(file))
            if now.get('mixer'):
                loud(now['mixer'], json.loads(sys.argv[2]))
        except (OSError, ValueError):                           # that one is not running
            pass
    sys.exit()

keeps = sys.argv[1] == '--replay'
path, want = sys.argv[1 + keeps], json.loads(sys.argv[2 + keeps])
mode, target = want['mode'], str(want['target'])
CRF = {'small': 28, 'very': 18, 'best': 14}.get(want.get('quality'), 22)
stop, pause = [], []                                            # filled by the signals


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


def most():
    """Pictures a second: never more than the screen shows."""
    try:
        o = json.loads(ask('niri', 'msg', '-j', 'outputs'))
        o = o.get(str(want.get('output') or target)) or next(iter(o.values()))
        return round(o['modes'][o['current_mode']]['refresh_rate'] / 1000)
    except (ValueError, KeyError, TypeError, StopIteration):
        return 60


def card():
    return next(iter(sorted(glob.glob('/dev/dri/renderD*'))), '')


def chip(says=None):
    """Whether the graphics chip makes videos here: True, False or None (not tried yet). A new kernel is tried again."""
    key = [card(), os.uname().release]
    if says is None:
        try:
            seen = json.load(open(CHIP))
            return seen['ok'] if seen['key'] == key else None
        except (OSError, ValueError, KeyError):
            return None if key[0] else False
    os.makedirs(os.path.dirname(CHIP), exist_ok=True)
    put(CHIP, {'key': key, 'ok': says})


def trial():
    """Half a second of the screen from the chip, against a picture of it: is it the same, and the right way up?"""
    out = want.get('output') or (target if mode == 'screen' else '')
    clip, shot = (os.path.join(RUN, f'umbra-trial-{os.getpid()}.{e}') for e in ('mkv', 'ppm'))
    small = lambda f: subprocess.run(['ffmpeg', '-v', 'error', '-i', f, '-vf', 'scale=64:36', '-frames:v', '1', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
        stdin=subprocess.DEVNULL, capture_output=True, timeout=10).stdout
    apart = lambda a, b: sum(abs(x - y) for x, y in zip(a, b)) / len(b)
    try:
        subprocess.run(['timeout', '-s', 'INT', '0.8', 'wf-recorder', '-y', '-f', clip, '-c', 'h264_vaapi', '-d', card(), '-p', 'qp=20', '-r', '30', '-D', '-o', out],
            stdin=subprocess.DEVNULL, capture_output=True, timeout=8)
        subprocess.run(['grim', '-t', 'ppm', '-o', out, shot], capture_output=True, timeout=5)
        a, b = small(clip), small(shot)
        if not a or len(a) != len(b):
            chip(False)
            return
        row = 64 * 3
        up, down = apart(a, b), apart(a, b''.join(b[i:i + row] for i in range(len(b) - row, -1, -row)))
        if up < 16 and down > up + 4:
            chip(True)
        elif down < up:
            chip(False)                                         # upside down; a plain screen says nothing and is tried again
    except (OSError, subprocess.TimeoutExpired):
        pass
    finally:
        for f in (clip, shot):
            if os.path.exists(f):
                os.unlink(f)


class Sound:
    """What to listen to. The speakers and the microphone go through a small mixer of our own that is gone when we are: it
    hears exactly what the speakers play, also behind the equaliser, and each can be made quieter while it records."""
    def __init__(self):
        self.name, self.mixer = None, None
        sink = ask('pactl', 'get-default-sink') if want.get('computer') else ''
        mic = ''
        if want.get('mic'):
            mic = str(want.get('micName') or '')
            if mic not in [l.split('\t')[1] for l in ask('pactl', 'list', 'short', 'sources').split('\n') if '\t' in l]:
                mic = ask('pactl', 'get-default-source')        # none chosen, or it is not plugged in
        if mic.endswith('.monitor') or mic.startswith('@'):     # there is no microphone
            mic = ''
        if sink.startswith('@'):
            sink = ''
        self.heard = {'computer': bool(sink), 'mic': bool(mic)}
        if sink or mic:
            self.name = f'umbra_mix_{os.getpid()}'
            self.conf = os.path.join(RUN, self.name + '.conf')
            with open(self.conf, 'w') as f:
                f.write(MIXER.replace('NAME', self.name))
            self.mixer = subprocess.Popen(['setpriv', '--pdeathsig', 'TERM', 'pipewire', '-c', self.conf], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(40):
                if f'{self.name}_in:input_RR' in ask('pw-link', '-i') and self.name in ask('pactl', 'list', 'short', 'sources'):
                    break
                time.sleep(.05)
            outs = ask('pw-link', '-o').split('\n')
            for node, tag, ends in ((sink, 'monitor_', ('FL', 'FR')), (mic, 'capture_', ('RL', 'RR'))):
                ports = [o for o in outs if o.startswith(f'{node}:{tag}')]
                for side, end in zip(('FL', 'FR'), ends):
                    for p in [o for o in ports if o.endswith(side)] or [o for o in ports if not o.endswith(('FL', 'FR'))][:1]:
                        ask('pw-link', p, f'{self.name}_in:input_{end}')
            loud(self.name + '_in', want.get('levels') or {})

    def close(self):
        if self.mixer:
            self.mixer.terminate()
            self.mixer.wait(3)
            os.unlink(self.conf)


# the first two inputs are the computer, the other two the microphone
MIXER = """context.properties = { log.level = 0 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
    { name = libpipewire-module-rt args = { nice.level = -11 } flags = [ ifexists nofail ] }
    { name = libpipewire-module-protocol-native }
    { name = libpipewire-module-client-node }
    { name = libpipewire-module-adapter }
    { name = libpipewire-module-filter-chain args = {
        node.description = "Umbra recording" media.name = "Umbra recording"
        filter.graph = {
            nodes = [ { type = builtin name = left label = mixer } { type = builtin name = right label = mixer } ]
            inputs = [ "left:In 1" "right:In 1" "left:In 2" "right:In 2" ] outputs = [ "left:Out" "right:Out" ]
        }
        capture.props = { node.name = "NAME_in" node.autoconnect = false audio.channels = 4 audio.position = [ FL FR RL RR ] }
        playback.props = { node.name = "NAME" media.class = Audio/Source priority.session = 1 audio.channels = 2 audio.position = [ FL FR ] }
    } } ]
"""


def screen(part, sound):
    w, h = map(int, re.findall(r'\d+', target)[-2:]) if mode == 'area' else (1000, 1000)
    fast = chip() and min(w, h) * want.get('scale', 1) >= 160   # it does not make very small ones
    cmd = ['wf-recorder', '-y', '-f', part, '-r', str(fps), '-D']
    cmd += ['-c', 'h264_vaapi', '-d', card(), '-p', f'qp={CRF + 1}'] if fast else ['-c', 'libx264', '-p', 'preset=veryfast', '-p', f'crf={CRF}', '-x', 'yuv420p']
    began = time.time()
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
        if fast and time.time() - began < 3:                    # the chip did not want to: from now on without it
            p.communicate()
            chip(False)
            return screen(part, sound)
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
    if chip() and min(w, h) >= 160 and Gst.ElementFactory.find('vah264enc'):
        make = f'video/x-raw,format=NV12,width={w},height={h},framerate={fps}/1,pixel-aspect-ratio=1/1 ! queue ! vah264enc rate-control=cqp qpi={CRF} qpp={CRF + 1} qpb={CRF + 2} b-frames=0 key-int-max={fps * 2}'
    else:
        make = f'video/x-raw,format=I420,width={w},height={h},framerate={fps}/1,pixel-aspect-ratio=1/1 ! queue ! x264enc speed-preset=veryfast tune=zerolatency pass=quant quantizer={CRF} key-int-max={fps * 2}'
    line = Gst.parse_launch(f'pipewiresrc name=frames path={node[0]} keepalive-time=100 ! {take} {cut}! videoconvert ! videoscale add-borders=true ! videorate '
        f'! {make} ! h264parse config-interval=1 ! mpegtsmux ! fdsink fd={mux.stdin.fileno()} sync=false')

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


PIECE, MOST = 2, 1 << 30                                        # seconds in a piece, bytes in all


def replay():
    """wf-recorder never stops; ffmpeg cuts what it makes into pieces of two seconds, and the old ones go. The runtime folder is
    memory, only this user can read it, and it is emptied at the end."""
    box = os.path.join(RUN, 'umbra-replay')
    lock = open(box + '.lock', 'w')
    for _ in range(50):                                         # the one before may still be tidying up
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except OSError:
            time.sleep(.1)
    else:
        sys.exit('It is already running')
    length, saving, wishes = [max(10, int(want.get('length', 120)))], [], []

    def say(**what):
        try:
            print(json.dumps(what), flush=True)
        except OSError:
            stop.append(1)

    def listen():
        for line in sys.stdin:
            word = line.split()
            if word[:1] == ['save']:
                wishes.append(1)
            elif word[:1] == ['length'] and len(word) == 2 and word[1].isdigit():
                length[0] = max(10, int(word[1]))
        stop.append(1)                                          # the shell is gone

    def pieces():
        return sorted(glob.glob(os.path.join(box, '*.ts')))

    def save(files):
        name = os.path.join(path, time.strftime('%Y-%m-%d %H-%M-%S') + ' replay')
        out, half = name + '.mp4', os.path.join(path, '.' + os.path.basename(name) + '.part.mp4')
        why = ''
        try:
            os.makedirs(path, exist_ok=True)
            p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'mpegts', '-i', 'pipe:0', '-c', 'copy', '-bsf:a', 'aac_adtstoasc', '-movflags', '+faststart', half],
                stdin=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
            try:
                for f in files:
                    shutil.copyfileobj(f, p.stdin, 1 << 20)
            except BrokenPipeError:
                pass
            why = p.communicate()[1].decode(errors='ignore').strip().split('\n')[-1]
            if p.returncode == 0 and os.path.getsize(half) > 1000:
                os.replace(half, out)
                why = ''
            else:
                why = why or 'It could not be written'
        except (OSError, ValueError) as e:
            why = str(e)
        finally:
            for f in files:
                f.close()
            if os.path.exists(half):
                os.unlink(half)
        say(saved=out, ok=not why, why=why)
        saving.clear()

    if chip() is None:
        trial()
    if not chip():
        sys.exit('The graphics chip cannot record here' if chip() is False else 'The graphics chip could not be checked. Open a window and try again')
    out = want.get('output') or target
    quit = ['setpriv', '--pdeathsig', 'TERM']                   # whatever happens to us, nothing goes on recording
    sound, both, short, worker = None, [], 0, None

    def end():
        for p, sign in zip(both, (signal.SIGINT, signal.SIGTERM)):
            if p.poll() is None:
                p.send_signal(sign)
                try:
                    p.wait(3)
                except subprocess.TimeoutExpired:
                    p.kill()
                    p.wait()

    try:
        sound = Sound()
        put(REPLAY, {'pid': os.getpid(), 'mixer': sound.mixer and sound.name + '_in'})
        threading.Thread(target=listen, daemon=True).start()
        while not stop:
            shutil.rmtree(box, ignore_errors=True)
            os.makedirs(box, 0o700)
            pipe = os.path.join(box, 'pipe')
            os.mkfifo(pipe, 0o600)
            began = time.time()
            both[:] = [subprocess.Popen([*quit, 'wf-recorder', '-y', '-m', 'mpegts', '-f', pipe, '-o', out, '-r', str(fps), '-D', '-c', 'h264_vaapi', '-d', card(),
                    '-p', f'qp={CRF + 1}', '-p', f'g={fps * PIECE}', '-p', 'bf=0', *(['--audio=' + sound.name, '-C', 'aac'] if sound.name else [])],
                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True),
                subprocess.Popen([*quit, 'ffmpeg', '-nostdin', '-v', 'quiet', '-analyzeduration', '1000000', '-f', 'mpegts', '-i', pipe, '-map', '0', '-c', 'copy', '-f', 'segment', '-segment_time', str(PIECE),
                    '-segment_format', 'mpegts', os.path.join(box, '%09d.ts')], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)]
            told = -1
            while not stop and all(p.poll() is None for p in both):
                all_ = pieces()
                keep = length[0] // PIECE + 2                   # the newest is still being written, the oldest is cut into
                size = {f: os.path.getsize(f) for f in all_}
                while len(all_) > 1 and (len(all_) > keep or sum(size[f] for f in all_) > MOST or shutil.disk_usage(RUN).free < 200 << 20):
                    os.unlink(all_.pop(0))
                held = min(length[0], max(0, len(all_) - 1) * PIECE)
                if held != told:
                    told = held
                    say(held=held)
                if wishes:
                    wishes.clear()
                    if not saving and held:
                        saving.append(1)
                        say(saving=True)
                        worker = threading.Thread(target=save, args=([open(f, 'rb') for f in all_[-(length[0] // PIECE + 1):]],))
                        worker.start()
                time.sleep(.1)
            end()
            if not stop:                                        # the screen went away for a moment, or it does not want to
                short = short + 1 if time.time() - began < 10 else 0
                if short > 4:
                    sys.exit('The recorder keeps stopping')
                say(held=0)
                time.sleep(1)
    finally:
        end()
        if worker:
            worker.join(60)
        shutil.rmtree(box, ignore_errors=True)
        if sound:
            sound.close()
        if os.path.exists(REPLAY):
            os.unlink(REPLAY)


fps = max(10, min(120, most(), int(want.get('fps', 30))))
if keeps:
    for s in (signal.SIGINT, signal.SIGTERM):
        signal.signal(s, lambda *_: stop.append(1))
    # The shell kills what it started without a word when it goes. So the work is done by a child of ours: it sees its input end
    # and tidies up. If it is the child that dies, we do.
    child = os.fork()
    if not child:
        os.setsid()
        replay()
        sys.exit()
    code = None
    while code is None:
        if stop:
            stop.clear()
            os.kill(child, signal.SIGTERM)
        done, status = os.waitpid(child, os.WNOHANG)
        code = os.waitstatus_to_exitcode(status) if done else time.sleep(.1)
    if code < 0:
        shutil.rmtree(os.path.join(RUN, 'umbra-replay'), ignore_errors=True)
        if os.path.exists(REPLAY):
            os.unlink(REPLAY)
    sys.exit(1 if code < 0 else code)
if running():
    sys.exit('already recording')
for s in (signal.SIGINT, signal.SIGTERM):
    signal.signal(s, lambda *_: stop.append(1))
signal.signal(signal.SIGUSR1, flip)
os.makedirs(os.path.dirname(path), exist_ok=True)
folder, name = os.path.split(path)
info = {'pid': os.getpid(), 'file': path, 'mode': mode, 'target': target, 'output': want.get('output'), 'box': want.get('box')}
before, parts, trouble, sound = 0.0, [], '', None
take = stream if mode == 'window' or not want.get('pointer', True) else screen
try:
    ready = time.time() + (float(want.get('quiet', 0)) if want.get('computer') or want.get('mic') else 0)
    sound = Sound()
    info.update(sound.heard, mixer=sound.mixer and sound.name + '_in')
    time.sleep(max(0, min(2, ready - time.time())))             # the shell's own start sound is not in it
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
    if good and chip() is None:
        trial()
if not good:
    print(trouble, file=sys.stderr)
    sys.exit(1)
