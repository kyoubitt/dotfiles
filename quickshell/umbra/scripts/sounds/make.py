#!/usr/bin/python3
"""Makes Umbra's own sounds: power menu, lock screen, screenshots, recordings, buttons and sliders. Only sums, nothing sampled from anywhere.
make.py [FOLDER]    writes them to FOLDER, or to where the shell looks for them
One family: soft round tones from one chord (D, A, D, F#, A), a breath of air at the start, all quieter than speech.
"""
import math, os, random, struct, sys, wave

RATE = 48000
D, A, D2, FS, A2 = 146.83, 220.0, 293.66, 369.99, 440.0
random.seed(7)


def silence(sec):
    return [0.0] * int(RATE * sec)


def add(into, part, at=0.0, much=1.0):
    n = int(at * RATE)
    into.extend([0.0] * (n + len(part) - len(into)))
    for i, v in enumerate(part):
        into[n + i] += v * much
    return into


def tone(freq, sec, soft=0.004, fade=5.0, to=None, bright=0.25):
    """A bell without the clang: the tone, its octave and a little of the twelfth, dying away. `to` slides the pitch."""
    out, ph, n = [], 0.0, int(sec * RATE)
    for i in range(n):
        t = i / RATE
        ph += (freq if to is None else freq * (to / freq) ** (i / n)) / RATE * 2 * math.pi
        env = min(1, t / soft) * math.exp(-fade * t) * min(1, (n - i) / (0.012 * RATE))
        out.append(env * (math.sin(ph) + bright * math.sin(2 * ph) * math.exp(-6 * t) + bright * 0.4 * math.sin(3 * ph) * math.exp(-12 * t)))
    return out


def air(sec, low, high, fade=30.0, soft=0.001):
    """Noise between two pitches: a click, a breath, a shutter blade."""
    a, b = (1 - math.exp(-2 * math.pi * f / RATE) for f in (high, low))
    x = y = 0.0
    out = []
    for i in range(int(sec * RATE)):
        t, w = i / RATE, random.uniform(-1, 1)
        x += a * (w - x)
        y += b * (x - y)
        out.append((x - y) * min(1, t / soft) * math.exp(-fade * t))
    return out


def charge(sec):
    """Rises as the liquid does, over exactly the time the button is held."""
    out, ph, ph2, n = [], 0.0, 0.0, int(sec * RATE)
    x = 0.0
    for i in range(n):
        p = i / n
        f = D * 2 ** (p * p * 1.0)
        ph += 2 * math.pi * f / RATE
        ph2 += 2 * math.pi * f * 1.503 / RATE
        x += (0.02 + 0.10 * p) * (random.uniform(-1, 1) - x)
        env = min(1, i / (0.05 * RATE)) * (0.35 + 0.65 * p) * min(1, (n - i) / (0.02 * RATE))
        out.append(env * (0.6 * math.sin(ph) + 0.28 * p * math.sin(ph2) + 0.2 * math.sin(2 * ph) * p + 0.5 * x))
    return out


def save(folder, name, data, peak):
    top = max(abs(v) for v in data) or 1
    with wave.open(os.path.join(folder, name + '.wav'), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, v / top * peak)) * 32767)) for v in data))


to = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.realpath(__file__)), '..', '..', 'assets', 'sounds')
os.makedirs(to, exist_ok=True)
for ms in (300, 500, 700, 1000, 1400, 2000):
    save(to, f'charge-{ms}', charge(ms / 1000), 0.42)
s = tone(D / 2 * 1.3, 0.5, fade=9, to=D / 2.4, bright=0.1); add(s, tone(D2, 0.7, fade=6), 0, 0.35); add(s, tone(A2, 0.7, fade=7), 0.01, 0.22); add(s, air(0.05, 300, 2500), 0, 0.5)
save(to, 'full', s, 0.62)
s = air(0.03, 700, 4000, 160); add(s, tone(A, 0.32, fade=13), 0.012, 0.8); add(s, tone(D, 0.45, fade=11), 0.085, 1.0); add(s, air(0.03, 400, 2500, 170), 0.085, 0.7)
save(to, 'lock', s, 0.5)
s = air(0.03, 900, 5000, 170); add(s, tone(D2, 0.3, fade=12), 0.005, 0.8); add(s, tone(A2, 0.55, fade=8), 0.08, 0.9)
save(to, 'unlock', s, 0.42)
s = tone(D * 1.06, 0.16, fade=12, to=D, bright=0.5); add(s, tone(D * 0.9, 0.26, fade=13, to=D * 0.8, bright=0.5), 0.13)
save(to, 'wrong', s, 0.5)
s = air(0.035, 1200, 7000, 120); add(s, air(0.06, 700, 5000, 75), 0.055, 0.8); add(s, tone(D, 0.05, fade=60), 0.055, 0.3)
save(to, 'shutter', s, 0.42)
save(to, 'tick', add(tone(D2, 0.12, soft=0.002, fade=38), air(0.012, 1500, 6000, 300), 0, 0.3), 0.4)
s = tone(D2, 0.12, fade=14); add(s, tone(FS, 0.2, fade=16), 0.06, 0.95)
save(to, 'record-start', s, 0.42)
s = tone(FS, 0.14, fade=14); add(s, tone(D2, 0.38, fade=11), 0.09, 0.95)
save(to, 'record-stop', s, 0.42)
# buttons and sliders: a soft tap of wood with a little of the same chord, very short
def tap(freq, body=0.5, sec=0.07, fade=70):
    return add(air(0.012, 900, 4500, 320), tone(freq, sec, soft=0.0015, fade=fade, bright=0.12), 0, body)
save(to, 'tap-press', tap(A), 0.30)
s = tap(D2); add(s, tap(A2, 0.7, 0.10, 45), 0.045); save(to, 'tap-on', s, 0.30)
s = tap(D2); add(s, tap(A, 0.7, 0.10, 45), 0.045); save(to, 'tap-off', s, 0.30)
save(to, 'tap-step', tap(D2, 0.35, 0.03, 130), 0.18)
s = tap(D, 0.9, 0.09, 50); add(s, air(0.02, 500, 2500, 220), 0.004, 0.6); save(to, 'tap-zero', s, 0.36)
s = []
for k, f in enumerate((D2, FS, A2)): add(s, tone(f, 0.30, soft=0.003, fade=13), 0.045 * k, 0.8)
save(to, 'tap-preset', s, 0.34)
for k in range(13):         # the equaliser: from -12 to +12 dB, an octave and a half up
    save(to, f'tap-eq-{k}', tap(A * 2 ** (k / 8), 0.6, 0.06, 65), 0.26)
