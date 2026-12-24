"""9 to Alive (T10 H1) How to Play pictures: draws each goal's shots as dashed gold paths with numbered badges and
rings over a `-ntaPose <goal>` capture (tools/nta_pose_shots.sh writes build/nta_poses/<goal>.png and .log; the log's
NLPOSE line gives the floor's (0,0) and (600,1060) in screen points, its NTATARGET lines the targets' centres).
Saves nta_goal_<goal>.jpg (~900 px tall). Usage: python3 tools/nta_howto_goals.py build/nta_poses GreyInvasionPinball/NineToAlive"""
import sys, os, re, math
from PIL import Image, ImageDraw, ImageFont
SRC, OUT = sys.argv[1], sys.argv[2]
GOLD = (255, 200, 60); FONT = None
for f in ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
    if os.path.exists(f): FONT = f; break
LT, RT = (238, 232), (362, 232)            # where the left / right flipper sends a shot from (floor points)
STAIRS = (300, 640)                        # the stairs' mouth
# goal: list of (path in floor points, badge number, ring centre, ring radius); a ring centre may name a target
SHOTS = {
    "map": [([RT, (144, 798), (100, 900)], 1, (144, 798), 34), ([LT, STAIRS], 2, (300, 690), 40),
            ([LT, "A"], 3, "A", 52)],
    "zombies": [([RT, "GARY"], 1, "GARY", 30), ([LT, "PAM"], 2, "PAM", 28)],
    "cubicle": [([LT, "W2"], 1, "W2", 42), ([LT, "ALARM"], 2, "ALARM", 28)],
    "server": [([RT, "LOCK"], 1, "LOCK", 30), ([LT, STAIRS], 2, (300, 690), 34)],
    "conference": [([LT, "PROJ"], 1, "PROJ", 28), ([RT, STAIRS], 2, (300, 690), 40)],
    "break": [([LT, (296, 760)], 1, (300, 795), 92), ([RT, STAIRS], 2, (300, 690), 34)],
    "copy": [([RT, (212, 748), (111, 866)], 1, (111, 866), 30), ([LT, "A"], 2, "A", 52), ([LT, STAIRS], 3, (300, 690), 34)],
    "hr": [([LT, "W2"], 1, "W2", 42)],
    "mail": [([RT, (205, 705), (111, 866)], 1, (111, 866), 30), ([LT, (395, 705), (487, 866)], 1, (487, 866), 30)],
    "cafeteria": [([LT, "A"], 1, "A", 52), ([RT, STAIRS], 2, (300, 690), 40)],
    "gym": [([RT, (215, 748)], 1, (215, 748), 30), ([LT, STAIRS], 2, (300, 690), 34)],
    "exec": [([RT, "1"], 1, "1", 26), ([LT, "4"], 2, "4", 26), ([LT, "3"], 3, "3", 26)],
    "roof": [([RT, "H"], 1, "H", 26), ([RT, "E"], 1, "E", 26), ([LT, "L"], 1, "L", 26), ([LT, "P"], 1, "P", 26)],
    "escape": [([LT, (298, 900)], 1, (300, 945), 72), ([], 2, "H", 26), ([], 2, "E", 26), ([], 2, "L", 26), ([], 2, "P", 26)],
}
def run(goal):
    log = open(os.path.join(SRC, goal + ".log"), errors="ignore").read()
    m = re.search(r"NLPOSE \S+ map ([\d.]+),([\d.]+) ([\d.]+),([\d.]+)", log)
    if not m: raise SystemExit("no NLPOSE line for " + goal)
    a = (float(m[1]), float(m[2])); b = (float(m[3]), float(m[4]))
    tg = {t[0]: (int(t[1]), int(t[2])) for t in re.findall(r"NTATARGET (\S+) (-?\d+) (-?\d+)", log)}
    img = Image.open(os.path.join(SRC, goal + ".png")).convert("RGB")
    W, H = img.size
    v = re.search(r"view \(([\d.]+), ([\d.]+)\)", log); k = W / float(v[1])
    def F(p): return tg[p] if isinstance(p, str) else p
    def P(p):
        p = F(p); return ((a[0] + p[0] / 600.0 * (b[0] - a[0])) * k, (a[1] + p[1] / 1060.0 * (b[1] - a[1])) * k)
    d = ImageDraw.Draw(img); s = k
    fnt = ImageFont.truetype(FONT, int(15 * s)) if FONT else None
    for path, n, ring, r in SHOTS[goal]:
        pts = [P(p) for p in path]
        for i in range(1, len(pts)):
            (x0, y0), (x1, y1) = pts[i - 1], pts[i]
            L = math.hypot(x1 - x0, y1 - y0); dash = 10 * s; t = 0
            while t < L:
                t1 = min(L, t + dash)
                d.line([(x0 + (x1 - x0) * t / L, y0 + (y1 - y0) * t / L), (x0 + (x1 - x0) * t1 / L, y0 + (y1 - y0) * t1 / L)],
                       fill=GOLD, width=int(3 * s))
                t += dash * 1.8
        if len(pts) > 1:
            (x0, y0), (x1, y1) = pts[-2], pts[-1]; ang = math.atan2(y1 - y0, x1 - x0); h = 12 * s
            d.polygon([(x1, y1), (x1 - h * math.cos(ang - 0.45), y1 - h * math.sin(ang - 0.45)),
                       (x1 - h * math.cos(ang + 0.45), y1 - h * math.sin(ang + 0.45))], fill=GOLD)
        c = P(ring); rr = r / 600.0 * abs(b[0] - a[0]) * k
        d.ellipse([c[0] - rr, c[1] - rr, c[0] + rr, c[1] + rr], outline=GOLD, width=int(2.5 * s))
        bx, by = c[0] + rr * 0.75, c[1] - rr * 0.75; br = 11 * s
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=GOLD, outline=(0, 0, 0), width=int(1.5 * s))
        if fnt:
            tw = d.textlength(str(n), font=fnt); d.text((bx - tw / 2, by - 9 * s), str(n), font=fnt, fill=(0, 0, 0))
    x0, y1 = P((-20, -10)); x1, y0 = P((620, 1095))      # the floor plus a margin (the Roof's ladder hangs above it)
    img = img.crop((max(0, int(x0)), max(0, int(y0)), min(W, int(x1)), min(H, int(y1))))
    h = 900; img = img.resize((int(img.width * h / img.height), h), Image.LANCZOS)
    name = "nta_goal_" + goal + ".jpg"
    img.save(os.path.join(OUT, name), quality=82); print(name, img.size, os.path.getsize(os.path.join(OUT, name)) // 1024, "KB")
goals = sys.argv[3:] or [g for g in SHOTS if os.path.exists(os.path.join(SRC, g + ".png"))]
for g in goals: run(g)
