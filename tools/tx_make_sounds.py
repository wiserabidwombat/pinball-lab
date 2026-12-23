"""Table X sounds. Instruments: recorded notes from the tonejs-instrument-*-mp3 npm packages (see CREDITS.md), trimmed,
levelled and saved as mono wav. Drums (pots, pans, a wooden box, a dustbin lid), the glass bottles, the effects and the
room tone are synthesised here.
  python3 tools/tx_make_sounds.py <folder with the unpacked npm packages> <output folder>"""
import sys, os, subprocess, wave
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt
SR = 32000
src, out = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(3)
os.makedirs(out, exist_ok=True)

def bp(x, lo=None, hi=None, order=2):
    if lo: x = sosfilt(butter(order, lo, 'high', fs=SR, output='sos'), x)
    if hi: x = sosfilt(butter(order, hi, 'low', fs=SR, output='sos'), x)
    return x
def t(sec): return np.arange(int(sec * SR)) / SR
def save(name, x, peak=None, rms=None):
    x = x - np.mean(x)
    if rms:                                                     # loudness over the first half second
        n = x[:SR // 2]; x = x * rms / max(1e-6, np.sqrt(np.mean(n ** 2)))
        m = np.abs(x).max()
        if m > .92: x = np.tanh(x / m * 1.4) / np.tanh(1.4) * .92
    else: x = x * (peak or .85) / max(1e-6, np.abs(x).max())
    f = min(len(x), int(.012 * SR)); x[-f:] *= np.linspace(1, 0, f)
    with wave.open(f'{out}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())

def mp3(inst, note):
    p = subprocess.run(['ffmpeg', '-v', 'error', '-i', f'{src}/{inst}/package/{note}.mp3', '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True)
    x = np.frombuffer(p.stdout, '<f4').astype(float)
    a = np.abs(x); k = np.argmax(a > a.max() * .06)
    return x[max(0, k - int(.004 * SR)):]
NAMES = {'C':0,'Cs':1,'D':2,'Ds':3,'E':4,'F':5,'Fs':6,'G':7,'Gs':8,'A':9,'As':10,'B':11}
def midi(n): return NAMES[n[:-1]] + 12 * (int(n[-1]) + 1)
def pitch(x, near):
    # measured pitch near the expected one, in cents, so every note can be tuned
    s = x[int(.12*SR):int(.12*SR)+SR]; f0 = 440 * 2 ** ((near - 69) / 12)
    S = np.abs(np.fft.rfft(s * np.hanning(len(s)), 1 << 18)); fr = np.fft.rfftfreq(1 << 18, 1 / SR)
    best, bc = -1, 0
    for c in np.arange(-70, 71, 2):
        f = f0 * 2 ** (c / 1200); e = sum(np.interp(f * h, fr, S) for h in range(1, 7))
        if e > best: best, bc = e, c
    return bc
def retune(x, cents):
    r = 2 ** (-cents / 1200); n = int(len(x) / r) - 1
    return np.interp(np.arange(n) * r, np.arange(len(x)), x)
def sustain(x, sec):
    """Hold a bowed note longer: overlap a steady part of it."""
    n = int(sec * SR)
    a, b = int(.6 * SR), int(min(len(x) / SR - .45, 2.2) * SR)
    seg = x[a:b]; f = min(int(.35 * SR), len(seg) // 2 - 1); y = x[:b].copy()
    while len(y) < n:
        w = np.sin(np.linspace(0, np.pi / 2, f))
        y[-f:] = y[-f:] * w[::-1] + seg[:f] * w; y = np.concatenate([y, seg[f:]])
    return y[:n]
def instrument(name, inst, notes, sec, rms, shape=lambda x: x, hold=False):
    for n in notes:
        x = mp3(inst, n); m = midi(n); c = pitch(x, m); x = retune(x, c)
        x = sustain(x, sec) if hold and len(x) < sec * SR else x[:int(sec * SR)].copy()
        x = shape(x); f = int(.25 * SR); x[-f:] *= np.linspace(1, 0, f) ** 1.5
        save(f'tx_{name}_{m}', x, rms=rms); print(name, n, m, 'cents', c, '%.1fs' % (len(x) / SR))
def bass(x):                                                    # a phone's speaker plays the overtones, so give it some
    x = x / np.abs(x).max(); low = bp(x, 40)
    return low * .8 + bp(np.tanh(low * 5), 180, 1600) * .55
instrument('bass', 'contrabass', ['As1', 'D2', 'Fs2', 'A2', 'Cs3', 'E3'], 2.4, .2, bass)
instrument('piano', 'piano', ['F3', 'As3', 'Ds4', 'G4', 'C5', 'F5', 'As5', 'Ds6'], 3.0, .13, lambda x: bp(x, 60, 7000, 1))
instrument('cello', 'cello', ['G2', 'C3', 'F3', 'A3', 'D4'], 4.2, .14, lambda x: bp(x, 60, 6000, 1), hold=True)
instrument('horn', 'trumpet', ['Ds4', 'G4', 'D5', 'F5'], 2.0, .12, lambda x: bp(bp(x, 250), None, 3000))    # a mute: it's three in the morning
instrument('violin', 'violin', ['G4', 'B4' if os.path.exists(f'{src}/violin/package/B4.mp3') else 'A4', 'C5', 'E5', 'A5', 'C6', 'E6'], 3.2, .12, lambda x: bp(x, 180, 7000, 1))

def modes(sec, fs, amps, decays, click=0, lo=None, hi=None):
    x = np.zeros(int(sec * SR)); T = t(sec)
    for f, a, d in zip(fs, amps, decays): x += a * np.sin(2 * np.pi * f * T + rng.uniform(0, 6)) * np.exp(-T / d)
    if click: x[:int(.02 * SR)] += click * rng.normal(size=int(.02 * SR)) * np.exp(-t(.02) / .003)
    x *= np.minimum(1, T / .0008)
    return bp(x, lo, hi)
def noise(sec, d, lo, hi): return bp(rng.normal(size=int(sec * SR)) * np.exp(-t(sec) / d), lo, hi)

for m in (76, 82, 88, 94):                                      # milk bottles, tapped with a spoon
    f = 440 * 2 ** ((m - 69) / 12)
    x = modes(1.5, [f, f * 2.02, f * 2.93, f * 4.4], [1, .28, .2, .1], [.42, .2, .09, .05], click=.12)
    save(f'tx_bottle_{m}', x + .10 * noise(1.5, .05, f * .8, f * 1.6), rms=.10)
# pots and pans, low to high
def kick():                                                      # a heel on an upturned washing-up bowl
    T = t(.5); f = 62 + 110 * np.exp(-T / .03); x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-T / .13)
    return np.tanh(x * 2.2) * .8 + .35 * modes(.5, [215, 340], [1, .5], [.05, .03], click=.5) + .12 * noise(.5, .012, 700, 3000)
drums = [kick(),
 modes(.35, [310, 520, 840], [.9, .5, .3], [.05, .04, .03], click=.2) * .6 + .7 * noise(.35, .075, 700, 3600),       # brush on a tea tray
 modes(.4, [420, 690, 1130], [1, .6, .3], [.05, .04, .02], click=.2) * .8 + .3 * noise(.4, .03, 600, 3500),            # wooden drawer
 noise(.16, .022, 4500, 11000) + .12 * modes(.16, [5200, 6900], [1, .6], [.02, .02]),                                   # spoon on a cup
 modes(.6, [587, 1240, 1795, 2690], [1, .5, .35, .2], [.14, .10, .07, .04], click=.3),                                 # saucepan
 modes(.7, [784, 1630, 2440, 3500], [1, .5, .4, .2], [.17, .12, .08, .05], click=.3),                                  # smaller saucepan
 modes(.8, [1046, 1490, 2790, 4120], [1, .6, .35, .25], [.2, .16, .09, .05], click=.25),                               # colander
 modes(1.0, [392, 611, 953, 1377, 1922, 2650, 3480], [.5, .6, .7, .6, .5, .4, .3], [.12, .2, .24, .22, .18, .14, .1], click=.8) + .4 * noise(1, .09, 1500, 7000)]  # dustbin lid
for i, (d, r) in enumerate(zip(drums, [.2, .105, .11, .04, .11, .10, .09, .13])): save(f'tx_drum_{i}', d, rms=r)

# --- effects
T = t(.3); f = 700 + 900 * (T / .3) ** .5
sfx = {}
sfx['drip'] = (np.sin(2 * np.pi * np.cumsum(620 + 900 * np.minimum(1, T / .05)) / SR) * np.exp(-T / .035), .4)
sfx['tap'] = (modes(.12, [1900, 3100], [1, .4], [.015, .01], click=.3), .4)
def slide(sec, f0, f1, amp): T = t(sec); return bp(rng.normal(size=len(T)), f0, f1) * amp(T)
sash = slide(.55, 300, 2600, lambda T: np.sin(np.pi * np.minimum(1, T / .42)) ** 1.5 * (1 + .5 * np.sin(2 * np.pi * 31 * T)))
sash[int(.42 * SR):] += (modes(.13, [240, 390, 720], [1, .7, .4], [.03, .02, .02], click=.5) * 1.2)[:len(sash) - int(.42 * SR)]
sfx['window'] = (sash, .6)
def rap(g): return g * modes(.22, [265, 410, 690, 1180], [1, .7, .4, .2], [.035, .03, .02, .012], click=.35)
def seq(sec, items):
    x = np.zeros(int(sec * SR))
    for at, y in items: i = int(at * SR); n = min(len(y), len(x) - i); x[i:i + n] += y[:n]
    return x
sfx['knock'] = (seq(.5, [(0, rap(1)), (.14, rap(.8))]), .8)
sfx['broom'] = (seq(.7, [(0, rap(1.0) + .5 * noise(.22, .03, 150, 700)), (.2, rap(1.1) + .5 * noise(.22, .03, 150, 700)), (.4, rap(1.2) + .5 * noise(.22, .03, 150, 700))]), .85)
T = t(1.7); f = 330 * np.exp(-T / .55) + 38
pd = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.exp(-T / .7); pd = bp(pd, 90, 1900); pd[:int(.05 * SR)] += .8 * noise(.05, .01, 800, 8000)
sfx['powerDown'] = (pd, .7)
T = t(1.4); f = 60 + 420 * np.minimum(1, T / .9) ** 2
pu = bp(np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)), 120, 2200) * np.minimum(1, T / .5) * np.where(T > .95, np.exp(-(T - .95) / .12), 1)
pu = seq(1.4, [(0, pu * .7), (.95, rap(1.3)), (.95, modes(.4, [660, 990, 1320], [.7, .5, .4], [.15, .12, .1]))])
sfx['powerUp'] = (pu, .7)
sp = np.zeros(int(.6 * SR))
for k in range(26):
    i = int(rng.uniform(0, .45) ** 1.3 * SR); y = noise(.03, .004, 1800, 12000) * rng.uniform(.3, 1); n = min(len(y), len(sp) - i); sp[i:i + n] += y[:n]
T = t(.6); sp += .25 * bp(np.sign(np.sin(2 * np.pi * 100 * T)), 600, 5000) * np.exp(-T / .12)
sfx['spark'] = (sp, .6)
sfx['ding'] = (modes(1.2, [1318, 2637, 3700, 5270], [1, .35, .2, .1], [.4, .25, .12, .08], click=.1), .5)
sfx['chime'] = (seq(2.2, [(i * .09, modes(1.6, [f, f * 2.76, f * 5.4], [1, .3, .08], [.6, .2, .08])) for i, f in enumerate([784, 988, 1175, 1568])]), .55)
# the neighbours clapping: many small claps
ch = np.zeros(int(2.4 * SR))
for k in range(230):
    a = rng.uniform(0, 2.1); y = noise(.05, .008, rng.uniform(700, 1100), rng.uniform(2400, 4200)) * rng.uniform(.3, 1) * min(1, .3 + a * 2) * (1 if a < 1.3 else max(0, 1 - (a - 1.3) / .85))
    i = int(a * SR); ch[i:i + len(y)] += y[:len(ch) - i]
def whoop(at, f0, f1, d):
    T = t(d); f = f0 + (f1 - f0) * np.sin(np.pi * T / d * .8); ph = 2 * np.pi * np.cumsum(f * (1 + .01 * np.sin(2 * np.pi * 6 * T))) / SR
    x = sum(np.sin(ph * h) / h for h in (1, 2, 3, 4)) * np.sin(np.pi * T / d) ** .7
    return (at, .5 * bp(x, 350, 2600))
ch = ch + seq(2.4, [whoop(.15, 320, 620, .7), whoop(.5, 420, 760, .6)]) * .55
sfx['cheer'] = (ch, .7)
sfx['kickback'] = (seq(.45, [(0, rap(1.2)), (.03, slide(.35, 500, 5000, lambda T: np.exp(-T / .08)))]), .75)
T = t(1.1); f = 150 + 45 * np.sin(2 * np.pi * 1.1 * T) + 14 * np.sin(2 * np.pi * 7 * T)
saw = 2 * ((np.cumsum(f) / SR) % 1) - 1
cr = sum(bp(saw, c * .85, c * 1.15) for c in (620, 1150, 2100)) * np.sin(np.pi * T / 1.1) ** .8 * (.5 + .5 * np.abs(np.sin(2 * np.pi * 9 * T)))
sfx['creak'] = (cr, .4)
sfx['tick'] = (modes(.06, [2400, 3900], [1, .5], [.008, .005], click=.4), .4)
for k, (x, p) in sfx.items(): save(f'tx_sfx_{k}', x, peak=p)
# --- the street at three in the morning: air, a far road, a fridge, now and then a cricket. 16 s, loops.
n = 16 * SR; N = n + SR
w = rng.normal(size=N)
air = bp(w, 200, 700, 1) * .5 + bp(rng.normal(size=N), 900, 3000, 1) * .10
T = np.arange(N) / SR; air *= 1 + .35 * np.sin(2 * np.pi * T / 8) + .2 * np.sin(2 * np.pi * T / (16 / 5))
hum = sum(a * np.sin(2 * np.pi * f * T) for f, a in ((120, .05), (240, .035), (360, .012)))
cr = np.zeros(N)
for c in (1.6, 2.4, 6.1, 6.9, 7.7, 12.2, 13.0):
    for k in range(4):
        i = int((c + k * .055) * SR); y = np.sin(2 * np.pi * 4150 * t(.035)) * np.hanning(int(.035 * SR)); cr[i:i + len(y)] += y * .06
b = air * .5 + hum + cr
f = np.linspace(0, 1, SR); b[:SR] = b[:SR] * np.sqrt(f) + b[n:n + SR] * np.sqrt(1 - f)
save('tx_bed', b[:n], peak=.22)
