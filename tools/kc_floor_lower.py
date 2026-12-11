"""Kaiju Protocol: Claude Cut (Table 13) M2 v1: the lower playfield painting (the floor texture under the clear coat).
A harbour city at night seen from above: the bay along the bottom (the flippers and inlanes over the water) with a lit
seawall and piers, a monster's shape under the water with its glowing back plates breaking the surface, and the city
grid climbing the table (roofs, rooftop lights, sodium street lights, traffic). Black enamel aprons with the title.
Original art; no film or franchise designs. Output: the floor for kc_bake_lower.py, covering LOWER_RECT at 3 px/pt.
Usage: python3 kc_floor_lower.py out.png [font.ttf]"""
import math, sys, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import kc_layout as L

LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)          # x0, y0, w, h: the lower table up to y 800 (above both knees)
PX = 3
X0, Y0, RW, RH = LOWER_RECT
WPX, HPX = int(RW * PX), int(RH * PX)
rng = random.Random(13)
nrng = np.random.default_rng(13)


def P(x, y):
    return ((x - X0) * PX, (Y0 + RH - y) * PX)


def poly(draw, pts, fill):
    draw.polygon([P(*p) for p in pts], fill=fill)


# ---------------------------------------------------------------- coordinates for numpy fields
yy, xx = np.mgrid[0:HPX, 0:WPX].astype(np.float32)
WX = X0 + xx / PX
WY = Y0 + RH - yy / PX


def smooth_noise(scale, octaves=4, seed=0):
    """Value noise in world points (blurred random grids), 0..1."""
    out = np.zeros((HPX, WPX), np.float32)
    amp, tot = 1.0, 0.0
    g = np.random.default_rng(seed)
    for o in range(octaves):
        s = scale / (2 ** o)
        gw, gh = int(RW / s) + 3, int(RH / s) + 3
        grid = g.random((gh, gw)).astype(np.float32)
        im = Image.fromarray((grid * 255).astype(np.uint8)).resize((WPX, HPX), Image.BICUBIC)
        out += amp * np.asarray(im, np.float32) / 255
        tot += amp
        amp *= 0.5
    return out / tot


# ---------------------------------------------------------------- the shore line (y of the seawall at each x)
def shore_y(x):
    return 452 + 18 * math.sin((x - 40) / 90) + 8 * math.sin(x / 37 + 1.3)


shore = np.vectorize(shore_y)(WX[0]).astype(np.float32)           # per column
water = WY < shore[None, :]

img = np.zeros((HPX, WPX, 3), np.float32)

# ---------------------------------------------------------------- water: deep night harbour
n1 = smooth_noise(60, 4, 1)
n2 = smooth_noise(9, 3, 2)
depth = np.clip((shore[None, :] - WY) / 320, 0, 1)
base_w = np.stack([0.012 + 0.010 * (1 - depth), 0.030 + 0.025 * (1 - depth), 0.060 + 0.030 * (1 - depth)], -1)
ripple = (np.sin(WX * 0.35 + n1 * 9 + WY * 0.05) * 0.5 + 0.5) * (n2 * 0.8 + 0.2)
water_col = base_w * (0.75 + 0.5 * ripple[..., None])
img = np.where(water[..., None], water_col, img)

# ---------------------------------------------------------------- city: a grid at 12 degrees
ang = math.radians(12)
ca, sa = math.cos(ang), math.sin(ang)
BLOCK, ROAD, AVE = 56.0, 9.0, 16.0          # block pitch, street width, avenue width (every 3rd street)
land = ~water
ground = np.stack([np.full_like(WX, 0.028), np.full_like(WX, 0.030), np.full_like(WX, 0.040)], -1)
img = np.where(land[..., None], ground, img)

pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(pil)
lights = Image.new("RGB", (WPX, HPX), (0, 0, 0))
dl = ImageDraw.Draw(lights)


def rot(u, v):
    """City-grid coordinates (u along the streets, v across) -> world."""
    return (L.CX + u * ca - v * sa, 430 + u * sa + v * ca)


def on_land(x, y, margin=6):
    return y > shore_y(x) + margin and X0 < x < X0 + RW and Y0 < y < Y0 + RH


roof_palette = [(0.075, 0.080, 0.100), (0.090, 0.090, 0.105), (0.060, 0.070, 0.095), (0.105, 0.100, 0.110),
                (0.050, 0.060, 0.080), (0.120, 0.115, 0.120)]
for i in range(-9, 10):
    for j in range(-2, 12):
        road_u = AVE if i % 3 == 0 else ROAD
        road_v = AVE if j % 3 == 0 else ROAD
        u0, v0 = i * BLOCK + road_u / 2, j * BLOCK + road_v / 2
        u1, v1 = (i + 1) * BLOCK - ROAD / 2, (j + 1) * BLOCK - ROAD / 2
        corners = [rot(u0, v0), rot(u1, v0), rot(u1, v1), rot(u0, v1)]
        if not all(on_land(*c, margin=10) for c in corners):
            continue
        # a park now and then
        if rng.random() < 0.07:
            poly(d, corners, (12, 22, 16))
            for _ in range(18):
                a, b = rng.uniform(u0 + 3, u1 - 3), rng.uniform(v0 + 3, v1 - 3)
                x, y = rot(a, b)
                r = rng.uniform(2.0, 4.0) * PX
                cx, cy = P(x, y)
                d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(9, 18 + rng.randint(0, 9), 12))
            continue
        # buildings: split the block into 1-4 lots each way
        nu, nv = rng.randint(1, 3), rng.randint(1, 3)
        for a in range(nu):
            for b in range(nv):
                gu = (u1 - u0) / nu; gv = (v1 - v0) / nv
                bu0, bv0 = u0 + a * gu + 1.2, v0 + b * gv + 1.2
                bu1, bv1 = u0 + (a + 1) * gu - 1.2, v0 + (b + 1) * gv - 1.2
                c = rng.choice(roof_palette)
                k = rng.uniform(0.8, 1.25)
                col = tuple(int(255 * min(1, ch * k)) for ch in c)
                pts = [rot(bu0, bv0), rot(bu1, bv0), rot(bu1, bv1), rot(bu0, bv1)]
                poly(d, pts, col)
                # roof edge highlight (parapet) on the up-left sides, shade on the down-right
                d.line([P(*pts[3]), P(*pts[0]), P(*pts[1])], fill=tuple(min(255, int(v * 1.6) + 6) for v in col), width=2)
                d.line([P(*pts[1]), P(*pts[2]), P(*pts[3])], fill=tuple(int(v * 0.55) for v in col), width=2)
                # rooftop units and lights
                for _ in range(rng.randint(0, 3)):
                    ua, vb = rng.uniform(bu0 + 2, bu1 - 2), rng.uniform(bv0 + 2, bv1 - 2)
                    x, y = rot(ua, vb)
                    cx, cy = P(x, y)
                    s = rng.uniform(1.5, 3.2) * PX
                    d.rectangle([cx - s, cy - s, cx + s, cy + s], fill=tuple(int(v * 1.35) for v in col))
                if rng.random() < 0.55:
                    ua, vb = rng.uniform(bu0 + 1, bu1 - 1), rng.uniform(bv0 + 1, bv1 - 1)
                    cx, cy = P(*rot(ua, vb))
                    warm = rng.random() < 0.8
                    lc = (255, 196, 110) if warm else (170, 215, 255)
                    r = rng.uniform(0.5, 1.1) * PX
                    dl.ellipse([cx - r, cy - r, cx + r, cy + r], fill=lc)
                if rng.random() < 0.06:                         # aircraft warning light on a tall one
                    cx, cy = P(*rot((bu0 + bu1) / 2, (bv0 + bv1) / 2))
                    dl.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=(255, 40, 30))

# street lights along every street, traffic on the avenues
for i in range(-9, 11):
    for t in np.arange(-2 * BLOCK, 12 * BLOCK, 11.0):
        for side in (-1, 1):
            road_w = AVE if i % 3 == 0 else ROAD
            x, y = rot(i * BLOCK + side * (road_w / 2 - 1.5), t)
            if on_land(x, y, 4):
                cx, cy = P(x, y)
                dl.ellipse([cx - 1.6, cy - 1.6, cx + 1.6, cy + 1.6], fill=(255, 168, 70))
for j in range(-2, 13):
    for t in np.arange(-9 * BLOCK, 10 * BLOCK, 11.0):
        for side in (-1, 1):
            road_w = AVE if j % 3 == 0 else ROAD
            x, y = rot(t, j * BLOCK + side * (road_w / 2 - 1.5))
            if on_land(x, y, 4):
                cx, cy = P(x, y)
                dl.ellipse([cx - 1.6, cy - 1.6, cx + 1.6, cy + 1.6], fill=(255, 168, 70))
for i in range(-9, 11, 3):                       # head / tail light streaks on the avenues
    for _ in range(26):
        t = rng.uniform(-2 * BLOCK, 12 * BLOCK)
        lane = rng.choice((-1, 1))
        x0, y0 = rot(i * BLOCK + lane * 3.5, t)
        x1, y1 = rot(i * BLOCK + lane * 3.5, t + rng.uniform(6, 14))
        if on_land(x0, y0, 4) and on_land(x1, y1, 4):
            col = (255, 250, 235) if lane > 0 else (255, 50, 40)
            dl.line([P(x0, y0), P(x1, y1)], fill=col, width=2)

# ---------------------------------------------------------------- the seawall, the promenade lights, the piers
shore_pts = [(x, shore_y(x)) for x in np.arange(X0, X0 + RW + 1, 2.0)]
d.line([P(x, y) for x, y in shore_pts], fill=(70, 72, 80), width=int(3.2 * PX))
d.line([P(x, y + 3.5) for x, y in shore_pts], fill=(28, 30, 36), width=int(2.5 * PX))
for x, y in shore_pts[::4]:
    cx, cy = P(x, y + 2)
    dl.ellipse([cx - 2.2, cy - 2.2, cx + 2.2, cy + 2.2], fill=(255, 190, 100))
for px0 in (26, 524):                             # piers out into the bay, down the outlanes
    y_top = shore_y(px0 + 9)
    poly(d, [(px0, y_top), (px0 + 18, y_top), (px0 + 18, y_top - 120), (px0, y_top - 120)], (52, 46, 40))
    for k in range(0, 120, 9):
        cx, cy = P(px0 + 9, y_top - k)
        dl.ellipse([cx - 1.8, cy - 1.8, cx + 1.8, cy + 1.8], fill=(255, 200, 120))

pil_np = np.asarray(pil, np.float32) / 255

# ---------------------------------------------------------------- the monster under the bay
# A huge dark shape gliding toward the city: an elongated body under the flippers, faint, with a row of glowing back
# plates breaking the surface and ripple rings round them. Original design (back plates like cooling fins, cyan glow).
body_c = (L.CX + 6, 318.0)
bx = (WX - body_c[0]) / 150
by = (WY - body_c[1]) / 58
body = np.exp(-(bx ** 2 + by ** 2) ** 1.6 * 1.4) * water
pil_np *= (1 - 0.55 * body[..., None])
# its faint bioluminescent outline under the water (a ring where the body fades out)
rim = np.clip(body * (1 - body) * 4, 0, 1) ** 2
pil_np += rim[..., None] * np.array([0.0, 0.05, 0.07], np.float32)
plates = []
for k in range(7):
    t = -0.75 + k * 0.25
    x = body_c[0] + t * 120
    y = body_c[1] + 10 * math.sin(t * 2.2) + 8
    s = 1.0 - abs(t) * 0.55
    plates.append((x, y, s))
glow = Image.new("RGB", (WPX, HPX), (0, 0, 0))
dg = ImageDraw.Draw(glow)
for x, y, s in plates:
    cx, cy = P(x, y)
    w, h = 7 * s * PX, 15 * s * PX
    dg.polygon([(cx - w, cy + h * 0.3), (cx, cy - h), (cx + w, cy + h * 0.3), (cx, cy + h * 0.6)], fill=(60, 230, 255))
    for r in (14, 22, 31):                           # ripple rings
        rr = r * s * PX
        d2 = ImageDraw.Draw(pil)
dr = ImageDraw.Draw(lights)
for x, y, s in plates:
    cx, cy = P(x, y)
    for r, a in ((15, 70), (24, 45), (34, 25)):
        rr = r * s * PX
        dr.ellipse([cx - rr, cy - rr * 0.45, cx + rr, cy + rr * 0.45], outline=(a // 3, a, int(a * 1.1)), width=2)

# ---------------------------------------------------------------- reflections of the city lights in the water
refl = np.asarray(lights, np.float32) / 255
refl_img = Image.fromarray((refl * 255).astype(np.uint8))
# mirror each column's light about the shore line by a simple vertical streak: sample lights just above the shore
streak = np.zeros_like(refl)
for col in range(0, WPX):
    sy = int((Y0 + RH - shore[col]) * PX)
    band = refl[max(sy - 30, 0):sy - 6, col].max(axis=0) if sy - 6 > 0 else np.zeros(3)
    length = int(60 * PX)
    if band.max() > 0.1:
        ramp = np.linspace(0.55, 0.0, length)[:, None] * band[None, :]
        y0 = sy + 6
        y1 = min(HPX, y0 + length)
        streak[y0:y1, col] = np.maximum(streak[y0:y1, col], ramp[:y1 - y0])
streak_img = Image.fromarray((np.clip(streak, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.5))
streak = np.asarray(streak_img, np.float32) / 255
wob = (0.6 + 0.4 * np.sin(WY * 1.3 + n2 * 12))[..., None]
pil_np += streak * wob * water[..., None] * 0.9

# ---------------------------------------------------------------- the light layers: crisp cores + soft glow
L1 = np.asarray(lights, np.float32) / 255
G1 = np.asarray(lights.filter(ImageFilter.GaussianBlur(5)), np.float32) / 255
G2 = np.asarray(lights.filter(ImageFilter.GaussianBlur(16)), np.float32) / 255
PG = np.asarray(glow, np.float32) / 255
PG1 = np.asarray(glow.filter(ImageFilter.GaussianBlur(6)), np.float32) / 255
PG2 = np.asarray(glow.filter(ImageFilter.GaussianBlur(24)), np.float32) / 255
out = pil_np + L1 * 0.9 + G1 * 1.1 + G2 * 0.9 + PG * 0.85 + PG1 * 1.3 + PG2 * 1.2

# a faint moonlit haze over the bay and a vignette toward the cabinet sides
out += water[..., None] * (np.array([0.010, 0.020, 0.035]) * (1 - depth)[..., None])
vig = np.clip(1 - ((WX - L.CX) / 330) ** 4, 0.55, 1)[..., None]
out *= vig

# ---------------------------------------------------------------- the aprons: black enamel with the title
pil = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(pil)
left_apron = [(X0, Y0), (L.CHUTE_X, Y0), L.APRON_END, L.SLOPE_TOP, (X0, L.SLOPE_TOP[1])]
right_apron = [L.M((L.CHUTE_X, Y0)), (X0 + RW, Y0), (X0 + RW, L.SLOPE_TOP[1]), L.M(L.SLOPE_TOP), L.M(L.APRON_END)]
for pts in (left_apron, right_apron):
    poly(d, pts, (10, 10, 13))
font_path = sys.argv[2] if len(sys.argv) > 2 else None
try:
    f_big = ImageFont.truetype(font_path, int(15 * PX)) if font_path else ImageFont.load_default()
    f_small = ImageFont.truetype(font_path, int(7.5 * PX)) if font_path else ImageFont.load_default()
except OSError:
    f_big = f_small = ImageFont.load_default()
d.text(P(30, 120), "KAIJU", font=f_big, fill=(255, 170, 51))
d.text(P(30, 100), "PROTOCOL", font=f_big, fill=(255, 170, 51))
d.text(P(400, 112), "CLAUDE CUT", font=f_small, fill=(210, 214, 222))
d.text(P(400, 99), "TABLE 13 - CITY DEFENSE", font=f_small, fill=(150, 156, 168))
# the shooter lane: plain dark wood-black, not the city
poly(d, [(L.SHOOT_IN, Y0), (X0 + RW, Y0), (X0 + RW, Y0 + RH), (L.SHOOT_IN, Y0 + RH)], (16, 15, 18))
# the drain: dark under the apron gap
poly(d, [(L.CHUTE_X, Y0), L.M((L.CHUTE_X, Y0)), L.M((L.CHUTE_X, L.CHUTE_BOTTOM)), (L.CHUTE_X, L.CHUTE_BOTTOM)], (2, 2, 4))

pil.save(sys.argv[1])
print("wrote", sys.argv[1], pil.size)
