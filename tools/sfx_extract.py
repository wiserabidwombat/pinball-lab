"""Pinball sound kit, step 2: cut the candidate hits (picks.json) out of the original recordings for listening.
Each clip: 96 → 48 kHz (pair average after a 3-tap smoothing), 2 ms fade in, 15 ms fade out, peak-normalised to −3 dBFS
for the listening page (the original peak level is kept in the JSON), 16-bit mono WAV <id>.wav.
Usage: python3 sfx_extract.py <library dir> <picks.json> <out dir>"""
import sys, os, json, wave
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sfx_hits import read24

LIB, PICKS, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)
SR = 96000
cache = {}
for p in json.load(open(PICKS)):
    if p["file"] not in cache:
        cache.clear()
        cache[p["file"]] = read24(os.path.join(LIB, p["file"]))
    x = cache[p["file"]]
    a, b = int(p["start"] * SR), min(len(x), int(p["end"] * SR))
    seg = x[a:b].astype(np.float64)
    seg = np.convolve(seg, [0.25, 0.5, 0.25], mode="same")
    seg = seg[: len(seg) // 2 * 2].reshape(-1, 2).mean(axis=1)          # 48 kHz
    n = len(seg)
    fi, fo = min(n, 96), min(n, 720)
    seg[:fi] *= np.linspace(0, 1, fi)
    seg[n - fo:] *= np.linspace(1, 0, fo)
    pk = np.max(np.abs(seg)) + 1e-9
    seg = seg / pk * 10 ** (-3 / 20)
    w = wave.open(os.path.join(OUT, p["id"] + ".wav"), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000)
    w.writeframes((np.clip(seg, -1, 1) * 32767).astype("<i2").tobytes())
    w.close()
print("wrote", len(os.listdir(OUT)))
