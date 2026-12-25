"""Neon Labyrinth (T8 M9) How to Play room pictures: draws each room's shots as dashed gold paths with numbered badges
and rings over a `-nlPose <Room>` capture (tools/nl_pose_shots.sh writes build/nl_poses/<Room>.png and .log, whose
NLPOSE line gives the floor's (0,0) and (600,1060) in screen points). Saves nl_goal_<room>.jpg (~900 px tall).
Usage: python3 tools/nl_howto_goals.py build/nl_poses GreyInvasionPinball/NeonLabyrinth   (numbers from the rooms' code)"""
import sys, os, re, math
from PIL import Image, ImageDraw, ImageFont
SRC, OUT = sys.argv[1], sys.argv[2]
GOLD = (255, 200, 60); FONT = None
for f in ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
    if os.path.exists(f): FONT = f; break
LT, RT = (238, 232), (362, 232)            # where the left / right flipper sends a shot from (floor points)
# room: list of (path in floor points, badge number, ring centre, ring radius)
SHOTS = {
    "Vault": [([LT, (274, 700)], 1, (300, 712), 92), ([RT, (300, 818)], 2, (300, 830), 26)],
    "Switchyard": [([RT, (220, 604)], 1, (214, 600), 28), ([LT, (300, 560), (300, 750)], 2, (300, 790), 48)],
    "Lock": [([RT, (220, 604)], 1, (214, 600), 28), ([LT, (300, 560), (300, 750)], 2, (300, 790), 48)],
    "Stream": [([RT, (220, 604)], 1, (214, 600), 28), ([LT, (300, 560), (300, 750)], 2, (300, 790), 48)],
    "Toll": [([RT, (220, 604)], 1, (214, 600), 28), ([LT, (300, 700)], 2, (300, 745), 56)],
    "Word": [([LT, (300, 640), (300, 800)], 1, (265, 860), 150)],
    "Bumper": [([LT, (295, 730)], 1, (300, 805), 112)],
    "Whack": [([RT, (250, 690)], 1, (300, 745), 150)],
    "PowerRing": [([RT, (178, 640), (140, 735)], 1, (160, 683), 36), ([LT, (422, 640), (460, 735)], 1, (440, 683), 36),
                  ([], 2, (300, 880), 72)],
    "Sentinel": [([LT, (300, 560), (300, 800)], 1, (300, 820), 42)],
    "GravityWell": [([RT, (205, 696)], 1, (200, 712), 28), ([LT, (298, 884)], 1, (300, 900), 28),
                    ([LT, (395, 696)], 1, (400, 712), 28), ([], 2, (300, 790), 44)],
    "Core": [([LT, (300, 690)], 1, (300, 780), 104)],
}
def load(room):
    log = open(os.path.join(SRC, room + ".log"), errors="ignore").read()
    m = re.search(r"NLPOSE \S+ map ([\d.]+),([\d.]+) ([\d.]+),([\d.]+)", log)
    if not m: raise SystemExit("no NLPOSE line for " + room)
    a = (float(m[1]), float(m[2])); b = (float(m[3]), float(m[4]))
    img = Image.open(os.path.join(SRC, room + ".png")).convert("RGB")
    return img, a, b
def run(room):
    img, a, b = load(room)
    W, H = img.size
    # screenshot pixels per screen point: the image's width over the view width (assume the capture fills it)
    k = W / 440.0 if W in (1320, 1290, 1206) else W / 430.0
    m = re.search(r"view \(([\d.]+), ([\d.]+)\)", open(os.path.join(SRC, room + ".log"), errors="ignore").read())
    if m: k = W / float(m[1])
    def P(p):
        x = a[0] + p[0] / 600.0 * (b[0] - a[0]); y = a[1] + p[1] / 1060.0 * (b[1] - a[1]); return (x * k, y * k)
    d = ImageDraw.Draw(img); s = k
    fnt = ImageFont.truetype(FONT, int(15 * s)) if FONT else None
    for path, n, ring, r in SHOTS.get(room, []):
        pts = [P(p) for p in path]
        for i in range(1, len(pts)):                        # dashed line
            (x0, y0), (x1, y1) = pts[i - 1], pts[i]
            L = math.hypot(x1 - x0, y1 - y0); dash = 10 * s
            t = 0
            while t < L:
                t1 = min(L, t + dash)
                d.line([(x0 + (x1 - x0) * t / L, y0 + (y1 - y0) * t / L), (x0 + (x1 - x0) * t1 / L, y0 + (y1 - y0) * t1 / L)],
                       fill=GOLD, width=int(3 * s))
                t += dash * 1.8
        if len(pts) > 1:                                    # arrow head
            (x0, y0), (x1, y1) = pts[-2], pts[-1]; ang = math.atan2(y1 - y0, x1 - x0); h = 12 * s
            d.polygon([(x1, y1), (x1 - h * math.cos(ang - 0.45), y1 - h * math.sin(ang - 0.45)),
                       (x1 - h * math.cos(ang + 0.45), y1 - h * math.sin(ang + 0.45))], fill=GOLD)
        c = P(ring); rr = r / 600.0 * abs(b[0] - a[0]) * k
        d.ellipse([c[0] - rr, c[1] - rr, c[0] + rr, c[1] + rr], outline=GOLD, width=int(2.5 * s))
        bx, by = c[0] + rr * 0.75, c[1] - rr * 0.75; br = 11 * s
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=GOLD, outline=(0, 0, 0), width=int(1.5 * s))
        if fnt:
            tw = d.textlength(str(n), font=fnt); d.text((bx - tw / 2, by - 9 * s), str(n), font=fnt, fill=(0, 0, 0))
    # crop to the floor (plus a margin) and shrink
    x0, y1 = P((-20, -10)); x1, y0 = P((620, 1075))
    img = img.crop((max(0, int(x0)), max(0, int(y0)), min(W, int(x1)), min(H, int(y1))))
    h = 900; img = img.resize((int(img.width * h / img.height), h), Image.LANCZOS)
    name = "nl_goal_" + room.lower() + ".jpg"
    img.save(os.path.join(OUT, name), quality=82); print(name, img.size)
rooms = sys.argv[3:] or [r for r in SHOTS if os.path.exists(os.path.join(SRC, r + ".png"))]
for r in rooms: run(r)
