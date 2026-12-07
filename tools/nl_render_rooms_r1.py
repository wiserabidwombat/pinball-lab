"""Neon Labyrinth T8 M6 round 1: design sketches (no Swift) for two new rooms, in the neon look on the current kit.

  DATA VAULT (drop-target room, a Corridor):  a bank of four data blocks across the upper table guards the UPLINK
  hole behind it. Knock all four down (SECTOR BREACHED) and the uplink is open: a ball in it is carried out by the
  cell's way on (the exit it didn't come in by), lit magenta. The blocks reset when the ball leaves.

  THE CORE (the finish):  the Core sits in the upper table inside two FIREWALL rings that turn in opposite directions,
  each with one gap. A shot through both gaps hits the Core: 3 hits = CORE BREACHED, jackpot and 2-ball multiball.

Usage: python3 nl_render_rooms_r1.py out.png   (run from tools/, uses nl_kit and nl_render_neon)
"""
import math, sys
from PIL import Image, ImageDraw, ImageFont
import nl_kit as K
import nl_layout as L
import nl_render_neon as R

def kit(n, exits=("left", "top", "right"), lit=None):
    R.grid(n)
    P_ = L.kit_parts(exits)
    for name, part in P_.items():
        if part[0] == "poly" and not name.startswith("sling"):
            n.line(part[1], R.CYAN, 1.0)
        elif part[0] == "circle" and not name.startswith(("flipper", "sling")):
            n.circle(part[1], part[2], R.CYAN, 1.0, core=1.6, halo=6)
    for side in ("L", "R"):
        top, corner, tip, _ = P_[f"sling {side}"][1]
        n.poly_fill([top, corner, tip], R.CYAN, 0.06)
        n.line([top, corner, tip], R.CYAN, 0.9)
        n.line([tip, top], R.WHITE, 1.0, core=2.6, halo=9)
        R.rails(n, K.return_wire(side), 17, R.CYAN, 0.22, core=0.9)
    for side, pv in (("L", K.PIVOT_L), ("R", K.PIVOT_R)):
        tip, poly = K.flipper_poly(pv, side)
        n.poly_fill(poly, R.CYAN, 0.12)
        n.line(poly + [poly[0]], R.WHITE, 1.0, core=2.0, halo=9)
    y0, y1 = K.SIDE_EXIT
    for key, x in (("left", K.WALL_L), ("right", K.WALL_R)):
        col = R.MAGENTA if lit == key else R.ORANGE
        n.line([(x, y0), (x, y1)], col, 1.0, core=4, halo=14 if lit == key else 10, glow=1.6 if lit == key else 1)
    n.line([(K.TOP_PORT[0], K.TOP_Y - 1), (K.TOP_PORT[1], K.TOP_Y - 1)],
           R.MAGENTA if lit == "top" else R.ORANGE, 1.0, core=4, halo=12)

def vault(n, cleared):
    kit(n, lit="right" if cleared else None)
    # four data blocks across the upper table (y 720), each 44 wide with 8 gaps, facing the flippers
    for i in range(4):
        x = 300 - 1.5 * 52 + i * 52
        box = [(x - 22, 712), (x + 22, 712), (x + 22, 732), (x - 22, 732), (x - 22, 712)]
        if cleared:
            n.line(box, R.CYAN, 0.25, core=1.0, halo=3)            # dropped: a faint outline flush with the floor
            for k in range(5):                                        # pixel shards
                n.circle((x - 16 + k * 8, 722 + (k % 2) * 6), 1.5, R.CYAN, 0.4, core=1, halo=3)
        else:
            n.poly_fill(box[:4], R.WHITE, 0.10)
            n.line(box, R.WHITE, 1.0, core=3.0, halo=10)
    # the uplink hole behind the bank, with its lane walls
    n.line([(230, 750), (230, 860)], R.CYAN, 1.0)
    n.line([(370, 750), (370, 860)], R.CYAN, 1.0)
    n.circle((300, 830), 20, R.MAGENTA if cleared else R.ORANGE, 1.0, core=2.5, halo=10, fill=0.25 if cleared else 0.1)
    n.text((300, 880), "UPLINK", 11, R.MAGENTA if cleared else R.ORANGE, 0.8)
    # a lane/lamp row that shows the blocks down
    for i in range(4):
        n.circle((255 + i * 30, 505), 9, R.WHITE if cleared else R.CYAN, 1.0 if cleared else 0.35, core=1.4, halo=6,
                 fill=0.5 if cleared else None)
    if cleared:
        # the carry out the way on (right): a light-rail from the uplink to the right exit
        R.rails(n, [(300, 830), (300, 900), (450, 900), (530, 845), (586, 835)], 21, R.MAGENTA, 1.0, core=1.8)
        n.text((300, 600), "SECTOR BREACHED", 15, R.MAGENTA, 0.9)
    else:
        n.text((300, 600), "DATA VAULT", 15, R.CYAN, 0.6)

def core(n, phase):
    kit(n, exits=("left", "top", "right"))
    C = (300, 780)
    # the Core: a pulsing hexagon
    hexa = [(C[0] + 34 * math.cos(math.radians(30 + 60 * k)), C[1] + 34 * math.sin(math.radians(30 + 60 * k))) for k in range(7)]
    n.poly_fill(hexa[:6], R.MAGENTA, 0.35)
    n.line(hexa, R.MAGENTA, 1.0, core=3.0, halo=16, glow=1.6)
    # two firewall rings, opposite turns, one gap each (gap 46 = 1.5 balls)
    for r, gap_deg, col in ((88, 250 + phase, R.ORANGE), (132, 290 - phase, R.ORANGE)):
        half = math.degrees(46 / 2 / r)
        pts = [(C[0] + r * math.cos(math.radians(a)), C[1] + r * math.sin(math.radians(a)))
               for a in [gap_deg + half + t for t in range(0, int(360 - 2 * half) + 1, 3)]]
        n.line(pts, col, 1.0, core=3.0, halo=12)
    # three hit lamps for the Core
    for i in range(3):
        n.circle((260 + i * 40, 505), 10, R.MAGENTA, 0.9 if i == 0 else 0.35, core=1.6, halo=7, fill=0.5 if i == 0 else None)
    n.text((300, 600), "THE CORE", 16, R.MAGENTA, 0.9)
    n.text((300, 470), "3 HITS = JACKPOT + MULTIBALL", 9, R.MAGENTA, 0.6)
    # a shot line through both gaps (dashed white)
    a1 = math.radians(250 + phase)
    p_in = (C[0] + 88 * math.cos(a1), C[1] + 88 * math.sin(a1))
    for k in range(10):
        t0, t1 = k / 10, (k + 0.5) / 10
        s = (243, 214)
        n.line([(s[0] + (p_in[0] - s[0]) * t0, s[1] + (p_in[1] - s[1]) * t0),
                (s[0] + (p_in[0] - s[0]) * t1, s[1] + (p_in[1] - s[1]) * t1)], R.WHITE, 0.6, core=1.4, halo=4)

def panel(fn, *a):
    n = R.Neon(); fn(n, *a); return n.image()

imgs = [(panel(vault, False), "DATA VAULT: four data blocks guard the uplink"),
        (panel(vault, True), "all four down: SECTOR BREACHED, the uplink carries the ball out the way on"),
        (panel(core, 0), "THE CORE: two firewall rings turn opposite ways; shoot through both gaps")]
w, h = imgs[0][0].size
cap = 60
out = Image.new("RGB", (w * 3 + 40, h + cap), (0, 0, 4))
d = ImageDraw.Draw(out)
fnt = ImageFont.truetype(R.FONT, 22)
for i, (im, c) in enumerate(imgs):
    out.paste(im, (i * (w + 20), cap))
    d.text((i * (w + 20) + 10, 18), c, font=fnt, fill=(200, 240, 255))
out = out.resize((out.width // 2, out.height // 2), Image.LANCZOS)
out.save(sys.argv[1] if len(sys.argv) > 1 else "nl_rooms_r1.png")
print(out.size)
