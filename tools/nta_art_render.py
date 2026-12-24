"""9 to Alive (T10 F1) full floor art: one baked picture per floor (nta_floor_<kind>.png, 1200 x 2120 = the 600 x 1060
cell at 2x), drawn with pycairo from the floor's real shapes (the NTASHAPE lines a `-ntaPose` capture prints; see
tools/nta_pose_shots.sh). Layers: the floor (palette, pattern, vignette), printed floor art (props, decals, footprints),
then every wall drawn as a solid rail with a drop shadow. The engine still strokes each wall on top in the floor's wall
colour (NtaArt), which becomes the rail's lit edge. Usage: python3 nta_art_render.py <poses dir> <out dir> [kind ...]"""
import sys, os, re, math, random
import cairo

SRC, OUT = sys.argv[1], sys.argv[2]
W, H, K = 600, 1060, 2

def rgb(h): return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
# kind: capture name, floor, alt, rail body, rail edge, accent, pattern
PAL = {
    "lobby": ("map", "786856", "8a7965", "5a3d28", "f5dcaa", "c8a050", "marble"),
    "cubicle": ("cubicle", "464e5c", "4e5664", "2e3440", "e6d7b4", "d9b25a", "carpet"),
    "server": ("server", "1a283e", "283a56", "0e1a2c", "78dcff", "40a0ff", "tiles60"),
    "conference": ("conference", "5c3e2a", "684832", "3a2414", "f0d296", "e0a040", "planks"),
    "break": ("break", "286060", "347070", "143c3c", "fff0d2", "ff7a50", "checker50"),
    "copy": ("copy", "54545a", "626268", "34343a", "ffc878", "ff9a30", "tiles40"),
    "hr": ("hr", "5a4256", "644a60", "3a2838", "f0c8e6", "e07ab0", "carpet"),
    "mail": ("mail", "5a5a56", "70706a", "3a3a36", "ffd23c", "ffb000", "concrete"),
    "cafeteria": ("cafeteria", "682828", "7a625a", "401818", "fff0dc", "ff5a40", "checker60"),
    "gym": ("gym", "223428", "2c4234", "142018", "aaff78", "60d040", "stripes"),
    "exec": ("exec", "56182a", "62202a", "34101a", "f0c85a", "ffd860", "carpet"),
    "roof": ("roof", "2c2834", "423c4a", "1a1620", "ffa550", "ff6030", "gravel"),
}

def shapes(name):
    out = []
    for line in open(os.path.join(SRC, name + ".log"), errors="ignore"):
        m = re.match(r"NTASHAPE (\S+) z (\S+) lw (\S+) s (\S+) f (\S+) p (.*)", line.strip())
        if not m: continue
        subs, cur, closed = [], [], []
        for tok in m[6].split():
            if tok == "M":
                if cur: subs.append((cur, False))
                cur = []
            elif tok == "Z":
                if cur: subs.append((cur, True)); cur = []
            elif "," in tok: cur.append(tuple(map(int, tok.split(","))))
        if cur: subs.append((cur, False))
        pts = [p for s, _ in subs for p in s]
        if not pts or not all(-30 <= x <= 630 and -30 <= y <= 1090 for x, y in pts): continue   # another floor's
        out.append(dict(z=float(m[2]), lw=float(m[3]), stroke=tuple(map(int, m[4].split(","))),
                        fill=tuple(map(int, m[5].split(","))), subs=subs))
    return out

def poly(c, pts, close=False):
    c.move_to(*pts[0])
    for p in pts[1:]: c.line_to(*p)
    if close: c.close_path()

def floor_pattern(c, kind, base, alt, rnd):
    c.set_source_rgb(*base); c.paint()
    c.set_source_rgb(*alt)
    pat = PAL[kind][6]
    if pat == "marble":                                     # big checks with soft veins
        for r in range(0, 11):
            for q in range(0, 6):
                if (r + q) % 2 == 0: c.rectangle(q * 100, r * 100, 100, 100)
        c.fill()
        c.set_line_width(1.2); c.set_source_rgba(1, 1, 1, .10)
        for _ in range(26):
            x, y = rnd.uniform(0, W), rnd.uniform(0, H); c.move_to(x, y)
            for _ in range(5):
                x += rnd.uniform(-40, 40); y += rnd.uniform(10, 50); c.line_to(x, y)
            c.stroke()
    elif pat == "carpet":                                    # carpet tiles, each weave turned 90 degrees
        c.set_line_width(2.4)
        for r in range(0, 22):
            for q in range(0, 12):
                x0, y0 = q * 50, r * 50
                for k in range(0, 50, 7):
                    if (r + q) % 2: c.move_to(x0 + k, y0); c.line_to(x0 + k, y0 + 50)
                    else: c.move_to(x0, y0 + k); c.line_to(x0 + 50, y0 + k)
        c.stroke()
        c.set_source_rgba(0, 0, 0, .12); c.set_line_width(1)
        for x in range(0, W + 1, 50): c.move_to(x, 0); c.line_to(x, H)
        for y in range(0, H + 1, 50): c.move_to(0, y); c.line_to(W, y)
        c.stroke()
    elif pat.startswith("tiles"):
        s = int(pat[5:]); c.set_line_width(3)
        for x in range(0, W + 1, s): c.move_to(x, 0); c.line_to(x, H)
        for y in range(0, H + 1, s): c.move_to(0, y); c.line_to(W, y)
        c.stroke()
        if s == 60:                                           # raised floor: vent tiles
            c.set_source_rgba(0, 0, 0, .35)
            for _ in range(40):
                q, r = rnd.randrange(10), rnd.randrange(18)
                for k in range(5): c.rectangle(q * 60 + 10, r * 60 + 10 + k * 9, 40, 4)
            c.fill()
    elif pat == "planks":
        c.set_line_width(2.5)
        for i, y in enumerate(range(0, H + 1, 36)):
            c.move_to(0, y); c.line_to(W, y)
            for x in range(90 if i % 2 else 0, W + 1, 180): c.move_to(x, y); c.line_to(x, y + 36)
        c.stroke()
        c.set_source_rgba(1, 1, 1, .05); c.set_line_width(1)
        for _ in range(160):
            y = rnd.uniform(0, H); x = rnd.uniform(0, W); c.move_to(x, y); c.line_to(x + rnd.uniform(30, 90), y + rnd.uniform(-1, 1))
        c.stroke()
    elif pat.startswith("checker"):
        s = int(pat[7:])
        for r in range(0, H // s + 1):
            for q in range(0, W // s + 1):
                if (r + q) % 2 == 0: c.rectangle(q * s, r * s, s, s)
        c.fill()
    elif pat in ("concrete", "gravel"):
        n = 9000 if pat == "gravel" else 5000
        for _ in range(n):
            r = rnd.uniform(.6, 2.2); c.arc(rnd.uniform(0, W), rnd.uniform(0, H), r, 0, 2 * math.pi); c.new_sub_path()
        c.fill()
        if pat == "concrete":                                 # expansion joints and oil stains
            c.set_source_rgba(0, 0, 0, .25); c.set_line_width(2)
            for y in range(0, H, 212): c.move_to(0, y); c.line_to(W, y)
            c.move_to(300, 0); c.line_to(300, H); c.stroke()
    elif pat == "stripes":
        for x in range(0, W, 160): c.rectangle(x, 0, 80, H)
        c.fill()
        c.set_source_rgba(0, 0, 0, .25)
        for x in range(0, W, 40):
            for y in range(0, H, 40): c.arc(x + 20, y + 20, 2.5, 0, 2 * math.pi); c.new_sub_path()
        c.fill()
    # vignette toward the cabinet edges
    g = cairo.RadialGradient(300, 560, 150, 300, 560, 720)
    g.add_color_stop_rgba(0, 0, 0, 0, 0); g.add_color_stop_rgba(1, 0, 0, 0, .45)
    c.set_source(g); c.paint()

# ---- printed props (flat, outlined, a little transparent so they read as floor art) ----
INK = (0.08, 0.07, 0.10)
def outline(c, w=2.2): c.set_source_rgba(*INK, .55); c.set_line_width(w); c.stroke()
def shape_fill(c, col, a=.5): c.set_source_rgba(*col, a); c.fill_preserve()
def rrect(c, x, y, w, h, r=6):
    c.new_sub_path(); c.arc(x + w - r, y + r, r, -math.pi / 2, 0); c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi); c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2); c.close_path()
def plant(c, x, y, s=1):
    c.arc(x, y, 14 * s, 0, 2 * math.pi); shape_fill(c, rgb("8c5a36")); outline(c)
    for i in range(7):
        t = i * 2 * math.pi / 7; c.arc(x + 12 * s * math.cos(t), y + 12 * s * math.sin(t), 9 * s, 0, 2 * math.pi)
        shape_fill(c, rgb("5aa050"), .6); outline(c, 1.6)
def desk(c, x, y, rot=0):
    c.save(); c.translate(x, y); c.rotate(rot)
    rrect(c, -36, -20, 72, 40, 5); shape_fill(c, rgb("c4a878")); outline(c)
    rrect(c, -14, 4, 28, 10, 2); shape_fill(c, rgb("3c4250"), .7); outline(c, 1.5)       # monitor
    rrect(c, -16, -12, 32, 7, 2); shape_fill(c, rgb("eeeeee"), .7); outline(c, 1.2)      # keyboard
    c.arc(0, -34, 11, 0, 2 * math.pi); shape_fill(c, rgb("363a46")); outline(c)          # chair
    c.arc(26, -8, 4, 0, 2 * math.pi); shape_fill(c, rgb("ffffff"), .7); outline(c, 1)    # mug
    c.restore()
def paper(c, x, y, a):
    c.save(); c.translate(x, y); c.rotate(a); c.rectangle(-7, -9, 14, 18); shape_fill(c, rgb("f4f2e8"), .55); outline(c, 1); c.restore()
def footprints(c, x0, y0, x1, y1, n=8):
    c.new_path(); c.set_source_rgba(*rgb("78c050"), .35)
    for i in range(n):
        t = i / (n - 1); x = x0 + (x1 - x0) * t + (8 if i % 2 else -8); y = y0 + (y1 - y0) * t
        c.save(); c.translate(x, y); c.scale(1, 1.6); c.arc(0, 0, 5, 0, 2 * math.pi); c.restore(); c.fill()
def sign(c, text, x, y, size, col, a=.22, rot=0):
    c.save(); c.translate(x, y); c.rotate(rot); c.scale(1, -1)
    c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); c.set_font_size(size)
    e = c.text_extents(text)
    if e.width > 165: c.set_font_size(size * 165 / e.width); e = c.text_extents(text)   # fits between the slings
    c.move_to(-e.width / 2 - e.x_bearing, e.height / 2)
    c.set_source_rgba(*col, a); c.show_text(text); c.new_path(); c.restore()
def rug(c, x, y, w, h, col, border):
    rrect(c, x - w / 2, y - h / 2, w, h, 10); shape_fill(c, col, .45); outline(c)
    rrect(c, x - w / 2 + 8, y - h / 2 + 8, w - 16, h - 16, 6); c.set_source_rgba(*border, .5); c.set_line_width(3); c.stroke()
def puddle(c, x, y, s, col=None):
    col = col or rgb("6ab04c")
    c.new_path(); c.save(); c.translate(x, y); c.scale(s, s * .7)
    for dx, dy, r in ((0, 0, 14), (12, 4, 9), (-11, -3, 8), (4, -10, 7)): c.arc(dx, dy, r, 0, 2 * math.pi); c.new_sub_path()
    c.restore(); c.set_source_rgba(*col, .35); c.fill()

def box(c, x, y, w, h, col, rot=0, tape=True):
    c.save(); c.translate(x, y); c.rotate(rot); c.rectangle(-w / 2, -h / 2, w, h); shape_fill(c, col, .6); outline(c)
    if tape: c.rectangle(-3, -h / 2, 6, h); c.set_source_rgba(*rgb("d8c088"), .7); c.fill()
    c.restore()
def chair(c, x, y, col=None):
    c.arc(x, y, 10, 0, 2 * math.pi); shape_fill(c, col or rgb("363a46")); outline(c, 1.6)
def round_table(c, x, y, r, col, chairs=4):
    for i in range(chairs):
        t = i * 2 * math.pi / chairs + .4; chair(c, x + (r + 10) * math.cos(t), y + (r + 10) * math.sin(t))
    c.arc(x, y, r, 0, 2 * math.pi); shape_fill(c, col); outline(c)
def splat(c, x, y, s, col, a=.45):
    c.new_path(); c.save(); c.translate(x, y); c.scale(s, s)
    for i in range(9):
        t = i * 2 * math.pi / 9; r = 9 + (i * 37 % 7); c.arc(r * math.cos(t), r * math.sin(t), 4 + (i * 13 % 4), 0, 2 * math.pi); c.new_sub_path()
    c.arc(0, 0, 10, 0, 2 * math.pi); c.restore(); c.set_source_rgba(*col, a); c.fill()
def hazard(c, x, y, w, h, a=.35):
    c.save(); c.rectangle(x, y, w, h); c.clip(); c.set_source_rgba(*rgb("ffd23c"), a); c.paint()
    c.set_source_rgba(0, 0, 0, a); c.set_line_width(8)
    for k in range(-int(h) - 20, int(w) + 20, 22): c.move_to(x + k, y); c.line_to(x + k + h, y + h)
    c.stroke(); c.restore()
def rack(c, x, y, w, h, rnd):
    rrect(c, x, y, w, h, 3); shape_fill(c, rgb("1c2230"), .75); outline(c)
    for k in range(int(h // 12)):
        c.rectangle(x + 4, y + 4 + k * 12, w - 8, 8); c.set_source_rgba(*rgb("2a3346"), .8); c.fill()
        for j in range(3):
            c.arc(x + w - 10 - j * 6, y + 8 + k * 12, 1.6, 0, 2 * math.pi)
            c.set_source_rgba(*rnd.choice((rgb("40ff80"), rgb("40a0ff"), rgb("ff5040"))), .9); c.fill()
def dumbbell(c, x, y, rot):
    c.save(); c.translate(x, y); c.rotate(rot); c.rectangle(-14, -2, 28, 4); shape_fill(c, rgb("bbbbbb"), .7); outline(c, 1)
    for sx in (-16, 16): rrect(c, sx - 4, -8, 8, 16, 2); shape_fill(c, rgb("303030"), .8); outline(c, 1)
    c.restore()
def plate(c, x, y, r):
    c.arc(x, y, r, 0, 2 * math.pi); shape_fill(c, rgb("2a2a2a"), .75); outline(c); c.arc(x, y, r * .3, 0, 2 * math.pi); shape_fill(c, rgb("888888"), .8); outline(c, 1)
def ac_unit(c, x, y):
    rrect(c, x - 34, y - 28, 68, 56, 4); shape_fill(c, rgb("9aa0a8"), .7); outline(c)
    c.arc(x, y, 20, 0, 2 * math.pi); shape_fill(c, rgb("50555c"), .8); outline(c, 1.5)
    for i in range(4):
        t = i * math.pi / 2; c.move_to(x, y); c.line_to(x + 18 * math.cos(t), y + 18 * math.sin(t))
    c.set_source_rgba(*rgb("c8ccd2"), .8); c.set_line_width(3); c.stroke()
def putting_green(c, x, y):
    c.save(); c.translate(x, y); c.scale(1.4, 1); c.arc(0, 0, 40, 0, 2 * math.pi); c.restore(); shape_fill(c, rgb("4aa040"), .55); outline(c)
    c.arc(x + 20, y + 6, 4, 0, 2 * math.pi); c.set_source_rgba(0, 0, 0, .8); c.fill()
    c.move_to(x + 20, y + 6); c.line_to(x + 20, y + 40); c.set_source_rgba(1, 1, 1, .8); c.set_line_width(2); c.stroke()
    c.move_to(x + 20, y + 40); c.line_to(x + 38, y + 34); c.line_to(x + 20, y + 28); c.close_path(); c.set_source_rgba(*rgb("ff4040"), .85); c.fill()
def tray(c, x, y, rot):
    c.save(); c.translate(x, y); c.rotate(rot); rrect(c, -16, -11, 32, 22, 3); shape_fill(c, rgb("d06030"), .6); outline(c, 1.4)
    c.arc(-6, 0, 5, 0, 2 * math.pi); shape_fill(c, rgb("f0e0a0"), .8); outline(c, 1)
    c.arc(7, 2, 4, 0, 2 * math.pi); shape_fill(c, rgb("80c040"), .8); outline(c, 1); c.restore()

SIDE_L, SIDE_R = 200, 400            # the open floor either side of the stairs
def props(c, kind, accent, rnd):
    c.new_path()
    if kind == "lobby":
        rug(c, 300, 760, 150, 70, rgb("7a2a2a"), rgb("e0b860"))
        sign(c, "LOBBY", 300, 400, 56, rgb("f5dcaa"), .20)
        sign(c, "GROUND FLOOR · 9 TO 5", 300, 350, 18, rgb("f5dcaa"), .25)
        plant(c, 150, 960); plant(c, 450, 960); plant(c, 200, 600, .8); plant(c, 400, 600, .8)
        for x in (380, 410, 440): chair(c, x, 900, rgb("6a3030"))
        box(c, 230, 520, 34, 22, rgb("3a3028"), .3, tape=False)                  # a dropped briefcase
        footprints(c, 300, 260, 300, 560, 10)
        for _ in range(6): paper(c, rnd.choice((rnd.uniform(150, 240), rnd.uniform(360, 450))), rnd.uniform(620, 900), rnd.uniform(0, 3))
        puddle(c, 240, 300, 1.0); puddle(c, 390, 520, .8)
    elif kind == "cubicle":
        for x, y, r in ((198, 900, 0), (198, 810, math.pi), (402, 900, 0), (402, 810, math.pi)): desk(c, x, y, r)
        plant(c, 150, 975); plant(c, 450, 975)
        sign(c, "CUBICLE FARM", 300, 390, 40, rgb("e6d7b4"), .18)
        for _ in range(8): paper(c, rnd.choice((rnd.uniform(120, 230), rnd.uniform(370, 480))), rnd.uniform(650, 940), rnd.uniform(0, 3))
        footprints(c, 260, 260, 330, 520, 9)
    elif kind == "server":
        for x in (150, 410): rack(c, x, 700, 44, 230, rnd)
        for col, off in ((rgb("40ff80"), -6), (rgb("40a0ff"), 0), (rgb("ff5040"), 6)):        # cable runs to the stairs
            c.move_to(194, 760 + off); c.curve_to(240, 760 + off, 240, 520 + off, 300, 500 + off); c.curve_to(360, 520 + off, 360, 760 + off, 410, 760 + off)
            c.set_source_rgba(*col, .35); c.set_line_width(3); c.stroke()
        hazard(c, 90, 600, 60, 18)
        sign(c, "SERVER ROOM", 300, 390, 40, rgb("78dcff"), .18)
        sign(c, "AUTHORIZED PERSONNEL ONLY", 300, 350, 15, rgb("78dcff"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "conference":
        c.save(); c.translate(300, 820); c.scale(1, 2.2); c.arc(0, 0, 70, 0, 2 * math.pi); c.restore()   # the projector's light on the floor
        c.set_source_rgba(1, 1, .8, .06); c.fill()
        for x, y in ((200, 900), (200, 820), (200, 740), (400, 900), (400, 820), (400, 740)): chair(c, x, y, rgb("2c1c12"))
        box(c, 230, 520, 40, 30, rgb("e8c0a0"), .2, tape=False)                   # a donut box
        for dx in (-10, 0, 10): c.arc(230 + dx, 520, 5, 0, 2 * math.pi); shape_fill(c, rgb("d07a4a"), .8); outline(c, 1)
        for x, y in ((380, 540), (410, 500)): c.arc(x, y, 6, 0, 2 * math.pi); shape_fill(c, rgb("ffffff"), .6); outline(c, 1)
        sign(c, "CONFERENCE ROOM", 300, 390, 34, rgb("f0d296"), .18)
        sign(c, "MEETING IN PROGRESS", 300, 350, 16, rgb("f0d296"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "break":
        round_table(c, 190, 760, 24, rgb("e8e0d0")); round_table(c, 410, 760, 24, rgb("e8e0d0"))
        splat(c, 230, 540, 1.2, rgb("5a3010")); splat(c, 380, 500, .8, rgb("6ab04c"))
        c.arc(410, 760, 5, 0, 2 * math.pi); shape_fill(c, rgb("d07a4a"), .8); outline(c, 1)
        sign(c, "BREAK ROOM", 300, 390, 40, rgb("fff0d2"), .18)
        sign(c, "WASH YOUR OWN MUG", 300, 350, 16, rgb("fff0d2"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "copy":
        for x, y, r in ((190, 700, .1), (410, 700, -.15), (420, 735, .3)): box(c, x, y, 40, 28, rgb("e8e4d8"), r, tape=False)
        splat(c, 380, 520, 1.3, rgb("101010"), .4)                                 # toner
        for _ in range(14): paper(c, rnd.uniform(150, 450), rnd.uniform(480, 940), rnd.uniform(0, 3))
        sign(c, "COPY ROOM", 300, 390, 40, rgb("ffc878"), .18)
        sign(c, "PC LOAD LETTER", 300, 350, 16, rgb("ffc878"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "hr":
        for x, y, r in ((190, 860, .1), (200, 820, -.2), (410, 860, .2)): box(c, x, y, 36, 26, rgb("a88c60"), r)
        chair(c, 200, 740); chair(c, 400, 740); plant(c, 420, 960)
        sign(c, "HUMAN RESOURCES", 300, 390, 34, rgb("f0c8e6"), .18)
        sign(c, "HANG IN THERE", 300, 350, 16, rgb("f0c8e6"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "mail":
        for x, y, r in ((200, 520, .2), (230, 495, -.1), (400, 510, .4)): box(c, x, y, 34, 26, rgb("b08850"), r)
        hazard(c, 120, 440, 360, 14, .25)
        sign(c, "MAILROOM", 300, 390, 40, rgb("ffd23c"), .2)
        sign(c, "FRAGILE · THIS SIDE UP", 300, 350, 16, rgb("ffd23c"), .3)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "cafeteria":
        for x, y in ((190, 760), (410, 760)):
            rrect(c, x - 30, y - 60, 60, 120, 6); shape_fill(c, rgb("e8e0d0"), .5); outline(c)
        tray(c, 190, 790, .2); tray(c, 410, 730, -.3)
        for x, y, s_ in ((230, 520, 1.1), (390, 540, .9), (300, 470, .7)): splat(c, x, y, s_, rgb("6ab04c"))
        sign(c, "CAFETERIA", 300, 390, 40, rgb("fff0dc"), .2)
        sign(c, "TODAY'S SPECIAL: BRAINS", 300, 350, 16, rgb("fff0dc"), .3)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "gym":
        plate(c, 410, 740, 22); plate(c, 440, 790, 16); dumbbell(c, 200, 520, .4); dumbbell(c, 400, 500, -.3)
        rrect(c, 380, 820, 50, 110, 8); shape_fill(c, rgb("8040c0"), .45); outline(c)        # a yoga mat
        c.arc(230, 480, 7, 0, 2 * math.pi); shape_fill(c, rgb("40a0ff"), .7); outline(c, 1)  # a water bottle
        sign(c, "GYM", 300, 390, 56, rgb("aaff78"), .18)
        sign(c, "NO PAIN · NO BRAINS", 300, 340, 16, rgb("aaff78"), .28)
        footprints(c, 300, 260, 300, 520, 8)
    elif kind == "exec":
        for x in (190, 410): plant(c, x, 960)
        c.arc(420, 760, 22, 0, 2 * math.pi); shape_fill(c, rgb("3a70c0"), .55); outline(c)    # a globe
        c.arc(420, 760, 22, 0, 2 * math.pi); c.set_source_rgba(*rgb("60b050"), .5); c.set_line_width(6); c.stroke()
        putting_green(c, 178, 770)
        sign(c, "EXECUTIVE SUITE", 300, 330, 30, rgb("f0c85a"), .22)
        footprints(c, 300, 260, 300, 440, 6)
    elif kind == "roof":
        ac_unit(c, 150, 520); ac_unit(c, 450, 520)
        for x, y in ((210, 420), (400, 430)): c.arc(x, y, 12, 0, 2 * math.pi); shape_fill(c, rgb("707680"), .7); outline(c)
        puddle(c, 250, 600, 1.4, rgb("4a5a70")); puddle(c, 360, 860, 1.1, rgb("4a5a70"))
        hazard(c, 60, 300, 480, 12, .25)
        sign(c, "ROOF · HELIPAD", 300, 360, 30, rgb("ffa550"), .2)
        footprints(c, 300, 240, 300, 420, 6)

def rails(c, shp, body, edge):
    walls = [s for s in shp if abs(s["z"] + 19.5) < .05 and s["fill"][3] == 0]
    posts = [s for s in shp if abs(s["z"] + 19.0) < .05]
    for pass_ in ("shadow", "body"):
        for s in walls:
            for pts, closed in s["subs"]:
                if len(pts) < 2: continue
                c.save()
                if pass_ == "shadow": c.translate(3, -5); c.set_source_rgba(0, 0, 0, .45); c.set_line_width(15)
                else: c.set_source_rgb(*body); c.set_line_width(11)
                c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
                poly(c, pts, closed); c.stroke(); c.restore()
                if pass_ == "body":                                   # a soft top light along the rail
                    c.save(); c.translate(-1, 1.5); c.set_source_rgba(*edge, .35); c.set_line_width(3)
                    c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
                    poly(c, pts, closed); c.stroke(); c.restore()
    for s in posts:                                                   # shadows under the engine's posts
        pts = [p for sp, _ in s["subs"] for p in sp]
        cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts)
        c.arc(cx + 3, cy - 5, 9, 0, 2 * math.pi); c.set_source_rgba(0, 0, 0, .4); c.fill()

def stairs(c, shp, edge, body):
    for s in shp:
        if abs(s["z"] - 15.0) > .05 or s["fill"][3] == 0: continue
        pts = max((sp for sp, _ in s["subs"]), key=len)              # the outline, not the rungs
        if len(pts) < 3: continue
        c.save(); poly(c, pts, True); c.clip()
        y0 = min(p[1] for p in pts); y1 = max(p[1] for p in pts)
        c.set_source_rgb(*body); c.paint()
        for i, y in enumerate(range(int(y0), int(y1), 18)):            # treads, lit edge up, shadow under
            c.rectangle(0, y, W, 13); c.set_source_rgba(*edge, .30 + .25 * (i / max(1, (y1 - y0) / 18))); c.fill()
            c.rectangle(0, y - 3, W, 3); c.set_source_rgba(0, 0, 0, .45); c.fill()
        c.restore()
        poly(c, pts, True); c.set_source_rgba(0, 0, 0, .6); c.set_line_width(3); c.stroke()

def render(kind):
    cap, base, alt, body, edge, accent, _ = PAL[kind]
    shp = shapes(cap)
    outer = max((s for s in shp if abs(s["z"] + 20) < .05), key=lambda s: len(s["subs"][0][0]))["subs"][0][0]
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W * K, H * K)
    c = cairo.Context(surf)
    c.scale(K, -K); c.translate(0, -H)                                # cell points, y up (as SpriteKit)
    poly(c, outer, True); c.clip()
    rnd = random.Random(kind)
    floor_pattern(c, kind, rgb(base), rgb(alt), rnd)
    props(c, kind, rgb(accent), rnd)
    stairs(c, shp, rgb(edge), rgb(body))
    rails(c, shp, rgb(body), rgb(edge))
    # the cabinet's inner edge: a dark band just inside the outline
    c.set_source_rgba(0, 0, 0, .55); c.set_line_width(14); poly(c, outer, True); c.stroke()
    path = os.path.join(OUT, f"nta_floor_{kind}.png"); surf.write_to_png(path); print(path)

for k in (sys.argv[3:] or PAL): render(k)
