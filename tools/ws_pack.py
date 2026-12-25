"""Turns the rendered light layers into what the game loads: one ASTC picture per lamp and layer, cropped to where it does
anything, as cube roots so the dark parts keep their steps.   ws_pack.py <render dir> <ws_people.png> <out dir>
Files: A.exr, B.exr (whole canvas), and <region>_<k>.exr for the parts that move."""
import sys, os, json, zlib, glob, time
from concurrent.futures import ThreadPoolExecutor
import numpy as np, astc_encoder as ac
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ws_layout as L
from ws_mix import load, ground, lampmask
from ws_table_sets import lampsets
SRC, PEOPLE, OUT = sys.argv[1:4]; os.makedirs(OUT, exist_ok=True)
A, B = load(SRC + '/A.exr'), load(SRC + '/B.exr'); H, W = A['amb'].shape[:2]; print('canvas', W, H)
FAINT = .0022                                                     # less than this at full power is nothing
blob = bytearray(); tex = []; jobs = []
def astc(rgb, block, q=ac.ASTCENC_PRE_MEDIUM if hasattr(ac, 'ASTCENC_PRE_MEDIUM') else 60.):
    h, w = rgb.shape[:2]; im = np.concatenate([rgb, np.full((h, w, 1), 255, np.uint8)], -1)
    cfg = ac.ASTCConfig(ac.ASTCProfile.LDR, block, block, 1, q); ctx = ac.ASTCContext(cfg)
    return ctx.compress(ac.ASTCImage(ac.ASTCType.U8, w, h, 1, im.tobytes()), ac.ASTCSwizzle.from_str('RGBA'))
def put(name, layer, x, y, img, block=6, region=None, k=0, pad=True):
    """img: linear light. Cropped to what matters."""
    img = np.maximum(np.nan_to_num(img), 0); m = img.max(-1) > FAINT
    if region is None:
        if not m.any(): return
        ys, xs = np.where(m.any(1))[0], np.where(m.any(0))[0]; y0, y1, x0, x1 = max(0, ys[0] - 4), min(m.shape[0], ys[-1] + 5), max(0, xs[0] - 4), min(m.shape[1], xs[-1] + 5)
    else: y0, y1, x0, x1 = 0, m.shape[0], 0, m.shape[1]
    c = img[y0:y1, x0:x1]; s = float(min(9., max(np.percentile(c.max(-1), 99.97), .02)))
    u8 = (np.cbrt(np.clip(c / s, 0, 1)) * 255 + .5).astype(np.uint8)
    e = dict(n=name, l=layer, x=int(x + x0), y=int(y + y0), w=int(x1 - x0), h=int(y1 - y0), s=round(s, 5), b=block); 
    if region: e['r'] = region; e['k'] = k
    tex.append(e); jobs.append((e, u8))
GROUPS = [g for g in A if g not in ('alpha', 'depth', 'disp')]
SOFT = {'lt': 8, 'fl': 8, 'fr': 8, 'desk': 8, 'sign': 8, 'reel': 8}                 # no fine detail of their own: coarser blocks
X, Y = ground(H, W); sets = lampsets()
for g in GROUPS:
    if g[0] == 'L' and g[1:].isdigit(): continue
    put(g, 0, 0, 0, A[g][..., :3], SOFT.get(g, 6)); put(g, 1, 0, 0, B[g][..., :3], SOFT.get(g, 6))
for n in L.LAMPS:
    m = lampmask(X, Y, n)[..., None]; ys, xs = np.where(m[..., 0].any(1))[0], np.where(m[..., 0].any(0))[0]; sl = np.s_[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]
    put(n, 0, int(xs[0]), int(ys[0]), A[sets[n]][..., :3][sl] * m[sl]); put(n, 1, int(xs[0]), int(ys[0]), B[sets[n]][..., :3][sl] * m[sl])
# the parts that move
regions = {}
for r, ((u0, v0, u1, v1), n) in L.REGIONS.items():
    x0, y0, x1, y1 = max(0, int(W / 2 + u0 * H)), max(0, int(v0 * H)), min(W, int(W / 2 + u1 * H) + 1), min(H, int(v1 * H) + 1); have = False
    for k in range(1, n + 1):
        f = f'{SRC}/{r}_{k}.exr'
        if not os.path.exists(f): continue
        S = load(f); h, w = S['amb'].shape[:2]; have = True; x1, y1 = x0 + w, y0 + h
        px, py = X[y0:y1, x0:x1], Y[y0:y1, x0:x1]
        for g in GROUPS:
            if g[0] == 'L' and g[1:].isdigit(): continue
            if max(S[g][..., :3].max(), A[g][y0:y1, x0:x1, :3].max()) > .004: put(g, 0, x0, y0, S[g][..., :3], 6, r, k)
        for lamp in L.LAMPS:
            q = lampmask(px, py, lamp)[..., None]
            if q.any() and (S[sets[lamp]][..., :3] * q).max() > .004: put(lamp, 0, x0, y0, S[sets[lamp]][..., :3] * q, 6, r, k)
    if have: regions[r] = [x0, y0, x1 - x0, y1 - y0, n]
al = (np.clip(B['alpha'].reshape(H, W), 0, 1) * 255 + .5).astype(np.uint8); ys, xs = np.where((al > 0).any(1))[0], np.where((al > 0).any(0))[0]
e = dict(n='alpha', l=1, x=int(xs[0]), y=int(ys[0]), w=int(xs[-1] - xs[0] + 1), h=int(ys[-1] - ys[0] + 1), s=1., b=5); tex.append(e); jobs.append((e, np.repeat(al[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1, None], 3, -1)))
pp = np.asarray(Image.open(PEOPLE).convert('L')); e = dict(n='people', l=2, x=0, y=0, w=pp.shape[1], h=pp.shape[0], s=1., b=6); tex.append(e); jobs.append((e, np.repeat(pp[..., None], 3, -1)))
t = time.time()
with ThreadPoolExecutor(4) as ex: data = list(ex.map(lambda j: astc(j[1], j[0]['b']), jobs))
for (e, _), d in zip(jobs, data): e['o'] = len(blob); e['c'] = len(d); blob += d
def depth(D):
    q = np.clip((np.nan_to_num(D.reshape(H, W), posinf=1e6) * 100 - 800) / 1800 * 65535, 0, 65535).astype(np.uint16)
    c = zlib.compressobj(9, zlib.DEFLATED, -15); r = c.compress(q.astype('<u2').tobytes()) + c.flush(); o = len(blob); blob.extend(r); return dict(w=W, h=H, o=o, c=len(r))
man = dict(size=[W, H], regions=regions, depthA=depth(A['depth']), depthB=depth(B['depth']), tex=tex)
open(OUT + '/ws_light.bin', 'wb').write(blob); json.dump(man, open(OUT + '/ws_light.json', 'w'), separators=(',', ':'))
print('packed', len(tex), 'pictures', round(len(blob) / 1e6, 1), 'MB in', round(time.time() - t), 's')
by = {}
for e in tex: by[e['n'] + str(e['l'])] = by.get(e['n'] + str(e['l']), 0) + e['c']
print(sorted(((round(v / 1e6, 2), k) for k, v in by.items()), reverse=True)[:30])
