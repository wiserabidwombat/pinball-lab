"""Window Seat sounds: a slow noir swing tune (100 bpm, 16 bars, 38.4 s) in six layers that loop together, and the effects.
Bass, trumpet, saxophone, trombone, clarinet, cello and piano are recorded notes (tonejs-instruments, CC BY 3.0, see CREDITS.md),
converted to 32 kHz mono wav named <instrument>_<note>.wav. The vibraphone, drums, rain and effects are synthesised here.
  python3 tools/ws_make_sounds.py <notes dir> <out dir>      then ffmpeg the ws_part_*.wav to flac"""
import sys, os, wave, glob, re
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
SR = 32000; src, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(16); BEAT = .6; BARS = 16; N = int(BARS * 4 * BEAT * SR)
def bp(x, lo=None, hi=None, order=2):
    if lo: x = sosfilt(butter(order, lo, 'high', fs=SR, output='sos'), x)
    if hi: x = sosfilt(butter(order, hi, 'low', fs=SR, output='sos'), x)
    return x
def t(s): return np.arange(int(s * SR)) / SR
def noise(s, d, lo, hi): return bp(rng.normal(size=int(s * SR)) * np.exp(-t(s) / d), lo, hi)
def modes(s, fs, amps, decays, click=0):
    T = t(s); x = sum(a * np.sin(2 * np.pi * f * T + rng.uniform(0, 6)) * np.exp(-T / d) for f, a, d in zip(fs, amps, decays))
    if click: n = int(.02 * SR); x[:n] += click * rng.normal(size=n) * np.exp(-t(.02) / .003)
    return x * np.minimum(1, T / .0008)
SEMI = dict(C=0, Cs=1, D=2, Ds=3, E=4, F=5, Fs=6, G=7, Gs=8, A=9, As=10, B=11); BANK = {}
for f in glob.glob(f'{src}/*.wav'):
    k, n = os.path.basename(f)[:-4].rsplit('_', 1); m = re.match(r'^([A-G]s?)(\d)$', n)
    if not m: continue
    with wave.open(f) as w: x = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768.
    e = np.abs(x); i = max(0, int(np.argmax(e > .06 * e.max())) - 100); x = x[i:]
    x = x / np.sqrt(np.mean(x[:SR // 2] ** 2)) * .12
    BANK.setdefault(k, {})[SEMI[m[1]] + 12 * (int(m[2]) + 1)] = x
cache = {}
def note(k, m, sec, rel=.08, vib=0.):
    key = (k, m, round(sec, 3), vib)
    if key in cache: return cache[key]
    near = min(BANK[k], key=lambda q: abs(q - m)); x = BANK[k][near]; r = 2 ** ((m - near) / 12); n = min(int(sec * SR), int(len(x) / r / 1.02) - 2); T = np.arange(n) / SR
    pos = np.cumsum(r * (1 + vib * np.sin(2 * np.pi * 5.3 * T) * np.clip((T - .25) / .4, 0, 1)))
    y = np.interp(pos, np.arange(len(x)), x); f = min(n, int(rel * SR)); y[-f:] *= np.linspace(1, 0, f) ** 1.5
    cache[key] = y; return y
def at(bar, beat):
    w = int(np.floor(beat)); f = beat - w; return (bar * 4 + w + (f * 4 / 3 if f <= .5 else 2 / 3 + (f - .5) * 2 / 3)) * BEAT
P = [np.zeros((N, 2)) for _ in range(6)]
def put(i, s, x, g=1., pan=0.):                                  # wraps, so tails carry over the loop
    k = (np.arange(len(x)) + int(s * SR)) % N; a = (pan + 1) * np.pi / 4
    np.add.at(P[i][:, 0], k, x * g * np.cos(a) * 1.414); np.add.at(P[i][:, 1], k, x * g * np.sin(a) * 1.414)
# C minor. bass root, bass scale, rootless voicing
C = {'Cm6': (36, (0, 3, 7, 9), (58 - 1, 62, 63, 67)), 'Fm9': (41, (0, 3, 7, 10), (56, 60, 63, 67)), 'G7': (43, (0, 4, 7, 10), (59, 63, 65, 68)), 'Ab7': (44, (0, 4, 7, 10), (54, 58, 60, 65)),
     'Dh': (38, (0, 3, 6, 10), (56, 60, 62, 65)), 'F9': (41, (0, 4, 7, 10), (57, 62, 63, 67)), 'Bbm9': (34, (0, 3, 7, 10), (56, 60, 61, 65)), 'Eb13': (39, (0, 4, 7, 10), (55, 60, 61, 65)),
     'AbM': (44, (0, 4, 7, 11), (55, 58, 60, 63)), 'Cm9': (36, (0, 3, 7, 10), (58, 62, 63, 67))}
bars = 'Cm6 Cm6 Fm9 G7 Cm6 Ab7 Dh G7 Cm9 F9 Bbm9 Eb13 AbM Dh G7 Cm6'.split()
# 0 bass, brushes
def bass(m, s): x = note('contrabass', m, s, .1); return bp(x, 45) * .8 + bp(np.tanh(x * 5), 200, 1600) * .3
swish = lambda s, g: bp(rng.normal(size=int(s * SR)), 1800, 8500) * np.sin(np.pi * np.linspace(0, 1, int(s * SR))) ** 1.5 * g
tap = noise(.12, .025, 1500, 9000) + .25 * modes(.12, [330, 610], [1, .5], [.03, .02])
T = t(.35); heel = np.sin(2 * np.pi * np.cumsum(66 + 90 * np.exp(-T / .02)) / SR) * np.exp(-T / .09)
for b, c in enumerate(bars):
    r, s, _ = C[c]; nx = C[bars[(b + 1) % 16]][0]; k = [r, r + s[(b * 3 + 1) % 4], r + s[(b * 5 + 2) % 4], nx + (1 if (b * 7) % 3 else -1)]
    if b in (0, 4): k[1] = r + 7; k[2] = r + 10 - (1 if c == 'Cm6' else 0)
    for q, m in enumerate(k): put(0, at(b, q), bass(m if m < 52 else m - 12, .60), 1.0 if q % 2 == 0 else .9)
    if b % 4 == 2: put(0, at(b, 3.5), bass(k[3], .22), .6)
    for q in range(4): put(0, at(b, q), swish(.5, .10 if q % 2 else .075), 1, .35 if q % 2 else -.1)
    for q in (1, 3): put(0, at(b, q), tap, .30, .2)
    put(0, at(b, 0), heel, .42)
    if b % 2: put(0, at(b, 3.5), tap, .16, .2)
# 1 vibraphone and piano: room left between them
def vibe(m, sec=2.2):
    f = 440 * 2 ** ((m - 69) / 12); T = t(sec); return (np.sin(2 * np.pi * f * T) + .22 * np.sin(2 * np.pi * f * 4 * T) * np.exp(-T / .12) + .06 * np.sin(2 * np.pi * f * 9.2 * T) * np.exp(-T / .03)) * np.exp(-T / .7) * (1 - .25 * np.sin(2 * np.pi * 4.6 * T)) * np.minimum(1, T / .002) * np.minimum(1, (sec - T) / .05)
for b, c in enumerate(bars):
    v = C[c][2]
    for q, g in ([(0, 1.), (2.5, .7)] if b % 2 == 0 else [(1.5, .85)]):
        for k, m in enumerate(v): put(1, at(b, q) + .012 * k, vibe(m + 12), .055 * g, -.35 + .2 * k)
    if b % 4 == 3:
        for k, m in enumerate((v[3] + 12, v[2] + 12, v[1] + 12, v[0] + 12)): put(1, at(b, 2 + k / 2), note('piano', m, .9, .3), .30, .3)
    elif b % 4 == 1:
        for m in v: put(1, at(b, 3), note('piano', m, .5, .2), .20, .3)
# 2 Satch's trumpet, muted, from across the courtyard
def mute(x): return bp(x, 520, 3600) + .6 * bp(x, 1300, 2400)
TUNE = [(0, 1, 67, 1.3), (0, 2.5, 72, .45), (0, 3, 75, 1.0), (1, 0, 74, 1.6), (1, 3, 72, .4), (1, 3.5, 70, .35), (2, 0, 68, 1.9), (2, 2.5, 72, .45), (2, 3, 77, .5), (2, 3.5, 75, .35), (3, 0, 74, 1.1), (3, 1.5, 71, 1.4),
        (4, 1, 67, .9), (4, 2, 72, .5), (4, 2.5, 75, .45), (4, 3, 79, 1.0), (5, 0, 78, 1.5), (5, 2.5, 75, .4), (5, 3, 72, .5), (6, 0, 74, .9), (6, 1.5, 72, .4), (6, 2, 68, 1.2), (7, 0, 67, 2.0),
        (8, 0, 79, 1.2), (8, 2, 77, .45), (8, 2.5, 75, .45), (8, 3, 74, .5), (9, 0, 72, 1.0), (9, 1.5, 69, 1.5), (10, .5, 73, .5), (10, 1, 77, 1.0), (10, 2.5, 75, .45), (10, 3, 73, .5), (11, 0, 72, .9), (11, 1.5, 67, 1.6),
        (12, 0, 75, 1.1), (12, 2, 72, .5), (12, 2.5, 68, .45), (12, 3, 67, .5), (13, 0, 65, 1.6), (13, 3, 68, .5), (14, 0, 71, .5), (14, .5, 74, .4), (14, 1, 77, 1.0), (14, 2.5, 75, .4), (14, 3, 71, .5), (15, 0, 72, 2.2)]
for b, q, m, d in TUNE: put(2, at(b, q) + rng.uniform(0, .02), mute(note('trumpet', m, d * 1.05, .12, .006 if d > .9 else 0.)), .9 if d > .6 else .75, -.3)
# 3 the chase: ride, saxophone riff, trombone stabs
ride = sum(modes(.8, [f], [a], [d]) for f, a, d in zip([3100, 4270, 5530, 7110, 8900, 11200], [.5, .6, 1, .8, .7, .5], [.25, .22, .2, .15, .12, .1])) * .3 + noise(.8, .08, 5000, 14000) * .5
snare = noise(.16, .045, 900, 9000) + .5 * modes(.16, [190, 335], [1, .6], [.05, .03])
for b, c in enumerate(bars):
    r, s, v = C[c]
    for q in (0, 1, 1.5, 2, 3, 3.5): put(3, at(b, q), ride, .13 if q % 1 else .2, .4)
    for q in ((1.5, 3) if b % 2 else (3.5,)): put(3, at(b, q), snare, .34, .1)
    riff = [(0, 0), (.5, 0), (1.5, s[1]), (2, 0), (2.5, -2), (3, 0)] if b % 2 == 0 else [(.5, s[1]), (1, s[2]), (2, s[1]), (2.5, 0)]
    rr = r + 12
    for q, d in riff: put(3, at(b, q), bp(note('saxophone', max(49, rr + d), .28 if q % 1 else .36, .06), 180), .42, -.25)
    for q in ((1.5,) if b % 2 == 0 else (0, 3.5)):
        for m in v[1:]: put(3, at(b, q), bp(note('trombone', m, .24, .07), 200), .26, .3)
    if b % 8 == 7:
        for k in range(8): put(3, (b * 4 + 2 + k / 4) * BEAT, snare, .16 + .04 * k, .1)
# 4 rain on the skylight and the gutters
rain = np.stack([bp(rng.normal(size=N + SR), 500, 9000, 1) for _ in range(2)], 1) * .045; f = np.linspace(0, 1, SR)[:, None]
rain[:SR] = rain[:SR] * np.sqrt(f) + rain[N:] * np.sqrt(1 - f); P[4] += rain[:N] * (1 + .25 * np.sin(2 * np.pi * np.arange(N) / N * 3))[:, None]
for _ in range(1500): q = rng.uniform(900, 4200); put(4, rng.uniform(0, 38), modes(.05, [q, q * 1.6], [1, .3], [.006, .004]), rng.uniform(.01, .07) , rng.uniform(-1, 1))
for _ in range(170): q = rng.uniform(420, 900); T = t(.09); put(4, rng.uniform(0, 38), np.sin(2 * np.pi * np.cumsum(q * (1 + 4 * T)) / SR) * np.exp(-T / .02), .1, rng.uniform(-.8, .8))
# 5 somebody on the stairs: cellos too close together, a heart, a clock
for b in range(16):
    for m, g in ((48, .5), (49 if b % 4 > 1 else 51, .4), (54 if b % 2 else 55, .25)):
        for k in range(16): put(5, (b * 4 + k / 4) * BEAT, bp(note('cello', m, .20, .06), 120), g * (.35 + .25 * np.sin(np.pi * (k / 16))), (m - 51) * .12)
    for q in (0, 2):
        for d, g in ((0, 1.), (.26, .7)):
            T = t(.3); put(5, (b * 4 + q) * BEAT + d, np.sin(2 * np.pi * np.cumsum(58 + 60 * np.exp(-T / .03)) / SR) * np.exp(-T / .07) + .35 * modes(.3, [210, 330], [1, .5], [.045, .03]), .8 * g)
    for q in range(4): put(5, (b * 4 + q) * BEAT, modes(.08, [2100 if q % 2 else 1600, 3700, 5200], [1, .5, .2], [.01, .006, .004], .4), .10, .5)
def hall(x, wet=.22, s=1.6):                                     # a brick courtyard
    n = int(s * SR); ir = np.stack([bp(rng.normal(size=n), 250, 4200, 1) for _ in range(2)], 1) * np.exp(-t(s) / .33)[:, None]; ir[:int(.018 * SR)] = 0; ir /= np.sqrt((ir ** 2).sum(0))
    y = np.stack([fftconvolve(np.concatenate([x[-n:, c], x[:, c]]), ir[:, c])[n:n + len(x)] for c in (0, 1)], 1); return x + wet * y
LEVEL = [.10, .055, .062, .050, .035, .075]; WET = [.10, .25, .75, .2, .1, .35]
for i in range(6): x = hall(P[i], WET[i]); P[i] = x * LEVEL[i] / np.sqrt(np.mean(x ** 2))
mix = P[0] + P[1] * .7 + P[2] * .6 + P[3]; k = .85 / np.percentile(np.abs(mix), 99.95)
print('scale', round(k, 2), 'peaks', [round(float(np.abs(x * k).max()), 2) for x in P])
def wav(name, x):
    x = x if x.ndim == 2 else x[:, None]
    with wave.open(f'{out}/{name}.wav', 'wb') as w: w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(wavsr); w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
wavsr = SR
for i, x in enumerate(P): wav(f'ws_part_{i}', np.tanh(x * k))
wav('mix_night', np.tanh((P[0] + .8 * P[1] + .75 * P[2]) * k)); wav('mix_arrest', np.tanh((P[0] + .7 * P[1] + .6 * P[2] + P[3]) * k)); wav('mix_visitor', np.tanh((P[5] + .1 * P[4]) * k))
# ---- effects, mono 48 kHz
def seq(s, items):
    x = np.zeros(int(s * SR))
    for a, y in items: i = int(a * SR); n = min(len(y), len(x) - i); x[i:i + n] += y[:n]
    return x
def bell(f, s=2., d=1.): return modes(s, [f * r for r in (.5, 1, 1.19, 1.5, 2, 2.74, 3.76, 5.1)], [.4, 1, .5, .3, .5, .25, .15, .08], [d * q for q in (1.4, .9, .7, .5, .45, .25, .15, .08)], .1) * np.minimum(1, (s - t(s)) / .1)
def tp(m, s, g=1.): return note('trumpet', m, s, .1, .005) * g
def brass(ms, s, g=1.): return sum(note('trombone' if m < 62 else 'trumpet', m, s, .15, .004) for m in ms) * g / len(ms) ** .5
def pad(x, s): return np.concatenate([x, np.zeros(max(0, int(s * SR) - len(x)))])[:int(s * SR)]
def pno(m, s, g=1.): return note('piano', m, s, .2) * g
def ring(s): T = t(s); return (np.sin(2 * np.pi * 1230 * T) + .8 * np.sin(2 * np.pi * 1545 * T) + .3 * np.sin(2 * np.pi * 3100 * T)) * (.5 + .5 * np.sign(np.sin(2 * np.pi * 21 * T))) * np.minimum(1, (s - T) / .12) * .12
def step_(g=1.): return seq(.42, [(0, modes(.3, [118, 205, 330, 610], [1, .8, .5, .25], [.05, .04, .03, .015], .5)), (.09, modes(.2, [150, 280, 520], [.5, .4, .2], [.03, .025, .015], .25)), (.16, modes(.25, [740, 910], [.05, .04], [.09, .07]))]) * g
click = modes(.12, [900, 1900, 3100], [1, .6, .3], [.018, .01, .006], .5)
blindDown = lambda s: seq(s, [(k * .022 * (1 + .02 * k), noise(.05, .008, 900, 7000) * (.35 + .03 * k)) for k in range(int(s / .03))])
T8 = t(3.4); rum = bp(rng.normal(size=len(T8)), 60, 700, 1); S = {}
S['clue'] = seq(1.8, [(0, click * .25), (.03, vibe(72, 1.6) * .2), (.13, vibe(75, 1.5) * .2), (.23, vibe(81, 1.5) * .24)])
S['dark'] = seq(.5, [(0, click * .5), (.02, modes(.4, [392, 588], [.25, .1], [.09, .05]))])
S['blind'] = seq(.65, [(0, blindDown(.5) * .8), (.5, modes(.14, [420, 980, 1900], [1, .6, .3], [.025, .015, .01], .5))])
S['seen'] = seq(.9, [(0, note('cello', 56, .5, .3) * 1.2), (.0, note('cello', 57, .5, .3)), (0, pno(44, .8, .5))])
S['shush'] = bp(rng.normal(size=int(.75 * SR)), 1900, 7500) * np.minimum(1, t(.75) / .05) * np.exp(-np.maximum(0, t(.75) - .3) / .09)
S['phone'] = seq(1.9, [(0, ring(.75)), (.95, ring(.75))])
S['busy'] = seq(1.1, [(k * .36, (np.sin(2 * np.pi * 480 * t(.2)) + np.sin(2 * np.pi * 620 * t(.2))) * .2 * np.minimum(1, (.2 - t(.2)) / .01) * np.minimum(1, t(.2) / .005)) for k in range(3)])
S['wrong'] = seq(1.7, [(0, tp(67, .34)), (.33, tp(66, .34)), (.66, tp(65, .3)), (.96, note('trumpet', 64, .7, .3, .03))])
S['solved'] = seq(2.6, [(0, brass((60, 63, 67), .16)), (.2, brass((60, 63, 67), .16)), (.4, brass((62, 65, 71), .3)), (.75, brass((60, 63, 67, 72, 75), 1.6, 1.25)), (.75, bell(1046, 1.7, .6) * .12), (.75, noise(1.4, .4, 4000, 14000) * .12)])
S['jackpot'] = seq(1.5, [(0, brass((63, 67, 72), .13)), (.15, brass((67, 72, 75), .9, 1.2)), (.15, bell(1568, 1.2, .5) * .12), (.15, noise(.9, .25, 4000, 14000) * .1)])
S['superb'] = seq(2.6, [(k * .1, tp(m, .14, .8)) for k, m in enumerate((67, 72, 75, 79))] + [(.42, brass((60, 67, 72, 75, 79), 1.7, 1.4)), (.42, bell(1046, 2., .8) * .16), (.42, noise(1.8, .5, 3500, 14000) * .15)])
S['visitor'] = seq(2.4, [(0, sum(pno(m, 2.2, .6) for m in (37, 43, 48, 49))), (0, note('cello', 49, 1.8, .8) * .8), (0, note('cello', 48, 1.8, .8) * .8), (.0, note('trombone', 43, 1.2, .6) * .7), (0, noise(.5, .12, 200, 3000) * .3)])
S['step'] = step_()
S['relight'] = seq(1., [(0, click * .8), (.03, modes(.7, [60 * 8, 60 * 12, 60 * 20], [.10, .07, .03], [.25, .2, .12])), (.04, vibe(84, .9) * .12)])
S['safe'] = seq(2., [(0, vibe(72, 1.8) * .16), (.12, vibe(76, 1.7) * .16), (.24, vibe(79, 1.6) * .16), (.36, vibe(83, 1.6) * .16), (.36, brass((60, 64, 67), 1., .5))])
S['caught'] = seq(2.4, [(0, sum(pno(m, 2.2, .7) for m in (36, 42, 43, 49))), (0, brass((48, 54, 60, 61), .9, 1.1)), (.02, noise(.7, .1, 200, 5000) * .7), (.35, seq(1.2, [(q, modes(.4, [w, w * 1.5, w * 2.3], [.2, .14, .08], [.08, .05, .03])) for q, w in zip(np.sort(rng.uniform(0, .8, 14)), rng.uniform(1800, 5200, 14))]))])
S['thunder'] = rum * (np.exp(-T8 / .7) + .5 * np.exp(-((T8 - .55) / .25) ** 2) + .35 * np.exp(-((T8 - 1.3) / .4) ** 2)) + np.pad(noise(.5, .06, 700, 9000), (0, len(T8) - int(.5 * SR))) * 1.2
S['lanes'] = seq(1.3, [(0, vibe(79, 1.1) * .2), (.09, vibe(84, 1.1) * .2), (.18, vibe(87, 1.1) * .2)])
S['target'] = vibe(75, .7) * .2 + pad(click * .1, .7)
S['extra'] = seq(2.2, [(0, brass((60, 64, 67), .2)), (.25, brass((62, 65, 69), .2)), (.5, brass((64, 67, 72, 76), 1.3, 1.2)), (.5, bell(1318, 1.6, .6) * .15)])
S['combo'] = seq(.8, [(0, pno(72, .5, .5)), (.0, vibe(84, .7) * .15)])
S['skill'] = seq(1.2, [(k * .07, vibe(m, 1.) * .18) for k, m in enumerate((72, 75, 79, 84))])
S['save'] = seq(1.3, [(0, vibe(79, 1.) * .18), (.14, vibe(75, 1.) * .18), (.28, vibe(79, 1.) * .2)])
S['bonus'] = seq(2.2, [(0, pno(60, 1.)), (.28, pno(63, 1.)), (.56, pno(62, 1.)), (.84, pno(48, 1.3)), (.84, pno(55, 1.3)), (.84, pno(60, 1.3))])
wavsr = 48000
for n, x in S.items():
    x = bp(x, 90); x = resample_poly(x, 3, 2); x = x * .8 / np.abs(x).max(); f = int(.02 * 48000); x[-f:] *= np.linspace(1, 0, f); X = np.abs(np.fft.rfft(x)) ** 2; F = np.fft.rfftfreq(len(x), 1 / 48000)
    body = X[(F > 200) & (F < 5000)].sum() / X.sum(); print(n, round(len(x) / 48000, 2), f'{body:.0%}', end=' | '); wav(f'ws_sfx_{n}', x)
