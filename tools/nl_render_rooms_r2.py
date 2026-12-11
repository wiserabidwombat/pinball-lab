import math, sys
sys.path.insert(0, sys.argv[1])
from PIL import Image, ImageDraw, ImageFont
import nl_kit as K, nl_layout as L, nl_render_neon as R
import importlib.util
spec = importlib.util.spec_from_file_location("r1", sys.argv[1] + "/nl_render_rooms_r1.py")
src = open(sys.argv[1] + "/nl_render_rooms_r1.py").read().split("def panel(")[0]
g = {}; exec(compile(src, "r1", "exec"), g)
kit = g["kit"]

def dashed(n, a, b, col=R.WHITE, k=10):
    for i in range(k):
        t0, t1 = i / k, (i + 0.5) / k
        n.line([(a[0]+(b[0]-a[0])*t0, a[1]+(b[1]-a[1])*t0), (a[0]+(b[0]-a[0])*t1, a[1]+(b[1]-a[1])*t1)], col, 0.6, core=1.4, halo=4)

def well(n):
    kit(n, lit="left")
    C = (300, 720)
    for r, a in ((95, 0.18), (72, 0.28), (50, 0.4), (30, 0.6)):        # the gravity well's warped rings
        n.circle(C, r, R.CYAN, a, core=1.2, halo=6)
    n.circle(C, 18, R.MAGENTA, 1.0, core=3, halo=14, fill=0.35, glow=1.5)
    n.circle((C[0] - 22, C[1] + 8), 15, R.WHITE, 1.0, core=2, halo=8, fill=0.6)   # the held ball, orbiting
    # the aim beam, sweeping between the three exits
    for ang, a in ((158, 1.0), (90, 0.25), (22, 0.25)):
        t = math.radians(ang); e = (C[0] + 230 * math.cos(t), C[1] + 230 * math.sin(t))
        n.line([C, e], R.MAGENTA if a == 1.0 else R.CYAN, a, core=2.5 if a == 1.0 else 1.2, halo=12 if a == 1.0 else 5)
    n.line([(150, 820), (300, 720)], R.WHITE, 0.0)
    # the funnel lane into the well from the centre shot
    n.line([(255, 560), (262, 640)], R.CYAN, 1.0); n.line([(345, 560), (338, 640)], R.CYAN, 1.0)
    for i in range(3):                                    # charge lamps: 3 coil targets power the well
        n.circle((270 + i * 30, 505), 9, R.MAGENTA, 0.9, core=1.4, halo=6, fill=0.5)
    n.text((300, 600), "GRAVITY WELL", 15, R.MAGENTA, 0.9)
    n.text((300, 470), "PRESS A FLIPPER TO RELEASE", 9, R.MAGENTA, 0.6)

def ring(n):
    kit(n, lit=None)
    # two spinners in the side orbits
    for x in (120, 480):
        n.line([(x - 26, 640), (x + 26, 640)], R.WHITE, 1.0, core=3.5, halo=14, glow=1.4)
        n.circle((x, 640), 30, R.CYAN, 0.45, core=1.0, halo=5)
        n.line([(x - 33, 580), (x - 33, 700)], R.CYAN, 0.8); n.line([(x + 33, 580), (x + 33, 700)], R.CYAN, 0.8)
    # the power ring around the top portal: 12 segments, 7 lit
    C = (300, 900)
    for k in range(12):
        a0 = math.radians(-90 + k * 30 + 3); a1 = math.radians(-90 + (k + 1) * 30 - 3)
        pts = [(C[0] + 70 * math.cos(a0 + (a1 - a0) * t / 6), C[1] + 70 * math.sin(a0 + (a1 - a0) * t / 6)) for t in range(7)]
        lit = k < 7
        n.line(pts, R.MAGENTA if lit else R.CYAN, 1.0 if lit else 0.3, core=4 if lit else 2, halo=12 if lit else 4)
    n.text(C, "58%", 14, R.MAGENTA, 0.9)
    n.text((300, 600), "POWER RING", 15, R.CYAN, 0.8)
    n.text((300, 470), "SPIN TO CHARGE · IT LEAKS", 9, R.CYAN, 0.6)
    for x in (120, 480):
        dashed(n, (300 + (x - 300) * 0.3, 240), (x, 610))

def sentinel(n):
    kit(n, lit=None)
    # a short centre ramp up to a mezzanine
    R.rails(n, [(300, 560), (300, 760)], 26, R.CYAN, 0.9)
    n.line([(150, 760), (450, 760)], R.CYAN, 0.7)
    n.line([(150, 860), (450, 860)], R.CYAN, 0.7)
    # the sentinel patrolling across the ramp's top
    x = 360; tri = [(x, 790), (x - 22, 828), (x + 22, 828), (x, 790)]
    n.poly_fill(tri[:3], R.ORANGE, 0.3); n.line(tri, R.ORANGE, 1.0, core=3, halo=14, glow=1.5)
    n.line([(170, 810), (430, 810)], R.ORANGE, 0.25, core=1, halo=4)
    n.text((x - 90, 810), "◄", 14, R.ORANGE, 0.6); n.text((x + 58, 810), "►", 14, R.ORANGE, 0.6)
    # the return wire for a miss
    R.rails(n, [(300, 860), (520, 860), (550, 700), (530, 470)], 15, R.CYAN, 0.25)
    for i in range(3):
        n.circle((270 + i * 30, 505), 9, R.ORANGE, 0.9 if i == 0 else 0.3, core=1.4, halo=6, fill=0.5 if i == 0 else None)
    n.text((300, 600), "SENTINEL", 15, R.ORANGE, 0.9)
    n.text((300, 470), "3 HITS OPEN THE WAY", 9, R.ORANGE, 0.6)
    dashed(n, (243, 214), (300, 560))

def panel(fn):
    n = R.Neon(); fn(n); return n.image()
caps = ["1  GRAVITY WELL (magnet)", "2  POWER RING (spinners)", "3  SENTINEL (moving target)"]
imgs = [panel(f) for f in (well, ring, sentinel)]
w, h = imgs[0].size; cap = 60
out = Image.new("RGB", (w * 3 + 40, h + cap), (0, 0, 4)); d = ImageDraw.Draw(out)
fnt = ImageFont.truetype(R.FONT, 30)
for i, im in enumerate(imgs):
    out.paste(im, (i * (w + 20), cap)); d.text((i * (w + 20) + 14, 14), caps[i], font=fnt, fill=(200, 240, 255))
out = out.resize((out.width // 2, out.height // 2), Image.LANCZOS)
out.save(sys.argv[2]); print(out.size)
