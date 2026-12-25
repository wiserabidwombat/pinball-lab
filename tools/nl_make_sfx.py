"""Neon Labyrinth (Table 08) sounds: the theme's synthwave events and the four bed loops. Original, no licence.
Usage: python3 nl_make_sfx.py <out dir>   (numpy + scipy). Writes nl_sfx_<name>.wav and nl_loop_<name>.wav,
48 kHz mono 16-bit (the kit player's format), every body in 200 Hz – 5 kHz (phone speakers). Mechanical sounds come from the shared kit."""
import sys, os, numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt
from scipy.io import wavfile
SR = 48000                                  # the shared kit player's format (KitSounds: 48 kHz mono 16-bit)
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(8)

def t_(d): return np.arange(int(d * SR)) / SR
def env(n, a=0.005, r=0.1, d=None):
    e = np.ones(n); A = max(1, int(a * SR)); R = max(1, int(r * SR))
    e[:A] = np.linspace(0, 1, A); e[-R:] *= np.linspace(1, 0, R) ** 2
    return e
def expdec(n, tau): return np.exp(-np.arange(n) / (tau * SR))
def saw(f, t): ph = np.cumsum(np.broadcast_to(f, t.shape) / SR); return 2 * (ph % 1) - 1
def sq(f, t, duty=0.5): ph = np.cumsum(np.broadcast_to(f, t.shape) / SR); return np.where(ph % 1 < duty, 1.0, -1.0)
def tri(f, t): ph = np.cumsum(np.broadcast_to(f, t.shape) / SR); return 2 * np.abs(2 * (ph % 1) - 1) - 1
def bp(x, lo, hi, order=4): return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)
def hp(x, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)
def lp(x, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), x)
def sweep_lp(x, f0, f1, chunks=64):
    """A low-pass whose cutoff glides f0 → f1 (block-wise)."""
    out = np.zeros_like(x); n = len(x); edges = np.linspace(0, n, chunks + 1).astype(int)
    zi = None
    for i in range(chunks):
        f = f0 * (f1 / f0) ** (i / max(1, chunks - 1))
        sos = butter(2, min(f, SR / 2 - 100), 'low', fs=SR, output='sos')
        from scipy.signal import sosfilt_zi
        if zi is None: zi = sosfilt_zi(sos) * 0
        seg, zi = sosfilt(sos, x[edges[i]:edges[i + 1]], zi=zi)
        out[edges[i]:edges[i + 1]] = seg
    return out
def crush(x, bits=6, hold=3):
    y = np.repeat(x[::hold], hold)[:len(x)]; q = 2 ** (bits - 1); return np.round(y * q) / q
def echo(x, d=0.11, fb=0.35, n=3):
    y = np.concatenate([x, np.zeros(int(d * SR * n))])
    for k in range(1, n + 1):
        s = int(d * SR * k); y[s:s + len(x)] += x * fb ** k
    return y
def note(m): return 440.0 * 2 ** ((m - 69) / 12)
def norm(x, peak_db=-3, loop=False):
    x = hp(np.tile(x, 3), 180, 2)[len(x):2 * len(x)] if loop else hp(x, 180, 2); x = x / (np.max(np.abs(x)) + 1e-9); return x * 10 ** (peak_db / 20)
def fade_edges(x, a=0.002, r=0.01):
    n = len(x); A = int(a * SR); R = int(r * SR); x = x.copy(); x[:A] *= np.linspace(0, 1, A); x[-R:] *= np.linspace(1, 0, R); return x
def save(name, x, peak_db=-3, loop=False):
    x = norm(x, peak_db, True) if loop else fade_edges(norm(x, peak_db)); wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16)); return x

def synth_note(f, d, kind="saw", det=0.006, cutoff=3500, a=0.004, r=0.08):
    t = t_(d); w = {"saw": saw, "sq": sq, "tri": tri}[kind]
    x = w(f * (1 - det), t) + w(f * (1 + det), t) + 0.5 * w(f * 2, t)
    return lp(x, cutoff) * env(len(t), a, r)

sfx = {}
# portal: an exit opens and the ball goes through. A rising A-minor arpeggio with a shimmer.
p = np.zeros(int(0.75 * SR))
for i, m in enumerate([69, 72, 76, 81, 84]):
    s = int(i * 0.07 * SR); n = synth_note(note(m), 0.32, "sq", det=0.004, cutoff=4200) * expdec(int(0.32 * SR), 0.12)
    p[s:s + len(n)] += n[:len(p) - s]
p += 0.25 * bp(rng.standard_normal(len(p)), 3000, 5000) * expdec(len(p), 0.25)
sfx["portal"] = (echo(p, 0.09, 0.3, 3), -3)
# breach: a sector's lock is solved. A detuned saw chord stab with a falling filter, and a short glitch.
t = t_(0.9); x = sum(saw(note(m) * (1 + d), t) for m in (57, 64, 69, 72) for d in (-0.008, 0.008))
x = sweep_lp(x, 5000, 500) * expdec(len(t), 0.35)
g = crush(sq(note(93), t_(0.12)) * 0.6, 4, 8); x[:len(g)] += g
sfx["breach"] = (x, -3)
# uplink: a rail carries the ball out. A noise whoosh sliding up, with a rising zap.
t = t_(0.45); nz = rng.standard_normal(len(t)); f = 500 * (8 ** (t / t[-1]))
z = sq(f, t, 0.3) * 0.35 * env(len(t), 0.01, 0.15)
wh = np.zeros_like(nz); edges = np.linspace(0, len(t), 33).astype(int)
for i in range(32):
    c = 600 * (6 ** (i / 31)); seg = bp(nz, c * 0.7, min(c * 1.4, 9000), 2)[edges[i]:edges[i + 1]]; wh[edges[i]:edges[i + 1]] = seg
sfx["uplink"] = ((wh * np.sin(np.pi * t / t[-1]) ** 1.5 + z), -4)
# ramp: a ball made up the ramp. A rising filtered saw.
t = t_(0.4); f = 260 * (3.2 ** (t / t[-1])); x = saw(f, t) + saw(f * 1.01, t)
sfx["ramp"] = (sweep_lp(x, 600, 4500) * env(len(t), 0.01, 0.12), -5)
# capture: a well, booth or hub takes the ball. Falling blips with an echo.
c = np.zeros(int(0.3 * SR))
for i, m in enumerate([88, 84, 79]):
    s = int(i * 0.06 * SR); n = sq(note(m), t_(0.05), 0.25) * expdec(int(0.05 * SR), 0.02); c[s:s + len(n)] += n
sfx["capture"] = (echo(lp(c, 5000), 0.08, 0.35, 3), -6)
# switch: a FLOW / LOCK / SWITCH target turns something. A two-tone blip.
a = sq(880, t_(0.06), 0.4) * expdec(int(0.06 * SR), 0.03); b = sq(1320, t_(0.07), 0.4) * expdec(int(0.07 * SR), 0.035)
sfx["switch"] = (lp(np.concatenate([a, b]), 5000), -7)
# blip: a lane rolled, the well's beam steps. One short bright tick.
sfx["blip"] = (lp(sq(1760, t_(0.07), 0.3), 5500) * expdec(int(0.07 * SR), 0.018), -9)
# drain: bounced back a layer. A falling crushed saw ("access denied").
t = t_(0.8); f = 700 * (0.25 ** (t / t[-1])); x = saw(f, t) + 0.6 * saw(f * 1.5, t)
x = crush(lp(x, 3000), 5, 4) * env(len(t), 0.005, 0.3)
x = bp(x, 200, 4000, 2); sfx["drain"] = (x, -4)
# whoosh: a ball rides a return wire. Band-passed noise rising then falling.
t = t_(0.5); nz = rng.standard_normal(len(t)); wh = np.zeros_like(nz); edges = np.linspace(0, len(t), 33).astype(int)
for i in range(32):
    c = 900 + 1600 * np.sin(np.pi * i / 31); wh[edges[i]:edges[i + 1]] = bp(nz, c * 0.75, c * 1.3, 2)[edges[i]:edges[i + 1]]
sfx["whoosh"] = (wh * np.sin(np.pi * t / t[-1]) ** 2, -10)
# core: the Core is breached. A big rising arpeggio over a swelling chord, then a bright hit.
d = 2.4; x = np.zeros(int(d * SR))
pad = sum(saw(note(m) * (1 + dd), t_(d)) for m in (57, 60, 64, 69) for dd in (-0.01, 0.0, 0.01))
x += sweep_lp(pad, 400, 4000) * np.minimum(1, t_(d) / 1.2) * env(len(x), 0.01, 0.8) * 0.5
for i, m in enumerate([69, 72, 76, 81, 84, 88, 93, 96]):
    s = int(i * 0.11 * SR); n = synth_note(note(m), 0.3, "sq", cutoff=4800) * expdec(int(0.3 * SR), 0.1); x[s:s + len(n)] += n
s = int(0.95 * SR); hit = sum(saw(note(m), t_(1.4)) for m in (69, 76, 81, 88)) * expdec(int(1.4 * SR), 0.45)
x[s:s + len(hit)] += 0.8 * sweep_lp(hit, 6000, 1200)
x += 0.3 * bp(rng.standard_normal(len(x)), 2500, 6000) * np.minimum(1, t_(d) / 0.95) * expdec(len(x), 1.0)
sfx["core"] = (x, -2)

os.makedirs(OUT, exist_ok=True)
made = {}
for k, (x, pk) in sfx.items(): made["nl_sfx_" + k] = save("nl_sfx_" + k, x, pk)

# The bed: four seamless 8 s loops (120 bpm, 4 bars, A minor: Am F C G), layered as the ball climbs.
L = 8.0; n = int(L * SR); beat = 0.5; prog = [57, 53, 60, 55]                 # chord roots (A3 F3 C4 G3)
chords = {57: (57, 60, 64), 53: (53, 57, 60), 60: (60, 64, 67), 55: (55, 59, 62)}
def loopify(x, tail):
    """x is L + tail long: cross-fade the tail into the start."""
    y = x[:n].copy(); T = len(tail) if tail is not None else 0
    return y
def render(fn, extra=1.0):
    m = int((L + extra) * SR); x = fn(m); y = x[:n].copy(); k = int(extra * SR)
    y[:k] += x[n:n + k]                               # what rang past the end wraps onto the start
    return y
def pad_fn(m):
    x = np.zeros(m); tt = t_(m / SR)
    for bar, r in enumerate(prog):
        s = int(bar * 2 * SR); d = 2.0 + 0.6; seg = int(d * SR)
        tone = sum(saw(note(c + 12) * (1 + dd), t_(d)) for c in chords[r] for dd in (-0.007, 0.007))
        e = np.minimum(1, t_(d) / 0.4) * np.clip((d - t_(d)) / 0.6, 0, 1)
        x[s:s + seg] += lp(tone, 1800) * e
    return x
def bass_fn(m):
    x = np.zeros(m)
    for bar, r in enumerate(prog):
        for e8 in range(8):                              # driving eighths, an octave up so phones play it
            s = int((bar * 2 + e8 * 0.25) * SR); d = 0.22
            f = note(r) * (2 if e8 % 2 else 1)
            tone = saw(f, t_(d)) + 0.5 * sq(f * 2, t_(d), 0.5)
            x[s:s + int(d * SR)] += sweep_lp(tone, 2400, 500, 8) * expdec(int(d * SR), 0.09)
    return x
def arp_fn(m):
    x = np.zeros(m)
    for bar, r in enumerate(prog):
        ns = list(chords[r]) + [chords[r][0] + 12]
        for k in range(16):                              # sixteenths up the chord, two octaves up
            s = int((bar * 2 + k * 0.125) * SR); d = 0.2
            f = note(ns[k % 4] + 24)
            x[s:s + int(d * SR)] += lp(sq(f, t_(d), 0.25), 4500) * expdec(int(d * SR), 0.05)
    return echo(x, 0.375, 0.3, 2)[:m]
def beat_fn(m):
    x = np.zeros(m)
    for q in range(16):                                  # quarters: a thumpy kick with a click; hats on the off-eighths
        s = int(q * beat * SR); d = 0.18; tt = t_(d)
        kick = np.sin(2 * np.pi * np.cumsum(220 * np.exp(-tt / 0.03) + 70) / SR) * expdec(len(tt), 0.07)
        kick = kick + 0.4 * bp(rng.standard_normal(len(tt)), 1500, 4000) * expdec(len(tt), 0.004)
        x[s:s + len(tt)] += kick
        if q % 2 == 1:                                   # snare on 2 and 4
            sn = bp(rng.standard_normal(int(0.2 * SR)), 900, 5000) * expdec(int(0.2 * SR), 0.06)
            sn += 0.5 * np.sin(2 * np.pi * 330 * t_(0.2)) * expdec(int(0.2 * SR), 0.04)
            x[s:s + len(sn)] += 0.8 * sn
        h = int((q * beat + 0.25) * SR); hh = hp(rng.standard_normal(int(0.05 * SR)), 6000, 4) * expdec(int(0.05 * SR), 0.012)
        x[h:h + len(hh)] += 0.35 * hh
    return x
loops = {"pad": (pad_fn, -12), "bass": (bass_fn, -11), "arp": (arp_fn, -13), "beat": (beat_fn, -11)}
for k, (fn, pk) in loops.items():
    y = render(fn); made["nl_loop_" + k] = save("nl_loop_" + k, y, pk, loop=True)

# The sampler for Aaron: every sound in order with 0.6 s gaps, then each loop twice (hear the seam), then all four.
gap = np.zeros(int(0.6 * SR)); parts = []
for k in sfx: parts += [made["nl_sfx_" + k], gap]
for k in loops: parts += [made["nl_loop_" + k], made["nl_loop_" + k], gap]
mix = sum(np.tile(made["nl_loop_" + k], 2) for k in loops); parts += [mix / np.max(np.abs(mix)) * 0.5]
smp = np.concatenate(parts); wavfile.write(os.path.join(OUT, "nl_sampler.wav"), SR, (smp * 32767).astype(np.int16))
print("made", len(made), "files; sampler", round(len(smp) / SR, 1), "s")
