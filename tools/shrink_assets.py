"""Makes the app's sounds and Window Seat's light file smaller without changing a sample or a pixel. Run on the Mac
after making new sounds or running ws_pack.py:   python3 tools/shrink_assets.py [app folder]
Sounds: every .wav becomes a .flac (macOS afconvert). Clips too short for a FLAC packet stay .wav; Bundle.soundURL finds either.
Light: ws_light.bin becomes ws_light.xzc, LZMA in 4 MB pieces that WsRenderer unpacks side by side."""
import lzma, os, struct, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
APP = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'GreyInvasionPinball')
PIECE = 4 << 20

def pcm(path):
    d = open(path, 'rb').read(); i = 12
    while i + 8 <= len(d):
        n = struct.unpack('<I', d[i + 4:i + 8])[0]
        if d[i:i + 4] == b'data': return d[i + 8:i + 8 + n]
        i += 8 + n + (n & 1)

def sound(wav):
    flac, back = wav[:-4] + '.flac', wav[:-4] + '.check.wav'
    subprocess.run(['afconvert', '-f', 'flac', '-d', 'flac', wav, flac], capture_output=True)
    subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16', flac, back], capture_output=True)
    ok = os.path.exists(back) and pcm(back) == pcm(wav)           # keep the .flac only when every sample matches
    if os.path.exists(back): os.remove(back)
    if ok: os.remove(wav)
    elif os.path.exists(flac): os.remove(flac)
    return ok

wavs = [os.path.join(d, f) for d, _, fs in os.walk(APP) for f in fs if f.endswith('.wav')]
with ThreadPoolExecutor(4) as ex: done = list(ex.map(sound, wavs))
print(f'sounds: {sum(done)} to FLAC, {len(done) - sum(done)} left as WAV')

src = os.path.join(APP, 'WindowSeat', 'ws_light.bin')
if os.path.exists(src):
    raw = open(src, 'rb').read()
    with ThreadPoolExecutor(4) as ex: parts = list(ex.map(lambda i: lzma.compress(raw[i:i + PIECE], preset=6), range(0, len(raw), PIECE)))
    out = struct.pack('<3I', len(raw), PIECE, len(parts)) + b''.join(struct.pack('<I', len(p)) for p in parts) + b''.join(parts)
    assert b''.join(lzma.decompress(p) for p in parts) == raw
    open(src[:-4] + '.xzc', 'wb').write(out); os.remove(src)
    print(f'light: {len(raw)} to {len(out)} bytes')
