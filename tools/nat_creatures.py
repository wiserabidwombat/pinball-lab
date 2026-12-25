"""The Naturalist (Table 11): cuts the creature sheet (AI-generated with SpriteCook, gpt-image-2; 6 x 4 on white) into pictures:
nat_c_<id>  a paper cut-out with a cream edge, for the table;  nat_b_<id>  the drawing alone, for the journal's pages.
  python3 tools/nat_creatures.py <sheet.png> <out dir>"""
import sys, cv2, numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
IDS = '''lanternFrog mossbackTurtle glassNewt reedHeron rippleOtter hoardSquirrel compassHare mapMoth sundialSnail drumBee emberBat crystalBeetle
echoShrew glowGrub paleOlm kiteSwift fogOwl broodWren vaneCrane thistleFinch coinCarp stagOfHours geodeBear stormAlbatross'''.split()
im = cv2.imread(sys.argv[1]).astype(np.float32) / 255; out = sys.argv[2]; H, W = im.shape[:2]
dark = 1 - im.min(-1); solid = (dark > .06).astype(np.uint8); solid = cv2.morphologyEx(solid, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
flood = np.pad(1 - solid, 1, constant_values=1).astype(np.uint8); m = np.zeros((H + 4, W + 4), np.uint8); cv2.floodFill(flood, m, (0, 0), 2); inside = (flood[1:-1, 1:-1] != 2).astype(np.uint8)
n, lab, st, ce = cv2.connectedComponentsWithStats(cv2.dilate(inside, np.ones((13, 13), np.uint8)))
cell = {}
big = [i for i in range(1, n) if st[i, 4] > 40000]
for i in range(1, n):
    if st[i, 4] < 260: continue
    j = i if i in big else min(big, key=lambda b: np.hypot(max(st[b, 0] - ce[i, 0], 0, ce[i, 0] - st[b, 0] - st[b, 2]), max(st[b, 1] - ce[i, 1], 0, ce[i, 1] - st[b, 1] - st[b, 3])))
    c, r = int(ce[j, 0] // (W / 6)), int(ce[j, 1] // (H / 4)); cell.setdefault(r * 6 + c, []).append(i)
assert sorted(cell) == list(range(24)), sorted(cell)
def fit(a, size): k = size / max(a.shape[:2]); return cv2.resize(a, None, fx=k, fy=k, interpolation=cv2.INTER_AREA if k < 1 else cv2.INTER_CUBIC)
def save(rgb, a, name, colors):
    o = Image.fromarray((np.clip(np.dstack([rgb[..., ::-1], a]), 0, 1) * 255 + .5).astype(np.uint8), 'RGBA')
    (o.quantize(colors, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG) if colors else o).save(f'{out}/{name}.png')
for k, parts in cell.items():
    mk = np.isin(lab, parts) & (inside > 0); ys, xs = np.where(mk); p = 46
    y0, y1, x0, x1 = ys.min() - p, ys.max() + p, xs.min() - p, xs.max() + p
    pad = lambda a, v: np.pad(a[max(0, y0):y1, max(0, x0):x1], [(max(0, -y0), max(0, y1 - H)), (max(0, -x0), max(0, x1 - W))] + [(0, 0)] * (a.ndim - 2), constant_values=v)
    c, a = pad(im, 1), gaussian_filter(pad(mk.astype(np.float32), 0), 1.2)
    # the book's: ink and paint only, so the paper shows through the white parts a little
    e = cv2.erode(a, np.ones((3, 3))); b = np.clip(e * 1.05, 0, 1); save(fit(c, 700), np.clip(fit(b, 700), 0, 1), f'nat_b_{IDS[k]}', 0)
    ker = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (47, 47)); edge = cv2.dilate(cv2.morphologyEx(np.pad(a, 60), cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (61, 61))), ker)[60:-60, 60:-60]; edge = np.clip((gaussian_filter(edge, 5) - .42) * 6, 0, 1)
    ink_ = np.clip((edge - cv2.erode(edge, np.ones((7, 7)))) * 1.4, 0, 1)[..., None]; paper = np.array([.86, .955, .985]); s = c * e[..., None] + paper * (1 - e[..., None]); s = s * (1 - ink_ * .6) + np.array([.12, .20, .30]) * ink_ * .6
    save(fit(s, 460), fit(edge, 460), f'nat_c_{IDS[k]}', 0)
print('24 creatures')
