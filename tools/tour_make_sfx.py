#!/usr/bin/env python3
"""Table 06 (Orbit: Grand Tour) · the space layer's sounds, synthesized (numpy + scipy; run in the cloud container — the
device VM has no scipy). Writes 48 kHz 16-bit mono WAVs, the kit's format, so the kit player plays them.

S4 (2026-12-10) · tour_sfx_liftoff.wav, ~4.2 s, timed to the liftoff (playLiftoff: flame 3 s, an accelerating 3 s climb
fading from 2 s, camera shake 2.4 s, play held 2.8 s):
  0.00 s  ignition: a sharp crack (bright noise, 25 ms) over a deep thump (48 → 30 Hz, 0.35 s)
  0.00–0.5 the rumble builds (brown noise low-passed at 140 Hz, rising)
  0.08–   the roar: brown noise through a low-pass that opens to ~1.4 kHz at 0.6 s, with rocket crackle (sparse random
          impulses through a 1.5–4 kHz band, fading in) and a sub rumble (35–55 Hz) under it, shaking to ~2.4 s
  1.8–4.2 going away: the low-pass closes (1.4 kHz → 250 Hz), the crackle thins, everything fades out
S5 (2026-12-10) · the event sounds, science fiction (Aaron: 'a bit more sci fi - lasers'): FM laser zaps, ring
modulation, phasers and a little digital grit; mixed for a phone speaker (energy at 200 Hz – 5 kHz):
  tour_sfx_mission      radio chatter: bandpassed static with a squelch, five quick beeps (ball into Mission Control)
  tour_sfx_stopStart    a rising synth arpeggio with a glide (a stop starts; the game varies its pitch per planet)
  tour_sfx_visited      a bright major chord with a sparkle that resolves (a stop is visited)
  tour_sfx_lost         a falling, muffled tone with a wobble (a stop runs out of time)
  tour_sfx_jackpot      a chord stab, a noise burst and a high bell (Moon / Saturn / Sun jackpots)
  tour_sfx_superJackpot two stabs, a rising sweep and a long bright chord (the super jackpot, ~2 s)
  tour_sfx_ramp         a rising whoosh (a ramp made)
  tour_sfx_orbit        a swirling sweep (an orbit made)
  tour_sfx_lanes        a quick four-note arpeggio up (S-T-A-R / O-R-B-T complete)
  tour_sfx_ballSave     a warbling "tractor beam" tone rising (ball saved)
  tour_sfx_drain        a low descending tone (drain)
S6 (2026-12-10) · the background bed, three seamless 8 s loops the game crossfades:
  tour_bed_idle   an airy pad that breathes, a faint shimmer and a few high pings (no stop running)
  tour_bed_stop   darker, a soft eighth-note pulse, a clock tick on every beat and a pulsing bass (a stop is running)
  tour_bed_multi  brighter, driving, sixteenth-note FM bleeps arpeggiating (multiball and the Sun Slingshot)
Usage: python3 tour_make_sfx.py <out dir> [seed]"""
import sys, os, wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 48000
OUT = sys.argv[1]
rng = np.random.default_rng(int(sys.argv[2]) if len(sys.argv) > 2 else 6)
os.makedirs(OUT, exist_ok=True)


def write(name, y, peak_db=-1.0):
    y = y - np.mean(y)
    y = y / (np.max(np.abs(y)) + 1e-12) * 10 ** (peak_db / 20)
    w = wave.open(os.path.join(OUT, name), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(y, -1, 1) * 32767).round().astype("<i2").tobytes())
    w.close()
    print("wrote", name, f"{len(y) / SR:.2f} s")


def env(t, points):
    """Piecewise-linear envelope through (time, value) points."""
    ts, vs = zip(*points)
    return np.interp(t, ts, vs)


def pink(n):
    """Pink noise (−3 dB/octave), by shaping white noise's spectrum."""
    w = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    w[1:] /= np.sqrt(f[1:])
    w[0] = 0
    p = np.fft.irfft(w, n)
    return p / (np.std(p) + 1e-12)


def sweep_lowpass(x, cut, block=480):
    """Time-varying low-pass: x filtered block by block with a 2nd-order Butterworth at cut[i] (state carried over by
    overlap: each block filtered with a lead-in)."""
    y = np.zeros_like(x)
    lead = 2400
    for s0 in range(0, len(x), block):
        s1 = min(len(x), s0 + block)
        a = max(0, s0 - lead)
        fc = float(np.clip(np.mean(cut[s0:s1]), 30, SR / 2.2))
        sos = butter(2, fc, "lowpass", fs=SR, output="sos")
        y[s0:s1] = sosfilt(sos, x[a:s1])[s0 - a:]
    return y


def liftoff():
    # Phone speakers give little below ~200 Hz, so the body of the sound sits at 150 Hz – 2 kHz; the sub is a small
    # extra for headphones.
    T = 4.2
    n = int(T * SR)
    t = np.arange(n) / SR
    hp = butter(2, 150, "highpass", fs=SR, output="sos")
    # ignition: a crack, and a thump with harmonics (so it reads on a phone)
    crack = rng.standard_normal(n) * np.exp(-t / 0.010) * (t < 0.04)
    crack = sosfilt(butter(2, [1200, 7000], "bandpass", fs=SR, output="sos"), crack)
    f = 110 - 50 * np.clip(t / 0.3, 0, 1)
    ph = 2 * np.pi * np.cumsum(f) / SR
    thump = (np.sin(ph) + 0.6 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)) * np.exp(-t / 0.10)
    # the roar: pink noise, high-passed at 150 Hz, through a low-pass that opens to 2 kHz then closes as it climbs away
    cut = env(t, [(0, 300), (0.08, 400), (0.6, 2000), (1.8, 1800), (3.2, 700), (4.2, 350)])
    roar = sosfilt(hp, sweep_lowpass(pink(n), cut))
    roar /= np.max(np.abs(roar)) + 1e-12
    roar_amp = env(t, [(0, 0.0), (0.05, 0.35), (0.5, 0.85), (0.7, 1.0), (1.8, 0.95), (3.0, 0.45), (3.9, 0.08), (4.2, 0)])
    # a throbbing low body (90–110 Hz plus harmonics) shaking like the camera, to ~2.4 s
    bf = 95 + 8 * np.sin(2 * np.pi * 3.1 * t)
    bph = 2 * np.pi * np.cumsum(bf) / SR
    body = (np.sin(bph) + 0.5 * np.sin(2 * bph) + 0.25 * np.sin(3 * bph))
    body *= (0.75 + 0.25 * np.sin(2 * np.pi * 7.3 * t)) * env(t, [(0, 0), (0.1, 0.5), (0.6, 0.7), (2.4, 0.55), (3.4, 0.1), (4.2, 0)])
    # crackle: sparse impulses, bandpassed, in after the ignition, thinning as it climbs away
    dens = env(t, [(0, 0), (0.3, 0), (0.7, 900), (2.0, 700), (3.2, 150), (4.0, 0)]) / SR
    imp = (rng.random(n) < dens) * rng.choice([-1, 1], n) * rng.uniform(0.4, 1, n)
    crackle = sosfilt(butter(2, [1500, 4000], "bandpass", fs=SR, output="sos"), imp)
    crackle /= np.max(np.abs(crackle)) + 1e-12
    crackle_amp = env(t, [(0, 0), (0.4, 0), (0.8, 0.25), (2.0, 0.22), (3.2, 0.08), (4.0, 0)])
    # sub, small
    sub = np.sin(2 * np.pi * 45 * t) * env(t, [(0, 0), (0.1, 1), (2.4, 0.8), (3.4, 0)])
    y = 0.5 * crack + 0.7 * thump + 1.0 * roar * roar_amp + 0.30 * body + crackle_amp * crackle + 0.12 * sub
    fade = np.ones(n); m = int(0.05 * SR); fade[-m:] = np.linspace(1, 0, m)
    write("tour_sfx_liftoff.wav", y * fade)


# ---------------------------------------------------------------------------- S5 · the event sounds
def tt(T):
    return np.arange(int(T * SR)) / SR


def note(f, T, attack=0.005, decay=None, harm=(1, 0.5, 0.33, 0.25, 0.2), vib=0.0, vibf=5.5):
    """A bright synth note: additive harmonics (saw-like), exponential decay, optional vibrato. `f` a number or an
    array (a glide)."""
    t = tt(T)
    ff = np.broadcast_to(np.asarray(f, dtype=float), t.shape) * (1 + vib * np.sin(2 * np.pi * vibf * t))
    ph = 2 * np.pi * np.cumsum(ff) / SR
    y = sum(a * np.sin((k + 1) * ph) for k, a in enumerate(harm))
    e = np.minimum(1, t / attack) * (np.exp(-t / decay) if decay else 1)
    return y * e


def at(total, start, y):
    """`y` placed at `start` seconds in a buffer of `total` seconds (mixed by adding)."""
    out = np.zeros(int(total * SR))
    a = int(start * SR)
    b = min(len(out), a + len(y))
    out[a:b] += y[: b - a]
    return out


def band(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def sweep_band(x, lo_f, hi_f, q=0.35, block=480):
    """Time-varying band-pass: a band from c·(1−q) to c·(1+q) with c moving from lo_f to hi_f (arrays or numbers)."""
    c = np.broadcast_to(np.asarray(np.linspace(lo_f, hi_f, len(x)) if np.isscalar(lo_f) else lo_f, float), x.shape)
    y = np.zeros_like(x)
    lead = 1200
    for s0 in range(0, len(x), block):
        s1 = min(len(x), s0 + block)
        a = max(0, s0 - lead)
        cc = float(np.mean(c[s0:s1]))
        sos = butter(2, [max(60, cc * (1 - q)), min(SR / 2.2, cc * (1 + q))], "bandpass", fs=SR, output="sos")
        y[s0:s1] = sosfilt(sos, x[a:s1])[s0 - a:]
    return y


def tail(y, ms=20):
    m = int(ms / 1000 * SR)
    y = y.copy()
    y[-m:] *= np.linspace(1, 0, m)
    return y


def laser(f0, f1, T, index=2.0, ratio=1.5, curve=4.0, decay=None):
    """A laser zap: an FM tone whose pitch sweeps exponentially f0 → f1 (fast at first: `curve` sets how fast) and whose
    modulation index fades, so it starts buzzy and ends pure."""
    t = tt(T)
    k = 1 - np.exp(-curve * t / T)
    k /= k[-1] if k[-1] else 1
    f = f0 * np.exp(np.log(f1 / f0) * k)
    mod = np.sin(2 * np.pi * np.cumsum(f * ratio) / SR)
    idx = index * np.exp(-3 * t / T)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR + idx * mod)
    e = np.minimum(1, t / 0.002) * (np.exp(-t / decay) if decay else np.minimum(1, (T - t) / max(T * 0.3, 1e-3)))
    return y * e


def ringmod(x, f):
    """Ring modulation: the metallic, science-fiction colour."""
    return x * np.sin(2 * np.pi * f * np.arange(len(x)) / SR)


def crush(x, hold=4, bits=6):
    """A touch of digital grit: sample-and-hold every `hold` samples, then quantise."""
    y = np.repeat(x[::hold], hold)[: len(x)]
    q = 2 ** (bits - 1)
    return np.round(y * q) / q


def phaser(x, rate=0.8, depth=0.7, base=900):
    t = np.arange(len(x)) / SR
    c = base * (1 + depth * np.sin(2 * np.pi * rate * t))
    return x + 0.8 * sweep_band(x, c, None, q=0.12)


def mission():
    """Radio static with a squelch, computer data chirps (fast FM bleeps), and a two-tone acknowledge."""
    T = 1.0
    t = tt(T)
    static = band(rng.standard_normal(len(t)), 500, 3200) * env(t, [(0, 0), (0.02, 0.35), (0.78, 0.3), (0.82, 0)])
    squelch = band(rng.standard_normal(len(t)), 1500, 5000) * np.exp(-np.maximum(0, t - 0.82) / 0.012) * (t > 0.82)
    chirps = np.zeros(len(t))
    for k in range(9):
        f = float(rng.choice([1400, 1800, 2200, 2600, 3000]))
        chirps += at(T, 0.06 + k * 0.045, laser(f, f * rng.uniform(0.7, 1.4), 0.035, index=3, ratio=2.01, curve=2))
    ack = at(T, 0.55, tail(laser(1320, 1320, 0.09, index=1.2, ratio=3), 8)) \
        + at(T, 0.66, tail(laser(1980, 1980, 0.12, index=1.2, ratio=3), 10))
    y = 0.5 * static + 0.6 * crush(chirps, 3, 7) + 0.8 * ack + 0.4 * squelch
    write("tour_sfx_mission.wav", tail(y), peak_db=-2)


def stop_start():
    """Warp up: a rising FM sweep with ring-mod shimmer, two laser zaps, landing on a bright chord."""
    T = 1.1
    rise = laser(180, 1400, 0.55, index=4, ratio=1.41, curve=1.2) * env(tt(0.55), [(0, 0.2), (0.5, 1), (0.55, 0.6)])
    y = at(T, 0, rise) + at(T, 0, ringmod(rise, 330) * 0.35)
    y += at(T, 0.50, laser(2400, 600, 0.14, index=2.5)) * 0.6 + at(T, 0.58, laser(2800, 700, 0.14, index=2.5)) * 0.5
    chord = sum(g * note(440.0 * m, T - 0.62, attack=0.004, decay=0.3, harm=(1, 0.3, 0.15))
                for m, g in [(1, 1), (1.5, 0.8), (2, 0.7)])
    y += at(T, 0.62, chord + 0.4 * ringmod(chord, 1250))
    write("tour_sfx_stopStart.wav", tail(y, 40), peak_db=-2)


def visited():
    """A laser-chime arpeggio up through ring-modulated bells, over a resonant sweep, resolving on a bright chord."""
    T = 1.5
    t = tt(T)
    y = np.zeros(len(t))
    for k, m in enumerate([1, 1.25, 1.5, 2, 2.5, 3]):
        f = 523.25 * m
        b = laser(f * 1.6, f, 0.22, index=1.5, ratio=3.5, curve=8, decay=0.09)
        y += at(T, k * 0.055, b + 0.4 * ringmod(b, 870))
    chord = sum(g * note(523.25 * m, T - 0.35, attack=0.01, decay=0.55, vib=0.004, harm=(1, 0.35, 0.15))
                for m, g in [(1, 1), (1.25, 0.8), (1.5, 0.8), (2, 0.6)])
    y += at(T, 0.35, chord)
    sweep = sweep_band(rng.standard_normal(len(t)), 600, 5000, q=0.08) * env(t, [(0, 0), (0.1, 0.5), (0.8, 0.3), (1.5, 0)])
    write("tour_sfx_visited.wav", tail(y + sweep, 60), peak_db=-2)


def lost():
    """Power down: a descending sweep that stutters as it dies, ring-modulated and gritty."""
    T = 1.2
    t = tt(T)
    y = laser(900, 120, T, index=3, ratio=0.5, curve=1.5)
    y = y * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * (14 - 8 * t) * t)))       # the stutter slows as it fails
    y = 0.7 * y + 0.4 * ringmod(y, 60)
    y = sosfilt(butter(2, [180, 2400], "bandpass", fs=SR, output="sos"), crush(y, 6, 6))
    write("tour_sfx_lost.wav", tail(y, 60), peak_db=-3)


def jackpot():
    """A laser blast (a fast buzzy zap down), a burst, and a ring-modulated metal bell."""
    T = 0.95
    t = tt(T)
    zap = laser(3200, 260, 0.32, index=5, ratio=1.5, curve=5)
    zap2 = laser(2600, 200, 0.28, index=4, ratio=2.0, curve=5)
    burst = band(rng.standard_normal(len(t)), 900, 6000) * np.exp(-t / 0.04)
    bellsrc = note(1046.5, T, attack=0.002, decay=0.4, harm=(1, 0, 0.3))
    bell = 0.5 * bellsrc + 0.5 * ringmod(bellsrc, 1720)
    y = at(T, 0, zap) + 0.6 * at(T, 0.06, zap2) + 0.5 * burst + 0.6 * bell
    write("tour_sfx_jackpot.wav", tail(y, 40), peak_db=-1.5)


def super_jackpot():
    """A three-shot laser volley, a rising warp sweep, then a big ring-modulated chord with a high bell."""
    T = 2.3
    t = tt(T)
    y = np.zeros(len(t))
    for k, (f0, f1) in enumerate([(3400, 300), (3000, 260), (3800, 240)]):
        y += at(T, k * 0.13, laser(f0, f1, 0.3, index=5, curve=5)) * (1 - 0.1 * k)
    warp = laser(150, 2200, 0.5, index=5, ratio=1.41, curve=1.0) * env(tt(0.5), [(0, 0.1), (0.45, 1), (0.5, 0.5)])
    y += at(T, 0.42, warp + 0.4 * ringmod(warp, 440))
    chordsrc = sum(g * note(392 * 2 * m, T - 0.92, attack=0.004, decay=0.8, vib=0.004, harm=(1, 0.35, 0.15))
                   for m, g in [(1, 1), (1.25, 0.8), (1.5, 0.8), (2, 0.6)])
    y += at(T, 0.92, 0.8 * chordsrc + 0.35 * ringmod(chordsrc, 1500))
    bell = note(3136, T - 0.92, attack=0.002, decay=0.5, harm=(1, 0, 0.2))
    y += at(T, 0.92, 0.3 * ringmod(bell, 600) + 0.2 * bell)
    write("tour_sfx_superJackpot.wav", tail(y, 80), peak_db=-1)


def ramp():
    """A rising zap: an FM sweep up with a resonant noise sweep under it."""
    T = 0.6
    t = tt(T)
    zap = laser(250, 2200, T, index=3.5, ratio=1.5, curve=1.6) * env(t, [(0, 0.3), (0.45, 1), (0.6, 0)])
    hiss = sweep_band(rng.standard_normal(len(t)), 500, 4000, q=0.1) * env(t, [(0, 0), (0.1, 0.4), (0.5, 0.5), (0.6, 0)])
    write("tour_sfx_ramp.wav", tail(zap + hiss, 20), peak_db=-3)


def orbit():
    """A swirling sweep: a phasered FM tone circling in pitch (doppler-like), with a whoosh."""
    T = 0.85
    t = tt(T)
    f = 700 * (1 + 0.35 * np.sin(2 * np.pi * 2.6 * t)) * (1 + 0.3 * t)
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR + 1.8 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR))
    tone *= env(t, [(0, 0), (0.06, 0.8), (0.6, 0.7), (0.85, 0)])
    whoosh = sweep_band(rng.standard_normal(len(t)), 1200 + 900 * np.sin(2 * np.pi * 2.6 * t), None, q=0.2) \
        * env(t, [(0, 0), (0.08, 0.6), (0.6, 0.5), (0.85, 0)])
    write("tour_sfx_orbit.wav", tail(phaser(tone, rate=2.6, base=1400) * 0.6 + whoosh, 20), peak_db=-3)


def lanes():
    """Computer bleeps: four quick FM blips up, the last held with a ring-mod sparkle."""
    T = 0.55
    y = np.zeros(int(T * SR))
    for i, f in enumerate([880, 1108.7, 1318.5, 1760]):
        d = 0.06 if i < 3 else 0.22
        b = tail(laser(f, f, d, index=2.2, ratio=2.0, curve=1), 6)
        y += at(T, i * 0.065, b if i < 3 else b + 0.4 * ringmod(b, 523))
    write("tour_sfx_lanes.wav", tail(crush(y, 2, 8), 20), peak_db=-3)


def ball_save():
    """A tractor beam: a warbling FM tone rising, through a phaser, with a ring-mod shimmer."""
    T = 0.9
    t = tt(T)
    f = 500 * np.exp(np.log(1.7) * np.clip(t / 0.8, 0, 1)) * (1 + 0.05 * np.sin(2 * np.pi * 16 * t))
    y = np.sin(2 * np.pi * np.cumsum(f) / SR + 1.5 * np.sin(2 * np.pi * np.cumsum(f * 2) / SR))
    y *= env(t, [(0, 0), (0.05, 1), (0.7, 0.8), (0.9, 0)])
    y = phaser(y, rate=1.5, base=1100) * 0.7 + 0.25 * ringmod(y, 1800)
    write("tour_sfx_ballSave.wav", tail(y, 20), peak_db=-3)


def drain():
    """Power failure: a long laser falling away into a low buzz, gritty at the end."""
    T = 1.2
    y = laser(1200, 90, T, index=4, ratio=1.01, curve=2.2)
    y = 0.7 * y + 0.3 * ringmod(y, 47)
    y = crush(y, 3, 7)
    y = sosfilt(butter(2, 170, "highpass", fs=SR, output="sos"), y)
    write("tour_sfx_drain.wav", tail(y, 60), peak_db=-3)


# ---------------------------------------------------------------------------- S6 · the background bed
# Three seamless 8 s loops (120 bpm, 16 beats) that the game crossfades: everything in them repeats exactly every 8 s —
# tones at whole multiples of 1/8 Hz, LFOs that divide 8 s, noise made periodic by the FFT, filters run circularly —
# so the loop has no seam at all. Mixed quiet and for a phone speaker (200 Hz – 3 kHz).
LOOP = 8.0
BEAT = 0.5


def q8(f):
    """Round a frequency to a whole number of cycles per loop."""
    return round(f * LOOP) / LOOP


def circ(sos, x):
    """Filter a loop circularly (three copies, keep the middle) so its end flows into its start."""
    n = len(x)
    return sosfilt(sos, np.tile(x, 3))[n:2 * n]


def pad_voice(f, harmonics=8, detune=0.25):
    t = tt(LOOP)
    y = np.zeros(len(t))
    for d in (-detune, 0, detune):
        ff = q8(f + d)
        for k in range(1, harmonics + 1):
            y += np.sin(2 * np.pi * ff * k * t + rng.uniform(0, 2 * np.pi)) / k
    return y


def periodic_noise():
    n = int(LOOP * SR)
    w = np.fft.rfft(rng.standard_normal(n))
    return np.fft.irfft(w, n)


def lfo(period, t, phase=0.0):
    return np.sin(2 * np.pi * t / period + phase)


def pings(t, notes, times, decay=0.6):
    """Soft high sine pings at given times (wrapping round the loop)."""
    y = np.zeros(len(t))
    for f, t0 in zip(notes, times):
        d = (t - t0) % LOOP
        y += np.sin(2 * np.pi * q8(f) * t) * np.exp(-d / decay) * np.minimum(1, d / 0.004)
    return y


def bed_idle():
    """Idle: a slow airy pad (Am9 voicing), its brightness breathing over the loop, with a faint shimmer and a few
    high pings."""
    t = tt(LOOP)
    chord = sum(g * pad_voice(f) for f, g in [(220, 0.8), (261.63, 0.6), (329.63, 0.7), (392, 0.5), (493.88, 0.45)])
    dark = circ(butter(2, 900, "lowpass", fs=SR, output="sos"), chord)
    bright = circ(butter(2, 2200, "lowpass", fs=SR, output="sos"), chord)
    m = 0.5 + 0.5 * lfo(8.0, t)
    y = dark * (1 - m) + bright * m
    y = circ(butter(2, 180, "highpass", fs=SR, output="sos"), y) * (0.85 + 0.15 * lfo(4.0, t, 1.0))
    y /= np.max(np.abs(y))
    air = circ(butter(2, [2500, 6000], "bandpass", fs=SR, output="sos"), periodic_noise())
    air = air / np.max(np.abs(air)) * (0.5 + 0.5 * lfo(8.0, t, 2.0))
    p = pings(t, [1760, 1318.5, 1975.5, 1568], [0.5, 2.75, 4.5, 6.25], decay=0.8)
    write("tour_bed_idle.wav", y + 0.08 * air + 0.12 * p, peak_db=-3)


def bed_stop():
    """A stop is running: darker (Dm, closed filter), a soft pulse on the eighths, and a ticking clock blip on the beat."""
    t = tt(LOOP)
    chord = sum(g * pad_voice(f, harmonics=6) for f, g in [(293.66, 0.8), (349.23, 0.6), (440, 0.6), (523.25, 0.35)])
    y = circ(butter(2, 1000, "lowpass", fs=SR, output="sos"), chord)
    y = circ(butter(2, 200, "highpass", fs=SR, output="sos"), y)
    ph = (t % (BEAT / 2)) / (BEAT / 2)
    y *= 0.55 + 0.45 * np.exp(-ph * 4)                          # the pulse on every eighth
    y /= np.max(np.abs(y))
    tick = np.zeros(len(t))
    for b in range(16):
        d = (t - b * BEAT) % LOOP
        f = 1975.5 if b % 4 == 0 else 1480
        tick += np.sin(2 * np.pi * q8(f) * t) * np.exp(-d / 0.025) * np.minimum(1, d / 0.002)
    bass = sum(np.sin(2 * np.pi * q8(146.83) * k * t) / k for k in (1, 2, 3)) * (0.6 + 0.4 * np.exp(-((t % BEAT) / BEAT) * 3))
    bass = circ(butter(2, 170, "highpass", fs=SR, output="sos"), bass)
    write("tour_bed_stop.wav", y + 0.22 * tick + 0.25 * bass / np.max(np.abs(bass)), peak_db=-3)


def bed_multi():
    """Multiball / the Sun: brighter (D major, open filter), sixteenth-note FM bleeps arpeggiating, a driving pulse."""
    t = tt(LOOP)
    chord = sum(g * pad_voice(f, harmonics=8) for f, g in [(293.66, 0.7), (369.99, 0.6), (440, 0.6), (587.33, 0.5)])
    y = circ(butter(2, 2600, "lowpass", fs=SR, output="sos"), chord)
    y = circ(butter(2, 200, "highpass", fs=SR, output="sos"), y)
    y *= 0.6 + 0.4 * np.exp(-((t % (BEAT / 2)) / (BEAT / 2)) * 3)
    y /= np.max(np.abs(y))
    arp = np.zeros(len(t))
    seq = [587.33, 739.99, 880, 1174.66, 880, 739.99, 1174.66, 1479.98]
    step = BEAT / 4
    for i in range(int(LOOP / step)):
        f = q8(seq[i % len(seq)] * (1 if (i // 16) % 2 == 0 else 1.122))
        d = (t - i * step) % LOOP
        e = np.exp(-d / 0.05) * np.minimum(1, d / 0.002)
        arp += np.sin(2 * np.pi * f * t + 1.5 * np.sin(2 * np.pi * 2 * f * t)) * e
    write("tour_bed_multi.wav", y + 0.3 * arp / np.max(np.abs(arp)), peak_db=-3)


BEDS = [bed_idle, bed_stop, bed_multi]


EVENTS = [mission, stop_start, visited, lost, jackpot, super_jackpot, ramp, orbit, lanes, ball_save, drain]

liftoff()
for make in EVENTS:
    make()
for make in BEDS:
    make()
