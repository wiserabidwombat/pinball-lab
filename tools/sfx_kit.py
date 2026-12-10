#!/usr/bin/env python3
"""Pinball sound kit, step 3: the shared mechanical kit, cut at full quality from the Sonniss "Pinball Machines" originals
(licensed; the WAVs stay gitignored — only these cut, processed clips ship inside the app).

Aaron's picks (2026-12-10, from the picker page; the backups become round-robin variants so repeats don't sound
mechanical): each role → kit_<role>_<n>.wav in GreyInvasionPinball/KitSounds/ (the app folder is a synchronized group).

Processing per clip: from the pick's start − 2 ms to its end + a tail (up to 40 ms, stopped 3 ms before the next detected
hit in the same recording, so no second sound leaks in); 96 → 48 kHz with a windowed-sinc low-pass (cut 21 kHz, 127 taps)
then every 2nd sample; 1 ms fade in, 12 ms fade out; DC removed; peak-normalised to −3 dBFS (levels are set in code);
16-bit mono WAV. The ball-roll loop: ~1.2 s from the middle of the (1.6 s) recording with a 0.2 s equal-power crossfade so it
loops seamlessly.
Usage: python3 sfx_kit.py <library dir> <picks.json> <hits.json> <out dir>"""
import sys, os, json, wave
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sfx_hits import read24

LIB, PICKS, HITS, OUT = sys.argv[1:5]
os.makedirs(OUT, exist_ok=True)
SR = 96000

KIT = {
    "flipper":      ["FL2", "FL3", "FL7"],   # up and down (down plays quieter, in code)
    "bumper":       ["E5", "E1", "E8"],
    "sling":        ["B2", "B3", "B4"],
    "standup":      ["D5", "D2"],
    "drop":         ["F3", "F5"],
    "rollover":     ["C3", "C2", "C5"],
    "spinner":      ["I5", "C7"],
    "holeIn":       ["GH1"],
    "kickout":      ["J4"],
    "bankReset":    ["J3"],
    "plungerRelease": ["PL6", "PL2"],
    "plungerPull":  ["PL1"],
    "ballBounce":   ["BB1"],
    "knocker":      ["H8", "H2"],
    "gear":         ["GR1"],
}
LOOP = ("ballRoll", "BR2")

picks = {p["id"]: p for p in json.load(open(PICKS))}
onsets = {}
for h in json.load(open(HITS)):
    onsets.setdefault(h["file"], []).append(h["start"])
for v in onsets.values():
    v.sort()

# windowed-sinc low-pass for 96 → 48 kHz
N = 127
n = np.arange(N) - (N - 1) / 2
fc = 21000 / SR
lp = 2 * fc * np.sinc(2 * fc * n) * np.blackman(N)
lp /= lp.sum()

cache = {}
def load(f):
    if f not in cache:
        cache.clear()
        cache[f] = read24(os.path.join(LIB, f))
    return cache[f]

def to48(seg):
    y = np.convolve(seg.astype(np.float64), lp, mode="same")
    return y[::2]

def write(path, y):
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000)
    w.writeframes((np.clip(y, -1, 1) * 32767).round().astype("<i2").tobytes())
    w.close()

report = []
for role, ids in KIT.items():
    for k, pid in enumerate(ids, 1):
        p = picks[pid]
        x = load(p["file"])
        a = max(0, int((p["start"] - 0.002) * SR))
        nxt = [t for t in onsets.get(p["file"], []) if t > p["start"] + 0.005]
        tail_end = p["end"] + 0.040
        if nxt:
            tail_end = min(tail_end, max(p["end"], nxt[0] - 0.003))
        b = min(len(x), int(tail_end * SR))
        pad = N  # extra samples so the filter has context, trimmed after
        a0, b0 = max(0, a - pad), min(len(x), b + pad)
        y = to48(x[a0:b0])
        y = y[(a - a0) // 2: (a - a0) // 2 + (b - a) // 2]
        y = y - y.mean()
        m = len(y)
        fi, fo = min(m, 48), min(m, 576)
        y[:fi] *= np.linspace(0, 1, fi)
        y[m - fo:] *= np.linspace(1, 0, fo)
        pk = np.max(np.abs(y)) + 1e-12
        y = y / pk * 10 ** (-3 / 20)
        name = f"kit_{role}_{k}.wav"
        write(os.path.join(OUT, name), y)
        report.append((name, pid, round(m / 48000, 3), round(20 * np.log10(pk), 1)))

# the ball-roll loop
role, pid = LOOP
p = picks[pid]
x = load(p["file"])
X = int(0.2 * SR)                                     # the recording is ~1.6 s: a ~1.2 s loop from its middle
L = min(int(1.2 * SR), len(x) - X - int(0.1 * SR))
s0 = max(0, (len(x) - L - X) // 2)
seg = x[s0: s0 + L + X].astype(np.float64)
y = to48(seg)
L2, X2 = L // 2, X // 2
body, tail = y[:L2], y[L2:L2 + X2]
t = np.linspace(0, np.pi / 2, X2)
body[:X2] = body[:X2] * np.sin(t) + tail * np.cos(t)      # the end flows into the start
body = body - body.mean()
body = body / (np.max(np.abs(body)) + 1e-12) * 10 ** (-6 / 20)
write(os.path.join(OUT, f"kit_{role}_loop.wav"), body)
report.append((f"kit_{role}_loop.wav", pid, round(len(body) / 48000, 3), 0))

for r in report:
    print("%-28s %-5s %6.3f s  source peak %6.1f dBFS" % r)
print("wrote", len(report), "files to", OUT)
