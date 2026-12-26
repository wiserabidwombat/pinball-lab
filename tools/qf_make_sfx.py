"""Quest & Flipper (Table 09) sounds: the Haunted Forest's own events and its night-forest bed. Original, no licence.
Usage: python3 qf_make_sfx.py <out dir>   (numpy + scipy). Writes qf_sfx_<name>.wav and qf_loop_forest.wav,
48 kHz mono 16-bit (the shared kit player's format), every body in 200 Hz - 5 kHz (phone speakers).
Mechanical sounds (flippers, slings, standups, spinner, kickouts) come from the shared kit (KitSounds/)."""
import sys, os, numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
SR = 48000
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(9)

def t_(d): return np.arange(int(d * SR)) / SR
def env(n, a=0.005, r=0.1):
    e = np.ones(n); A = max(1, int(a * SR)); R = max(1, int(r * SR))
    e[:A] = np.linspace(0, 1, A); e[-R:] *= np.linspace(1, 0, R) ** 2
    return e
def expdec(n, tau): return np.exp(-np.arange(n) / (tau * SR))
def ph(f, t): return np.cumsum(np.broadcast_to(f, t.shape) / SR)
def sq(f, t, duty=0.5): return np.where(ph(f, t) % 1 < duty, 1.0, -1.0)
def tri(f, t): return 2 * np.abs(2 * (ph(f, t) % 1) - 1) - 1
def sine(f, t): return np.sin(2 * np.pi * ph(f, t))
def bp(x, lo, hi, order=4): return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)
def hp(x, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)
def lp(x, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), x)
def note(m): return 440.0 * 2 ** ((m - 69) / 12)
def place(buf, x, at):
    s = int(at * SR); n = min(len(x), len(buf) - s); buf[s:s + n] += x[:n]; return buf
def pluck(f, d, bright=0.5):
    """Karplus-Strong: a lute-like plucked string."""
    n = int(d * SR); p = max(2, int(SR / f)); out = np.zeros(n); out[:p] = rng.uniform(-1, 1, p)
    for i in range(p, n):
        out[i] = 0.996 * (bright * out[i - p] + (1 - bright) * 0.5 * (out[i - p] + out[i - p - 1]))
    return lp(out, 3500, 4) * env(n, 0.001, 0.05)
def bell(f, d, tau=0.6):
    """An inharmonic bell (church-bell partial ratios)."""
    t = t_(d); x = np.zeros(len(t))
    for r, g in ((0.5, 0.5), (1.0, 1.0), (1.19, 0.6), (1.5, 0.45), (2.0, 0.35), (2.51, 0.25), (3.0, 0.15)):
        x += g * np.sin(2 * np.pi * f * r * t) * expdec(len(t), tau / (0.6 + r * 0.4))
    return x * env(len(t), 0.002, 0.05)
def wind(d, lo, hi, seed=0):
    return bp(np.random.default_rng(seed).standard_normal(int(d * SR)), lo, hi, 2)
def sweep_bp(x, c0, c1, q=0.5, chunks=40):
    out = np.zeros_like(x); edges = np.linspace(0, len(x), chunks + 1).astype(int)
    for i in range(chunks):
        c = c0 * (c1 / c0) ** (i / max(1, chunks - 1))
        out[edges[i]:edges[i + 1]] = bp(x, c * (1 - q), min(c * (1 + q), 20000), 2)[edges[i]:edges[i + 1]]
    return out
def knock(f=320, d=0.18):
    """A hollow wooden knock: a noise burst through a wood resonance."""
    t = t_(d); x = bp(rng.standard_normal(len(t)), f * 0.8, f * 1.3, 2) * expdec(len(t), 0.03)
    return x + 0.6 * np.sin(2 * np.pi * f * t) * expdec(len(t), 0.05)
def norm(x, peak_db=-3, loop=False):
    if loop: x = hp(np.tile(x, 3), 180, 2)[len(x):2 * len(x)]
    else: x = hp(x, 180, 2)
    x = x / (np.max(np.abs(x)) + 1e-9); return x * 10 ** (peak_db / 20)
def fade_edges(x, a=0.002, r=0.015):
    A = int(a * SR); R = int(r * SR); x = x.copy(); x[:A] *= np.linspace(0, 1, A); x[-R:] *= np.linspace(1, 0, R); return x
def save(name, x, peak_db=-3, loop=False):
    x = norm(x, peak_db, True) if loop else fade_edges(norm(x, peak_db))
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16)); return x

sfx = {}
# launch: the ball heads into the forest. A breath of wind rising, under a low wooden knock.
t = t_(0.55); w = sweep_bp(rng.standard_normal(len(t)), 400, 2400) * np.sin(np.pi * t / t[-1]) ** 1.4
sfx["launch"] = (place(w, 0.9 * knock(260, 0.2), 0.0), -4)
# drain: a ball is lost. A low bell tolls over a falling minor phrase.
d = np.zeros(int(1.3 * SR)); place(d, bell(233, 1.3, 0.7), 0)
for i, m in enumerate([64, 60, 57]): place(d, 0.35 * tri(note(m), t_(0.3)) * expdec(int(0.3 * SR), 0.12), 0.05 + i * 0.16)
sfx["drain"] = (d, -3)
# orbit: the ball runs the forest edge. A gust passing.
t = t_(0.5); sfx["orbit"] = (sweep_bp(rng.standard_normal(len(t)), 700, 1800, 0.4) * np.sin(np.pi * t / t[-1]) ** 2, -6)
# ramp: up the old road. A rising run on a plucked lute (A minor pentatonic).
r = np.zeros(int(0.7 * SR))
for i, m in enumerate([57, 60, 62, 64, 67, 69]): place(r, pluck(note(m), 0.4), i * 0.06)
sfx["ramp"] = (r, -4)
# scoop: the well or the hollow log takes the ball. A hollow knock and a falling pluck.
s = np.zeros(int(0.5 * SR)); place(s, knock(300, 0.2), 0); place(s, 0.6 * pluck(note(64), 0.4), 0.06); place(s, 0.5 * pluck(note(57), 0.4), 0.13)
sfx["scoop"] = (s, -4)
# hit: a monster takes a blow. A woody thunk with a little crack.
h = knock(220, 0.22); h[:int(0.01 * SR)] += 0.8 * bp(rng.standard_normal(int(0.01 * SR)), 1500, 4500, 2)
sfx["hit"] = (h, -4)
# fell: the Treant crashes down. A crack, a falling rumble of wood, then a horn call.
f = np.zeros(int(1.6 * SR)); cr = bp(rng.standard_normal(int(0.08 * SR)), 900, 4800, 2) * expdec(int(0.08 * SR), 0.02)
place(f, cr, 0); place(f, 0.7 * bp(rng.standard_normal(int(0.7 * SR)), 200, 700, 2) * expdec(int(0.7 * SR), 0.25), 0.04)
for i, m in enumerate([57, 64, 69]):
    tt = t_(0.55); hn = (sq(note(m), tt, 0.35) * 0.5 + tri(note(m), tt)) * env(len(tt), 0.03, 0.2)
    place(f, 0.45 * lp(hn, 2800), 0.45 + i * 0.18)
sfx["fell"] = (f, -3)
# witch: the Lantern Witch rises. A wavering, cackling formant over a low drone.
t = t_(1.0); vib = 1 + 0.04 * np.sin(2 * np.pi * 7 * t); cack = (np.sin(2 * np.pi * 9 * t) > 0.2).astype(float)
v = sq(note(76) * vib * (1 - 0.15 * t), t, 0.3); v = bp(v, 700, 1400, 2) + 0.5 * bp(v, 2200, 3000, 2)
sfx["witch"] = (v * lp(cack, 40) * env(len(t), 0.02, 0.2) + 0.4 * tri(note(45) * 2, t) * env(len(t), 0.2, 0.3), -4)
# banish: a monster is banished. A bright rising arpeggio and a high bell.
b = np.zeros(int(1.2 * SR))
for i, m in enumerate([69, 72, 76, 81, 84]): place(b, 0.5 * sq(note(m), t_(0.25), 0.25) * expdec(int(0.25 * SR), 0.08), i * 0.07)
place(b, 0.8 * bell(note(81) / 2, 0.9, 0.5), 0.35)
sfx["banish"] = (lp(b, 5000), -3)
# ghost: a ghost appears. A theremin-like moan sliding down.
t = t_(0.8); g = sine(note(79) * (1 - 0.3 * t / t[-1]) * (1 + 0.02 * np.sin(2 * np.pi * 6 * t)), t)
sfx["ghost"] = ((g + 0.3 * sine(note(91) * (1 - 0.3 * t / t[-1]), t)) * env(len(t), 0.1, 0.3), -6)
# gold: coins found. Two quick bright pings.
c = np.zeros(int(0.35 * SR))
for i, m in enumerate([88, 93]): place(c, sq(note(m), t_(0.2), 0.5) * expdec(int(0.2 * SR), 0.05), i * 0.07)
sfx["gold"] = (lp(c, 5000), -6)
# save: a ball save or the Knight's shield. A metal clang with a ring.
t = t_(0.7); cl = sum(g * np.sin(2 * np.pi * 520 * r * t) * expdec(len(t), 0.25 / r) for r, g in ((1, 1), (2.76, 0.6), (5.4, 0.35), (8.9, 0.2)))
sfx["save"] = (cl * env(len(t), 0.001, 0.1), -4)
# perk: a perk is chosen. A soft chord of plucks and a bell.
p = np.zeros(int(1.0 * SR))
for i, m in enumerate([69, 73, 76]): place(p, pluck(note(m), 0.8), i * 0.03)
place(p, 0.5 * bell(note(88) / 2, 0.8, 0.4), 0.1)
sfx["perk"] = (p, -4)

for name, (x, db) in sfx.items(): save("qf_sfx_" + name, x, db)

# bed: the night forest. A 12 s seamless loop: circular (FFT-shaped) wind that breathes, crickets and a distant owl.
L = 12.0; n = int(L * SR); spec = np.fft.rfft(np.random.default_rng(3).standard_normal(n)); fr = np.fft.rfftfreq(n, 1 / SR)
spec *= np.exp(-0.5 * ((np.log(fr + 1) - np.log(500)) / 0.5) ** 2); wnd = np.fft.irfft(spec, n)
tt = np.arange(n) / SR; wnd *= 0.6 + 0.4 * np.sin(2 * np.pi * tt / 6) ** 2      # whole periods in 12 s, so it loops
bed = wnd / np.max(np.abs(wnd)) * 0.5
for k in range(18):                                  # cricket chirps: short 4.2 kHz trills
    at = (k * 0.67 + 0.13 * (k % 3)) % (L - 0.2); ch = t_(0.12)
    bed = place(bed, 0.12 * np.sin(2 * np.pi * 4200 * ch) * (np.sin(2 * np.pi * 60 * ch) > 0) * env(len(ch), 0.005, 0.03), at)
for at in (2.5, 3.1):                                # the owl: two soft hoots
    ho = t_(0.35); bed = place(bed, 0.35 * sine(note(64) * (1 - 0.05 * ho / ho[-1]), ho) * np.sin(np.pi * ho / ho[-1]) ** 2, at)
save("qf_loop_forest", bed, -8, loop=True)

# check: share of each sound's energy in 200 Hz - 5 kHz (phone speakers).
for f_ in sorted(os.listdir(OUT)):
    if not f_.startswith("qf_"): continue
    _, x = wavfile.read(os.path.join(OUT, f_)); X = np.abs(np.fft.rfft(x.astype(float))) ** 2; fr = np.fft.rfftfreq(len(x), 1 / SR)
    print(f"{f_:24s} {len(x) / SR:5.2f} s  in-band {X[(fr >= 200) & (fr <= 5000)].sum() / X.sum():.0%}")
