"""The Naturalist's own sounds, all synthesized (the machine's noises come from the shared kit).
   python3 tools/nat_make_sounds.py        writes GreyInvasionPinball/Naturalist/Sounds/nat_*   (numpy, scipy; ffmpeg for the flacs)
Clips sit at 200 Hz to 5 kHz, where a phone's speaker is."""
import os, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, lfilter, sosfilt, sosfiltfilt
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../GreyInvasionPinball/Naturalist/Sounds'); os.makedirs(OUT, exist_ok=True)
SR = 48000; rng = np.random.default_rng(11)

def t(s): return np.arange(int(s * SR)) / SR
def hz(m): return 440 * 2 ** ((m - 69) / 12)
NAMES = {'C': 0, 'C#': 1, 'D': 2, 'D#': 3, 'E': 4, 'F': 5, 'F#': 6, 'G': 7, 'G#': 8, 'A': 9, 'A#': 10, 'B': 11}
def midi(n): return 12 * (int(n[-1]) + 1) + NAMES[n[:-1]]
def band(x, lo, hi, order=2): return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)
def low(x, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), x)
def high(x, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)
def env(n, a, d, p=1.0):
    """Fast rise over a seconds, then an exponential fall with time constant d."""
    x = np.arange(n) / SR; return np.minimum(1, x / max(a, 1e-4)) ** p * np.exp(-np.maximum(0, x - a) / d)
def noise(s): return rng.standard_normal(int(s * SR))
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)
def mix(s, *parts):
    out = np.zeros(int(s * SR))
    for at, x in parts:
        i = int(at * SR); x = x[:max(0, len(out) - i)]; out[i:i + len(x)] += x
    return out
def add(*xs):
    out = np.zeros(max(len(x) for x in xs))
    for x in xs: out[:len(x)] += x
    return out
def room(x, amount=0.25, size=1.0):
    """A small wooden room: a handful of echoes, each a little darker."""
    out = np.concatenate([x, np.zeros(int(0.5 * size * SR))]); src = out.copy()
    for k, (d, g) in enumerate([(0.023, .5), (0.037, .42), (0.053, .36), (0.079, .3), (0.113, .22), (0.167, .16), (0.231, .1)]):
        i = int(d * size * SR); out[i:] += amount * g * low(src, 4200 - 420 * k)[:-i]
    return out

def pluck(f, s, bright=0.5, damp=0.996):
    """A plucked string (Karplus-Strong)."""
    n = int(s * SR); p = SR / f - 1; N = int(p); fr = p - N
    x = np.zeros(n); b = rng.uniform(-1, 1, N); b = lfilter([bright], [1, bright - 1], b); b -= b.mean()
    pick = np.roll(b, N // 5); x[:N] = (b - 0.7 * pick)[:n]
    a = np.zeros(N + 4); a[0] = 1; a[N:N + 4] -= damp * np.convolve([.25, .5, .25], [1 - fr, fr])
    y = lfilter([1], a, x); y[-int(.02 * SR):] *= np.linspace(1, 0, int(.02 * SR)); return y / (np.abs(y).max() + 1e-9)
def whistle(f, s, vib=0.004, breath=0.05):
    x = t(s); v = 1 + vib * np.sin(2 * np.pi * 5.4 * x) * np.clip((x - .12) / .2, 0, 1); ph = 2 * np.pi * np.cumsum(f * v * (1 - .02 * np.exp(-x / .02))) / SR
    y = np.sin(ph) + .28 * np.sin(2 * ph) + .1 * np.sin(3 * ph) + .03 * np.sin(4 * ph) + breath * band(noise(s), f * .9, min(f * 2.2, 15000))[:len(x)]
    e = np.minimum(1, x / .03) * np.minimum(1, (s - x) / .05); return y * np.clip(e, 0, 1)
def bar(f, s=0.7, d=0.18):
    """A wooden bar, marimba-like."""
    x = t(s); return (np.sin(2 * np.pi * f * x) * np.exp(-x / d) + .35 * np.sin(2 * np.pi * f * 3.93 * x) * np.exp(-x / (d * .3)) + .12 * np.sin(2 * np.pi * f * 9.2 * x) * np.exp(-x / (d * .1))) * np.minimum(1, x / .001)
def bell(f, s=1.4, d=0.45):
    x = t(s); return sum(g * np.sin(2 * np.pi * f * r * x) * np.exp(-x / (d * q)) for r, g, q in [(1, 1, 1), (2.0, .45, .7), (2.76, .3, .5), (5.4, .16, .25)]) * np.minimum(1, x / .002)
def fiddle(f, s, n=3):
    x = t(s); y = 0
    for k in range(n):
        v = f * (1 + (k - 1) * .0035) * (1 + .005 * np.sin(2 * np.pi * (5.2 + .3 * k) * x + k)); ph = np.cumsum(v) / SR + k * .31
        y = y + 2 * (ph % 1) - 1
    y = band(y, 250, 3600, 1) + .5 * band(y, 900, 1500, 1); return y / n * np.clip(np.minimum(x / .07, (s - x) / .09), 0, 1)
def brass(f, s):
    x = t(s); v = f * (1 + .003 * np.sin(2 * np.pi * 5 * x) * np.clip((x - .25) / .3, 0, 1)) * (1 - .03 * np.exp(-x / .025)); ph = 2 * np.pi * np.cumsum(v) / SR
    e = np.clip(np.minimum(x / .05, (s - x) / .1), 0, 1); y = 0
    for k in range(1, 13):
        if f * k > 7000: break
        y = y + np.sin(k * ph) / k ** .7 * e ** (1 + .28 * k) * np.exp(-((k * f - 900) / 2600) ** 2)
    return y * .4
def page(s=0.35):
    x = t(s); y = band(noise(s), 900, 4800); return y * (np.exp(-((x - .1) / .05) ** 2) + .5 * np.exp(-((x - .2) / .03) ** 2)) * (1 + .5 * np.sin(2 * np.pi * 60 * x))
def scratch(n=3, s=0.12):
    """A pencil on paper."""
    return mix(n * s * .8 + .1, *[(k * s * .8, band(noise(s), 1800, 5200) * np.hanning(int(s * SR)) * (.8 + .2 * (k % 2))) for k in range(n)])
def tune(notes, step, f, last=0.6): return mix(step * len(notes) + last, *[(i * step, f(hz(midi(n)))) for i, n in enumerate(notes)])

def write(name, x, peak=0.85, fade=0.02):
    x = np.asarray(x, float); x = high(x, 90); k = int(fade * SR)
    if fade: x[-k:] *= np.linspace(1, 0, k)
    x = np.tanh(x / np.abs(x).max() * 1.15); x = x / np.abs(x).max() * peak
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
    F = np.abs(np.fft.rfft(x)) ** 2; q = np.fft.rfftfreq(len(x), 1 / SR); inb = F[(q > 200) & (q < 5000)].sum() / F.sum()
    print(f'{name:24s} {len(x) / SR:5.2f} s   200-5000 Hz {inb * 100:4.0f} %' + ('   <- weak on a phone' if inb < .7 else ''))

def clips():
    drum = lambda f, d=.12, s=.4: sweep(f * (1 + 1.2 * np.exp(-t(s) / .02))) * env(int(s * SR), .001, d)
    write('nat_sfx_bait', room(mix(.6, (0, bar(hz(midi('A4')))), (.07, bar(hz(midi('D5')))), (0, .2 * band(noise(.1), 800, 4000) * env(4800, .002, .02))), .2))
    write('nat_sfx_emerge', room(mix(1.3, (0, .5 * band(noise(.7), 700, 3800) * np.hanning(int(.7 * SR)) * (1 + .7 * np.sin(2 * np.pi * 13 * t(.7)))), (.35, .7 * tune(['D5', 'F#5', 'A5', 'D6'], .07, lambda f: pluck(f, .6)))), .25))
    write('nat_sfx_struck', mix(.4, (0, drum(260, .07)), (0, .7 * band(noise(.12), 500, 3000) * env(5760, .001, .025)), (.02, .5 * bar(520, .3, .06))))
    write('nat_sfx_stun', room(mix(1.2, (0, drum(230, .08)), (.05, .6 * sweep(900 - 500 * t(.5) + 40 * np.sin(2 * np.pi * 14 * t(.5))) * env(24000, .01, .2)), *[(.25 + .13 * i, .35 * bell(hz(midi(n)), .7, .16)) for i, n in enumerate(['E6', 'A5', 'E6', 'A5', 'E6'])]), .2))
    write('nat_sfx_net', room(mix(1.7, (0, .7 * band(noise(.3), 600, 4500) * np.hanning(int(.3 * SR)) ** 2), (.17, tune(['D5', 'A5', 'F#5', 'A5', 'D6'], .085, lambda f: add(pluck(f, 1.0), .5 * bell(f, .8, .22)), 1.0)), (.25, .3 * scratch(4))), .25))
    write('nat_sfx_page', mix(.5, (0, page(.4))))
    write('nat_sfx_escape', room(mix(.9, *[(i * .06, .7 * band(noise(.07), 700, 3000) * env(3360, .003, .02) * (1 - i * .1)) for i in range(7)], (.05, .5 * sweep(700 - 420 * t(.6)) * env(28800, .02, .22)))))
    write('nat_sfx_jackpot', room(tune(['A5', 'D6', 'F#6'], .07, lambda f: add(bell(f, 1.0, .28), .6 * pluck(f / 2, .8)), 1.0), .2))
    write('nat_sfx_superJackpot', room(mix(2.4, (0, tune(['D5', 'F#5', 'A5', 'D6', 'F#6', 'A6'], .08, lambda f: add(bell(f, 1.2, .35), .5 * pluck(f, .8)), 1.4)), *[(.48, .5 * brass(hz(midi(n)), 1.3)) for n in ('D4', 'A4', 'D5', 'F#5')], (.48, drum(200, .2, .8))), .25))
    horn = lambda notes: mix(3.0, *[(a, brass(hz(midi(n)), d)) for a, d, n in notes])
    write('nat_sfx_expedition', room(horn([(0, .2, 'A4'), (.2, .2, 'D5'), (.4, .9, 'F#5'), (.4, .9, 'D5'), (.4, .9, 'A4')])[:91200] + mix(1.9, (0, drum(210, .14)), (.2, drum(210, .14)), (.4, drum(180, .25, .8))), .25))
    write('nat_sfx_migration', room(horn([(0, .5, 'D4'), (0, .5, 'A4'), (.5, .5, 'G4'), (.5, .5, 'B4'), (1.0, 1.7, 'D5'), (1.0, 1.7, 'A4'), (1.0, 1.7, 'F#5'), (1.0, 1.7, 'D4')]) * .8 + mix(3.0, *[(i * .125, (.3 + .7 * i / 20) * drum(170 + 20 * (i % 3), .1)) for i in range(20)]), .3, 1.4))
    write('nat_sfx_level', room(mix(2.2, *[(i * .13, .8 * band(noise(.09), 900, 3600) * env(4320, .001, .015) + bar(700 + 60 * (i % 2), .09, .03)) for i in range(5)], (.7, tune(['G5', 'B5', 'D6', 'G6'], .09, lambda f: add(pluck(f, 1), .5 * bell(f, 1, .3)), 1.0))), .25))
    write('nat_sfx_letter', mix(.3, (0, bar(hz(midi('F#5')), .3, .08)), (0, .2 * scratch(1))))
    write('nat_sfx_multiplier', room(tune(['D5', 'G5', 'B5', 'E6'], .06, lambda f: add(bar(f, .7, .16), .3 * bell(f, .6, .15)), .6), .2))
    drop = lambda f, s=.2: sweep(f * (1 + 1.4 * t(s) / s)) * env(int(s * SR), .004, .05)
    write('nat_sfx_splash', mix(.9, (0, band(noise(.8), 350, 3800) * env(int(.8 * SR), .012, .16)), (.03, .8 * drop(330, .25)), (.15, .5 * drop(620)), (.24, .4 * drop(880)), (.36, .3 * drop(740))))
    write('nat_sfx_lily', mix(.45, (0, drop(300, .3) * 1.1), (.0, .4 * bar(420, .4, .09))))
    honk = lambda f, s=.22: band(np.sign(sweep(f * (1 + .15 * np.exp(-t(s) / .03)))) * np.hanning(int(s * SR)) ** .5, 500, 2600)
    write('nat_sfx_heron', mix(.4, (0, honk(430, .2)), (0, .5 * drum(260, .05, .2))))
    write('nat_sfx_reed', room(mix(1.0, (0, .8 * band(noise(.5), 1200, 4800) * np.hanning(int(.5 * SR)) * (1 + .8 * np.sin(2 * np.pi * 19 * t(.5)))), (.25, .8 * drop(280, .3)), (.4, .5 * drop(480)))))
    write('nat_sfx_scoop', room(mix(.6, (0, drum(230, .1)), (.03, .5 * band(noise(.25), 400, 2200) * np.hanning(int(.25 * SR))), (.12, .4 * bar(330, .4, .1)))))
    write('nat_sfx_goal', room(mix(1.9, (0, .5 * scratch(5)), (.4, tune(['A5', 'B5', 'D6', 'F#6', 'A6'], .08, lambda f: bell(f, 1.1, .3), 1.1))), .3))
    write('nat_sfx_skill', room(tune(['D6', 'F#6', 'A6'], .05, lambda f: add(bell(f, .8, .2), .5 * bar(f / 2, .6)), .8), .2))
    write('nat_sfx_saved', room(tune(['A4', 'D5', 'F#5'], .08, lambda f: add(pluck(f, .8), .5 * bar(f, .8, .15)), .8), .2))
    write('nat_sfx_drain', room(tune(['A4', 'F#4', 'D4'], .17, lambda f: add(pluck(f, 1.0, .4), .4 * bar(f, 1.0, .2)), 1.0), .25))
    write('nat_sfx_gameOver', room(mix(3.2, (0, tune(['D5', 'B4', 'G4', 'A4'], .27, lambda f: pluck(f, 1.3, .45), 1.0)), *[(1.15 + .03 * i, .8 * pluck(hz(midi(n)), 2.0, .45)) for i, n in enumerate(['D4', 'A4', 'D5', 'F#5'])], (2.0, .3 * page(.4))), .3))
    write('nat_sfx_shelf', mix(.35, (0, bar(760, .3, .05)), (.05, .6 * bell(1900, .3, .06)), (.0, .4 * band(noise(.05), 900, 4000) * env(2400, .001, .012))))
    write('nat_sfx_combo', room(tune(['F#5', 'A5'], .06, lambda f: bar(f, .5, .13), .4), .15))
    write('nat_sfx_parry', mix(.35, (0, bar(980, .3, .05)), (0, .7 * band(noise(.08), 1000, 4500) * env(3840, .001, .015)), (0, .6 * drum(300, .05, .2))))

def calls():
    def chirp(a, b, s, h=2): return (sweep(np.linspace(a, b, int(s * SR))) + .3 * sweep(np.linspace(a * h, b * h, int(s * SR)))) * np.hanning(int(s * SR))
    write('nat_call_sky', room(mix(1.0, (0, chirp(2100, 2900, .09)), (.12, chirp(2700, 2200, .12)), (.27, chirp(2300, 3200, .08)), (.37, chirp(3100, 2000, .2)), (.62, .7 * chirp(2400, 3000, .09))), .3, 1.5))
    hoot = lambda f, s: (sweep(f * (1 + .06 * np.sin(np.linspace(0, np.pi, int(s * SR))))) + .35 * sweep(2 * f * np.ones(int(s * SR))) + .12 * band(noise(s), 400, 1500)) * np.hanning(int(s * SR)) ** .7
    write('nat_call_cave', room(mix(1.0, (0, hoot(430, .2)), (.27, hoot(390, .45))), .8, 2.2))
    s = .2; croak = lambda f: band(np.sign(sweep(f * np.ones(int(s * SR)))) * (.5 + .5 * np.sign(sweep(34 * np.ones(int(s * SR))))) * np.hanning(int(s * SR)) ** .5, 380, 2400)
    write('nat_call_pond', room(mix(.8, (0, croak(210)), (.22, 1.1 * croak(280)), (.48, .3 * chirp(500, 1100, .1))), .25))
    growl = band(np.sign(sweep(250 + 60 * np.sin(np.linspace(0, np.pi, int(.45 * SR))))) * (1 + .6 * np.sin(2 * np.pi * 27 * t(.45)))[:int(.45 * SR)], 420, 2200) * np.hanning(int(.45 * SR)) ** .6
    write('nat_call_grove', room(mix(1.0, (0, .4 * band(noise(.3), 1200, 4500) * np.hanning(int(.3 * SR))), (.12, growl), (.6, .5 * chirp(900, 1300, .1)), (.72, .5 * chirp(1200, 800, .13))), .25))

def beds():
    """Loops: the ends are cross-faded into the starts."""
    L, X = 14, 2; n = L * SR
    def loop(x): x = x.copy(); k = X * SR; w = np.linspace(0, np.pi / 2, k); y = x[:n].copy(); y[:k] = x[:k] * np.sin(w) + x[n:n + k] * np.cos(w); return y
    slow = lambda f: .6 + .4 * np.sin(2 * np.pi * f * t(L + X))
    def scatter(make, count, lo=.2):
        x = np.zeros((L + X) * SR)
        for _ in range(count):
            c = make(); i = rng.integers(int(.1 * SR), n - len(c) - SR // 5); x[i:i + len(c)] += c * rng.uniform(lo, 1)
        x[n:] = 0; return x
    def bird():
        f = rng.uniform(2200, 4200); k = rng.integers(2, 6); s = rng.uniform(.05, .11)
        return mix(k * s * 1.5 + .1, *[(i * s * 1.5, sweep(np.linspace(f, f * rng.uniform(.8, 1.3), int(s * SR))) * np.hanning(int(s * SR))) for i in range(k)])
    write('nat_bed_day', loop(.16 * band(noise(L + X), 300, 1600) * slow(1 / 7)) + .45 * scatter(bird, 15)[:n], .6, 0)
    x = t(L + X); cricket = np.sin(2 * np.pi * 4100 * x) * (np.sin(2 * np.pi * 26 * x) > .2) * (np.sin(2 * np.pi * 1.0 * x) > .1); cricket = low(cricket, 4800)
    c2 = np.sin(2 * np.pi * 3500 * x) * (np.sin(2 * np.pi * 31 * x) > .3) * (np.sin(2 * np.pi * .5 * x + 1) > .3); c2 = low(c2, 4400)
    hoot = lambda: mix(1.4, *[(a, sweep(f * np.ones(int(s * SR))) * np.hanning(int(s * SR))) for a, s, f in [(0, .25, 420), (.4, .16, 400), (.62, .6, 390)]])
    write('nat_bed_night', loop(.14 * band(noise(L + X), 250, 1000) * slow(1 / 7) + .16 * cricket + .1 * c2) + .5 * scatter(hoot, 2, .8)[:n], .6, 0)
    gulp = lambda: sweep(rng.uniform(300, 700) * (1 + t(.14) * 6)) * env(int(.14 * SR), .01, .03)
    write('nat_bed_pond', loop(.3 * band(noise(L + X), 350, 1500) * slow(3 / 7) + .15 * band(noise(L + X), 1500, 4000) * slow(4 / 7)) + .5 * scatter(gulp, 60)[:n], .6, 0)

# ---- the music: one tune, five layers that loop together ------------------------------------------------------------------
BPM = 118; E8 = 60 / BPM / 2; BARS = 24; TOTAL = int(round(BARS * 8 * E8 * SR))
CH = 'D D G D D G A A  D D G D G A D D  Bm G D A Bm G A A'.split()
VOICE = {'D': ['D3', 'A3', 'D4', 'F#4', 'A4'], 'G': ['G2', 'B3', 'D4', 'G4', 'B4'], 'A': ['A2', 'A3', 'C#4', 'E4', 'A4'], 'Bm': ['B2', 'B3', 'D4', 'F#4', 'B4']}
A1 = [('D5', 2), ('F#5', 1), ('A5', 2), ('B5', 1), ('A5', 1), ('F#5', 1), ('E5', 1), ('F#5', 1), ('D5', 4), ('A4', 2), ('B4', 2), ('D5', 1), ('G5', 2), ('F#5', 1), ('E5', 1), ('D5', 1), ('F#5', 3), ('E5', 1), ('D5', 4)]
TUNE = A1 + [('D5', 2), ('F#5', 1), ('A5', 2), ('B5', 1), ('A5', 1), ('F#5', 1), ('B5', 2), ('D6', 1), ('B5', 2), ('A5', 1), ('G5', 1), ('B5', 1), ('A5', 3), ('F#5', 1), ('E5', 2), ('C#5', 2), ('E5', 6), ('A4', 2)] \
     + A1 + [('B5', 2), ('A5', 1), ('G5', 2), ('F#5', 1), ('G5', 1), ('B5', 1), ('A5', 2), ('G5', 1), ('E5', 2), ('F#5', 1), ('G5', 1), ('E5', 1), ('D5', 3), ('F#5', 1), ('D5', 4), ('D5', 2), (None, 6)] \
     + [('B5', 3), ('A5', 1), ('F#5', 4), ('G5', 3), ('F#5', 1), ('D5', 4), ('F#5', 2), ('A5', 2), ('D6', 4), ('C#6', 2), ('B5', 2), ('A5', 4), ('B5', 3), ('C#6', 1), ('D6', 2), ('B5', 2), ('G5', 2), ('B5', 2), ('D6', 2), ('B5', 2), ('A5', 6), ('G5', 1), ('F#5', 1), ('E5', 6), ('C#5', 2)]
assert sum(d for _, d in TUNE) == BARS * 8

def music():
    def put(out, at, x):                                             # tails wrap round, so the loop has no seam
        i = int(at * E8 * SR) + np.arange(len(x)); np.add.at(out, i % TOTAL, x)
    P = [np.zeros(TOTAL) for _ in range(5)]
    cache = {}
    def pl(n, s, b): return cache.setdefault((n, s, b), pluck(hz(midi(n)), s, b))
    for b, c in enumerate(CH):
        v = VOICE[c]; o = b * 8
        for k, i in enumerate([0, 2, 3, 4, 1, 3, 2, 4]):              # picked guitar
            put(P[0], o + k, (.55 if k % 4 else .8) * pl(v[i], 1.4, .45) * rng.uniform(.85, 1))
        for k, i in [(0, 0), (3, 0), (4, 1)]:                          # upright bass, with enough harmonics for a phone
            f = hz(midi(v[0]) + (7 if i else 0)); x = t(.55); y = sum(np.sin(2 * np.pi * f * h * x) / h ** .8 for h in range(1, 7)) * env(len(x), .006, .22); put(P[0], o + k, .32 * y)
        for k in range(8):                                             # shaker and claps
            s = .09; put(P[2], o + k + (.06 if k % 2 else 0), (.5 if k % 2 else .32) * band(noise(s), 2500, 7000) * env(int(s * SR), .012, .02))
        for k in (2, 6):
            for d in (0, .011, .023): put(P[2], o + k + d / E8, .55 * band(noise(.12), 900, 2800) * env(5760, .001, .022))
        for k, g in [(0, 1), (3, .5), (4, .8), (6, .4), (7, .55)]:      # frame drum
            f = 150 if k in (0, 4) else 215; x = t(.35); put(P[3], o + k, g * .9 * (sweep(f * (1 + .9 * np.exp(-x / .025))) * env(len(x), .001, .1) + .25 * band(noise(.35), 300, 1800) * env(len(x), .001, .03)))
        for k, i in [(0, 2), (1, 3), (2, 4), (3, 3), (4, 2), (5, 3), (6, 4), (7, 3)]:  # fiddles, short bows
            put(P[3], o + k, .42 * fiddle(hz(midi(v[i]) + 12), E8 * .92))
        for n in v[1:4]: put(P[3], o, .16 * fiddle(hz(midi(n) + 12), E8 * 7.8))
        top = {'D': 'F#4', 'G': 'G4', 'A': 'E4', 'Bm': 'D4'}[c]
        for n, g in [(top, 1), (v[1], .7), (v[2], .7)]: put(P[4], o, g * .5 * brass(hz(midi(n)), E8 * 3.6)); put(P[4], o + 4, g * .42 * brass(hz(midi(n)), E8 * 2.7))
        put(P[4], o + 7, .5 * brass(hz(midi(top) + (5 if c != 'D' else 3)), E8 * .9))
    at = 0
    for n, d in TUNE:
        if n:
            put(P[1], at, .5 * whistle(hz(midi(n)), d * E8 * .96 + .03)); put(P[1], at, .4 * pl(n, .9, .6)); put(P[1], at, .16 * bar(hz(midi(n)), .5, .12))
        at += d
    for i, (x, g) in enumerate(zip(P, [.55, .5, .32, .55, .6])):
        x = np.tile(x, 2); wet = x.copy()
        for d, k in [(.031, .22), (.047, .18), (.083, .13), (.127, .09)]: wet += k * low(np.roll(x, int(d * SR)), 3500)
        x = high(wet, 80)[TOTAL:]; x = np.tanh(x / np.percentile(np.abs(x), 99.7) * .9); x = x / np.abs(x).max() * g
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-ar', '32000', '-sample_fmt', 's16', '-compression_level', '12', f'{OUT}/nat_part_{i}.flac'], input=x.astype('<f4').tobytes(), check=True)
        print('part', i, round(TOTAL / SR, 2), 's', round(os.path.getsize(f'{OUT}/nat_part_{i}.flac') / 1e6, 2), 'MB', 'rms', round(float(np.sqrt((x ** 2).mean())), 3))
    return P

for w in sys.argv[1:] or ['clips', 'calls', 'beds', 'music']: globals()[w]()
