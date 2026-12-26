"""Kaiju Protocol: Claude Cut (Table 13) G1 v1: the upper playfield painting (the floor under the clear coat), the
continuation of kc_floor_lower.py's harbour city at night, seen from above:
  - the city grid at 12 degrees carries on from the lower table (roofs, rooftop lights, sodium street lights, traffic);
  - the PLAZA under the skyline: pale paving between the nose posts and the tower row, amber guide chevrons to the
    towers, a civil-defence roundel; the three towers' footings;
  - the Kaiju's lair behind the towers: dark churned ground cracked open with glowing cyan fissures that run up the
    three channels to the jaw, red hazard chevrons in each channel;
  - both orbit lanes as elevated highways (dark asphalt, dashed amber centre line, edge lights);
  - under the arch: the D-E-F lanes with their letters, and the pops' reactor rings (concentric cyan);
  - cut-outs (dark holes) exactly where KcInserts puts the tower HP lamps.
Original art; no film or franchise designs. Covers UPPER_RECT at 3 px/pt (the same as the lower bake).
Usage: python3 kc_floor_upper.py out.png [font.ttf]"""
import math, sys, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import kc_layout as L
import kc_upper as U

UPPER_RECT = (-40.0, 740.0, 680.0, 600.0)          # x0, y0, w, h: must match kc_bake_upper.py and KcTableScene
PX = 3
X0, Y0, RW, RH = UPPER_RECT
WPX, HPX = int(RW * PX), int(RH * PX)
rng = random.Random(1313)
OUT = sys.argv[1]
FONT = sys.argv[2] if len(sys.argv) > 2 else None
INSERT_HOLE_R = 102 / 6 * 0.8 / 2 + 0.6            # KcInserts: round sprite 102 px at 6 px/pt, hpScale 0.8 (+ a lip)


def P(x, y):
    return ((x - X0) * PX, (Y0 + RH - y) * PX)


def font(size_pt):
    try:
        return ImageFont.truetype(FONT, int(size_pt * PX)) if FONT else ImageFont.load_default()
    except OSError:
        return ImageFont.load_default()


yy, xx = np.mgrid[0:HPX, 0:WPX].astype(np.float32)
WX = X0 + xx / PX
WY = Y0 + RH - yy / PX


def noise(scale, seed):
    g = np.random.default_rng(seed)
    out = np.zeros((HPX, WPX), np.float32)
    amp = 1.0; tot = 0.0
    for o in range(4):
        s = scale / 2 ** o
        n = g.random((int(HPX / (s * PX)) + 3, int(WPX / (s * PX)) + 3)).astype(np.float32)
        im = Image.fromarray((n * 255).astype(np.uint8)).resize((WPX, HPX), Image.BICUBIC)
        out += np.asarray(im, np.float32) / 255 * amp; tot += amp; amp *= 0.5
    return out / tot


# ---------------------------------------------------------------- 1. the city at night (as on the lower table)
base = np.zeros((HPX, WPX, 3), np.float32)
base[:] = (0.035, 0.038, 0.05)
img = Image.fromarray((base * 255).astype(np.uint8))
d = ImageDraw.Draw(img, 'RGBA')
ANG = math.radians(12)
ca, sa = math.cos(ANG), math.sin(ANG)


def rot(u, v):                                       # grid coords -> world (rotated 12 degrees about the centre)
    return (L.CX + u * ca - v * sa, 1000 + u * sa + v * ca)


BLOCK, STREET = 30.0, 7.0
for i in range(-16, 17):
    for j in range(-14, 14):
        u0, v0 = i * (BLOCK + STREET), j * (BLOCK + STREET)
        # a block cut into 1-4 buildings
        cuts = rng.choice([1, 2, 2, 3, 4])
        for k in range(cuts):
            a = u0 + BLOCK * k / cuts + 1.2; b = u0 + BLOCK * (k + 1) / cuts - 1.2
            h = rng.random()
            if rng.random() < 0.07:                  # a park: dark green, a few lamps
                col = (8, 18, 12, 255)
            else:
                g = int(12 + h * 20)
                col = (g, g + 1, g + 5, 255)
            d.polygon([P(*rot(a, v0)), P(*rot(b, v0)), P(*rot(b, v0 + BLOCK)), P(*rot(a, v0 + BLOCK))], fill=col)
            # parapet (lighter rim) and a few lit windows / rooftop units
            d.line([P(*rot(a, v0 + BLOCK)), P(*rot(b, v0 + BLOCK))], fill=(60, 62, 74, 110), width=1)
            for _ in range(rng.randint(2, 7)):
                x, y = rot(rng.uniform(a, b), rng.uniform(v0, v0 + BLOCK))
                c = rng.choice([(255, 214, 140), (255, 240, 210), (160, 210, 255)])
                r = rng.uniform(0.3, 0.6) * PX
                px, py = P(x, y)
                d.ellipse([px - r, py - r, px + r, py + r], fill=(*c, 230))
            if rng.random() < 0.05:                  # aircraft-warning red
                x, y = rot((a + b) / 2, v0 + BLOCK / 2); px, py = P(x, y)
                d.ellipse([px - 2, py - 2, px + 2, py + 2], fill=(255, 40, 30, 255))
        # sodium street lights along the street below the block
        for t in np.arange(0, BLOCK + STREET, 11.0):
            x, y = rot(u0 + t, v0 - STREET / 2); px, py = P(x, y)
            d.ellipse([px - 1.6, py - 1.6, px + 1.6, py + 1.6], fill=(255, 170, 70, 210))
        # traffic streaks
        if rng.random() < 0.35:
            t0 = rng.uniform(0, BLOCK)
            col = (255, 250, 235, 150) if rng.random() < 0.5 else (255, 60, 40, 150)
            d.line([P(*rot(u0 + t0, v0 - STREET * 0.3)), P(*rot(u0 + t0 + 14, v0 - STREET * 0.3))], fill=col, width=2)

# street glow: blur a copy of the lights and add it back
glow = img.filter(ImageFilter.GaussianBlur(6 * PX / 3))
arr = np.asarray(img, np.float32) / 255 + np.asarray(glow, np.float32) / 255 * 0.55
arr *= (0.85 + 0.3 * noise(120, 5))[..., None]
img = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(img, 'RGBA')


def poly(pts, fill, width=0, outline=None):
    d.polygon([P(*p) for p in pts], fill=fill, outline=outline, width=width)


def line(pts, fill, w):
    d.line([P(*p) for p in pts], fill=fill, width=int(w * PX), joint='curve')


def disc(c, r, fill, outline=None, width=0):
    x, y = P(*c)
    d.ellipse([x - r * PX, y - r * PX, x + r * PX, y + r * PX], fill=fill, outline=outline, width=int(width * PX))


# ---------------------------------------------------------------- 2. the orbit lanes: elevated highways
M = L.M
for s, f in (("L", lambda p: p), ("R", M)):
    lane = [f((L.WALL_L, U.ORBIT_MOUTH_Y - 30)), f((U.ORBIT_IN_X, U.ORBIT_MOUTH_Y - 30)),
            f((U.ORBIT_IN_X, U.ORBIT_WALL_TOP_Y)), f((U.ORBIT_IN_X, L.ARCH_START + 40)), f((L.WALL_L, L.ARCH_START + 40))]
    poly(lane, (22, 23, 28, 255))
    cx = (L.WALL_L + U.ORBIT_IN_X) / 2
    for y in np.arange(U.ORBIT_MOUTH_Y - 20, L.ARCH_START + 30, 22):
        line([f((cx, y)), f((cx, y + 11))], (255, 176, 60, 200), 1.4)
    for y in np.arange(U.ORBIT_MOUTH_Y - 20, L.ARCH_START + 30, 16):
        disc(f((L.WALL_L + 5, y)), 1.0, (120, 200, 255, 220))
        disc(f((U.ORBIT_IN_X - 5, y)), 1.0, (120, 200, 255, 220))
# the shooter lane: plain steel-grey under the arch (as the lower bake)
poly([(L.SHOOT_IN, Y0), (L.SHOOT_OUT, Y0), (L.SHOOT_OUT, L.ARCH_START), (L.SHOOT_IN, L.ARCH_START)], (30, 31, 36, 255))

# ---------------------------------------------------------------- 3. the plaza under the skyline
plaza = [U.NOSE_POST, (U.PLAZA_X0, U.TOWER_Y0), (M((U.PLAZA_X0, U.TOWER_Y0))), M(U.NOSE_POST),
         M((U.NOSE_POST[0], U.NOSE_POST[1])), (U.NOSE_POST[0], U.NOSE_POST[1])]
poly(plaza, (52, 50, 48, 255))
# paving: a fine grid of slabs, slightly varied
for gx in np.arange(170, 400, 9):
    line([(gx, U.NOSE_POST[1]), (gx, U.TOWER_Y0)], (36, 35, 34, 170), 0.5)
for gy in np.arange(U.NOSE_POST[1], U.TOWER_Y0, 9):
    line([(160, gy), (410, gy)], (36, 35, 34, 170), 0.5)
# amber guide chevrons up the plaza toward the towers
for k, y in enumerate(np.arange(862, 892, 14)):
    a = 150 + k * 40
    line([(L.CX - 14, y), (L.CX, y + 8), (L.CX + 14, y)], (255, 170, 40, min(255, a)), 2.2)
# a civil-defence roundel in the plaza (original): a ring, a triangle, "CD"
disc((L.CX, 830), 22, None, outline=(255, 196, 70, 220), width=1.6)
disc((L.CX, 830), 17, (40, 40, 44, 230))
tri = [(L.CX, 844), (L.CX - 13, 821), (L.CX + 13, 821)]
poly(tri, (255, 196, 70, 230))
fnt = font(9)
tx, ty = P(L.CX, 828)
d.text((tx, ty), "CD", fill=(30, 30, 34, 255), font=fnt, anchor='mm')
# the towers' footings: dark concrete pads with a lit edge
for n, (x0, y0, x1, y1) in U.TOWERS.items():
    poly([(x0 - 4, y0 - 6), (x1 + 4, y0 - 6), (x1 + 4, y1 + 4), (x0 - 4, y1 + 4)], (34, 34, 38, 255))
    line([(x0 - 4, y0 - 6), (x1 + 4, y0 - 6)], (255, 190, 90, 200), 1.0)

# ---------------------------------------------------------------- 4. the lair behind the towers
lair = [(U.PLAZA_X0, U.TOWER_Y1), (U.PLAZA_X0, U.CHAMBER_SIDE_TOP_Y), U.ROOF_PEAK,
        M((U.PLAZA_X0, U.CHAMBER_SIDE_TOP_Y)), M((U.PLAZA_X0, U.TOWER_Y1))]
poly(lair, (16, 14, 18, 255))
lmask = Image.new('L', (WPX, HPX), 0)
ImageDraw.Draw(lmask).polygon([P(*p) for p in lair], fill=255)
# fissures: from each channel's slot up to the jaw, jagged, glowing cyan
fiss = Image.new('RGBA', (WPX, HPX), (0, 0, 0, 0))
fd = ImageDraw.Draw(fiss)
for x0 in (214.0, 284.0, 354.0):
    pts = [(x0, U.TOWER_Y1 + 2)]
    x, y = x0, U.TOWER_Y1 + 2
    while y < U.KAIJU[1] - 20:
        y += rng.uniform(6, 11)
        x += (U.KAIJU[0] - x) * 0.18 + rng.uniform(-4, 4)
        pts.append((x, y))
    fd.line([P(*p) for p in pts], fill=(90, 255, 255, 255), width=int(1.6 * PX))
    for p in pts[1:-1:2]:                           # side cracks
        q = (p[0] + rng.uniform(-12, 12), p[1] + rng.uniform(-3, 8))
        fd.line([P(*p), P(*q)], fill=(60, 220, 255, 200), width=int(0.8 * PX))
fglow = fiss.filter(ImageFilter.GaussianBlur(4 * PX))
img = Image.alpha_composite(img.convert('RGBA'), Image.composite(fglow, Image.new('RGBA', fglow.size), lmask))
img = Image.alpha_composite(img, Image.composite(fiss, Image.new('RGBA', fiss.size), lmask))
d = ImageDraw.Draw(img, 'RGBA')
# red hazard chevrons in each channel, pointing at the jaw
for x0 in (214.0, 284.0, 354.0):
    for k in range(2):
        y = U.TOWER_Y1 + 10 + k * 12
        dx = (U.KAIJU[0] - x0) * 0.12 * (k + 1)
        line([(x0 + dx - 8, y), (x0 + dx, y + 6), (x0 + dx + 8, y)], (255, 50, 40, 210), 1.6)
# a red glow ring under the jaw (the Kaiju's maw lights it from inside)
for r, a in ((34, 40), (30, 70), (27, 110)):
    disc(U.KAIJU, r, None, outline=(255, 40, 30, a), width=1.2)

# ---------------------------------------------------------------- 5. under the arch: D-E-F lanes and the reactor
for i, (x, y) in enumerate(U.TOP_LANE_ROLLOVERS if hasattr(U, 'TOP_LANE_ROLLOVERS') else
                           [((U.TOP_LANE_POSTS_X[k] + U.TOP_LANE_POSTS_X[k + 1]) / 2, 1204.0) for k in range(3)]):
    poly([(x - 18, U.TOP_LANE_Y0 - 14), (x + 18, U.TOP_LANE_Y0 - 14), (x + 18, U.TOP_LANE_Y1 + 10),
          (x - 18, U.TOP_LANE_Y1 + 10)], (20, 22, 30, 255))
    # (the letters are the game's own labels above the lanes; the floor only darkens the lane)
for b in U.BUMPERS:                                # the pops' reactor rings
    for r, a in ((36, 70), (31, 110), (27, 160)):
        disc(b, r, None, outline=(80, 230, 255, a), width=1.0)
disc((L.CX, 1100), 64, None, outline=(80, 230, 255, 60), width=2.0)

# ---------------------------------------------------------------- 6. insert cut-outs (tower HP lamps)
for n, lamps in U.TOWER_HP_LAMPS.items():
    for c in lamps:
        disc(c, INSERT_HOLE_R + 0.8, (120, 118, 112, 255))         # the chrome-ish trim ring
        disc(c, INSERT_HOLE_R, (6, 5, 6, 255))                     # the hole the lamp sits in

# outside the playfield (cabinet / beyond the arch) stays dark; the bake draws the cabinet over it
img.convert('RGB').save(OUT)
print('saved', OUT, img.size)
