"""The Naturalist (Table 11): the pictures. A field journal in ink and watercolour, drawn over the table's own geometry
(nat_deck.py / nat_layout.py, through NatStationLayout.swift), so every line on the page is where the ball meets it.
  python3 tools/nat_art.py <out dir> [only,these]      then tools/nat_pack.py puts them in Assets.xcassets/NatArt
Fonts (Google Fonts, OFL): Caveat Brush, IM Fell English. Creatures: nat_creatures.py."""
import sys, os, re, math
import numpy as np, cv2, cairo
from scipy.ndimage import gaussian_filter
HERE = os.path.dirname(os.path.abspath(__file__)); S = 3; OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/nat'; os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)
src = open(os.path.join(HERE, '../GreyInvasionPinball/Naturalist/NatStationLayout.swift')).read()
G = {}
for m in re.finditer(r'static let (\w+)[^=\n]*= (.*?)(?=\n    static|\n    ///|\n    // MARK|\n}\s*$)', src, re.S):
    q = [(float(a), float(b)) for a, b in re.findall(r'CGPoint\(x: ([-\d.]+), y: ([-\d.]+)\)', m[2])]
    if m[1] in ('deckWalls', 'deckHeronFaces'):
        G[m[1]] = [[(float(a), float(b)) for a, b in re.findall(r'CGPoint\(x: ([-\d.]+), y: ([-\d.]+)\)', w)] for w in re.findall(r'\[\s*CGPoint.*?\]', m[2], re.S)]
    elif q: G[m[1]] = q if len(q) > 1 else q[0]
INK = (0.17, 0.12, 0.09); SEPIA = (0.36, 0.24, 0.15)
SKY, CAVE, POND, GROVE, OCHRE = (0.36, 0.62, 0.84), (0.47, 0.36, 0.60), (0.12, 0.55, 0.56), (0.42, 0.60, 0.24), (0.86, 0.62, 0.27)
W, H = 640, 1360

def noise(h, w, scale, seed, octaves=3):
    r = np.random.default_rng(seed); out = np.zeros((h, w), np.float32); amp = 1.0; tot = 0
    for o in range(octaves):
        c = max(2, int(scale / 2 ** o)); g = r.random((h // c + 3, w // c + 3)).astype(np.float32)
        out += amp * cv2.resize(g, (w + c, h + c), interpolation=cv2.INTER_CUBIC)[:h, :w]; tot += amp; amp *= .5
    return out / tot

class Page:
    """An RGBA picture in table points: box = (x, y, w, h), origin bottom-left as in the game."""
    def __init__(p, box, scale=S, paper=None):
        p.x, p.y, p.w, p.h = box; p.s = scale; p.pw, p.ph = round(p.w * scale), round(p.h * scale)
        p.a = np.zeros((p.ph, p.pw, 4), np.float32)              # premultiplied RGBA
        if paper is not None: p.a[..., :3] = paper; p.a[..., 3] = 1
    def ctx(p):
        sf = cairo.ImageSurface(cairo.FORMAT_ARGB32, p.pw, p.ph); c = cairo.Context(sf)
        c.scale(p.s, -p.s); c.translate(-p.x, -p.y - p.h); c.set_line_cap(1); c.set_line_join(1); return sf, c
    def arr(p, sf): sf.flush(); return np.ndarray((p.ph, p.pw, 4), np.uint8, sf.get_data())[..., [2, 1, 0, 3]].astype(np.float32) / 255
    def mask(p, draw):
        sf, c = p.ctx(); c.set_source_rgba(1, 1, 1, 1); draw(c); return p.arr(sf)[..., 3]
    def over(p, rgba): p.a = rgba + p.a * (1 - rgba[..., 3:])
    def small(p, f):
        """Runs the drawing on a surface just big enough for it: (pixels, x, y), or None if nothing lands on the page."""
        rec = cairo.RecordingSurface(cairo.CONTENT_COLOR_ALPHA, None); c = cairo.Context(rec); c.scale(p.s, -p.s); c.translate(-p.x, -p.y - p.h); c.set_line_cap(1); c.set_line_join(1); f(c)
        x, y, w, h = rec.ink_extents(); x0, y0, x1, y1 = max(0, int(x) - 2), max(0, int(y) - 2), min(p.pw, int(x + w) + 3), min(p.ph, int(y + h) + 3)
        if x1 <= x0 or y1 <= y0: return None
        sf = cairo.ImageSurface(cairo.FORMAT_ARGB32, x1 - x0, y1 - y0); k = cairo.Context(sf); k.set_source_surface(rec, -x0, -y0); k.paint(); sf.flush()
        return np.ndarray((y1 - y0, x1 - x0, 4), np.uint8, sf.get_data())[..., [2, 1, 0, 3]].astype(np.float32) / 255, x0, y0
    def draw(p, f):
        r = p.small(f)
        if r is None: return
        q, x, y = r; h, w = q.shape[:2]; a = p.a[y:y + h, x:x + w]; a[...] = q + a * (1 - q[..., 3:])
    def wash(p, draw, color, strength=.55, seed=1, rough=2.2, edge=.35, glaze=True, bleed=0.):
        """Watercolour: a wobbly edge where pigment gathers, blooms inside. glaze: multiplies what is below, like paint on paper."""
        r = p.small(lambda c: (c.set_source_rgba(1, 1, 1, 1), draw(c)))
        if r is None: return
        q, qx, qy = r; pad = int(p.s * (6 + bleed * 2.5)); y0, y1, x0, x1 = max(0, qy - pad), min(p.ph, qy + q.shape[0] + pad), max(0, qx - pad), min(p.pw, qx + q.shape[1] + pad)
        m = np.zeros((y1 - y0, x1 - x0), np.float32); m[qy - y0:qy - y0 + q.shape[0], qx - x0:qx - x0 + q.shape[1]] = q[..., 3]; h, w = m.shape; k = p.s
        dx, dy = [(noise(h, w, 22 * k / 3, seed + i, 3) - .5) * 2 * rough * k * 2 for i in (0, 50)]
        gy, gx = np.mgrid[0:h, 0:w].astype(np.float32); m = cv2.remap(m, gx + dx, gy + dy, cv2.INTER_LINEAR)
        if bleed: m = gaussian_filter(m, bleed * k)
        inner = gaussian_filter(m, 2.2 * k); rim = np.clip((m - inner) * 2.2, 0, 1) if not bleed else 0
        d = m * strength * (.62 + .76 * noise(h, w, 60 * k / 3, seed + 7, 4)) * (.93 + .14 * noise(h, w, 4, seed + 9, 1)) + rim * edge * strength * 1.5
        d = np.clip(d, 0, 1)[..., None]; c = np.array(color, np.float32); a = p.a[y0:y1, x0:x1]
        if glaze: a[..., :3] *= 1 - d * (1 - c)
        else: a[...] = np.concatenate([c * d, d], -1) + a * (1 - d)
    def save(p, name):
        a = np.clip(p.a, 0, 1); rgb = np.where(a[..., 3:] > 1e-4, a[..., :3] / np.maximum(a[..., 3:], 1e-4), 0)
        o = (np.concatenate([rgb[..., ::-1], a[..., 3:]], -1) * 255 + .5).astype(np.uint8)
        cv2.imwrite(f'{OUT}/{name}.png', o if p.a[..., 3].min() < .999 else o[..., :3], [cv2.IMWRITE_PNG_COMPRESSION, 6]); print(name, o.shape)

def resample(pts, step=5.):
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        n = max(1, int(math.dist(a, b) / step)); out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(1, n + 1)]
    return out
def path(c, pts, close=False):
    c.move_to(*pts[0]); [c.line_to(*q) for q in pts[1:]]
    if close: c.close_path()
def ink(c, pts, w=1.6, color=INK, a=.92, wob=.45, close=False, seed=None):
    """A pen line by hand: it wanders a little and presses unevenly."""
    r = np.random.default_rng(abs(int(seed)) if seed is not None else int(abs(pts[0][0] * 7 + pts[-1][1] * 13)) % 99991)
    if close: pts = list(pts) + [pts[0]]
    q = resample(pts); n = len(q)
    if n < 2: return
    j = gaussian_filter(r.normal(size=(n, 2)), (1.6, 0)) * wob * 1.9; pr = gaussian_filter(r.normal(size=n), 3) * .55
    q = [(x + j[i, 0], y + j[i, 1]) for i, (x, y) in enumerate(q)]; c.set_source_rgba(*color, a)
    for i in range(n - 1): c.set_line_width(max(.35, w * (1 + pr[i]))); c.move_to(*q[i]); c.line_to(*q[i + 1]); c.stroke()
def circle(x, y, r, n=48, a0=0): return [(x + r * math.cos(a0 + 2 * math.pi * i / n), y + r * math.sin(a0 + 2 * math.pi * i / n)) for i in range(n)]
def text(c, s, x, y, size, font='Caveat Brush', color=INK, a=.9, angle=0, center=True, italic=False):
    c.save(); c.translate(x, y); c.rotate(angle); c.scale(1, -1); c.select_font_face(font, 1 if italic else 0, 0); c.set_font_size(size)
    e = c.text_extents(s); c.move_to(-e.width / 2 - e.x_bearing if center else 0, -e.y_bearing / 2 - (e.height + e.y_bearing) / 2 if center else 0)
    c.set_source_rgba(*color, a); c.show_text(s); c.restore()
def bezier(p0, p1, p2, n=24): return [((1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0], (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1]) for t in np.linspace(0, 1, n)]
def leaf_shape(x, y, l, w, a):
    ca, sa = math.cos(a), math.sin(a); f = lambda u, v: (x + u * ca - v * sa, y + u * sa + v * ca)
    top = [f(l * t, w * math.sin(math.pi * t ** .8)) for t in np.linspace(0, 1, 14)]; bot = [f(l * t, -w * math.sin(math.pi * t ** .8)) for t in np.linspace(1, 0, 14)]
    return top + bot[1:-1], f
def leaf(p, x, y, l, w, a, color, st=.6, seed=0, veins=True, line=1.):
    sh, f = leaf_shape(x, y, l, w, a); p.wash(lambda c: (path(c, sh, True), c.fill()), color, st, seed=seed, rough=.6)
    def d(c):
        ink(c, sh, line, SEPIA, .8, .25, True, seed); ink(c, [f(0, 0), f(l * .95, 0)], line * .8, SEPIA, .7, .2, seed=seed + 1)
        if veins:
            for t in np.arange(.2, .85, .16):
                for s in (1, -1): ink(c, [f(l * t, 0), f(l * (t + .13), s * w * .72 * math.sin(math.pi * (t + .1) ** .8))], line * .5, SEPIA, .55, .1, seed=seed + int(t * 50))
    p.draw(d)
def fern(p, x, y, l, a, color, seed=0, bend=.5, st=.6):
    n = 15; pts = []; th = a; X, Y = x, y
    for i in range(n): pts.append((X, Y, th)); X += l / n * math.cos(th); Y += l / n * math.sin(th); th += bend / n
    def d(c):
        ink(c, [q[:2] for q in pts], 1.1, SEPIA, .8, .2, seed=seed)
    for i, (X, Y, th) in enumerate(pts[1:]):
        k = math.sin(math.pi * (.12 + .88 * (1 - i / n)) * .55) * l * .27
        for s in (1, -1):
            sh, _ = leaf_shape(X, Y, k, k * .17, th + s * 1.05); p.wash(lambda c: (path(c, sh, True), c.fill()), color, st, seed=seed + i * 3 + s, rough=.4)
            p.draw(lambda c: ink(c, sh, .55, SEPIA, .6, .12, True, seed + i))
    p.draw(d)
def rock(p, x, y, r, color, seed, squash=.75, st=.75, base=(.82, .78, .72)):
    q = np.random.default_rng(seed); k = 9; sh = [(x + r * (.85 + .3 * q.random()) * math.cos(t), y + r * squash * (.85 + .3 * q.random()) * math.sin(t)) for t in np.linspace(0, 2 * math.pi, k, endpoint=False)]
    sm = []                                                       # round the corners
    for i in range(k): a, b, d = sh[i - 1], sh[i], sh[(i + 1) % k]; sm += bezier(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), b, ((b[0] + d[0]) / 2, (b[1] + d[1]) / 2), 5)[:-1]
    f = lambda c: (path(c, sm, True), c.fill()); p.draw(lambda c: (c.set_source_rgba(*base, 1), f(c))); p.wash(f, color, st, seed=seed, rough=.4, edge=.5)
    p.wash(lambda c: (path(c, [(u, v - r * .1) for u, v in sm if v < y + r * .1] + [(x + r * .5, y - r * .05), (x - r * .5, y - r * .1)], True), c.fill()), tuple(v * .6 for v in color), st * .6, seed=seed + 3, rough=.5)
    p.draw(lambda c: (ink(c, sm, 1.3, INK, .9, .25, True, seed), ink(c, [(x - r * .4, y + r * .3 * squash), (x - r * .05, y + r * .42 * squash)], .7, INK, .5, .2, seed=seed)))

def paper(h, w, base=(.955, .90, .775), seed=3):
    n = noise(h, w, 420, seed, 5); f = noise(h, w, 5, seed + 1, 2); g = np.random.default_rng(seed).normal(size=(h, w)).astype(np.float32)
    v = 1 - .09 * (n - .5) * 2 - .03 * (f - .5) + .011 * gaussian_filter(g, .8)
    return np.stack([np.clip(v * b * (1 - k * (n - .5)), 0, 1) for b, k in zip(base, (0, .05, .16))], -1).astype(np.float32)

def page():
    p = Page((0, 0, W, H), S, paper(H * S, W * S)); outer = G['outerWall']; field = lambda c: (path(c, outer, True), c.fill(), c.rectangle(20, 30, 560, 200), c.fill())
    fm = p.mask(field)
    # ruled faintly, as a notebook is
    p.draw(lambda c: [(c.set_source_rgba(.35, .5, .6, .13), c.set_line_width(.5), c.move_to(0, y), c.line_to(W, y), c.stroke()) for y in range(8, H, 17)])
    # habitats, wet in wet
    B = lambda pts: (lambda c: (path(c, pts, True), c.fill()))
    p.wash(B([(18, 760), (75, 780), (75, 1010), (150, 1010), (150, 1140), (60, 1160), (110, 1280), (260, 1340), (470, 1340), (640, 1240), (640, 1340), (0, 1340), (0, 760)]), SKY, .62, 21, 5, .2, bleed=11)
    p.wash(B([(15, 545), (85, 610), (210, 600), (180, 700), (120, 800), (20, 800)]), SKY, .42, 23, 6, .2, bleed=14)
    p.wash(B([(140, 830), (215, 830), (215, 1010), (300, 1090), (420, 1020), (420, 1270), (330, 1330), (120, 1310), (60, 1160), (140, 1000)]), CAVE, .95, 25, 5, .2, bleed=8)
    p.wash(B([(150, 650), (245, 640), (240, 820), (130, 820)]), CAVE, .42, 27, 6, .2, bleed=13)
    p.wash(B([(262, 640), (338, 640), (352, 860), (248, 860)]), OCHRE, .55, 29, 6, .2, bleed=13)
    p.wash(B([(262, 870), (338, 870), (338, 1035), (300, 1050), (262, 1035)]), (.30, .19, .12), .9, 30, 1, .3)
    p.wash(B([(345, 650), (450, 640), (480, 810), (386, 815)]), POND, .46, 31, 6, .2, bleed=13)
    p.wash(B([(455, 600), (585, 540), (585, 830), (510, 820)]), GROVE, .52, 33, 6, .2, bleed=13)
    p.wash(B([(518, 815), (584, 815), (584, 1100), (560, 1190), (440, 1250), (455, 990), (518, 965)]), GROVE, .80, 35, 5, .25, bleed=11)
    p.wash(B([(410, 805), (455, 805), (455, 1000), (410, 1010)]), (.62, .44, .28), .8, 37, 1.5, .3)
    p.wash(B([(150, 90), (450, 90), (430, 560), (300, 620), (170, 560)]), (.88, .72, .45), .20, 39, 8, .2, bleed=26)
    p.wash(B([(20, 60), (190, 60), (150, 260), (70, 330), (20, 520)]), GROVE, .26, 41, 8, .3, bleed=16)
    p.wash(B([(410, 60), (580, 60), (580, 520), (530, 330), (450, 260)]), POND, .22, 43, 8, .3, bleed=16)
    # clouds and birds in the arch
    def cloud(x, y, k, sd):
        m = lambda c: [(c.arc(x + dx * k, y + dy * k, r * k, 0, 7), c.fill()) for dx, dy, r in ((-22, 0, 11), (-8, 6, 15), (9, 5, 13), (23, 0, 9), (0, -3, 13))]
        h = p.mask(m) * fm; p.a[..., :3] += (np.array([.99, .98, .94]) - p.a[..., :3]) * (gaussian_filter(h, 2) * .8)[..., None]
        p.draw(lambda c: [ink(c, [(x + (dx + r * math.cos(t)) * k, y + (dy + r * math.sin(t)) * k) for t in np.linspace(a, b, 9)], .9, (.25, .35, .45), .7, .2, seed=sd + i) for i, (dx, dy, r, a, b) in enumerate(((-22, 0, 11, 1.6, 4.2), (-8, 6, 15, .6, 2.6), (9, 5, 13, .1, 1.9), (23, 0, 9, -1.2, 1.4)))])
    cloud(85, 1235, .9, 3); cloud(46, 905, .62, 5); cloud(470, 1285, 1., 7); cloud(545, 1215, .6, 9); cloud(58, 690, .5, 11)
    p.draw(lambda c: [ink(c, bezier((x - 9 * k, y + 4 * k), (x - 4 * k, y + 7 * k), (x, y)) + bezier((x, y), (x + 4 * k, y + 7 * k), (x + 9 * k, y + 4 * k)), 1.1, INK, .8, .1, seed=int(x)) for x, y, k in ((165, 1290, 1), (190, 1300, .7), (520, 1255, .8), (45, 965, .7), (57, 845, .8), (110, 640, .7), (128, 655, .5))])
    # inside the culvert: strata and little crystals
    p.draw(lambda c: [ink(c, [(152 + 3 * i, y), (180, y + 5 - i), (208 - 3 * i, y - 2)], .7, (.2, .12, .3), .4, .5, seed=y) for i, y in enumerate(range(860, 985, 24))])
    # the lower table: a sketchbook's margin
    fern(p, 28, 40, 135, 1.45, GROVE, 60, -.6); fern(p, 150, 36, 95, 1.9, (.50, .60, .28), 90, .6, .45); fern(p, 215, 34, 60, 2.2, (.44, .58, .24), 95, .4, .45); fern(p, 572, 66, 150, 1.95, (.30, .55, .45), 120, .5); fern(p, 455, 60, 90, 1.15, (.36, .56, .40), 150, -.6, .45)
    # paw prints wander up the middle
    def paw(c, x, y, a, k=1.):
        c.save(); c.translate(x, y); c.rotate(a); c.set_source_rgba(.40, .25, .14, .42)
        for u, v, r, s in ((0, -2, 4.6, .85), (-4.6, 4.2, 1.9, 1), (-1.6, 6.4, 1.9, 1), (1.8, 6.4, 1.9, 1), (4.8, 4.2, 1.9, 1)): c.save(); c.translate(u * k, v * k); c.scale(1, s); c.arc(0, 0, r * k, 0, 7); c.fill(); c.restore()
        c.restore()
    tr = bezier((250, 170), (170, 420), (250, 610), 15); p.draw(lambda c: [paw(c, x + (6 if i % 2 else -6), y, math.atan2(tr[min(i + 1, 14)][1] - tr[max(i - 1, 0)][1], tr[min(i + 1, 14)][0] - tr[max(i - 1, 0)][0]) - 1.57, .8) for i, (x, y) in enumerate(tr) if not (285 < y < 330 or 340 < y < 365 or 408 < y < 575)])
    # compass rose round the surveyed lamps
    cx, cy = 300, 492
    p.wash(lambda c: (c.arc(cx, cy, 63, 0, 7), c.fill()), (.93, .80, .55), .55, 61, 1.2, .5)
    def rose(c):
        ink(c, circle(cx, cy, 63), 1.4, SEPIA, .85, .4, True, 1); ink(c, circle(cx, cy, 59), .6, SEPIA, .7, .3, True, 2)
        for i in range(32): a = i * math.pi / 16; r = 57 if i % 4 else 54; ink(c, [(cx + r * math.cos(a), cy + r * math.sin(a)), (cx + 59 * math.cos(a), cy + 59 * math.sin(a))], .6, SEPIA, .7, 0)
        for i in range(4):
            a = i * math.pi / 2 + math.pi / 2; tip = (cx + 52 * math.cos(a), cy + 52 * math.sin(a)); s1 = [(cx + 9 * math.cos(a + d), cy + 9 * math.sin(a + d)) for d in (.785, -.785)]
            for k, q in enumerate(s1): path(c, [(cx, cy), q, tip], True); c.set_source_rgba(*(SEPIA if k else (.93, .85, .68)), .85); c.fill(); ink(c, [(cx, cy), q, tip], .8, INK, .85, .15, True)
    p.draw(rose); p.draw(lambda c: text(c, 'N', cx, cy + 71, 13, 'IM FELL English', SEPIA))
    p.draw(lambda c: (text(c, 'The Naturalist', 300, 308, 31, 'IM FELL English', INK, .92, 0, True, True), ink(c, bezier((232, 288), (300, 280), (368, 289)), 1, SEPIA, .8, .3)))
    p.draw(lambda c: text(c, 'two catches, one expedition', 300, 419, 10.5, 'Caveat Brush', SEPIA, .8))
    p.draw(lambda c: text(c, 'ball save', 300, 98, 11, 'Caveat Brush', SEPIA, .85))
    # a ladybird and notes in the margins
    # solid blocks: rock between sky and cave, timber under the station, trees between pond and grove
    def block(pts, color, sd, st=.8):
        sh = [(x + 5, y - 6) for x, y in pts]; p.wash(B(sh), (.35, .27, .22), .5, sd + 5, .8, .1, bleed=1.4)
        p.draw(lambda c: (B(pts)(c.set_source_rgba(.93, .87, .75, 1) or c))); p.wash(B(pts), color, st, sd, .8, .5)
    ld, st_, rd = G['leftDivider'][:-1], G['station'][:-1], G['rightDivider'][:-1]
    block(ld, (.60, .55, .62), 201); block(st_, (.80, .62, .40), 203, .75); block(rd, (.42, .58, .28), 205, .9)
    lm = p.mask(B(ld)); q = Page((0, 0, W, H)); q.a[:] = 0
    r = np.random.default_rng(4)
    for i in range(26):
        x, y = r.uniform(74, 148), r.uniform(800, 990); rock(q, x, y, r.uniform(9, 16), [(.55, .50, .60), (.62, .58, .60), (.48, .43, .56)][i % 3], 300 + i, st=.7, base=(.88, .85, .84))
    p.over(q.a * lm[..., None])
    rm = p.mask(B(rd)); q = Page((0, 0, W, H))
    for i in range(34):
        x, y = r.uniform(458, 520), 990 - i * 5.4; leaf(q, x, y, r.uniform(20, 30), r.uniform(6, 9), r.uniform(.4, 2.7), [(.35, .55, .22), (.50, .63, .25), (.28, .47, .26)][i % 3], .85, 400 + i, True, .7)
    p.over(q.a * rm[..., None])
    p.draw(lambda c: [ink(c, [(212 + i, 850 + 14 * i), (258, 885 + 12 * i)], .8, SEPIA, .6, .3) for i in range(0, 10)] and None)
    p.draw(lambda c: [ink(c, [(342, 886 + 13 * i), (392 + i * 1.6, 836 + 15 * i)], .8, SEPIA, .6, .3) for i in range(0, 10)] and None)
    boardwalk(p, 800, False)
    # beyond the walls: the page's worn border
    edge = 1 - fm; sh = gaussian_filter(edge, 5 * S); p.a[..., :3] *= (1 - .45 * sh * fm)[..., None]
    lane = p.mask(lambda c: (c.rectangle(580, 60, 45, 1030), c.fill())); p.a[..., :3] *= 1 - lane[..., None] * (1 - np.array([.93, .82, .62])) * .9
    out = np.clip(edge - lane, 0, 1); lea = np.array([.40, .25, .16]) * (.75 + .5 * noise(H * S, W * S, 26, 71, 3))[..., None]
    p.a[..., :3] = p.a[..., :3] * (1 - out[..., None]) + lea * out[..., None]
    st1 = resample([(x + (6 if x < 320 else -0) * 0, y) for x, y in outer], 9)
    # the shooter lane is a surveyor's tape
    p.draw(lambda c: [(ink(c, [(625, y), (625 - (16 if i % 5 == 0 else 8), y)], .9, (.55, .12, .10) if i % 5 == 0 else INK, .8, .1), i % 5 == 0 and text(c, str(i * 2), 598, y, 9, 'IM FELL English', INK, .75)) for i, y in enumerate(range(230, 1080, 14))] and None)
    # rails: a dark twig with a light along it
    def rail(pts, close=False, w=5.2, sd=0):
        q = list(pts) + ([pts[0]] if close else [])
        def d(c):
            c.set_source_rgba(.12, .07, .04, .28); c.set_line_width(w + 2); path(c, [(x + 2.5, y - 3.5) for x, y in q]); c.stroke()
            ink(c, q, w, (.20, .12, .07), 1, .15, seed=sd); ink(c, q, w * .55, (.45, .29, .17), 1, .12, seed=sd); ink(c, [(x - .8, y + 1) for x, y in q], w * .17, (.86, .68, .46), .9, .1, seed=sd)
        p.draw(d)
    rail(outer, sd=1)
    for i, k in enumerate(('rightWall', 'shooterLaneWall', 'laneGuideLeft', 'laneGuideRight', 'leftKnee', 'rampLip')): rail(G[k], sd=2 + i)
    for i, b in enumerate((ld, st_, rd)): rail(b, True, sd=12 + i)
    rail(G['branch'], w=6, sd=20); rail(G['launchGate'], w=3.4, sd=21)
    # slings: two big leaves with a rubber vein
    for k, (t, co, ti) in enumerate((G['slingLeft'], G['slingRight'])):
        tri = [t, co, ti]; p.draw(lambda c: (B([(x + 4, y - 5) for x, y in tri])(c.set_source_rgba(.15, .1, .05, .25) or c)))
        p.draw(lambda c: B(tri)(c.set_source_rgba(.93, .88, .74, 1) or c)); p.wash(B(tri), GROVE if k == 0 else (.24, .56, .50), .95, 500 + k, .5, .6)
        mid = ((t[0] + ti[0]) / 2, (t[1] + ti[1]) / 2)
        p.draw(lambda c: (ink(c, [co, (co[0] + (mid[0] - co[0]) * .9, co[1] + (mid[1] - co[1]) * .9)], 1.2, INK, .7, .2),
                          [ink(c, [(co[0] + (mid[0] - co[0]) * u, co[1] + (mid[1] - co[1]) * u), (co[0] + (e[0] - co[0]) * min(.93, u + .42) + (mid[0] - co[0]) * .06, co[1] + (e[1] - co[1]) * min(.93, u + .42) + (mid[1] - co[1]) * .06)], .7, INK, .55, .2) for u in (.15, .35, .55) for e in (t, ti)],
                          ink(c, [t, co, ti], 3.6, (.24, .14, .08), 1, .2), ink(c, [ti, t], 5, (.70, .20, .13), 1, .1), ink(c, [(ti[0], ti[1] + 1), (t[0], t[1] + 1)], 1.2, (.97, .62, .48), .9, .1)))
    def pin(x, y, r, col=(.80, .62, .30)):
        def d(c):
            c.set_source_rgba(.1, .06, .03, .35); c.arc(x + 1.8, y - 2.4, r + .6, 0, 7); c.fill()
            g = cairo.RadialGradient(x - r * .35, y + r * .35, 0, x, y, r * 1.1); g.add_color_stop_rgb(0, 1, .96, .8); g.add_color_stop_rgb(.35, *col); g.add_color_stop_rgb(1, *[v * .45 for v in col]); c.set_source(g); c.arc(x, y, r, 0, 7); c.fill()
            c.set_source_rgba(*INK, .9); c.set_line_width(.9); c.arc(x, y, r, 0, 7); c.stroke()
        p.draw(d)
    for k in ('laneGuidePostLeft', 'laneGuidePostRight', 'outlanePostLeft', 'outlanePostRight'): pin(*G[k], 6)
    for q in G['mouthPosts']: pin(*q, 6.5)
    for s in ('slingLeft', 'slingRight'):
        for q, r_ in zip(G[s], (8, 6.5, 7)): pin(*q, r_, (.78, .74, .68))
    # ---- inserts, unlit: the same places as NatLook.Lamp
    sL, sR = (243, 214), (357, 214); L = dict(sky=(sR, (46, 790)), cave=(sR, (180, 830)), station=((300, 214), (300, 880)), pond=(sL, (432, 805)), grove=(sL, (552, 820)))
    col = dict(sky=SKY, cave=CAVE, station=OCHRE, pond=POND, grove=GROVE); at = lambda s, y: (L[s][0][0] + (L[s][1][0] - L[s][0][0]) * (y - L[s][0][1]) / (L[s][1][1] - L[s][0][1]), y)
    def insert(x, y, r, color, sd):
        p.a_ = None; p.draw(lambda c: (c.set_source_rgba(.97, .93, .83, .95), c.arc(x, y, r, 0, 7), c.fill())); p.wash(lambda c: (c.arc(x, y, r, 0, 7), c.fill()), color, .42, sd, .3, .8)
        p.draw(lambda c: ink(c, circle(x, y, r), 1.5, INK, .9, .22, True, sd))
    for s in L:
        x, y = at(s, 760 if s == 'station' else 745 if s == 'sky' else 725); a = math.atan2(L[s][1][1] - L[s][0][1], L[s][1][0] - L[s][0][0]) - math.pi / 2
        ar = [(x + u * math.cos(a) - v * math.sin(a), y + u * math.sin(a) + v * math.cos(a)) for u, v in ARROW]
        p.draw(lambda c: B(ar)(c.set_source_rgba(.97, .93, .83, .95) or c)); p.wash(B(ar), col[s], .45, 600 + len(s), .3, .8); p.draw(lambda c: ink(c, ar, 1.6, INK, .92, .25, True, 5))
        if s != 'station':
            for i in range(3): insert(*at(s, (640 if s == 'sky' else 668) - 25 * i), 9.5, col[s], 610 + i + len(s) * 4)
    for (h, a) in (('sky', 135), ('cave', 225), ('grove', 45), ('pond', 315)): insert(300 + 40 * math.cos(math.radians(a)), 492 + 40 * math.sin(math.radians(a)), 16.5, col[h], 640 + a)
    for i, (x, t) in enumerate(((47, 'N'), (103.5, 'O'), (496.5, 'T'), (553, 'E'))): insert(x, 425, 15.5, OCHRE, 660 + i); p.draw(lambda c: text(c, t, x, 425, 21, 'IM FELL English', INK, .9))
    for x in (47, 553): insert(x, 365, 13.5, (.85, .35, .28), 670); p.draw(lambda c: ([ink(c, [(x - 8 + 5 * j, 371 - abs(j - 1.5) * 1.2), (x - 4 + 2.8 * j, 357)], .8, INK, .8, .1) for j in range(4)], [ink(c, [(x - 9 + j, 369 - 5 * j), (x + 9 - j, 369 - 5 * j)], .8, INK, .8, .1) for j in range(3)]) and None)
    for i in range(5): insert(236 + 32 * i, 352, 13, OCHRE, 680 + i); p.draw(lambda c: text(c, f'{i + 2}x', 236 + 32 * i, 352, 13.5, 'IM FELL English', INK, .85))
    for i in range(2): insert(284 + 32 * i, 401, 11, (.85, .35, .28), 690 + i)
    insert(300, 128, 19.5, (.85, .35, .28), 695); p.draw(lambda c: (ink(c, [(300 + 10 * math.cos(t), 128 + 10 * math.sin(t)) for t in np.linspace(.6, 5.6, 20)], 1.6, INK, .85, .1), ink(c, [(312, 137), (308.5, 133), (314, 131.5)], 1.6, INK, .85, .1)))
    # icons in the compass
    def icon(c, h, x, y):
        k = 1.
        if h == 'sky': ink(c, bezier((x - 10, y + 2), (x - 4, y + 9), (x, y - 2)) + bezier((x, y - 2), (x + 4, y + 9), (x + 10, y + 2)), 1.7, INK, .85, .1)
        if h == 'cave': ink(c, [(x - 7, y - 7), (x - 4, y + 3), (x, y + 9), (x + 5, y + 2), (x + 7, y - 7)], 1.5, INK, .85, .1, True); ink(c, [(x, y + 9), (x - 1, y - 7)], .9, INK, .7, .1)
        if h == 'pond': [ink(c, [(x - 9 + 18 * t, y + d + 2 * math.sin(t * 12)) for t in np.linspace(0, 1, 14)], 1.4, INK, .85, .05) for d in (5, 0, -5)]
        if h == 'grove': sh, f = leaf_shape(x - 8, y - 7, 21, 5.5, .75); ink(c, sh, 1.4, INK, .85, .1, True); ink(c, [f(-2, 0), f(18, 0)], 1, INK, .8, .1)
    p.draw(lambda c: [icon(c, h, 300 + 40 * math.cos(math.radians(a)), 492 + 40 * math.sin(math.radians(a))) for h, a in (('sky', 135), ('cave', 225), ('grove', 45), ('pond', 315))] and None)
    # names of the lanes, written on the blocks
    def tag(t, x, y, size, a, color):
        w = len(t) * size * .40 + 12
        def d(c):
            c.save(); c.translate(x, y); c.rotate(a); c.set_source_rgba(.1, .06, .03, .3); c.rectangle(-w / 2 + 2, -size * .62 - 2.5, w, size * 1.24); c.fill(); c.set_source_rgba(.985, .95, .86, 1); c.rectangle(-w / 2, -size * .62, w, size * 1.24); c.fill(); c.restore()
        p.draw(d); p.draw(lambda c: text(c, t, x, y, size, 'Caveat Brush', tuple(v * .55 for v in color), 1, a))
    tag('SKY', 46, 800, 16, 0, SKY); tag('CAVE', 180, 835, 16, 0, CAVE); tag('POND', 432, 812, 16, 0, POND); tag('GROVE', 551, 806, 16, 0, GROVE)
    p.save('nat_page')
ARROW = [(0, 19), (15, 2), (6.5, 2), (6.5, -19), (-6.5, -19), (-6.5, 2), (-15, 2)]

def deck():
    box = (30, 980, 390, 350); plan = G['deckPlan'][:-1]; f = lambda c: (path(c, plan, True), c.fill())
    p = Page(box); sh = gaussian_filter(p.mask(lambda c: (path(c, [(x + 6, y - 9) for x, y in plan], True), c.fill())), 4 * S); inside = p.mask(f)
    p.a[..., 3] = sh * .30 * (1 - inside)
    body = Page(box); body.draw(lambda c: (c.set_source_rgb(.72, .92, .88), f(c)))
    body.wash(f, (.08, .56, .60), .92, 5, 1.2, .8); body.wash(lambda c: (c.arc(225, 1160, 120, 0, 7), c.fill()), (.05, .48, .58), .5, 6, 6, .1, bleed=18)
    # lines of light on the water, and fish under it
    def d(c):
        r = np.random.default_rng(8)
        for i in range(34):
            x, y, l = r.uniform(70, 370), r.uniform(1030, 1300), r.uniform(8, 26); ink(c, bezier((x, y), (x + l / 2, y + 3), (x + l, y)), r.uniform(.7, 1.6), (.90, 1, .97), .55, .1, seed=i)
        for x, y, a in ((160, 1235, .4), (300, 1105, 2.6), (262, 1218, 1.2)):
            sh, g = leaf_shape(x, y, 26, 5, a); path(c, sh, True); c.set_source_rgba(.88, .42, .18, .5); c.fill(); path(c, [g(1, 0), g(-8, 5), g(-8, -5)], True); c.fill()
    body.draw(d); al = body.a * inside[..., None]; al = al * .80; p.over(al)
    p.save('nat_deck')
    q = Page(box)
    # lily pads near the edges, clear of the ball's way
    # spillway: water going over the lip
    for i in range(9): q.draw(lambda c: ink(c, [(203 + 5.5 * i, 1012), (203 + 5.5 * i, 988)], 2.2, (.93, 1, 1), .75, .6, seed=i))
    def bank(pts, sd):                                             # stones on the wall's far side, their inner edge on the line
        cx, cy = 225, 1160; r = np.random.default_rng(sd)
        for i, (x, y) in enumerate(resample(pts, 13)):
            dx, dy = x - cx, y - cy; l = math.hypot(dx, dy) or 1; k = r.uniform(7.5, 10.5); rock(q, x + dx / l * k * .72, y + dy / l * k * .72, k, [(.52, .50, .46), (.62, .57, .48), (.44, .46, .47)][i % 3], sd * 40 + i, .85, .8)
    walls = G['deckWalls']
    for i, w in enumerate(walls):
        if i in (4, 6): continue
        if i in (0, 1, 2, 3): 
            def d(c, w=w):
                c.set_source_rgba(0, .1, .12, .3); c.set_line_width(8); path(c, [(x + 2, y - 4) for x, y in w]); c.stroke(); ink(c, w, 6.5, (.20, .12, .07), 1, .15); ink(c, w, 3.8, (.55, .37, .22), 1, .12); ink(c, [(x, y + 1.2) for x, y in w], 1, (.92, .76, .52), .9, .1)
            q.draw(d)
        else: bank(w, i + 1)
    # the reed bed: a dark hollow behind two stones, reeds round it
    hx, hy = G['deckReedHole']; q.draw(lambda c: (c.set_source_rgba(.02, .16, .17, .9), c.arc(hx, hy, 17, 0, 7), c.fill(), ink(c, circle(hx, hy, 17), 1.6, INK, .9, .3, True)))
    q.draw(lambda c: (ink(c, walls[6], 6, (.20, .12, .07), 1, .15), ink(c, walls[6], 3.4, (.55, .37, .22), 1, .12)))
    for i, (x, y, l, a) in enumerate(((58, 1196, 52, 1.75), (64, 1200, 66, 1.62), (52, 1215, 60, 1.5), (96, 1262, 44, 1.9), (104, 1240, 50, 1.45), (72, 1248, 50, 1.7), (88, 1252, 56, 1.55))):
        sh, g = leaf_shape(x, y, l, 2.6, a); q.draw(lambda c: (path(c, sh, True), c.set_source_rgba(.45, .62, .25, 1), c.fill(), ink(c, sh, .8, INK, .85, .1, True)))
        if i % 2: X, Y = g(l * .8, 0); q.draw(lambda c: (c.set_source_rgb(.42, .24, .12), c.save(), c.translate(X, Y), c.rotate(a), c.scale(1, .36), c.arc(0, 0, 9, 0, 7), c.restore(), c.fill()))
    for i, (x, y) in enumerate(G['deckReedPosts']): rock(q, x, y, 6.5, (.55, .52, .46), 900 + i, 1)
    for x, y, r_, a in ((383, 1135, 13, 1), (70, 1135, 12, 2.5), (150, 1296, 14, .5), (300, 1298, 12, 4)): pad(q, x, y, r_, a, 0)
    q.draw(lambda c: (text(c, 'Reed Bed', 122, 1251, 12, 'Caveat Brush', (.95, 1, .96), .95, -1.05)))
    q.save('nat_deck_rim')
def cavern():
    """What the pond's water hides: a crystal cave round the three mushrooms, and its light as a second picture (added on top, so it can flare)."""
    box = (30, 980, 390, 350); plan = G['deckPlan'][:-1]; f = lambda c: (path(c, plan, True), c.fill()); p = Page(box); g = Page(box); inside = p.mask(f)
    mid = (232, 1172); bumpers = G['bumpers']; r = np.random.default_rng(31)
    b = Page(box); b.draw(lambda c: (c.set_source_rgb(.36, .28, .52), f(c))); n = noise(b.ph, b.pw, 150, 5, 4)[..., None]; b.a[..., :3] *= .72 + .6 * n
    # the floor is lit in the middle and falls away into the dark at the walls
    yy, xx = np.mgrid[0:b.ph, 0:b.pw].astype(np.float32); X, Y = box[0] + xx / S, box[1] + box[3] - yy / S
    d = np.hypot((X - mid[0]) / 165, (Y - mid[1]) / 135); b.a[..., :3] *= np.clip(1.5 - .95 * d, .30, 1.4)[..., None]
    b.draw(lambda c: [ink(c, circle(*mid, q, 40, .3 * i), .8, (.12, .07, .2), .35, 2.2, True, 70 + i) for i, q in enumerate((52, 78, 101, 122))] and None)
    for i in range(46):                                           # pebbles
        t, q = r.uniform(0, 6.28), r.uniform(30, 150); x, y = mid[0] + q * math.cos(t) * 1.1, mid[1] + q * math.sin(t) * .85
        if min(math.dist((x, y), c) for c in bumpers) > 34: rock(b, x, y, r.uniform(2, 4.5), (.42, .34, .58), 1400 + i, .8, .7, (.55, .48, .68))
    # teeth of rock all round, pointing in
    edge = resample(plan + plan[:1], 15)
    for ring, (l0, l1, w, col) in enumerate(((34, 52, 12, (.17, .12, .27)), (18, 34, 10, (.27, .20, .40)))):
        for i, (x, y) in enumerate(edge):
            if y < 1040 and x < 226: continue                    # the way in from the Cave lane stays open
            a = math.atan2(mid[1] - y, mid[0] - x) + r.uniform(-.22, .22); l = r.uniform(l0, l1) * (.6 if y < 1100 else 1); u = lambda s, t: (x + s * math.cos(a) - t * math.sin(a), y + s * math.sin(a) + t * math.cos(a))
            sh = [u(-8, -w), u(l * .45, -w * .5), u(l, 0), u(l * .5, w * .55), u(-8, w)]
            b.draw(lambda c: (path(c, sh, True), c.set_source_rgb(*col), c.fill(), path(c, [sh[0], sh[1], sh[2], u(-8, -w * .1)], True), c.set_source_rgba(.62, .52, .82, .30), c.fill(), ink(c, sh[:], 1.3, (.07, .04, .12), .95, .25, False, i + 90 * ring)) and None)
    # crystals
    CY, MG, AM = (.30, .92, .98), (.98, .42, .86), (1., .76, .30)
    for k, (x, y, col, z) in enumerate(((62, 1138, CY, .9), (134, 1288, MG, .95), (196, 1302, CY, .9), (292, 1296, AM, .95), (366, 1256, CY, 1.), (350, 1100, MG, .95), (290, 1050, CY, .75), (112, 1092, AM, .9))):
        a0 = math.atan2(mid[1] - y, mid[0] - x); z *= .86
        for j, (da, l) in enumerate(((-.95, 24), (.95, 26), (-.5, 36), (.55, 33), (0, 46))):
            a = a0 + da + r.uniform(-.1, .1); l *= z; w = l * .19; u = lambda s, t: (x + s * math.cos(a) - t * math.sin(a), y + s * math.sin(a) + t * math.cos(a))
            L, R, C = [u(0, w), u(l * .74, w), u(l, 0)], [u(0, -w), u(l * .74, -w), u(l, 0)], [u(0, w * .2), u(l * .70, w * .2), u(l, 0)]
            def d_(c):
                path(c, L + C[::-1], True); c.set_source_rgb(*[.35 + .65 * v for v in col]); c.fill(); path(c, R + C[::-1], True); c.set_source_rgb(*[v * .62 for v in col]); c.fill()
                ink(c, L + R[::-1], 1.3, (.07, .04, .12), .95, .12, True, k * 9 + j); ink(c, C, .8, (1, 1, 1), .8, .1, seed=k * 9 + j)
            b.draw(d_); g.draw(lambda c: (path(c, L + R[::-1], True), c.set_source_rgba(*col, .8), c.fill()) and None)
        cx, cy = x + 20 * z * math.cos(a0), y + 20 * z * math.sin(a0)
        def halo(c, q=62 * z, col=col):
            m = cairo.RadialGradient(cx, cy, 0, cx, cy, q); [m.add_color_stop_rgba(t, *col, v) for t, v in ((0, .60), (.35, .26), (1, 0))]; c.set_source(m); c.arc(cx, cy, q, 0, 7); c.fill()
        g.draw(halo)
    for i in range(70):                                           # glow-worms
        t, q = r.uniform(0, 6.28), r.uniform(60, 165); x, y = mid[0] + q * math.cos(t), mid[1] + q * math.sin(t) * .82; k = r.uniform(.7, 1.5)
        for pg, a in ((b, 1), (g, .9)): pg.draw(lambda c: (c.set_source_rgba(.72, 1, .80, a), c.arc(x, y, k, 0, 7), c.fill()) and None)
    for x, y in bumpers:                                          # each mushroom stands in its own pool of light
        def pool(c):
            m = cairo.RadialGradient(x, y, 18, x, y, 56); [m.add_color_stop_rgba(t, 1, .62, .34, v) for t, v in ((0, .62), (.4, .26), (1, 0))]; c.set_source(m); c.arc(x, y, 56, 0, 7); c.fill()
        g.draw(pool)
    p.over(b.a * inside[..., None]); p.save('nat_cavern'); g.a *= inside[..., None]; g.save('nat_cavern_glow')
def pad(q, x, y, r, a, flower=1):
    sh = [(x, y)] + [(x + r * math.cos(t), y + r * math.sin(t)) for t in np.linspace(a + .25, a + 2 * math.pi - .25, 30)]
    q.draw(lambda c: (c.set_source_rgba(0, .1, .1, .3), path(c, [(u + 2, v - 3) for u, v in sh], True), c.fill(), c.set_source_rgb(.60, .74, .36), path(c, sh, True), c.fill())); q.wash(lambda c: (path(c, sh, True), c.fill()), (.36, .58, .22), .8, int(x), .3, .6)
    q.draw(lambda c: (ink(c, sh, 1.2, INK, .9, .15, True), [ink(c, [(x, y), (x + r * .85 * math.cos(t), y + r * .85 * math.sin(t))], .6, INK, .5, .1) for t in np.linspace(a + .6, a + 5.7, 7)]) and None)
    if flower:
        for ring, n, l in ((0, 9, .82), (1, 6, .56)):
            for i in range(n):
                s2, _ = leaf_shape(x, y, r * l, r * .19, i * 2 * math.pi / n + ring * .4); q.draw(lambda c: (path(c, s2, True), c.set_source_rgb(*((.97, .78, .84) if ring == 0 else (1, .92, .93))), c.fill(), ink(c, s2, .8, (.45, .16, .28), .9, .1, True)))
        q.draw(lambda c: (c.set_source_rgb(.98, .78, .25), c.arc(x, y, r * .19, 0, 7), c.fill(), ink(c, circle(x, y, r * .19, 14), .8, INK, .8, .1, True)))

def boardwalk(p, y0, raised=True):
    """The planks from y0 up to the dock. raised: with ropes and a shadow; otherwise just the planks that lie on the page."""
    way = [q for q in G['rampPath'] if q[1] >= y0]; way = way if y0 > 810 else [(432, 806)] + way[1:]; pts = resample(way + [G['dock']], 1.); r = np.random.default_rng(5)
    w = lambda i: 24 if pts[i][1] > 868 or pts[i][0] < 431 else 24 + (868 - pts[i][1]) / 62 * 17                     # it opens at the mouth
    def nrm(i): a, b = pts[max(0, i - 3)], pts[min(len(pts) - 1, i + 3)]; l = math.dist(a, b) or 1; return -(b[1] - a[1]) / l, (b[0] - a[0]) / l
    def side(s, dx=0, dy=0): return [(x + nrm(i)[0] * w(i) * s + dx, y + nrm(i)[1] * w(i) * s + dy) for i, (x, y) in enumerate(pts)]
    if raised: p.draw(lambda c: (c.set_source_rgba(.08, .05, .03, .30), path(c, side(1, 6, -8) + side(-1, 6, -8)[::-1], True), c.fill()))
    for i in range(0, len(pts) - 2, 9):
        if not raised and pts[i][1] > 945: break
        j = min(i + 8, len(pts) - 1); a, b = nrm(i), nrm(j); e1, e2 = r.uniform(-1.5, 1.5, 2); wi, wj = w(i), w(j); k = r.uniform(.85, 1.08)
        pl = [(pts[i][0] + a[0] * (wi + e1), pts[i][1] + a[1] * (wi + e1)), (pts[j][0] + b[0] * (wj + e1), pts[j][1] + b[1] * (wj + e1)), (pts[j][0] - b[0] * (wj + e2), pts[j][1] - b[1] * (wj + e2)), (pts[i][0] - a[0] * (wi + e2), pts[i][1] - a[1] * (wi + e2))]
        p.draw(lambda c: (c.set_source_rgb(.80 * k, .63 * k, .43 * k), path(c, pl, True), c.fill())); p.wash(lambda c: (path(c, pl, True), c.fill()), (.62, .42, .25), .5, i, .2, .5)
        p.draw(lambda c: (ink(c, pl, 1., INK, .85, .15, True, i), ink(c, [((pl[0][0] * 2 + pl[1][0] * 3) / 5, (pl[0][1] * 2 + pl[1][1] * 3) / 5), ((pl[3][0] * 2 + pl[2][0] * 3) / 5, (pl[3][1] * 2 + pl[2][1] * 3) / 5)], .5, SEPIA, .5, .3, seed=i)))
    if not raised: return
    for s in (1, -1):
        full, q = side(s), []
        for v, a, b in zip(full[1:], zip(full, full[1:]), zip(pts, pts[1:])):      # inside the turn the rope takes the short way
            if (a[1][0] - a[0][0]) * (b[1][0] - b[0][0]) + (a[1][1] - a[0][1]) * (b[1][1] - b[0][1]) > .15: q.append(v)
        p.draw(lambda c: (ink(c, q, 4.2, (.24, .14, .08), 1, .1), ink(c, q, 2.2, (.90, .80, .58), 1, .1)))
        for x, y in q[8::44]: p.draw(lambda c: (c.set_source_rgb(.45, .29, .17), c.arc(x, y, 4, 0, 7), c.fill(), ink(c, circle(x, y, 4, 14), 1.1, INK, .95, .1, True), c.set_source_rgb(.85, .68, .45), c.arc(x - 1, y + 1, 1.4, 0, 7), c.fill()))
def ramp(): p = Page((340, 930, 130, 270)); boardwalk(p, 926); p.save('nat_ramp')

def waterfall():
    p = Page((60, 460, 200, 550)); pts = resample(G['waterfallPath'], 3.); n = len(pts)
    def nrm(i): a, b = pts[max(0, i - 2)], pts[min(n - 1, i + 2)]; l = math.dist(a, b) or 1; return -(b[1] - a[1]) / l, (b[0] - a[0]) / l
    side = lambda k: [(x + nrm(i)[0] * k, y + nrm(i)[1] * k) for i, (x, y) in enumerate(pts)]
    p.a[..., 3] = gaussian_filter(p.mask(lambda c: (c.set_line_width(20), path(c, [(x + 5, y - 6) for x, y in pts]), c.stroke())), 3 * S) * .22
    p.draw(lambda c: (path(c, side(8) + side(-8)[::-1], True), c.set_source_rgba(.62, .88, .93, .34), c.fill()))
    p.draw(lambda c: [ink(c, side(k), w, col, a, .7, seed=int(k * 9) + 50) for k, w, col, a in ((-5, 1.4, (1, 1, 1), .7), (2, 1.8, (1, 1, 1), .75), (5.5, 1, (.95, 1, 1), .7), (8.4, 1.1, (.10, .42, .50), .7), (-8.4, 1.1, (.10, .42, .50), .7))] and None)
    x, y = pts[-1]; p.draw(lambda c: [(c.set_source_rgba(1, 1, 1, .8), c.arc(x + dx, y + dy, r, 0, 7), c.fill()) for dx, dy, r in ((-7, 4, 4), (0, 1, 5), (8, 4, 4), (4, 9, 3), (-3, 9, 3))] and None)
    p.save('nat_waterfall')

def stations():
    WOOD, DARK, ROOF, GLASS = (.80, .60, .38), (.52, .34, .20), (.62, .25, .18), (.98, .84, .48)
    for lv in range(1, 6):
        p = Page((190, 800, 240, 300)); B = lambda pts: (lambda c: (path(c, pts, True), c.fill()))
        def part(pts, color, st=.75, sd=1, base=(.95, .89, .76), w=1.8):
            p.draw(lambda c: B([(x + 4, y - 5) for x, y in pts])(c.set_source_rgba(.1, .06, .03, .22) or c)); p.draw(lambda c: B(pts)(c.set_source_rgb(*base) or c)); p.wash(B(pts), color, st, sd + lv * 7, .4, .5); p.draw(lambda c: ink(c, pts, w, INK, .95, .25, True, sd))
        def planks(x0, x1, y0, y1, step=9): p.draw(lambda c: [ink(c, [(x0 + 2, y), (x1 - 2, y)], .7, SEPIA, .55, .25, seed=int(y)) for y in np.arange(y0 + step, y1, step)] and None)
        def window(x, y, w=16, h=18):
            part([(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x - w / 2, y + h)], GLASS, .95, int(x), (1, .93, .66), 1.6); p.draw(lambda c: (ink(c, [(x, y), (x, y + h)], 1.1, INK, .9, .1), ink(c, [(x - w / 2, y + h / 2), (x + w / 2, y + h / 2)], 1.1, INK, .9, .1)))
        def door():                                              # the way in: always open, the scoop behind it
            sh = [(272, 884), (328, 884), (328, 922)] + [(300 + 28 * math.cos(t), 922 + 24 * math.sin(t)) for t in np.linspace(0, math.pi, 14)] + [(272, 922)]
            p.draw(lambda c: (path(c, sh, True), c.set_source_rgb(.13, .08, .06), c.fill(), ink(c, sh, 3.4, DARK, 1, .2, True), ink(c, sh, 1.1, INK, .9, .3, True)))
            p.wash(lambda c: (c.arc(300, 905, 17, 0, 7), c.fill()), (1, .72, .30), .55, 3, 1, .0, glaze=False, bleed=5)
        def roof(pts, sd, color=ROOF):
            part(pts, color, .9, sd); y0, y1 = min(q[1] for q in pts), max(q[1] for q in pts)
            from shapely.geometry import Polygon, LineString
            pg = Polygon(pts)
            for y in np.arange(y0 + 7, y1, 7):
                g = pg.intersection(LineString([(0, y), (700, y)]))
                if not g.is_empty and g.length > 6: a, b = g.bounds[0], g.bounds[2]; p.draw(lambda c: (ink(c, [(a + 1, y), (b - 1, y)], .8, INK, .6, .2, seed=int(y)), [ink(c, [(x, y), (x, y - 7)], .6, INK, .5, .1) for x in np.arange(a + (4 if int(y) % 2 else 8), b - 2, 9)]))
        def lantern(x, y):
            p.wash(lambda c: (c.arc(x, y, 12, 0, 7), c.fill()), (1, .75, .3), .5, int(x), .5, 0, glaze=False, bleed=4); p.draw(lambda c: (c.set_source_rgb(1, .86, .45), c.rectangle(x - 3.5, y - 5, 7, 10), c.fill(), ink(c, [(x - 3.5, y - 5), (x + 3.5, y - 5), (x + 3.5, y + 5), (x - 3.5, y + 5)], 1.2, INK, .95, .1, True), ink(c, [(x, y + 5), (x, y + 10)], 1, INK, .9, .1)))
        if lv == 1:
            part([(300, 1002), (218, 886), (382, 886)], (.90, .74, .46), .7, 1); p.draw(lambda c: [ink(c, [(300, 1002), (x, 886)], .8, SEPIA, .5, .4) for x in (238, 258, 342, 362)] and None)
            p.draw(lambda c: (path(c, [(300, 972), (274, 884), (326, 884)], True), c.set_source_rgb(.13, .08, .06), c.fill())); p.wash(lambda c: (c.arc(300, 905, 14, 0, 7), c.fill()), (1, .72, .30), .6, 3, 1, 0, glaze=False, bleed=5)
            part([(300, 975), (274, 884), (258, 884), (285, 960)], (.80, .58, .32), .8, 2); part([(300, 975), (326, 884), (342, 884), (315, 960)], (.80, .58, .32), .8, 3)
            p.draw(lambda c: (ink(c, [(300, 1000), (300, 1022)], 2, DARK, 1, .1), ink(c, [(218, 886), (206, 874)], 1.2, INK, .8, .1), ink(c, [(382, 886), (394, 874)], 1.2, INK, .8, .1))); part([(300, 1021), (300, 1008), (324, 1014)], (.85, .30, .22), .9, 5)
            for i, (x, y) in enumerate(((236, 876), (247, 872), (241, 882))): p.draw(lambda c: ink(c, [(x - 9, y), (x + 9, y + 2)], 3.4, DARK, 1, .2))
        else:
            wd = 78 if lv < 5 else 92
            if lv >= 3:                                          # the tower, beside the front so it hides nothing
                x0, x1, top = 346, 396, (1062 if lv == 3 else 1040)
                part([(x0, 885), (x1, 885), (x1 - 4, top), (x0 + 4, top)], (.72, .55, .40), .8, 21); planks(x0, x1, 885, top, 11); window(371, 1005, 15, 18); window(371, 960, 15, 18)
                if lv == 3:
                    part([(338, 1062), (404, 1062), (404, 1070), (338, 1070)], DARK, .8, 22); roof([(336, 1070), (406, 1070), (371, 1096)], 23)
                else:                                            # the observatory's dome and telescope
                    dome = [(371 + 34 * math.cos(t), 1048 + 34 * math.sin(t)) for t in np.linspace(0, math.pi, 22)]; part([(334, 1040), (408, 1040), (408, 1050), (334, 1050)], DARK, .8, 24); part(dome, (.33, .55, .60), .85, 25)
                    p.draw(lambda c: (path(c, [(371, 1052), (380, 1052), (398, 1076), (388, 1081)], True), c.set_source_rgb(.10, .08, .12), c.fill(), [ink(c, bezier((371 + dx, 1049), (371 + dx * 1.05, 1070), (371, 1082)), .8, INK, .6, .2) for dx in (-24, -10)]))
                    p.draw(lambda c: (ink(c, [(377, 1058), (400, 1086)], 7, (.35, .22, .10), 1, .05), ink(c, [(377, 1058), (400, 1086)], 4.6, (.88, .68, .30), 1, .05), ink(c, [(396, 1090), (404, 1083)], 3, (.35, .22, .10), 1, .05)))
            part([(300 - wd, 884), (300 + wd, 884), (300 + wd, 948), (300 - wd, 948)], WOOD, .75, 11); planks(300 - wd, 300 + wd, 884, 948)
            roof([(300 - wd - 11, 946), (300 + wd + 11, 946), (300 + wd * .55, 998), (300 - wd * .55, 998)], 12, ROOF if lv < 5 else (.20, .45, .42))
            lv < 4 and window(300 - 53, 905); window(300 + 53, 905)
            p.draw(lambda c: None); part([(238, 990), (252, 990), (252, 1016), (238, 1016)], (.60, .52, .48), .8, 13)
            p.draw(lambda c: [ink(c, [(245 + 5 * math.sin(t * 1.7) * t * .3 + t * 2, 1018 + t * 7) for t in np.linspace(0, 3.2, 12)], 1.6, (.55, .55, .58), .6, .5)] and None)
            if lv >= 4: 
                gl = [(208, 884), (240, 884), (240, 934), (224, 950), (208, 934)]; part(gl, (.55, .80, .62), .7, 31, (.90, .97, .92)); p.draw(lambda c: [ink(c, [(x, 884), (x, 940)], .8, INK, .6, .1) for x in (216, 224, 232)] and None)
                for i, x in enumerate((213, 222, 233)): leaf(p, x, 885, 26, 5, 1.2 + .3 * i, (.35, .60, .25), .8, 40 + i, False, .7)
            if lv >= 5:
                for x, col in ((246, SKY), (265, CAVE), (335, POND), (354, GROVE)): part([(x - 8, 996), (x + 8, 996), (x + 8, 968), (x, 975), (x - 8, 968)], col, .95, int(x), (.97, .93, .85), 1.3)
                p.draw(lambda c: (ink(c, [(300, 996), (300, 1030)], 2.2, DARK, 1, .1),)); part([(300, 1030), (300, 1012), (330, 1021)], (.95, .72, .20), .95, 33)
                sh = [(300 + (11 if i % 2 else 25) * math.sin(i * math.pi / 8), 967 + (8 if i % 2 else 18) * math.cos(i * math.pi / 8)) for i in range(16)]; part(sh, (.95, .74, .25), .9, 34)
            door(); lantern(268, 940); lantern(332, 940)
            p.draw(lambda c: (path(c, [(262, 948), (338, 948), (338, 962), (262, 962)], True), c.set_source_rgb(.96, .90, .74), c.fill(), ink(c, [(262, 948), (338, 948), (338, 962), (262, 962)], 1.3, INK, .95, .2, True), text(c, 'FIELD STATION', 300, 955, 8.6, 'IM FELL English', INK, .95)))
        p.save(f'nat_station_{lv}')

def flippers():
    """Pencils: the eraser is the pivot, the point is the tip."""
    p = Page((-18, -18, 110, 36), 5); R, r, L = 12, 6, 80
    a = math.acos((R - r) / L); up = lambda x, k=1.: (R + (r - R) * x / L) * k
    body = [(R * math.cos(t), R * math.sin(t)) for t in np.linspace(a, 2 * math.pi - a, 30)] + [(L + r * math.cos(t), r * math.sin(t)) for t in np.linspace(-a, a, 14)]
    p.a[..., 3] = gaussian_filter(p.mask(lambda c: (path(c, [(x + 2, y - 3) for x, y in body], True), c.fill())), 7) * .35
    def d(c):
        path(c, body, True); c.clip()
        for x0, x1, col in ((-14, 9, (.88, .44, .44)), (9, 19, (.72, .70, .64)), (19, 66, (.96, .74, .20)), (66, 78.5, (.93, .78, .56)), (78.5, 90, (.22, .20, .22))):
            c.set_source_rgb(*col); c.rectangle(x0, -14, x1 - x0, 28); c.fill()
        for y0, y1, k in ((3.4, 14, .30), (-14, -3.8, -.35)): c.set_source_rgba(*((1, 1, 1) if k > 0 else (0, 0, 0)), abs(k)); c.rectangle(-14, y0, 110, y1 - y0); c.fill()
        for x in (11.5, 14, 16.5): ink(c, [(x, -14), (x, 14)], .8, (.3, .28, .26), .8, 0)
        c.set_source_rgba(.62, .36, .05, .8); c.set_line_width(.7); [(c.move_to(19, y), c.line_to(66, y * .72), c.stroke()) for y in (3.4, -3.8)]
    p.draw(d); p.draw(lambda c: (ink(c, body, 1.9, INK, 1, .1, True, 3), ink(c, [(66, 7), (68, 3), (66, 0), (68, -3), (66, -7)], .9, INK, .8, .1), text(c, 'HB', 30, 0, 6.5, 'IM FELL English', (.45, .22, .03), .9)))
    p.save('nat_flipper_left'); p.a = p.a[:, ::-1].copy()
    q = Page((-92, -18, 110, 36), 5); q.a = p.a; q.save('nat_flipper_right')

def bits():
    p = Page((-33, -33, 66, 66), 5)                               # a mushroom from above, its cap the bumper
    p.a[..., 3] = gaussian_filter(p.mask(lambda c: (c.arc(4, -6, 24, 0, 7), c.fill())), 16) * .45
    cap = lambda c: (c.arc(0, 0, 24, 0, 7), c.fill()); p.draw(lambda c: (c.set_source_rgb(.93, .62, .50), cap(c))); p.wash(cap, (.78, .16, .16), .95, 3, .4, .7); p.wash(lambda c: (c.arc(4, -6, 19, 0, 7), c.fill()), (.55, .08, .14), .4, 5, 1, 0, bleed=3)
    p.draw(lambda c: (c.set_source_rgba(1, 1, 1, .28), c.save(), c.translate(-7, 10), c.rotate(.6), c.scale(1, .5), c.arc(0, 0, 10, 0, 7), c.restore(), c.fill()))
    p.draw(lambda c: [(c.set_source_rgb(.99, .96, .88), c.save(), c.translate(x, y), c.scale(1, .85), c.arc(0, 0, r, 0, 7), c.restore(), c.fill(), ink(c, circle(x, y, r, 14), .8, INK, .7, .15, True)) for x, y, r in ((0, 1, 5), (-12, 6, 3.6), (9, 12, 3.2), (13, -4, 3.8), (-7, -12, 3.6), (4, -15, 2.6), (-2, 16, 2.4), (-17, -4, 2.2))] and None)
    p.draw(lambda c: ink(c, circle(0, 0, 24), 2, INK, 1, .3, True)); p.save('nat_mushroom')
    p = Page((-30, -30, 60, 60), 5); pad(p, 0, 0, 22, .6); p.save('nat_lily')
    p = Page((-13, -13, 40, 48), 6)                               # a heron standing on the bank: the target is at its feet
    B = lambda pts: (path(p.c, pts, True), p.c.fill())
    body = bezier((-4, 4), (3, 16), (17, 9), 12) + bezier((17, 9), (8, -2), (-2, 1), 10); neck = bezier((-1, 9), (-11, 17), (-2, 24), 12)
    def d(c):
        c.set_source_rgba(.1, .06, .03, .3); c.save(); c.translate(5, -10); c.scale(1, .3); c.arc(0, 0, 12, 0, 7); c.restore(); c.fill()
        ink(c, [(5, 3), (3, -10)], 1.6, (.30, .42, .22), 1, .1); ink(c, [(9, 4), (9, -10)], 1.6, (.30, .42, .22), 1, .1); path(c, body, True); c.set_source_rgb(.56, .66, .74); c.fill(); ink(c, body, 1.4, INK, 1, .1, True)
        ink(c, neck, 4.6, INK, 1, 0); ink(c, neck, 2.8, (.93, .92, .88), 1, 0); c.set_source_rgb(.93, .92, .88); c.arc(-1, 25, 3.6, 0, 7); c.fill(); ink(c, circle(-1, 25, 3.6, 16), 1.2, INK, 1, .05, True)
        path(c, [(-4, 26.5), (-12.5, 23), (-4, 23.4)], True); c.set_source_rgb(.93, .60, .18); c.fill(); ink(c, [(-4, 26.5), (-12.5, 23), (-4, 23.4)], .9, INK, 1, 0, True); ink(c, bezier((1, 27), (7, 29), (11, 25)), 1.4, INK, 1, .1); c.set_source_rgb(*INK); c.arc(-2.2, 25.6, .8, 0, 7); c.fill()
        ink(c, bezier((4, 9), (10, 6), (16, 8)), .9, INK, .7, .1)
    p.draw(d); p.save('nat_heron_target')
    p = Page((-28, -14, 56, 28), 5); tag = [(-28, 5), (-28, -5), (-22, -9), (28, -9), (28, 9), (-22, 9)]    # a specimen label that spins
    p.draw(lambda c: (path(c, [(x * .97, y) for x, y in tag], True), c.set_source_rgb(.97, .91, .76), c.fill(), ink(c, [(x * .97, y) for x, y in tag], 1.6, INK, 1, .1, True), c.set_source_rgb(.80, .22, .16), c.arc(-21, 0, 2.4, 0, 7), c.fill(), text(c, 'grove no. 7', 3, 0, 9.5, 'Caveat Brush', INK, .95))); p.save('nat_spinner')
    p = Page((-17, -85, 34, 110), 4)                              # the plunger: a brass-tipped brush in a spring
    p.draw(lambda c: ([ink(c, [(-9 if i % 2 else 9, -80 + 5 * i), (9 if i % 2 else -9, -75 + 5 * i)], 2.4, (.42, .40, .40), 1, .1) for i in range(11)], c.set_source_rgb(.66, .42, .22), c.rectangle(-5, -85, 10, 66), c.fill(), c.set_source_rgb(.86, .66, .32), c.rectangle(-12, -25, 24, 44), c.fill(), c.set_source_rgba(1, 1, 1, .4), c.rectangle(-8, -25, 5, 44), c.fill(), c.set_source_rgb(.75, .22, .16), c.rectangle(-12, 17, 24, 8), c.fill(), ink(c, [(-12, -25), (12, -25), (12, 25), (-12, 25)], 1.8, INK, 1, .1, True), ink(c, [(-12, 17), (12, 17)], 1.2, INK, 1, .1), ink(c, [(-12, -16), (12, -16)], 1.2, INK, .8, .1)) and None); p.save('nat_plunger')
    def soft(name, n, f):
        y, x = np.mgrid[-1:1:n * 1j, -1:1:n * 1j]; a = np.clip(f(np.hypot(x, y)), 0, 1); cv2.imwrite(f'{OUT}/{name}.png', np.dstack([np.full((n, n, 3), 255, np.uint8), (a * 255).astype(np.uint8)]))
    soft('nat_glow', 192, lambda r: np.clip(1 - r, 0, 1) ** 1.7); soft('nat_mote', 48, lambda r: np.clip(1 - r, 0, 1) ** 1.1 * 1.3)
    n = 160; y, x = np.mgrid[-1:1:n * 1j, -1:1:n * 1j]; r = np.hypot(x, y); hot = np.clip(1 - r * 1.25, 0, 1) ** .8    # a lit insert: colour (the tint) with a pale heart
    cv2.imwrite(f'{OUT}/nat_dot.png', np.dstack([np.full((n, n, 3), 255, np.uint8), (np.clip((.93 - r) * 40, 0, 1) * (.96 - .28 * hot) * 255).astype(np.uint8)]))
    p = Page((-17, -20, 34, 40), 5); p.draw(lambda c: (path(c, [(u * .93, v * .95) for u, v in ARROW], True), c.set_source_rgb(1, 1, 1), c.fill())); p.save('nat_arrow')
    p = Page((-50, -14, 100, 28), 3); p.a[..., 3] = gaussian_filter(p.mask(lambda c: (c.save(), c.scale(1, .26), c.arc(0, 0, 40, 0, 7), c.restore(), c.fill())), 9) * .45; p.save('nat_shade')
    p = Page((-60, -60, 120, 120), 4); p.draw(lambda c: [ink(c, [(54 * math.cos(t), 54 * math.sin(t)) for t in np.linspace(i * .524, i * .524 + .33, 9)], 3.6, (.80, .16, .12), .95, .2, seed=i) for i in range(12)] and None); p.save('nat_ring')
    p = Page((-60, -60, 120, 120), 4); p.draw(lambda c: [ink(c, circle(0, 0, r), 2.4 - i * .5, (1, 1, 1), .9 - i * .25, .5, True, i) for i, r in enumerate((54, 40, 26))] and None); p.save('nat_ripple')
    st = [((9 if i % 2 else 22) * math.sin(i * math.pi / 5), (9 if i % 2 else 22) * math.cos(i * math.pi / 5)) for i in range(10)]
    p = Page((-24, -24, 48, 48), 3); p.draw(lambda c: (path(c, st, True), c.set_source_rgb(1, .83, .28), c.fill(), ink(c, st, 2.6, INK, 1, .2, True))); p.save('nat_star')
    p = Page((-12, -12, 24, 24), 4); p.draw(lambda c: (c.set_source_rgb(1, .97, .9), c.arc(0, 0, 11, 0, 7), c.fill(), c.set_source_rgb(.86, .18, .14), c.arc(0, 0, 8.2, 0, 7), c.fill(), ink(c, circle(0, 0, 8.4), 1.8, INK, 1, .1, True))); p.save('nat_pip')

def desk():
    n = 1300; w = np.zeros((n, n, 3), np.float32); g = noise(n, n, 300, 5, 3)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32); board = (x // 163).astype(int); ph = np.random.default_rng(2).random(20)[board % 20]
    st = cv2.resize(np.random.default_rng(3).random((14, n)).astype(np.float32), (n, n), interpolation=cv2.INTER_CUBIC); v = .72 + .22 * st + .14 * np.sin((x % 163) * .16 + g * 26 + ph * 9) + .12 * (ph - .5)
    v *= np.where((x % 163) < 2.5, .35, 1); w[:] = v[..., None] * np.array([.36, .23, .15]); r = np.hypot(x - n / 2, y - n / 2) / n; w *= np.clip(1.15 - r * .9, .3, 1)[..., None]
    cv2.imwrite(f'{OUT}/nat_desk.png', (np.clip(w, 0, 1)[..., ::-1] * 255).astype(np.uint8)); print('nat_desk')
if __name__ == '__main__':
    todo = dict(page=page, deck=deck, cavern=cavern, ramp=ramp, waterfall=waterfall, stations=stations, flippers=flippers, bits=bits, desk=desk)
    for k in (sys.argv[2].split(',') if len(sys.argv) > 2 else todo): todo[k]()
