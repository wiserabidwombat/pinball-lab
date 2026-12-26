"""Table 13 (Kaiju Protocol: Claude Cut) T13 H1 v1: the How to Play map and goal pictures.

Starts from the game itself: the Simulator in the Top-Down camera with `-playlab kaijucut -cameraMode topDown
-kcPose <name>` (KcTableScene.debugPose sets the goal up with the real rules, then freezes it), so the Kaiju, towers,
lamps and moods are exactly what the rules show for that goal, over the G1 v6 art. This script draws the shots on as
dashed gold paths with step numbers and rings round what to look at, crops, and saves ~900 px JPEGs
(kc_goal_<name>.jpg, kc_howto_map.jpg) for KcHowToPlay.swift.
World points, y up. Top-Down camera on the iPhone 17 Pro Max Simulator (KCPOSE cam): centre (300, 691.19), scale
1.47111 pt of world per screen pt, view 440 x 956 pt, 3 px per screen pt.
Usage: python3 kc_howto_goals.py <poses dir (<name>.png)> <out dir> [names; default all]"""
import sys, os, math
from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
os.makedirs(OUT, exist_ok=True)
CX, CY, S, VW, VH, PX = 300.0, 691.1911010742188, 1.4711110591888428, 440.0, 956.0, 3
GOLD = (255, 196, 70, 255)
CYAN = (92, 230, 255, 255)
MAP_WORLD = (-10, 30, 610, 1320)        # KcHowToPlayView.mapWorld: x0, y0, x1, y1
FULL = MAP_WORLD
TOP = (-10, 640, 610, 1320)


def px(x, y):
    return (((x - CX) / S + VW / 2) * PX, (VH / 2 - (y - CY) / S) * PX)


L, R = (227, 214), (341, 214)            # a ball on each flipper's sweet spot (KcLayout.sweetLeft / sweetRight)
SUBWAY = [R, (255, 560), (197, 820), (197, 990)]
MECHA = [L, (320, 560), (387, 820), (387, 990)]
PATHS = {
    "plunge": [(570, 175), (572, 1150), (535, 1250), (440, 1292), (330, 1262), (302, 1222)],
    "towerC": [L, (268, 600), (284, 915)],
    "towerL": [R, (240, 600), (214, 915)],
    "towerR": [L, (330, 600), (354, 915)],
    "channel": [R, (225, 600), (209, 912), (252, 1030)],
    "subway": SUBWAY,
    "subwayDrop": [(197, 990), (175, 1062), (110, 1062), (78, 960), (70, 700)],
    "rail": [(80, 640), (150, 780), (240, 960), (276, 1028)],
    "airstrike": [L, (440, 560), (522, 780), (522, 1010), (488, 1170), (390, 1262)],
    "harbor": [R, (150, 560), (52, 770), (48, 1010), (90, 1175), (190, 1262)],
    "mechaBank": [L, (380, 560), (452, 762)],
    "evac": [R, (240, 520), (118, 782)],
    "mecha": MECHA,
    "grid": [L, (400, 420), (494, 598)],
}


def dashed(d, pts, col, width=8, dash=24, gap=14):
    pp = [px(*p) for p in pts]
    for (x0, y0), (x1, y1) in zip(pp, pp[1:]):
        L_ = math.hypot(x1 - x0, y1 - y0)
        t = 0.0
        while t < L_:
            t1 = min(L_, t + dash)
            seg = [(x0 + (x1 - x0) * t / L_, y0 + (y1 - y0) * t / L_),
                   (x0 + (x1 - x0) * t1 / L_, y0 + (y1 - y0) * t1 / L_)]
            d.line(seg, fill=(0, 0, 0, 150), width=width + 5)
            d.line(seg, fill=col, width=width)
            t = t1 + gap
    (xa, ya), (xb, yb) = pp[-2], pp[-1]
    a = math.atan2(yb - ya, xb - xa)
    h = 34
    tri = [(xb, yb), (xb - h * math.cos(a - 0.45), yb - h * math.sin(a - 0.45)),
           (xb - h * math.cos(a + 0.45), yb - h * math.sin(a + 0.45))]
    d.polygon(tri, fill=col, outline=(0, 0, 0, 180))


FONT = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 36)


def badge(d, at, num, col=GOLD):
    x, y = px(*at)
    r = 28
    d.ellipse([x - r, y - r, x + r, y + r], fill=col, outline=(0, 0, 0, 220), width=4)
    t = str(num)
    w = d.textlength(t, font=FONT)
    d.text((x - w / 2, y - 22), t, font=FONT, fill=(0, 0, 0, 255))


def ring(d, at, r_world, num=None, col=GOLD, badge_at=None):
    x, y = px(*at)
    r = r_world / S * PX
    d.ellipse([x - r - 4, y - r - 4, x + r + 4, y + r + 4], outline=(0, 0, 0, 150), width=5)
    for k in range(3):
        d.ellipse([x - r - k, y - r - k, x + r + k, y + r + k], outline=col, width=3)
    if num is not None:
        badge(d, badge_at or (at[0] + r_world * 0.75, at[1] + r_world * 0.75), num, col)


def shot(d, name, num=None, col=GOLD, at=0.5):
    pts = PATHS[name]
    dashed(d, pts, col)
    if num is None:
        return
    seg = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    goal = sum(seg) * at
    for (a, b), s in zip(zip(pts, pts[1:]), seg):
        if goal <= s:
            f = goal / s
            badge(d, (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), num, col)
            return
        goal -= s


def save(im, crop, out_name):
    x0, y1 = px(crop[0], crop[1])
    x1, y0 = px(crop[2], crop[3])
    im = im.crop((int(x0), int(y0), int(x1), int(y1)))
    w = 900
    im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).convert("RGB")
    im.save(os.path.join(OUT, out_name), quality=80, optimize=True)
    print(out_name, im.size, os.path.getsize(os.path.join(OUT, out_name)) // 1024, "KB")


def picture(name, pose, draw, crop=FULL):
    if ONLY and name not in ONLY:
        return
    im = Image.open(os.path.join(SRC, pose + ".png")).convert("RGBA")
    over = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw(ImageDraw.Draw(over))
    save(Image.alpha_composite(im, over), crop, f"kc_goal_{name}.jpg")


TOWERS = [(214, 952), (284, 952), (354, 952)]


def g_skill(d):
    shot(d, "plunge", 2, at=0.2)
    ring(d, (300, 1204), 20, 1, badge_at=(340, 1170))


def g_towers(d):
    for n in ("towerL", "towerC", "towerR"):
        shot(d, n)
    for i, c in enumerate(TOWERS):
        ring(d, c, 30, i + 1, badge_at=(c[0], c[1] + 52))


def g_jaw(d):
    shot(d, "channel", 1, at=0.62)
    ring(d, (284, 1045), 32, 2, badge_at=(345, 1060))


def g_railgun(d):
    shot(d, "subway", 1, at=0.55)
    shot(d, "subwayDrop")
    ring(d, (66, 616), 30, 2, badge_at=(120, 600))
    shot(d, "rail", 3, at=0.55, col=CYAN)


def g_voltjaw(d):
    shot(d, "airstrike", 1, at=0.3)
    ring(d, (522, 833), 30, 2, badge_at=(470, 860))


def g_apex(d):
    shot(d, "mechaBank", 1, at=0.55)
    ring(d, (455, 778), 34)
    ring(d, (284, 862), 26, 2, badge_at=(330, 840))


def g_extra(d):
    shot(d, "evac", 1, at=0.55)
    ring(d, (108, 796), 26)
    shot(d, "mecha", 2, at=0.6)


def g_evac(d):
    shot(d, "subway", 1, at=0.55)
    shot(d, "evac", 2, at=0.55)
    ring(d, (108, 796), 26)


def g_mecha(d):
    shot(d, "mecha", 1, at=0.6)


def g_omega(d):
    shot(d, "harbor", 1, at=0.45)
    shot(d, "subway", 2, at=0.7)
    shot(d, "mecha", 3, at=0.7)
    shot(d, "airstrike", 4, at=0.45)


def g_lanes(d):
    ring(d, (300, 1204), 20, 1, badge_at=(300, 1250))
    ring(d, (284, 1100), 78, 2, badge_at=(370, 1040))


def g_bonus(d):
    for i, c in enumerate(TOWERS):
        ring(d, c, 30, i + 1, badge_at=(c[0], c[1] + 52))


def g_hex(d):
    shot(d, "grid", 1, at=0.55)
    ring(d, (507, 612), 40)
    ring(d, (284, 134), 24, 2, badge_at=(335, 150))
    ring(d, (45, 300), 24, 3, badge_at=(90, 330))


picture("skill", "skill", g_skill)
picture("towers", "towers", g_towers)
picture("jaw", "jaw", g_jaw)
picture("railgun", "railgun", g_railgun)
picture("voltjaw", "voltjaw", g_voltjaw)
picture("apex", "apex", g_apex)
picture("extra", "second", g_extra)
picture("evac", "evac", g_evac)
picture("mecha", "mecha", g_mecha)
picture("omega", "omega", g_omega)
picture("protocol2", "protocol2", g_jaw)
picture("lanes", "lanes", g_lanes, crop=TOP)
picture("bonus", "towers", g_bonus, crop=TOP)
picture("hex", "hex", g_hex)
if not ONLY or "map" in ONLY:
    save(Image.open(os.path.join(SRC, "map.png")).convert("RGBA"), MAP_WORLD, "kc_howto_map.jpg")
