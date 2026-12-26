"""Kaiju Protocol: Claude Cut (Table 13) G1 v6: the table's placards printed into the playfield art (no floating labels):
EVAC, MECHA, POWER GRID, RAILGUN, APEX and the D/E/F lane letters, in Orbitron, as ink under the clear coat (a soft
dark key line, the colour, a faint highlight from the coat). Floor prints sit at z 0, so they need no lean.

  kc_lower  world (-40, -75)–(640, 800) at 3 px/pt (RGBA; its top 40 pt fade into the upper art)
  kc_upper  world (-40, 740)–(640, 1340) at 3 px/pt (RGB)
Usage: python3 kc_placards.py lower_base.png upper_base.png lower_out.png upper_out.png Orbitron.ttf"""
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

lo_in, up_in, lo_out, up_out, FONT = sys.argv[1:6]
PX = 3
PLACARDS = [   # text, world centre, size (pt), colour, angle (deg)
    ('EVAC', (104, 832), 9, (255, 110, 175), 0),
    ('MECHA', (452, 812), 9, (255, 180, 72), -14),
    ('POWER GRID', (470, 640), 8, (92, 242, 230), 90),
    ('RAILGUN', (60, 578), 8, (226, 166, 255), 0),
    ('APEX', (284, 857), 7, (255, 140, 60), 0),
    ('D', (244, 1206), 12, (255, 212, 76), 0),
    ('E', (300, 1206), 12, (255, 212, 76), 0),
    ('F', (356, 1206), 12, (255, 212, 76), 0),
]


def stamp(base, rect_y_top, text, c, size, col, ang):
    """Print text centred at world c on an image whose top edge is world y rect_y_top, x origin −40."""
    f = ImageFont.truetype(FONT, int(size * PX * 1.25))
    w, h = int(size * PX * len(text) * 1.2 + 40), int(size * PX * 2.4)
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.text((w / 2, h / 2), text, font=f, fill=(*col, 235), anchor='mm')
    key = layer.split()[3].filter(ImageFilter.GaussianBlur(PX * 0.9))
    shadow = Image.new('RGBA', layer.size, (0, 0, 0, 0)); shadow.putalpha(key.point(lambda a: int(a * 0.8)))
    hi = Image.new('RGBA', layer.size, (0, 0, 0, 0))
    ImageDraw.Draw(hi).text((w / 2 - 1, h / 2 - 1), text, font=f, fill=(255, 255, 255, 60), anchor='mm')
    out = Image.new('RGBA', layer.size, (0, 0, 0, 0))
    out.alpha_composite(shadow); out.alpha_composite(layer); out.alpha_composite(hi)
    if ang: out = out.rotate(ang, expand=True, resample=Image.BICUBIC)
    px, py = (c[0] + 40) * PX, (rect_y_top - c[1]) * PX
    if -out.width < px < base.width + out.width and -out.height < py < base.height + out.height:
        base.alpha_composite(out, (int(px - out.width / 2), int(py - out.height / 2)))


K = 0.404
SLING_L = [(132.0, 445.0), (132.0, 300.0), (192.14, 278.11)]     # top, corner, tip (KcLayout.slingLeft)


def sling_art(base, tri):
    """The slingshots' smoky plastics get printed art (G1 v6): a dark harbour skyline with lit windows rising from the
    corner, a cyan glow behind it and an amber hazard stripe along the kicking face. Printed on the plastic's top
    (z 23 in the lower bake), so shifted up by 23·K, and clipped to the plastic's outline less a margin."""
    import random
    rng = random.Random(int(tri[0][0]))
    z = 23 * K
    cx = sum(p[0] for p in tri) / 3; cy = sum(p[1] for p in tri) / 3
    shrink = [(cx + (x - cx) * 0.86, cy + (y - cy) * 0.86 + z) for x, y in tri]
    P = lambda x, y: ((x + 40) * PX, (800 - y) * PX)
    xs = [P(*q)[0] for q in shrink]; ys = [P(*q)[1] for q in shrink]
    x0, y0, x1, y1 = int(min(xs)) - 2, int(min(ys)) - 2, int(max(xs)) + 3, int(max(ys)) + 3
    w, h = x1 - x0, y1 - y0
    art = Image.new('RGBA', (w, h), (0, 0, 0, 0)); d = ImageDraw.Draw(art)
    for k in range(h):                                     # the cyan glow, strongest low down
        a = int(110 * (k / h) ** 1.6)
        d.line([(0, k), (w, k)], fill=(40, 200, 230, a))
    x = 0
    while x < w:                                           # the skyline
        bw = rng.randint(int(4 * PX), int(9 * PX)); bh = rng.randint(int(h * 0.25), int(h * 0.75))
        d.rectangle([x, h - bh, x + bw, h], fill=(8, 10, 16, 235))
        for wy in range(h - bh + 6, h - 4, 7):
            for wx in range(x + 3, x + bw - 3, 6):
                if rng.random() < 0.3: d.rectangle([wx, wy, wx + 2, wy + 2], fill=(255, 200, 110, 230))
        x += bw + rng.randint(1, 4)
    (tx, ty), (px, py) = P(*shrink[0]), P(*shrink[2])     # the hazard stripe along the face (top → tip)
    seg = [(tx - x0, ty - y0), (px - x0, py - y0)]
    d.line(seg, fill=(255, 160, 50, 230), width=int(2.2 * PX))
    mask = Image.new('L', (w, h), 0)
    ImageDraw.Draw(mask).polygon([(qx - x0, qy - y0) for qx, qy in zip(xs, ys)], fill=200)
    art.putalpha(Image.fromarray(__import__('numpy').minimum(__import__('numpy').asarray(art.split()[3]), __import__('numpy').asarray(mask))))
    base.alpha_composite(art, (x0, y0))


lo = Image.open(lo_in).convert('RGBA')
sling_art(lo, SLING_L)
sling_art(lo, [(568 - x, y) for x, y in SLING_L])
up = Image.open(up_in).convert('RGBA')
for text, c, size, col, ang in PLACARDS:
    if c[1] < 760: stamp(lo, 800, text, c, size, col, ang)
    else: stamp(up, 1340, text, c, size, col, ang)
lo.save(lo_out, optimize=True)
up.convert('RGB').save(up_out, optimize=True)
print('placards printed')
