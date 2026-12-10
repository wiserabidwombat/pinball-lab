#!/usr/bin/env python3
"""CHOMP! M9 v3: the beach bed — two seamless 8 s loops (48 kHz mono 16-bit, the kit's format) for KitSoundPlayer's
loop layers, as Grand Tour's tour_bed_*:

    python3 tools/chomp_make_bed.py <out dir>

  chomp_bed_beach  gentle surf (two slow washes per loop), a little fizz, a distant gull now and then
  chomp_bed_multi  busier: bigger surf, more gulls, a soft shaker pulse (multiball)

Seamless: noise is made for one loop and filtered over three tiled copies (the middle one kept); every envelope and
rhythm repeats a whole number of times per loop; gull calls wrap around the seam. Energy sits in 300 Hz–4 kHz, where a
phone speaker plays. All synthesized (numpy), original.
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
SR = 48000
L = 8.0
N = int(L * SR)
t = np.arange(N) / SR
rng = np.random.default_rng(11)


def loop_filter(x, sos):
    y = signal.sosfilt(sos, np.concatenate([x, x, x]))
    return y[N:2 * N]


def bp(lo, hi, o=2): return signal.butter(o, [lo, hi], 'bandpass', fs=SR, output='sos')


def surf(strength, washes=2):
    n = rng.standard_normal(N)
    body = loop_filter(n, bp(300, 1800))
    fizz = loop_filter(rng.standard_normal(N), bp(2000, 4500))
    ph = 2 * np.pi * washes * t / L
    wash = 0.55 + 0.45 * (0.5 - 0.5 * np.cos(ph)) ** 1.6          # a slow swell, whole cycles per loop
    fz = (0.5 - 0.5 * np.cos(ph - 0.6)) ** 3                       # the fizz trails the swell as it breaks
    return strength * (body * wash + 0.5 * fizz * fz)


def gull(start, f0=1500, f1=950, d=0.24, gain=0.25):
    tt = np.arange(int(d * SR)) / SR
    f = np.geomspace(f0, f1, len(tt)) * (1 + 0.03 * np.sin(2 * np.pi * 18 * tt))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = (np.sin(ph) + 0.15 * np.sin(2 * ph)) * np.sin(np.pi * tt / d) ** 1.5 * gain
    out = np.zeros(N); i = int(start * SR) % N
    for k, v in enumerate(x): out[(i + k) % N] += v
    return out


def shaker(gain, per_loop=32):
    out = np.zeros(N)
    hit = signal.sosfilt(bp(3000, 7000), rng.standard_normal(int(0.05 * SR))) * np.exp(-np.arange(int(0.05 * SR)) / (0.012 * SR))
    for k in range(per_loop):
        g = gain * (1.0 if k % 2 == 0 else 0.55)
        i = int(k * N / per_loop)
        out[i:i + len(hit)] += hit[:N - i] * g
    return out


def write(name, x, peak_db):
    x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)
    step = np.abs(np.diff(np.concatenate([x, x[:1]])))
    print(name, f"seam step {abs(x[0] - x[-1]):.4f} vs 95th pct {np.percentile(step, 95):.4f}")
    with wave.open(os.path.join(OUT, f'{name}.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


beach = surf(1.0) + gull(1.7, gain=0.18) + gull(1.98, 1400, 900, 0.28, 0.15) + gull(6.3, 1600, 1000, 0.22, 0.12)
write('chomp_bed_beach', beach, -9)
multi = (surf(1.0, washes=4) + gull(0.9) + gull(1.15, 1400, 900, 0.28, 0.22) + gull(3.4, 1700, 1100, 0.2, 0.2)
         + gull(5.2) + gull(5.45, 1350, 880, 0.3, 0.22) + gull(7.1, 1600, 1000, 0.22, 0.18) + shaker(0.35))
write('chomp_bed_multi', multi, -8)
