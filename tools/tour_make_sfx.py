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


liftoff()
