"""9 to Alive (T10 S1) theme sounds, synthesized: numpy + scipy. Bodies at 200 Hz - 5 kHz (phone speakers).
Writes nta_sfx_*.wav / nta_loop_bed.wav (44.1 kHz, 16-bit mono) to the folder given."""
import sys, os, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt
SR = 44100; OUT = sys.argv[1]; rng = np.random.default_rng(10)
def t(d): return np.arange(int(SR * d)) / SR
def bp(x, lo, hi, o=4): return sosfilt(butter(o, [lo, hi], 'band', fs=SR, output='sos'), x)
def hp(x, f, o=4): return sosfilt(butter(o, f, 'high', fs=SR, output='sos'), x)
def env(n, a, d):                                  # attack s, exponential decay time constant s
    tt = np.arange(n) / SR; return np.minimum(tt / max(a, 1e-4), 1) * np.exp(-tt / d)
def bell(f, d, dec):
    tt = t(d); x = sum(g * np.sin(2 * np.pi * f * m * tt) for m, g in ((1, 1), (2.76, .4), (5.4, .2), (8.9, .08)))
    return x * env(len(tt), .002, dec)
def saw(f, tt): ph = np.cumsum(f / SR) if np.ndim(f) else f * tt; return 2 * (ph % 1) - 1
def save(name, x, peak=0.89):
    x = hp(x, 180); x = sosfilt(butter(4, 5500, "low", fs=SR, output="sos"), x); x = x / (np.abs(x).max() + 1e-9) * peak
    n = int(SR * 0.004); x[-n:] *= np.linspace(1, 0, n)
    wavfile.write(os.path.join(OUT, name + '.wav'), SR, (x * 32767).astype(np.int16))
    X = np.abs(np.fft.rfft(x)) ** 2; fr = np.fft.rfftfreq(len(x), 1 / SR)
    print(f"{name}: {len(x)/SR:.2f} s, band 200-5k {X[(fr>=200)&(fr<=5000)].sum()/X.sum()*100:.0f}%")
def place(dst, x, at):
    i = int(at * SR); dst[i:i + len(x)] += x[:len(dst) - i]
# elevator ding-dong: a floor's stairs open
x = np.zeros(int(SR * 1.3)); place(x, bell(1046.5, 1.0, .45), 0); place(x, bell(830.6, 1.0, .55), .32); save('nta_sfx_stairs', x)
# zombie groan: a buzzy voice through two formants, wobbling pitch, a little breath
tt = t(1.0); f = 125 * (1 + .06 * np.sin(2 * np.pi * 5.5 * tt) - .12 * tt)
v = saw(f, tt); v = bp(v, 300, 900, 2) * 1.0 + bp(v, 1100, 1700, 2) * .6 + bp(rng.standard_normal(len(tt)), 400, 2500) * .12
save('nta_sfx_groan', v * env(len(tt), .12, .5) * (1 - np.exp(-(1 - tt) * 12)))
# cash register: a drawer clack and a bright bell
x = np.zeros(int(SR * 1.0)); place(x, bp(rng.standard_normal(int(SR * .06)), 800, 4000) * env(int(SR * .06), .001, .015) * 1.2, 0)
place(x, bell(2093, .9, .35) + .6 * bell(2637, .9, .3), .07); save('nta_sfx_jackpot', x)
# running up the stairs: six quick steps, each a little higher
x = np.zeros(int(SR * .8))
for i in range(6):
    n = int(SR * .07); s = bp(rng.standard_normal(n), 250 + 60 * i, 1400 + 120 * i) * env(n, .002, .018)
    s += .5 * np.sin(2 * np.pi * (220 + 30 * i) * np.arange(n) / SR) * env(n, .002, .025)
    place(x, s, i * .11)
save('nta_sfx_upstairs', x)
# whoosh round the orbit
n = int(SR * .55); w = rng.standard_normal(n); sweep = np.linspace(0, 1, n)
w = sum(bp(w, lo, lo * 1.6) * np.exp(-((sweep - c) / .18) ** 2) for lo, c in ((500, .2), (900, .4), (1500, .6), (2400, .8)))
save('nta_sfx_whoosh', w * np.sin(np.pi * sweep))
# drain: a sad trombone, four falling notes
x = np.zeros(int(SR * 1.6))
for i, (fq, d) in enumerate(((392, .28), (370, .28), (349, .28), (330, .7))):
    tt = t(d); f = fq * (1 + .015 * np.sin(2 * np.pi * 6 * tt) * (tt > .15)); s = bp(saw(f, tt), 250, 2200, 2)
    place(x, s * env(len(tt), .03, d * 1.5) * (1 - np.exp(-(d - tt) * 30)), i * .3)
save('nta_sfx_drain', x)
# helicopter: rotor chops (for the Roof's call and lift-off)
tt = t(1.6); chop = (np.sin(2 * np.pi * 11 * tt) > .6).astype(float); chop = np.convolve(chop, np.hanning(300) / 150, 'same')
save('nta_sfx_rotor', bp(rng.standard_normal(len(tt)), 250, 1800) * chop * np.minimum(tt / .4, 1) * np.minimum((1.6 - tt) / .3, 1))
# the bed: office muzak in a minor key under a fluorescent hum, 8 s, loops seamlessly
L = 8.0; tt = t(L); bed = .05 * (np.sin(2 * np.pi * 240 * tt) + .5 * np.sin(2 * np.pi * 360 * tt))
chords = [(220, 261.6, 329.6), (196, 246.9, 293.7), (174.6, 220, 261.6), (164.8, 207.7, 246.9)]   # Am G F E
for k, ch in enumerate(chords):
    seg = t(2.0); e = np.sin(np.pi * seg / 2.0) ** 2
    pad = sum(np.sin(2 * np.pi * f * 2 * seg) + .3 * np.sin(2 * np.pi * f * 4 * seg) for f in ch) * e * .12
    arp = np.zeros(len(seg))
    for j in range(8):
        n = int(SR * .25); f = ch[j % 3] * 4; arp[j * n:(j + 1) * n] += np.sin(2 * np.pi * f * np.arange(n) / SR) * env(n, .005, .12) * .18
    bed[k * len(seg):(k + 1) * len(seg)] += pad + arp
save('nta_loop_bed', bed, peak=.6)
