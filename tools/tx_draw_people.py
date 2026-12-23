"""Table X: the rooms and the people in the windows (pycairo). Units are points of each window; y up.
  python3 tools/tx_draw_people.py <out dir>"""
import cairo, math, sys, os, random
import numpy as np
from PIL import Image, ImageFilter
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
K = 5
SIZE = [(90, 108), (60, 88), (90, 108), (64, 92), (90, 108), (90, 60), (68, 50)]
GLOW = [(1, .60, .32), (1, .78, .42), (1, .60, .66), (.74, .62, 1), (1, .88, .50), (.55, .93, .82), (.90, .94, 1)]
random.seed(9)

class C:
    def __init__(s, w, h):
        s.s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w * K, h * K); s.c = cairo.Context(s.s); s.w, s.h = w, h
        s.c.scale(K, -K); s.c.translate(0, -h); s.c.set_line_cap(cairo.LINE_CAP_ROUND); s.c.set_line_join(cairo.LINE_JOIN_ROUND); s.ink()
    def ink(s, r=.055, g=.04, b=.06, a=1): s.c.set_source_rgba(r, g, b, a)
    def dot(s, x, y, rx, ry=None, rot=0):
        c = s.c; c.save(); c.translate(x, y); c.rotate(math.radians(rot)); c.scale(rx, ry or rx); c.arc(0, 0, 1, 0, 7); c.restore(); c.fill()
    def limb(s, pts):                                           # (x, y, half width) …: a tapered limb
        for (x0, y0, r0), (x1, y1, r1) in zip(pts, pts[1:]):
            n = 24
            for i in range(n + 1):
                t = i / n; s.c.arc(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r0 + (r1 - r0) * t, 0, 7); s.c.fill()
    def line(s, pts, w):
        s.c.set_line_width(w); s.c.move_to(*pts[0])
        for p in pts[1:]: s.c.line_to(*p)
        s.c.stroke()
    def blob(s, pts):                                           # closed smooth shape through the points
        n = len(pts); s.c.move_to(*pts[0])
        for i in range(n):
            a, b, c, d = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
            s.c.curve_to(b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, c[0], c[1])
        s.c.close_path(); s.c.fill()
    def rect(s, x, y, w, h): s.c.rectangle(x, y, w, h); s.c.fill()
    def img(s):
        a = np.ndarray((s.h * K, s.w * K, 4), np.uint8, s.s.get_data()).copy()[..., [2, 1, 0, 3]].astype(float)
        al = a[..., 3:] / 255; a[..., :3] = np.where(al > 0, a[..., :3] / np.maximum(al, 1e-3), 0)
        return Image.fromarray(a.clip(0, 255).astype(np.uint8), 'RGBA')

def finish(cv, i, name):
    """Rim light: the lamp behind them catches the edge of the figure."""
    im = cv.img(); a = np.asarray(im.split()[3]).astype(float) / 255
    A = Image.fromarray((a * 255).astype(np.uint8))
    soft = np.asarray(A.filter(ImageFilter.GaussianBlur(K * 1.15))).astype(float) / 255
    rim = np.clip((1 - soft) * 2.0, 0, 1) ** 1.6 * a
    base = np.asarray(im).astype(float)[..., :3] / 255
    g = np.array(GLOW[i]); yy = np.linspace(1, .55, a.shape[0])[:, None]
    rgb = base * 1.0 + rim[..., None] * g * .75 * yy[..., None] + a[..., None] * g * .035
    out = np.dstack([np.clip(rgb, 0, 1), a]); Image.fromarray((out * 255).astype(np.uint8), 'RGBA').save(f'{OUT}/{name}_{i}.png')

def who(i): cv = C(*SIZE[i]); return cv
# 0 Theo: curls and headphones, pots and pans on the counter
c = who(0)
c.blob([(27, 0), (24, 36), (25, 55), (33, 63), (45, 65), (57, 63), (64, 55), (64, 36), (62, 0)]); c.limb([(44, 62, 5), (44, 72, 4.6)])
c.dot(44, 80, 9.6, 11)
for k in range(17): t = math.pi * (k / 16 * 1.24 - .12); c.dot(44 + 10.5 * math.cos(t), 83 + 9.5 * math.sin(t), 4.1 + (k % 3) * .5)
c.line([(33, 80), (34, 88), (40, 95), (48, 95), (54, 88), (55, 80)], 2); c.dot(33.4, 79, 3, 4.6); c.dot(54.6, 79, 3, 4.6)
c.limb([(29, 56, 5.4), (17, 47, 4.4), (22, 38, 3.2)]); c.line([(21, 38), (31, 33)], 2.2); c.dot(32, 32.6, 3, 2)
c.blob([(4, 0), (5, 26), (22, 27), (23, 0)]); c.rect(2, 25, 24, 2.5)                    # stock pot
c.rect(30, 0, 24, 22); c.rect(28, 21, 28, 2.4); c.line([(55, 21), (62, 24)], 2.4)     # saucepan
c.line([(76, 0), (76, 36)], 2); c.dot(76, 37, 13, 2.2, 6); c.dot(76, 39.5, 2, 1.6)      # a lid on a broom handle
finish(c, 0, 'tx_who')
c = who(0); c.limb([(59, 56, 5.4), (69, 47, 4.2), (73, 58, 3.2)]); c.line([(73, 58), (78, 73)], 2.2); c.dot(79, 76, 2.8, 4, -18); finish(c, 0, 'tx_arm')
# 1 Mr. Okafor: a big man in a flat cap, arms round the double bass
c = who(1)
c.blob([(26, 0), (23, 28), (24, 46), (31, 54), (42, 55), (52, 52), (57, 42), (57, 0)]); c.limb([(40, 52, 5), (39, 60, 4.6)]); c.dot(39, 66, 7.6, 9)
c.blob([(29, 69), (30, 75), (38, 78.5), (47, 76), (48.5, 70), (42, 71.5), (33, 70.5)]); c.blob([(24.5, 68), (29, 71.5), (35, 71), (33, 68.6)])   # cap
c.limb([(35, 58.5, 2.4), (41, 58.5, 2.4)])                                                # beard
c.ink(.12, .06, .03)
c.blob([(19, 0), (6, 6), (5, 18), (11, 25), (8, 33), (11, 41), (19, 44), (27, 41), (30, 33), (27, 25), (33, 18), (32, 6)])
c.line([(19, 42), (20.5, 78)], 3.2); c.blob([(18, 77), (18, 84), (21, 87), (24, 84), (22.6, 77)])
for y in (79, 82): c.line([(16, y), (25, y)], 1.4)
c.ink(.75, .55, .32, .55); c.line([(18.2, 12), (20, 77)], .35); c.line([(20.2, 12), (21, 77)], .35); c.rect(14.5, 16.5, 9, 1.1)
c.ink(); c.limb([(29, 48, 4.4), (17, 54, 3.6), (19, 64, 3)])
finish(c, 1, 'tx_who')
c = who(1); c.limb([(50, 47, 4.8), (51, 31, 4), (31, 26, 2.8)]); c.dot(28, 26, 3.4, 2.4); finish(c, 1, 'tx_arm')
# 2 Ines: at the piano in the lamplight, hair up
c = who(2)
c.blob([(14, 0), (13, 24), (17, 44), (21, 57), (29, 62), (37, 58), (39, 46), (36, 28), (40, 20), (54, 18), (55, 10), (54, 0)]); c.limb([(30, 58, 4), (32, 68, 3.6)]); c.dot(34, 76, 8.6, 9.6)
c.blob([(24, 74), (24, 83), (31, 88.5), (40, 86.5), (43.5, 80), (37, 81), (31, 76), (28, 70)]); c.dot(22, 85, 6.2); c.limb([(41.5, 74.5, 1.5), (43.4, 73.6, 1)])
c.rect(62, 0, 24, 55); c.rect(59, 54, 29, 3); c.rect(48, 30, 16, 4.5); c.line([(51, 0), (51, 30)], 2.4)
c.line([(60, 60), (64, 74)], 1.4); c.blob([(59, 58), (62, 75), (76, 77), (74, 58)])     # the music
c.line([(82, 57), (82, 66)], 2.4); c.ink(1, .85, .5); c.dot(82, 69.4, 1.3, 2.7); c.ink()
finish(c, 2, 'tx_who')
c = who(2); c.limb([(29, 55, 4.4), (35, 40, 3.5), (50, 38, 2.4)]); c.limb([(50, 38, 2.2), (55, 36.2, 1.4)]); finish(c, 2, 'tx_arm')
# 3 Vera: long hair, the cello between her knees
c = who(3)
c.blob([(10, 0), (13, 18), (18, 34), (19, 50), (24, 57), (32, 59), (41, 57), (46, 50), (46, 34), (52, 18), (55, 0)]); c.limb([(32, 56, 3.8), (32, 64, 3.4)]); c.dot(32, 71, 7.2, 8.6, 6)
c.blob([(23, 72), (25, 80), (32, 83), (39, 80), (41.5, 70), (43, 56), (40, 47), (37.6, 58), (38, 68), (33, 75), (27, 71), (26, 60), (22, 52), (21, 62)])
c.ink(.15, .065, .035); c.blob([(32, 3), (21, 7), (20, 17), (25, 23), (22, 30), (25, 37), (32, 39), (39, 37), (42, 30), (39, 23), (44, 17), (43, 7)]); c.line([(32, 38), (27, 68)], 2.6); c.blob([(25, 66), (24, 72), (26, 74), (28.6, 72), (28.6, 67)])
c.line([(32, 3), (32, 0)], 1.2); c.ink(.8, .62, .4, .6); c.line([(31.5, 10), (27, 67)], .35); c.line([(32.8, 10), (28, 67)], .35); c.rect(28.5, 15, 7, 1)
c.ink(); c.limb([(21, 51, 4), (14, 45, 3.2), (26, 56, 2.4)])
finish(c, 3, 'tx_who')
c = who(3); c.limb([(43, 52, 4.2), (54, 40, 3.4), (50, 29, 2.4)]); c.line([(54, 29.6), (9, 24.5)], 1.1); c.dot(50, 28, 2.4); finish(c, 3, 'tx_arm')
# 4 Lou: braces and a pork-pie hat, trumpet up
c = who(4)
c.blob([(18, 0), (17, 30), (19, 48), (25, 56), (35, 59), (45, 55), (50, 46), (50, 28), (49, 0)]); c.limb([(35, 56, 4.8), (37, 64, 4.4)]); c.dot(38, 72, 9, 10); c.limb([(46.5, 72, 2), (48.4, 70.6, 1.4)])
c.blob([(24, 79), (31, 82.5), (45, 82), (54, 78.5), (53, 76.6), (40, 79), (25, 77)]); c.blob([(29, 80), (30, 90), (38, 88.6), (46, 90), (47.5, 80)])
finish(c, 4, 'tx_who')
c = who(4); c.limb([(30, 50, 5), (45, 40, 4), (59, 62, 3)])
c.ink(.62, .40, .10); c.line([(49, 66.5), (76, 70)], 1.8); c.c.set_line_width(1.6); c.c.save(); c.c.translate(63, 65.5); c.c.rotate(.13); c.c.rectangle(-7, -3.2, 13, 6.4); c.c.restore(); c.c.stroke()
c.blob([(74, 69), (80, 71.5), (84, 77), (86.4, 77), (87.6, 64), (85.4, 63.6), (80, 68)])
for x in (60.5, 63.2, 66): c.line([(x, 63), (x - .5, 72)], 1.5)
c.ink(); c.limb([(57.5, 60, 2.8), (60, 66, 2.6)]); finish(c, 4, 'tx_arm')
# 5 Ada and Bo: two children who should be asleep, and the milk bottles
c = who(5)
c.blob([(12, 0), (13, 16), (18, 23), (26, 25), (34, 23), (38, 14), (38, 0)]); c.dot(26, 34, 9, 9.6); c.dot(15, 33, 3.4, 5.4, -25); c.dot(37, 33, 3.4, 5.4, 25); c.blob([(17, 36), (19, 43), (26, 46), (33, 43), (35, 36), (26, 40)])
c.blob([(56, 0), (56, 14), (61, 22), (69, 24), (77, 21), (81, 13), (81, 0)]); c.dot(69, 33, 9, 9.4)
for a, l in ((70, 13), (95, 14), (118, 12.5)): c.limb([(69, 35, 5), (69 + l * math.cos(math.radians(a)), 34 + l * math.sin(math.radians(a)), .8)])
c.dot(77.6, 33, 2, 2.6)
for k, (x, f) in enumerate(((7, .5), (22, .75), (37, .35), (48, .6), (58, .85))):
    c.ink(.14, .30, .28, .85); c.blob([(x - 4.4, 0), (x - 4.4, 12), (x - 1.8, 16), (x - 1.8, 21), (x + 1.8, 21), (x + 1.8, 16), (x + 4.4, 12), (x + 4.4, 0)])
    c.ink(.92, .96, .90, .75); c.rect(x - 3.6, 0, 7.2, 12 * f)
c.ink(); finish(c, 5, 'tx_who')
c = who(5); c.limb([(60, 19, 3.8), (54, 27, 3), (47, 31, 2.4)]); c.line([(47, 31), (40, 35)], 1.4); c.dot(39, 35.6, 1.7, 2.6, 60); finish(c, 5, 'tx_arm')
# 6 Mr. Gale: nightcap, moustache, violin
c = who(6)
c.blob([(22, 0), (22, 13), (27, 20), (36, 23), (46, 21), (53, 14), (54, 0)]); c.dot(36, 31, 7.6, 8.8, -6); c.limb([(28.6, 31, 1.6), (26.4, 29.6, 1.8)])
c.blob([(27.5, 34), (31, 42), (39, 45.5), (49, 42), (56, 33), (57, 27), (53.6, 31), (47, 36), (44, 34), (36, 37)]); c.dot(56.6, 25, 2.9)
c.line([(27, 35), (44, 35.6)], 2.6); c.ink(.86, .86, .84, .9); c.limb([(31, 27.6, 1.4), (26, 25.8, .7)]); c.limb([(31, 27.6, 1.4), (36, 26, .7)]); c.ink()
c.ink(.17, .07, .03); c.blob([(33, 22), (30, 26.6), (24.6, 25.4), (21, 27.4), (15.4, 25.4), (14.4, 20.6), (19, 17.6), (23.6, 18.4), (28.4, 16.8), (32.6, 18.6)]); c.line([(16, 22), (3, 20)], 1.8); c.blob([(4, 18.4), (1, 19), (1, 21), (4, 21.4)])
c.ink(); c.limb([(25, 14, 3.4), (12, 9, 2.8), (7, 18, 2)])
finish(c, 6, 'tx_who')
c = who(6); c.limb([(48, 17, 3.8), (52, 28, 3), (38, 31, 2.2)]); c.line([(40, 31.5), (9, 24.5)], .9); finish(c, 6, 'tx_arm')

# --- rooms
def room(i, dress):
    w, h = SIZE[i]; g = np.array(GLOW[i]); H, W = h * K, w * K
    yy, xx = np.mgrid[0:H, 0:W]; x = xx / K; y = h - yy / K
    lx, ly = LAMP[i]; d = np.hypot((x - lx), (y - ly) * .9) / max(w, h)
    lum = .34 + .80 * np.exp(-(d / .42) ** 2)
    stripe = 1 + .05 * np.sign(np.sin(x * 2 * math.pi / 7)) * (i in (1, 2, 4, 6)) + .035 * np.sign(np.sin(x * 2 * math.pi / 8) * np.sin(y * 2 * math.pi / 8)) * (i in (0, 3))
    warm = np.dstack([np.clip(lum * stripe * q, 0, 1) for q in (g * .92 + .05)])
    im = Image.fromarray((warm * 255).astype(np.uint8)).convert('RGBA')
    cv = C(w, h); dress(cv); d_ = cv.img().filter(ImageFilter.GaussianBlur(K * .55)); im = Image.alpha_composite(im, d_)
    gl = np.exp(-(np.hypot(x - lx, y - ly) / 9) ** 2)[..., None]; a = np.asarray(im).astype(float)[..., :3]
    a = a + (255 - a) * gl * .9
    v = 1 - .32 * (np.abs(x / w - .5) * 2) ** 4; a *= v[..., None]
    Image.fromarray(a.clip(0, 255).astype(np.uint8)).save(f'{OUT}/tx_room_{i}.png')
LAMP = [(70, 92), (13, 72), (74, 84), (52, 78), (14, 84), (45, 52), (12, 40)]
def tone(cv, i, k=.30, a=.75): g = GLOW[i]; cv.ink(g[0] * k, g[1] * k * .8, g[2] * k * .8, a)
def r0(c):
    tone(c, 0); c.rect(4, 74, 26, 2)
    for x, r in ((9, 4), (18, 3.2), (26, 2.6)): c.rect(x - r, 76, 2 * r, 2 * r); c.rect(x + r, 76 + r, 3, 1)
    for x in (8, 15, 22): c.line([(x, 73), (x, 66)], .8); c.dot(x, 63, 2.4, 3)
    c.line([(70, 108), (70, 96)], .8); c.rect(0, 28, 90, 2.4)
def frame(c, x, y, w, h): c.rect(x, y, w, h)
def r1(c):
    tone(c, 1); frame(c, 26, 60, 9, 12); c.rect(6, 40, 14, 2); c.line([(13, 42), (13, 68)], 1); c.blob([(7, 68), (10, 77), (16, 77), (19, 68)]); c.rect(44, 0, 16, 40)
    for y in (8, 18, 28): c.ink(1, .8, .45, .4); c.rect(46, y, 12, .8)
def r2(c):
    tone(c, 2); frame(c, 8, 70, 13, 16); frame(c, 25, 82, 9, 9); c.line([(74, 60), (74, 80)], 1.2); c.blob([(64, 80), (68, 91), (80, 91), (84, 80)]); c.rect(0, 0, 90, 10)
def r3(c):
    tone(c, 3); c.rect(2, 0, 12, 56)
    for y in range(6, 56, 10):
        for k in range(5): c.ink(*[q * (.30 + .12 * ((k * 7 + y) % 3)) for q in GLOW[3]], .9); c.rect(3 + k * 2.1, y, 1.7, 6 + (k * 3 + y) % 3)
    tone(c, 3); c.line([(52, 0), (52, 74)], 1.2); c.blob([(45, 74), (48, 84), (56, 84), (59, 74)]); frame(c, 22, 66, 9, 13)
def r4(c):
    tone(c, 4); c.line([(14, 0), (14, 80)], 1.3); c.blob([(5, 80), (9, 91), (19, 91), (23, 80)]); frame(c, 56, 78, 24, 17); c.rect(58, 0, 30, 24); c.dot(73, 32, 9); c.line([(73, 32), (80, 40)], 2)   # gramophone
def r5(c):
    tone(c, 5); c.blob([(0, 60), (0, 34), (18, 60)]); c.blob([(90, 60), (90, 34), (72, 60)])
    for x, y in ((30, 52), (38, 47), (55, 49), (63, 54)): c.line([(x, 60), (x, y)], .4); c.dot(x, y, 2)
def r6(c):
    tone(c, 6); frame(c, 22, 32, 9, 11); c.rect(56, 0, 12, 34); c.line([(12, 0), (12, 36)], 1); c.blob([(6, 36), (8, 43), (16, 43), (18, 36)])
for i, f in enumerate((r0, r1, r2, r3, r4, r5, r6)): room(i, f)

# the cat: body with its head, and a tail on its own joint (box 60 x 56, joint at 44, 6)
def finish_cat(cv, name):
    global GLOW
    finish(cv, 4, name); os.replace(f'{OUT}/{name}_4.png', f'{OUT}/{name}.png')
SIZE.append((60, 56))
c = C(60, 56); c.blob([(14, 1), (11, 10), (14, 24), (20, 33), (29, 34), (37, 27), (43, 14), (44, 4), (40, 1)]); c.dot(21, 38, 8.6, 7.6); c.blob([(13.6, 40), (12.6, 51), (19, 45)]); c.blob([(22, 45.4), (28.4, 51), (28.6, 40)]); c.limb([(17, 14, 3), (15, 2, 2.6)]); c.limb([(23, 13, 3), (23, 2, 2.6)])
finish_cat(c, 'tx_cat')
c = C(60, 56); c.limb([(42, 4, 2.8), (50, 4, 2.6), (55, 9, 2.4), (55, 17, 2.2), (51, 22, 2)]); finish_cat(c, 'tx_cat_tail')
if '--sheet' in sys.argv:
    W = Image.new('RGB', (sum((s[0] * K + 10) for s in SIZE[:7]), 560), (20, 20, 30)); x = 0
    for i in range(7):
        im = Image.open(f'{OUT}/tx_room_{i}.png').convert('RGBA')
        for n in ('who', 'arm'): im = Image.alpha_composite(im, Image.open(f'{OUT}/tx_{n}_{i}.png'))
        W.paste(im, (x, 0)); x += im.width + 10
    q = Image.new('RGBA', (300, 280), (110, 105, 100, 255))
    for n in ('tx_cat_tail', 'tx_cat'): q = Image.alpha_composite(q, Image.open(f'{OUT}/{n}.png'))
    W.paste(q, (W.width - 350, 270)); W.save(f'{OUT}/sheet.png')
