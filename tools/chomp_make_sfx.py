#!/usr/bin/env python3
"""CHOMP! M9 v1 (plan step 11, juice): the table's own beach clips, chomp_sfx_<name>.wav (48 kHz, mono, 16-bit — the
shared kit's format, so KitSoundPlayer plays them beside the mechanical kit).

    python3 tools/chomp_make_sfx.py <out dir>

The mechanical parts (flippers, slings, bumper, targets, rollovers, spinner, plunger, knocker) are the shared kit
(KitSounds/, Sonniss "Pinball Machines" by C. A. Sound). Everything beachy is synthesized here with numpy, so it's
original: steel drums, ukulele strums (Karplus-Strong), marimba, a slide whistle, a lifeguard whistle, a seagull,
splashes, a wave whoosh, a corgi's arf. No film music, nothing that sounds like a famous two-note shark theme.
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
SR = 48000
rng = np.random.default_rng(7)


def t_(d): return np.arange(int(d * SR)) / SR
def noise(d): return rng.standard_normal(int(d * SR))


def env(d, a=0.004, curve=5.0):
    t = t_(d); n = len(t); e = np.ones(n); na = max(1, int(a * SR))
    e[:na] = np.linspace(0, 1, na); e[na:] = np.exp(-curve * (t[na:] - t[na]) / max(d - a, 1e-3)); return e


def bp(x, lo, hi, o=2): return signal.sosfilt(signal.butter(o, [lo, hi], 'bandpass', fs=SR, output='sos'), x)
def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'lowpass', fs=SR, output='sos'), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'highpass', fs=SR, output='sos'), x)


def fade(x, fin=0.002, fout=0.02):
    x = x.copy(); a, b = int(fin * SR), int(fout * SR)
    if a: x[:a] *= np.linspace(0, 1, a)
    if b: x[-b:] *= np.linspace(1, 0, b)
    return x


def mix(length, *parts):
    """parts: (start seconds, signal)."""
    out = np.zeros(int(length * SR))
    for s, x in parts:
        i = int(s * SR); j = min(len(out), i + len(x)); out[i:j] += x[:j - i]
    return out


def chirp_phase(f):  # f: per-sample frequency array
    return 2 * np.pi * np.cumsum(f) / SR


def note(n): return 440.0 * 2 ** ((n - 69) / 12)   # MIDI note → Hz


# ---------------------------------------------------------------- instruments
def steel(f, d=0.9):
    """A steel pan note: a bright fundamental, a strong octave, a metallic 3rd partial, fast-decaying shimmer."""
    t = t_(d)
    x = (np.sin(2 * np.pi * f * t) * env(d, 0.002, 4)
         + 0.55 * np.sin(2 * np.pi * 2 * f * t) * env(d, 0.002, 6)
         + 0.28 * np.sin(2 * np.pi * 3.01 * f * t) * env(d, 0.002, 9)
         + 0.12 * np.sin(2 * np.pi * 4.2 * f * t) * env(d, 0.001, 14))
    return x


def pluck(f, d=0.8, bright=0.5):
    """Karplus-Strong string (a ukulele / surf-guitar pluck)."""
    n = int(d * SR); p = max(2, int(SR / f))
    buf = rng.uniform(-1, 1, p) * 0.8
    buf = lp(buf, 1500 + 5000 * bright, 1) if p > 12 else buf
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        buf[i % p] = 0.996 * 0.5 * (buf[i % p] + buf[(i + 1) % p])
    return out * env(d, 0.001, 2.0)


def strum(notes, d=1.0, gap=0.018):
    return mix(d + gap * len(notes), *[(k * gap, pluck(note(m), d) * 0.6) for k, m in enumerate(notes)])


def marimba(f, d=0.35):
    t = t_(d)
    return (np.sin(2 * np.pi * f * t) * env(d, 0.002, 6) + 0.25 * np.sin(2 * np.pi * 3.9 * f * t) * env(d, 0.001, 16))


def splash(d=0.6, bright=1.0):
    x = noise(d)
    x = bp(x, 700, 5000 * bright) * env(d, 0.003, 6)
    bub = mix(d, *[(rng.uniform(0.02, d * 0.6), np.sin(chirp_phase(np.linspace(f, f * 1.6, int(0.05 * SR))))
                    * env(0.05, 0.002, 4) * 0.25) for f in rng.uniform(500, 1300, 8)])
    return x + bub


def whistle(f0, f1, d, vib=6.0, depth=0.02):
    t = t_(d); f = np.geomspace(f0, f1, len(t)) * (1 + depth * np.sin(2 * np.pi * vib * t))
    ph = chirp_phase(f)
    return (np.sin(ph) + 0.15 * np.sin(2 * ph)) + 0.05 * bp(noise(d), 2000, 6000)


def wood(f, d=0.12):
    t = t_(d)
    return (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t * 60)) * env(d, 0.001, 9) \
        + 0.3 * bp(noise(d), 1500, 5000) * env(d, 0.0005, 30)


def cymbal(d=1.2):
    return hp(noise(d), 5000) * env(d, 0.002, 4) * 0.35


# ---------------------------------------------------------------- the sounds
S = {}
S['ramp'] = (lambda d=0.95: (lambda x: x / np.max(np.abs(x)))(
    np.concatenate([bp(seg, f * 0.8, f * 1.25) for seg, f in zip(np.array_split(noise(d), 32),
                    np.concatenate([np.geomspace(350, 2200, 20), np.geomspace(2200, 700, 12)]))])) * env(d, 0.25, 3))()
S['orbit'] = mix(0.6, (0, whistle(1500, 950, 0.22, 18, 0.03) * env(0.22, 0.01, 3)),
                 (0.26, whistle(1400, 900, 0.26, 18, 0.03) * env(0.26, 0.01, 3)))             # a seagull's two calls
S['launch'] = splash(0.55, 1.0)                                                     # under the plunger's release
S['drain'] = whistle(1300, 330, 1.2, 5.5, 0.025) * env(1.2, 0.02, 1.5)                       # a sad slide whistle
S['ballSave'] = mix(1.0, (0, whistle(2900, 2900, 0.3, 32, 0.04) * env(0.3, 0.005, 1.0)),
                    (0.4, whistle(2900, 2900, 0.45, 32, 0.04) * env(0.45, 0.005, 1.5)))       # lifeguard whistle
S['extraBall'] = mix(1.6, (0, strum([67, 72, 76, 81], 1.1)), (0.35, strum([67, 72, 76, 81], 1.1)),
                     (0.7, steel(note(84), 0.9) * 0.8))
S['skillShot'] = mix(1.0, *[(k * 0.09, steel(note(m), 0.7) * 0.7) for k, m in enumerate([72, 76, 79, 84])])
S['modeStart'] = mix(1.5, *[(k * 0.11, pluck(note(m), 0.9, 0.9) * (1 + 0.3 * np.sin(2 * np.pi * 9 * t_(0.9))))
                            for k, m in enumerate([76, 74, 71, 69, 71, 76])])            # a twangy surf lick
S['multiball'] = mix(2.2, (0, splash(0.6, 1.2)), *[(0.15 + k * 0.1, steel(note(m), 0.9) * 0.6)
                                                    for k, m in enumerate([67, 71, 74, 79, 83, 86])],
                     (0.85, strum([55, 62, 67, 71, 74], 1.2)), (0.85, cymbal(1.2)))
S['addBall'] = mix(0.8, (0, splash(0.35, 0.9) * 0.6), (0.08, steel(note(79), 0.6) * 0.7))
S['award'] = mix(0.7, *[(k * 0.07, marimba(note(m), 0.35)) for k, m in enumerate([72, 76, 79])])
S['combo'] = mix(0.9, *[(k * 0.05, marimba(note(m), 0.3)) for k, m in enumerate([72, 74, 76, 79, 81, 84])])
S['bark'] = mix(0.5, *[(s, bp(signal.sawtooth(chirp_phase(np.linspace(f, f * 0.7, int(0.11 * SR)))) + 0.3 * noise(0.11),
                           500, 2600) * env(0.11, 0.004, 3)) for s, f in ((0, 520), (0.18, 560))])   # Biscuit: arf arf
S['wizardStart'] = mix(3.0, (0, cymbal(1.5)), *[(k * 0.12, steel(note(m), 1.0) * 0.6) for k, m in
                                                enumerate([60, 64, 67, 72, 76, 79, 84])],
                       (0.9, strum([60, 67, 72, 76], 1.4)), (1.3, strum([65, 69, 72, 77], 1.4)),
                       (1.7, strum([67, 71, 74, 79], 1.6)))
S['wizardComplete'] = mix(3.2, (0, splash(0.8, 1.3)), (0.1, cymbal(2.0)),
                          *[(0.1 + k * 0.08, steel(note(m), 1.1) * 0.55) for k, m in
                            enumerate([72, 76, 79, 84, 79, 84, 88, 91])],
                          (1.0, strum([60, 64, 67, 72, 76], 1.8)), (1.0, cymbal(1.6)))

S['jackpot'] = mix(1.6, (0, cymbal(1.2) * 1.2), (0, steel(note(79), 0.9)), (0, steel(note(84), 0.9) * 0.8),
                   (0.12, steel(note(88), 1.0) * 0.8), (0.05, splash(0.5, 1.3) * 0.5))          # M9 v2: a jackpot
S['superJackpot'] = mix(2.6, (0, cymbal(1.8) * 1.3), (0, splash(0.8, 1.4) * 0.6),
                        *[(k * 0.07, steel(note(m), 1.2) * 0.6) for k, m in enumerate([72, 76, 79, 84, 88, 91, 96])],
                        (0.55, strum([60, 64, 67, 72, 76], 1.6)), (0.55, cymbal(1.4)))      # M9 v2: a super jackpot

PEAK_DB = {'bumper': -3, 'standup': -4, 'lane': -6, 'spinner': -8, 'ramp': -6, 'orbit': -7, 'launch': -5, 'drain': -10,
           'ballSave': -11, 'extraBall': -4, 'skillShot': -4, 'modeStart': -4, 'multiball': -4, 'addBall': -5,
           'award': -5, 'combo': -5, 'bark': -2, 'finHit': -2, 'boat': -3, 'jackpot': -3, 'superJackpot': -3, 'wizardStart': -4, 'wizardComplete': -4}


def write(name, x):
    x = np.asarray(x, dtype=np.float64)
    x = fade(x - np.mean(x[:64]) * 0, 0.002, 0.03)
    x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (PEAK_DB.get(name, -4) / 20)
    with wave.open(os.path.join(OUT, f'chomp_sfx_{name}.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


for name, x in S.items():
    write(name, x)
print(len(S), 'clips →', OUT)
