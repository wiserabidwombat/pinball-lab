"""Pinball sound kit, step 1: cut every individual hit out of the Sonniss "Pinball Machines" recordings.

For each WAV (96 kHz / 24-bit mono): a 1 ms energy envelope of the high-passed signal, onsets where the energy jumps
(adaptive threshold, ≥ 35 ms apart), each hit running from 3 ms before its onset until it decays 36 dB under its peak,
the next onset, or 1.6 s. Per hit: features for sorting (peak level, decay time, spectral centroid / spread over the
first 60 ms, low / mid / high band shares, spectral flatness = noise vs. tone, how clean it is = the level just before
the onset vs. the peak, and whether another hit lands within its tail).
Usage: python3 sfx_hits.py <library dir> <out.json>"""
import sys, os, glob, json, wave
import numpy as np

SR = 96000
FR = SR // 1000                     # 1 ms frames


def read24(path):
    w = wave.open(path)
    n, ch, sw, sr = w.getnframes(), w.getnchannels(), w.getsampwidth(), w.getframerate()
    raw = np.frombuffer(w.readframes(n), dtype=np.uint8)
    assert sw == 3 and ch == 1 and sr == SR, (path, sw, ch, sr)
    a = raw.reshape(-1, 3).astype(np.int32)
    v = a[:, 0] | (a[:, 1] << 8) | (a[:, 2] << 16)
    v = np.where(v & 0x800000, v - 0x1000000, v)
    return v.astype(np.float32) / 8388608.0


def db(x):
    return 10 * np.log10(np.maximum(x, 1e-12))


def features(seg):
    head = seg[: int(0.06 * SR)]
    if len(head) < 1024:
        head = np.pad(head, (0, 1024 - len(head)))
    win = np.hanning(len(head))
    spec = np.abs(np.fft.rfft(head * win)) ** 2
    f = np.fft.rfftfreq(len(head), 1 / SR)
    band = (f > 30) & (f < 20000)
    s, fb = spec[band], f[band]
    tot = s.sum() + 1e-12
    cen = float((s * fb).sum() / tot)
    spread = float(np.sqrt((s * (fb - cen) ** 2).sum() / tot))
    low = float(s[fb < 300].sum() / tot)
    mid = float(s[(fb >= 300) & (fb < 3000)].sum() / tot)
    high = float(s[fb >= 3000].sum() / tot)
    flat = float(np.exp(np.mean(np.log(s + 1e-12))) / (np.mean(s) + 1e-12))
    # the strongest narrow peak (bells / chimes ring at one pitch)
    pk = float(fb[np.argmax(s)])
    return dict(centroid=round(cen), spread=round(spread), low=round(low, 3), mid=round(mid, 3), high=round(high, 3),
                flatness=round(flat, 4), peakHz=round(pk))


def hits_in(path):
    x = read24(path)
    hp = np.diff(x, prepend=x[0])                           # crude high-pass: transients stand out
    n = len(x) // FR
    e = (hp[: n * FR].reshape(n, FR) ** 2).mean(axis=1)
    ef = (x[: n * FR].reshape(n, FR) ** 2).mean(axis=1)    # full-band energy for decay / levels
    le = db(e)
    # onset strength: the rise over the last 3–6 ms
    prev = np.r_[np.full(6, -120.0), le[:-6]]
    rise = le - np.maximum(prev, np.r_[np.full(3, -120.0), le[:-3]])
    med = np.median(le)
    floor = np.percentile(le, 20)
    onsets = []
    i = 6
    while i < n - 5:
        if rise[i] > 9 and le[i] > floor + 18 and le[i] > med - 6:
            j = i + int(np.argmax(le[i:i + 8]))            # onset frame → local peak within 8 ms
            onsets.append((i, j))
            i = j + 35
        else:
            i += 1
    out = []
    lef = db(ef)
    for k, (o, p) in enumerate(onsets):
        nxt = onsets[k + 1][0] if k + 1 < len(onsets) else n
        peak = lef[p]
        end = p
        while end < min(n, o + 1600) and end < nxt and lef[end] > peak - 36:
            end += 1
        a = max(0, (o - 3) * FR)
        b = min(len(x), end * FR)
        seg = x[a:b]
        pre = lef[max(0, o - 25): max(1, o - 3)]
        pre_db = float(np.max(pre)) if len(pre) else -120.0
        d = dict(file=os.path.basename(path), start=round(a / SR, 4), end=round(b / SR, 4),
                 dur=round((b - a) / SR, 3), peak=round(float(peak), 1),
                 clean=round(float(peak - pre_db), 1), cutByNext=bool(end >= nxt and nxt < n))
        d.update(features(seg))
        out.append(d)
    return out



if __name__ == "__main__":
    LIB, OUT = sys.argv[1], sys.argv[2]
    allhits = []
    files = sorted(glob.glob(os.path.join(LIB, "*.wav")))
    for i, p in enumerate(files):
        h = hits_in(p)
        allhits += h
        print(f"{i + 1}/{len(files)} {os.path.basename(p)[24:]}: {len(h)} hits", flush=True)
    json.dump(allhits, open(OUT, "w"), indent=0)
    print("total hits", len(allhits))
