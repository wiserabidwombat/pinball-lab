"""Table Y sounds: a tune exactly one minute long (120 bpm, 30 bars) in six parts, the watch's rewind, the museum's room
tone and the effects. The bass, piano, trumpet and violin are Table X's recorded notes (tonejs-instruments, see
CREDITS.md), retuned; the clock, brushes, vibraphone and effects are synthesised here.
  python3 tools/ty_make_sounds.py <TableX/Sounds> <out dir>      then afconvert the ty_part_*.wav to m4a"""
import sys, os, wave
import numpy as np
from scipy.signal import butter, sosfilt
SR = 48000; src, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(14)
BEAT = .5; N = 60 * SR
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
def save(name, x, peak=.85):
    x = x - np.mean(x); x = x * peak / max(1e-6, np.abs(x).max()); f = min(len(x), int(.01 * SR)); x[-f:] *= np.linspace(1, 0, f)
    with wave.open(f'{out}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
def put(a, at, x, g=1.):
    i = int(at * SR); n = min(len(x), len(a) - i)
    if n > 0 and i >= 0: a[i:i + n] += x[:n] * g
def load(f):
    with wave.open(f'{src}/{f}.wav') as w: return np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768., w.getframerate()
BANK = {k: {m: load(f'tx_{k}_{m}') for m in ms} for k, ms in dict(bass=(34, 38, 42, 45, 49, 52), piano=(53, 58, 63, 67, 72, 77, 82, 87), horn=(63, 67, 74, 77), violin=(67, 69, 72, 76, 81, 84, 88)).items()}
cache = {}
def note(k, m, sec, rel=.06):
    if (k, m, sec) in cache: return cache[k, m, sec]
    near = min(BANK[k], key=lambda q: abs(q - m)); x, sr = BANK[k][near]
    r = 2 ** ((m - near) / 12) * sr / SR; n = min(int(sec * SR), int(len(x) / r) - 2)
    y = np.interp(np.arange(n) * r, np.arange(len(x)), x); f = min(n, int(rel * SR)); y[-f:] *= np.linspace(1, 0, f) ** 1.4
    cache[k, m, sec] = y; return y
def at(bar, beat):                                               # swung eighths: x.5 lands two thirds of the way
    w = int(beat); f = beat - w
    return (bar * 4 + w + (f * 4 / 3 if f <= .5 else 2 / 3 + (f - .5) * 2 / 3)) * BEAT
P = [np.zeros(N) for _ in range(6)]
# a sly minor tune: eight bars, three times, then six bars of the walls closing in
CH = [('Am', 33, (57, 60, 66, 71)), ('Am', 33, (57, 60, 66, 71)), ('Dm', 38, (60, 64, 65, 69)), ('Dm', 38, (60, 64, 65, 69)),
      ('Am', 33, (57, 60, 66, 71)), ('F7', 41, (57, 63, 67, 72)), ('Bh', 35, (57, 62, 65, 69)), ('E7', 40, (56, 62, 65, 68))]
SC = {'Am': (0, 3, 7, 9, 10, 12), 'Dm': (0, 3, 7, 10, 12), 'F7': (0, 4, 7, 10, 12), 'Bh': (0, 3, 6, 10, 12), 'E7': (0, 4, 7, 8, 10, 12)}
END = [('Am', 33, (57, 60, 66, 71)), ('Am', 34, (58, 61, 67, 70)), ('Am', 35, (59, 62, 68, 71)), ('E7', 36, (60, 63, 69, 72)), ('E7', 40, (62, 65, 68, 74)), ('E7', 40, (62, 65, 68, 77))]
bars = [CH[b % 8] for b in range(24)] + END
# 0: the clock and the bass
tick = modes(.09, [2350, 3900, 5600], [1, .6, .3], [.010, .007, .004], .5); tock = modes(.09, [1650, 2900, 4300], [1, .5, .2], [.012, .008, .004], .4)
def bassnote(m, sec): x = note('bass', m, sec, .08); return bp(x, 45) * .75 + bp(np.tanh(x * 5), 200, 1500) * .35
for s in range(60):
    put(P[0], s, tick, .34); put(P[0], s + .5, tock, .22)
    if s >= 50: put(P[0], s + .25, tock, .16); put(P[0], s + .75, tock, .16)
for b, (q, root, v) in enumerate(bars):
    nxt = bars[(b + 1) % 30][1]; s = SC[q]
    if b < 2: line = [(0, root), (1.5, root + 7), (3, root + 10)]
    elif b < 24: line = [(0, root), (1, root + s[(b * 5 + 1) % len(s)]), (2, root + s[(b * 3 + 2) % len(s)]), (3, nxt + (1 if b % 2 else -1))]
    else: line = [(k / 2, root + (12 if k % 2 else 0)) for k in range(8)]
    for bt, m in line:
        m = m + 12 if m < 33 else m
        put(P[0], at(b, bt) if b < 24 else (b * 4 + bt) * BEAT, bassnote(m, .55 if b >= 24 else .62), 1.5)
# 1: brushes, a rim, a soft heel
brush = noise(.18, .05, 2500, 9000); tip = noise(.09, .016, 5000, 14000); rim = modes(.1, [820, 1650, 2500], [1, .6, .3], [.02, .012, .01], .3)
T = t(.3); heel = np.sin(2 * np.pi * np.cumsum(70 + 90 * np.exp(-T / .02)) / SR) * np.exp(-T / .08) + .3 * modes(.3, [260, 410], [1, .5], [.03, .02])
for b in range(30):
    for bt in (0, 1, 1.5, 2, 3, 3.5): put(P[1], at(b, bt), tip, .30 if bt % 1 else .42)
    for bt in (1, 3): put(P[1], at(b, bt), brush, .34); put(P[1], at(b, bt), rim, .12)
    for bt in ((0, 2.5) if b % 2 else (0,)): put(P[1], at(b, bt), heel, .8)
    if b % 4 == 3:
        for k in range(4): put(P[1], at(b, 2 + k / 2), brush, .2 + .08 * k)
    if b >= 24:
        for k in range(16): put(P[1], (b * 4 + k / 4) * BEAT, tip, .16 + .02 * (b - 24))
# 2: vibraphone
def vibe(m, sec=1.6):
    f = 440 * 2 ** ((m - 69) / 12); T = t(sec)
    return (np.sin(2 * np.pi * f * T) + .22 * np.sin(2 * np.pi * f * 4 * T) * np.exp(-T / .12) + .06 * np.sin(2 * np.pi * f * 9.2 * T) * np.exp(-T / .03)) * np.exp(-T / .55) * (1 - .22 * np.sin(2 * np.pi * 5.5 * T)) * np.minimum(1, T / .002) * np.minimum(1, (sec - T) / .05)
for b, (q, root, v) in enumerate(bars):
    hits = [(0, 1.), (1.5, .8)] if b % 2 == 0 else [(.5, .7), (2.5, .9)]
    if b >= 24: hits = [(k, .8) for k in range(4)]
    for bt, g in hits:
        for m in v: put(P[2], at(b, bt), vibe(m + 12), .10 * g)
    if b % 8 in (3, 7) and b < 24:
        for k, m in enumerate(v): put(P[2], at(b, 2 + k / 2), vibe(m + 12 + (12 if k == 3 else 0)), .15)
# 3: piano, a low riff in octaves that answers the bass
RIFF = [(0, 0), (.5, 3), (1.5, 0), (2, -1), (2.5, 0)]
for b, (q, root, v) in enumerate(bars):
    r = root + 24 if root < 38 else root + 12
    if b < 24:
        for bt, d in (RIFF if b % 2 == 0 else [(1.5, 7), (2, 6), (2.5, 3), (3.5, 0)]):
            for o in (0, 12): put(P[3], at(b, bt), note('piano', r + d + o, .30 if bt % 1 else .4, .1), .62 if o == 0 else .4)
        if b % 4 == 3:
            for m in v: put(P[3], at(b, 3), note('piano', m + 12, .9, .2), .28)
    else:
        for k in range(8): put(P[3], (b * 4 + k / 2) * BEAT, note('piano', v[k % 4] + 12, .3, .1), .55)
# 4: the trumpet, with a mute in, has the tune
TUNE = {0: [(1, 76, .8), (2, 75, .4), (2.5, 76, 1.0)], 1: [(1, 72, .5), (1.5, 69, 1.4)], 2: [(1, 77, .8), (2, 76, .4), (2.5, 74, 1.1)], 3: [(1.5, 72, .4), (2, 74, .4), (2.5, 72, .4), (3, 69, .8)],
        4: [(1, 76, .8), (2, 79, .4), (2.5, 78, .5), (3.5, 76, 1.2)], 5: [(1.5, 75, .4), (2, 72, 1.4)], 6: [(.5, 74, .4), (1, 72, .4), (1.5, 71, .4), (2, 69, .4), (2.5, 74, .9)], 7: [(0, 71, .8), (1.5, 68, .4), (2, 69, .4), (2.5, 71, 1.0)]}
def mute(x): y = bp(x, 500, 3400); return y + .5 * bp(x, 1300, 2300)
for b in range(24):
    for bt, m, d in TUNE[b % 8]:
        put(P[4], at(b, bt), mute(note('horn', m - (12 if b < 8 and False else 0), d * .62, .09)), 1.05)
for k, m in enumerate([76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 88]): put(P[4], 48 + k, mute(note('horn', m, .55, .1)), .8)
# 5: violin: long high notes over the tune, then a tremolo that climbs to midnight
HI = [84, 81, 81, 77, 84, 84, 81, 80]
for b in range(24): put(P[5], b * 2., note('violin', HI[b % 8] - (0 if b >= 8 else 12), 2.05, .3), .75); put(P[5], b * 2. + 1, note('violin', HI[b % 8] - 12 - (3 if b % 2 else 0), 1.0, .2), .35)
for k in range(96):
    m = 76 + k * 12 / 96; put(P[5], 48 + k * .125, note('violin', round(m), .16, .05), .5 + .5 * k / 96)
LEVEL = [.20, .055, .075, .10, .085, .085]
for i, x in enumerate(P):
    r = np.sqrt(np.mean(x ** 2)); P[i] = x * LEVEL[i] / r * (.55 if i == 0 else 1)
mix = sum(P); k = .86 / np.percentile(np.abs(mix), 99.95); print('mix scale', k, [round(20 * np.log10(np.abs(x * k).max()), 1) for x in P])
def room(x):                                                     # a marble hall
    y = x.copy()
    for d, g in ((.031, .16), (.047, .13), (.071, .10), (.103, .075), (.149, .05), (.211, .035)): n = int(d * SR); y[n:] += bp(x[:-n], 250, 5000, 1) * g
    return y
for i, x in enumerate(P):
    y = np.tanh(room(x * k)); f = int(.02 * SR); y[-f:] *= np.linspace(1, 0, f)
    with wave.open(f'{out}/ty_part_{i}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32000).astype('<i2').tobytes())
np.save(f'{out}/mix.npy', (mix * k).astype('f4'))
# the rewind: the tape backwards, faster and faster, then the brake
L = 2.8; n = int(L * SR); u = np.linspace(0, 1, n); sp = 1.2 + 5.5 * np.sin(np.pi * np.minimum(1, u * 1.02)) ** .8; pos = np.cumsum(sp); src_ = mix[::-1] * k
rw = np.interp(pos, np.arange(len(src_)), src_); rw = bp(rw, 180, 7500) + .10 * bp(rng.normal(size=n), 900, 5000) * sp / 6
ck = np.zeros(n); q = 0.
while q < L - .05: put(ck, q, tick, .5); q += .16 / (1 + 4 * np.sin(np.pi * q / L))
save('ty_rewind', (rw + ck) * np.minimum(1, (1 - u) * 14) * np.minimum(1, u * 40), .7)
# the museum at night: a dozen clocks that don't agree, a long way off. 8 s, loops
n = 8 * SR; bed = np.zeros(n + SR)
for per, f, g, off in ((1, 2100, .5, 0), (1, 1500, .4, .5), (.5, 3300, .16, .13), (.8, 2700, .15, .31), (1.6, 900, .3, .7), (2, 620, .4, 1.1)):
    q = off
    while q < 8: put(bed, q, modes(.1, [f, f * 1.7, f * 2.6], [1, .4, .2], [.011, .007, .004], .15), g); q += per
air = bp(rng.normal(size=n + SR), 180, 600, 1) * .05; f = np.linspace(0, 1, SR); air[:SR] = air[:SR] * np.sqrt(f) + air[n:n + SR] * np.sqrt(1 - f)
save('ty_bed', room(bed)[:n] + air[:n], .3)
# effects
def bell(f, s=2.4, d=1.): return modes(s, [f * r for r in (.5, 1, 1.19, 1.5, 2, 2.74, 3.76, 5.1)], [.5, 1, .55, .3, .5, .25, .15, .08], [d * q for q in (1.4, .9, .7, .5, .45, .25, .15, .08)], .1) * np.minimum(1, (s - t(s)) / .1)
def seq(s, items):
    x = np.zeros(int(s * SR)); [put(x, a, y) for a, y in items]; return x
clack = modes(.14, [520, 1180, 2300, 3700], [1, .7, .5, .3], [.02, .015, .01, .006], .6)
S = {}
S['key'] = (seq(.6, [(0, clack * .6), (.07, clack * .8), (.14, clack), (.15, modes(.45, [1175, 2350, 3520], [.6, .3, .1], [.16, .09, .05]))]), .6)
S['click'] = (modes(.12, [900, 1900, 3100], [1, .6, .3], [.018, .01, .006], .4), .5)
S['shot'] = (seq(1.2, [(0, bell(880, 1.1, .3))]), .45)
S['job'] = (seq(1.8, [(0, bell(659, 1.6, .4)), (.09, bell(880, 1.6, .4)), (.18, bell(1319, 1.6, .5))]), .6)
g = np.sin(np.pi * np.minimum(1, t(1.5) / 1.4)) ** .5
rat = np.zeros(int(1.5 * SR)); q = 0.
while q < 1.3: put(rat, q, clack, .5); q += .055 + q * .02
S['open'] = (seq(3, [(0, rat + bp(rng.normal(size=len(rat)), 150, 900) * g * .5), (1.32, modes(1.5, [196, 311, 523, 831], [1, .8, .5, .3], [.5, .35, .2, .1], 1.) * 1.6), (1.4, bell(523, 1.6, .5) * .5)]), .75)
S['steal'] = (seq(3.4, [(i * .055, bell(f, 2.4, .5) * .6) for i, f in enumerate((523, 659, 784, 988, 1175, 1568, 1976, 2637))]), .7)
S['hush'] = (np.sin(np.pi * np.minimum(1, t(.55) / .55)) ** .6 * bp(rng.normal(size=int(.55 * SR)), 2400, 7500) * (.8 + .2 * np.sin(2 * np.pi * 28 * t(.55))), .4)
S['wrong'] = (seq(.45, [(0, modes(.2, [233, 466, 699], [1, .6, .4], [.07, .05, .04], .3)), (.13, modes(.3, [208, 416, 624], [1, .6, .4], [.09, .06, .04], .3))]), .55)
S['shake'] = (seq(.9, [(0, bell(1047, .8, .22)), (.08, bell(1568, .8, .25))]), .5)
S['strike'] = (bell(330, 2.8, 1.1) + .4 * bell(660, 2.8, .5), .8)
S['midnight'] = (seq(4, [(k * .62, bell(262, 2.2, 1.1) + .4 * bell(524, 2.2, .5)) for k in range(3)]), .8)
T = t(2.2); f = np.cumsum(420 * np.exp(-T / .8) + 60) / SR
S['late'] = (seq(2.6, [(sum(.06 * 1.22 ** j for j in range(k)), clack * (1 - k / 22)) for k in range(17)]) + np.pad(.35 * bp(np.sin(2 * np.pi * f) + .4 * np.sin(4 * np.pi * f), 120, 2500) * np.exp(-T / .8), (0, int(.4 * SR))), .65)
S['extra'] = (seq(1.6, [(k * .045, clack * (.4 + .04 * k)) for k in range(12)] + [(.6, bell(1319, 1., .3)), (.7, bell(1760, .9, .3))]), .6)
for k_, (x, p) in S.items():
    save('ty_sfx_' + k_, x, p); F = np.abs(np.fft.rfft(x)) ** 2; fr = np.fft.rfftfreq(len(x), 1 / SR); print(k_, '%.2fs' % (len(x) / SR), 'body %.0f%%' % (100 * F[(fr > 200) & (fr < 5000)].sum() / F.sum()))
