"""Table 09 (Quest & Flipper) T9 M4 v1: the How to Play map and goal pictures. T9 M9 v4: the redesigned table's shots
(quest/redesign/qf_layout_r3.py): the left orbit (Graveyard), the Old Road ramp, the Treant, the Hollow Log, the right orbit.

Starts from the game itself: the Simulator in the Top-Down camera with `-playlab quest -questPose <name>`
(tools/qf_pose_shots.sh), so the monsters, lanterns and gate are exactly what the rules show for that goal. This script
draws the shots on as dashed gold paths with step numbers and rings round what to look at, crops, and saves ~900 px
JPEGs (qf_goal_<name>.jpg, qf_howto_map.jpg) for QfHowToPlay.swift.
World points, y up. Top-Down camera on the iPhone 18 Pro Max Simulator (QFPOSE): centre (320, 723.06), scale 1.53778
pt of world per screen pt, view 440 x 956 pt, 3 px per screen pt.
Usage: python3 qf_howto_goals.py <poses dir (<name>.png)> <out dir> [names; default all]"""
import sys, os, math
from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
os.makedirs(OUT, exist_ok=True)
CX, CY, S, VW, VH, PX = 320.0, 723.0578002929688, 1.5377777814865112, 440.0, 956.0, 3
GOLD = (255, 200, 90, 255)
WISP = (128, 227, 255, 255)
MAP_WORLD = (-10, 20, 650, 1350)        # QfHowToPlayView.mapWorld: x0, y0, x1, y1
CROP_FULL = (-10, 110, 650, 1345)


def px(x, y):
    return (((x - CX) / S + VW / 2) * PX, (VH / 2 - (y - CY) / S) * PX)


L, R = (232, 226), (368, 226)            # a ball cradled on each flipper
PATHS = {
    "barkL": [L, (270, 560), (292, 852)],
    "barkR": [R, (330, 560), (308, 852)],
    "trunk": [L, (275, 600), (300, 895)],
    "oldRoad": [L, (165, 560), (150, 830), (150, 1060)],
    "well": [R, (200, 450), (66, 630)],
    "east": [L, (380, 560), (484, 856)],
    "log": [R, (400, 560), (420, 880)],
    "graveyard": [R, (150, 600), (45, 820), (45, 1030), (90, 1240), (220, 1318), (380, 1322)],
    "plunge": [(602, 140), (602, 1150), (585, 1262), (520, 1300)],
    "ghostShot": [L, (248, 600), (250, 720)],
}


def dashed(d, pts, col, width=7, dash=22, gap=14):
    pp = [px(*p) for p in pts]
    for (x0, y0), (x1, y1) in zip(pp, pp[1:]):
        L_ = math.hypot(x1 - x0, y1 - y0)
        t = 0.0
        while t < L_:
            t1 = min(L_, t + dash)
            d.line([(x0 + (x1 - x0) * t / L_, y0 + (y1 - y0) * t / L_),
                    (x0 + (x1 - x0) * t1 / L_, y0 + (y1 - y0) * t1 / L_)], fill=col, width=width)
            t = t1 + gap
    (xa, ya), (xb, yb) = pp[-2], pp[-1]
    a = math.atan2(yb - ya, xb - xa)
    h = 30
    d.polygon([(xb, yb), (xb - h * math.cos(a - 0.45), yb - h * math.sin(a - 0.45)),
               (xb - h * math.cos(a + 0.45), yb - h * math.sin(a + 0.45))], fill=col)


def font(size):
    for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


FONT = font(34)


def badge(d, at, num, col=GOLD):
    x, y = px(*at)
    r = 26
    d.ellipse([x - r, y - r, x + r, y + r], fill=col, outline=(0, 0, 0, 200), width=3)
    t = str(num)
    w = d.textlength(t, font=FONT)
    d.text((x - w / 2, y - 21), t, font=FONT, fill=(0, 0, 0, 255))


def ring(d, at, r_world, num=None, col=GOLD, badge_at=None):
    x, y = px(*at)
    r = r_world / S * PX
    for k in range(3):
        d.ellipse([x - r - k, y - r - k, x + r + k, y + r + k], outline=col, width=3)
    if num is not None:
        badge(d, badge_at or (at[0] + r_world * 0.8, at[1] + r_world * 0.8), num, col)


def shot(d, name, num=None, col=GOLD, at=0.5):
    pts = PATHS[name]
    dashed(d, pts, col)
    if num is None:
        return
    # badge at a fraction of the path's length
    seg = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    goal = sum(seg) * at
    for (a, b), s in zip(zip(pts, pts[1:]), seg):
        if goal <= s:
            f = goal / s
            badge(d, (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), num, col)
            return
        goal -= s


def save(name, im, crop, out_name):
    x0, y1 = px(crop[0], crop[1])
    x1, y0 = px(crop[2], crop[3])
    im = im.crop((int(x0), int(y0), int(x1), int(y1)))
    w = 900
    im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).convert("RGB")
    im.save(os.path.join(OUT, out_name), quality=82, optimize=True)
    print(out_name, im.size, os.path.getsize(os.path.join(OUT, out_name)) // 1024, "KB")


def picture(name, draw, crop=CROP_FULL):
    if ONLY and name not in ONLY:
        return
    im = Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")
    over = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw(ImageDraw.Draw(over))
    save(name, Image.alpha_composite(im, over), crop, f"qf_goal_{name}.jpg")


def drifter_path(n=24):
    # QfTableLayout: x 70 -> 530, y = 600 + 40 sin(2.5 pi f); left to right in the pose
    return [(70 + 460 * i / n, 600 + 40 * math.sin(2.5 * math.pi * i / n)) for i in range(n + 1)]


def g_bark(d):
    shot(d, "barkL")
    shot(d, "barkR")
    ring(d, (300, 858), 48, 1, badge_at=(372, 820))


def g_trunk(d):
    shot(d, "trunk", 1, at=0.75)
    ring(d, (300, 905), 42)
    ring(d, (454, 478), 34, 2)


def g_gate(d):
    shot(d, "oldRoad", 1, at=0.45)
    ring(d, (48, 1205), 34, 2, badge_at=(105, 1250))


def g_witch(d):
    shot(d, "well", 1, at=0.75)
    ring(d, (300, 975), 60, 2, badge_at=(380, 1030))
    shot(d, "east", 3, at=0.7)
    ring(d, (300, 566), 40, 4, badge_at=(250, 520))


def g_glade(d):
    shot(d, "plunge", 1, at=0.45)
    for c in [(160, 1260), (210, 1150), (450, 1260)]:
        ring(d, c, 30, col=WISP)
    badge(d, (265, 1150), 2, WISP)
    for x in (270, 330, 390):
        dashed(d, [(x, 1262), (x, 1196)], GOLD, width=6, dash=14, gap=10)
    badge(d, (330, 1172), 3)


def g_ghosts(d):
    shot(d, "ghostShot", None)
    ring(d, (250, 745), 40, 1, badge_at=(190, 775))
    dashed(d, drifter_path(), WISP)
    badge(d, (420, 545), 2, WISP)


def g_scoops(d):
    shot(d, "well", 1, at=0.8)
    shot(d, "log", 2, at=0.75)
    shot(d, "graveyard", 3, at=0.45)
    ring(d, (45, 930), 30)


def g_map():
    if ONLY and "map" not in ONLY:
        return
    im = Image.open(os.path.join(SRC, "map.png")).convert("RGBA")
    save("map", im, MAP_WORLD, "qf_howto_map.jpg")


g_map()
picture("bark", g_bark)
picture("trunk", g_trunk)
picture("gate", g_gate)
picture("witch", g_witch)
picture("glade", g_glade)
picture("ghosts", g_ghosts)
picture("scoops", g_scoops)
