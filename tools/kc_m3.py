"""Table 13 M3: checks, shot fan, flip-timing windows and the drawing of the upper-table sketch (kc_upper.py).
Usage: python3 tools/kc_m3.py [out.png] [report.json]

Gaps: every pair of parts edge to edge. Closed < 30 (no ball), passage >= 45 (1.5 balls), 30-45 = WEDGE. Parts that
meet on purpose (gap < 1) are joined and skipped.

Timing windows: the Kc flipper's own carry model (KcFlipper.contactLaunch / advance, ported): a ball comes off the
inlane onto the resting flipper and rolls down it (5/7 g sin 30 deg); the player flips at time t; the face swings at
35 rad/s and carries the ball out along it (along'' = 5/7 (w^2 along + g . arm)) until it rolls off the tip or the
flipper reaches its stop; it leaves at rate . arm + w . along . normal and flies under gravity until it crosses a
shot's mouth or touches a part. Swept over t every 0.2 ms, for a slow and a typical inlane feed. This is an estimate
for the layout (no spin, no bounces after the first contact); the Shot Lab measures the real ones in M5.
"""
import json, math, sys
import kc_layout as L
import kc_upper as U

R = L.BALL_R
G = -900.0


# ---------------------------------------------------------------- geometry
def seg_dist(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / max(dx * dx + dy * dy, 1e-9)))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))


def segs_of(part):
    if part[0] == "poly":
        ps = part[1]
        return [(ps[i], ps[i + 1]) for i in range(len(ps) - 1)], 0.0
    return [(part[1], part[1])], part[2]


def cross(a, b, c, d):
    def o(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0


def seg_seg(a, b, c, d):
    if cross(a, b, c, d):
        return 0.0
    return min(seg_dist(a, c, d), seg_dist(b, c, d), seg_dist(c, a, b), seg_dist(d, a, b))


def gap(p, q):
    sp, rp = segs_of(p)
    sq, rq = segs_of(q)
    return min(seg_seg(a, b, c, d) for a, b in sp for c, d in sq) - rp - rq


def verdict(g):
    return "joined" if g < 1 else "closed" if g < L.CLOSED_MAX else "WEDGE" if g < L.PASSAGE_MIN else "passage"


def closest(p, q):
    """The two nearest points of parts p and q (centre lines; radii not taken off)."""
    best = (1e9, None, None)
    for a, b in segs_of(p)[0]:
        for c, d in segs_of(q)[0]:
            for x, (s0, s1) in ((a, (c, d)), (b, (c, d))):
                dd = seg_dist(x, s0, s1)
                if dd < best[0]:
                    best = (dd, x, proj(x, s0, s1))
            for x, (s0, s1) in ((c, (a, b)), (d, (a, b))):
                dd = seg_dist(x, s0, s1)
                if dd < best[0]:
                    best = (dd, proj(x, s0, s1), x)
    return best[1], best[2]


def proj(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / max(dx * dx + dy * dy, 1e-9)))
    return (a[0] + t * dx, a[1] + t * dy)


def walled_off(P, a, b):
    """Is the gap between a and b across another wall (so no ball can be in it from both sides)? A wall counts if the
    line between the two nearest points crosses it or passes through one of its corners."""
    p, q = closest(P[a], P[b])
    for n, part in P.items():
        if n in (a, b) or part[0] != "poly":
            continue
        for s0, s1 in segs_of(part)[0]:
            if cross(p, q, s0, s1):
                return n
        for v in part[1]:
            if seg_dist(v, p, q) < 0.5 and math.dist(v, p) > 0.5 and math.dist(v, q) > 0.5:
                return n
    return None


# Gaps of 30-45 pt that are not wedges, with the reason (checked by hand against the drawing).
ACKNOWLEDGED = {
    frozenset(["chamber roof L", "tower L"]): "only while tower L stands, and then its channel is shut",
    frozenset(["chamber roof R", "tower R"]): "only while tower R stands, and then its channel is shut",
    frozenset(["ramp wall outer L", "plaza wall L"]): "the ramp's own channel: a ball there is on the ramp layer",
    frozenset(["ramp wall outer R", "plaza wall R"]): "the ramp's own channel: a ball there is on the ramp layer",
    frozenset(["ramp wall outer L", "tower L"]): "both end on the island slope; the gap runs along that wall",
    frozenset(["ramp wall outer R", "tower R"]): "both end on the island slope; the gap runs along that wall",
    frozenset(["chamber roof L", "bumper 1"]): "across the roof's peak; bumper 2 closes the peak (26 pt)",
    frozenset(["chamber roof R", "bumper 0"]): "across the roof's peak; bumper 2 closes the peak (26 pt)",
}


def gap_check(mode_parts=True):
    P = U.all_parts(mode_parts)
    upper = set(U.upper_parts(mode_parts))
    names = list(P)
    rows = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if a not in upper and b not in upper:
                continue                                # lower-table pairs were checked in M1 (kc_checks.py)
            g = gap(P[a], P[b])
            if g < 60:
                v = verdict(g)
                if v in ("WEDGE", "passage"):
                    w = walled_off(P, a, b)
                    if w:
                        v = "behind " + w
                    elif v == "WEDGE" and frozenset([a, b]) in ACKNOWLEDGED:
                        v = "ok: " + ACKNOWLEDGED[frozenset([a, b])]
                rows.append((round(g, 1), v, a, b))
    rows.sort()
    return rows


def arch_y(x):
    """The arch's height above x (the polyline from kc_layout.arch)."""
    pts = L.arch()
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if min(x0, x1) <= x <= max(x0, x1) and x1 != x0:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return L.TOP_Y


def named_passages():
    tl = min(arch_y(x) for x in U.TOP_LANE_POSTS_X) - U.TOP_LANE_Y1
    out = [
        ("left orbit lane (wall -> inner wall)", U.ORBIT_IN_X - L.WALL_L),
        ("right orbit lane (inner wall -> shooter lane wall)", L.WALL_R - U.M((U.ORBIT_IN_X, 0))[0]),
        ("ramp mouths (each)", U.RAMP_X1 - U.RAMP_X0),
        ("skyline mouth", U.CEN_X1 - U.CEN_X0),
        ("tower to tower (must be closed: the shield)", U.TOWER_GAP),
        ("tower row -> Kaiju jaw (a fallen tower's slot)", U.KAIJU[1] - U.KAIJU_R - U.TOWER_Y1),
        ("top lanes (between posts)", U.TOP_LANE_POSTS_X[1] - U.TOP_LANE_POSTS_X[0] - 0),
        ("over the top lanes to the arch (orbit path)", tl),
        ("bumper to bumper", min(math.dist(a, b) for i, a in enumerate(U.BUMPERS) for b in U.BUMPERS[i + 1:]) - 2 * U.BUMPER_R),
    ]
    return [(n, round(v, 1), verdict(v)) for n, v in out]


def placement():
    """Heights as % of the way from the flipper tips to the top (the open-table rule: the shot line at 45-56 %)."""
    tip_y = L.TIP_L_REST[1]
    span = L.TOP_Y - tip_y
    pc = lambda y: round((y - tip_y) / span * 100, 1)
    return [("sling tops", pc(L.SLING_TOP_L[1])), ("railgun (side wall)", pc(U.RAILGUN[1])),
            ("grid bank (side wall)", pc(U.GRID_Y[0])), ("orbit mouths", pc(U.ORBIT_MOUTH_Y)),
            ("skyline mouth", pc(U.CEN_MOUTH_Y)), ("ramp mouths", pc(U.RAMP_MOUTH_Y)),
            ("tower fronts", pc(U.TOWER_Y0)), ("Kaiju jaw", pc(U.KAIJU[1]))]


def straight_fan():
    out = {}
    for fl, sp in (("left", L.SWEET_L), ("right", L.SWEET_R)):
        out[fl] = {k: round(math.degrees(math.atan2(m[1] - sp[1], m[0] - sp[0])), 1) for k, m in aim_points().items()}
    return out


# ---------------------------------------------------------------- the flipper carry model (left flipper)
PIV = L.PIVOT_L
LEN, RP, RT = L.FLIP_LEN, L.FLIP_RP, L.FLIP_RT
TH_REST = -L.FLIP_REST
TH_STOP = TH_REST + L.FLIP_TRAVEL
OMEGA = 35.0


def half(a):
    return RP + (RT - RP) * min(max(a / LEN, 0), 1)


def on_face(a, th):
    arm = (math.cos(th), math.sin(th)); n = (-math.sin(th), math.cos(th))
    off = half(a) + R + 0.3
    return (PIV[0] + a * arm[0] + off * n[0], PIV[1] + a * arm[1] + off * n[1]), arm, n


def release(a, rate):
    """Flip with the ball at `along` a rolling out at `rate`: carry it and let it go. -> position, velocity."""
    th = TH_REST
    h = 0.0005
    for _ in range(400):
        arm = (math.cos(th), math.sin(th))
        rate += 5.0 / 7.0 * (OMEGA * OMEGA * a + G * arm[1]) * h
        a += rate * h
        th += OMEGA * h
        if th >= TH_STOP:
            th = TH_STOP
            break
        if a > LEN:
            break
    a = min(a, LEN)
    p, arm, n = on_face(a, th)
    v = (rate * arm[0] + OMEGA * a * n[0], rate * arm[1] + OMEGA * a * n[1])
    return p, v


def roll(a0, v0, t):
    """The ball rolling down the resting flipper: along and rate after t (None once it's off the tip)."""
    acc = 5.0 / 7.0 * G * math.sin(TH_REST)
    a = a0 + v0 * t + 0.5 * acc * t * t
    return (None if a > LEN else (a, v0 + acc * t))


FLY_SKIP = ("flipper pivot", "launch gate", "lane guide", "hex shield", "apex stomp")


def fly(p, v, parts, shots, targets):
    """First thing the launched ball does: crosses a shot's mouth, or touches a part (a reject / a target)."""
    x, y = p; vx, vy = v
    h = 0.001
    pre = [(n, segs_of(part)) for n, part in parts.items() if not any(s in n for s in FLY_SKIP)]
    for _ in range(1500):
        nx, ny = x + vx * h, y + vy * h
        vy += G * h
        for k, (a, b) in shots.items():
            if cross((x, y), (nx, ny), a, b):
                return k
        for n, (ss, r) in pre:
            if min(seg_dist((nx, ny), a, b) for a, b in ss) < R + r:
                for k, ts in targets.items():
                    if n in ts:
                        return k
                return "reject: " + n
        x, y = nx, ny
        if y < 160:
            return "falls back"
    return "still flying"


def mirror_pv(p, v):
    return (2 * L.CX - p[0], p[1]), (-v[0], v[1])


def windows(flipper, feed, a0=20.0, dt=0.0002):
    parts = U.all_parts(mode_parts=False)
    t = 0.0
    rows = []
    while True:
        st = roll(a0, feed, t)
        if st is None:
            break
        p, v = release(*st)
        if flipper == "right":
            p, v = mirror_pv(p, v)
        e = fly(p, v, parts, U.SHOTS, U.TARGET_SHOTS)
        rows.append((round(t * 1000, 1), round(math.degrees(math.atan2(v[1], v[0])), 1), round(math.hypot(*v)), e))
        t += dt
    out = {}
    cur = None
    for t_ms, ang, spd, e in rows + [(None, None, None, "_end")]:
        if e != cur:
            if cur is not None:
                out.setdefault(cur, []).append([start, last, a_start, a_last])
            cur, start, a_start = e, t_ms, ang
        last, a_last = t_ms, ang
    total = rows[-1][0] if rows else 0
    return out, total


def timing_report():
    rep = {}
    for fl in ("left", "right"):
        for feed in (0.0, 300.0, 550.0):
            w, total = windows(fl, feed)
            shots = {}
            for k, runs in w.items():
                ms = sum(b - a + 0.2 for a, b, *_ in runs)
                shots[k] = {"ms": round(ms, 1), "runs": runs}
            rep[f"{fl} flipper, feed {int(feed)} pt/s"] = {"on the flipper ms": total, "shots": shots}
    return rep


# ---------------------------------------------------------------- the drawing
SHOT_COL = {"1 Left orbit": "#4fc3ff", "2 Evac scoop": "#ff6fae", "3 Left ramp": "#7dff9a", "4 Skyline": "#ffd34d",
            "5 Right ramp": "#ff8a5c", "6 Mecha targets": "#ffb347", "7 Right orbit": "#d58cff", "8 Power Grid": "#5cf2e6"}


def aim_points():
    """Where each shot is aimed (the middle of its mouth or target face)."""
    P = U.all_parts()
    out = {k: U.mid(seg) for k, seg in U.SHOTS.items()}
    out["2 Evac scoop"] = U.mid(P["island face L"][1][:2])
    out["6 Mecha targets"] = U.mid(P["island face R"][1][:2])
    out["8 Power Grid"] = U.mid(P["grid1"][1])
    return out


def render(out, rep, fan):
    """The drawing, with PIL (no matplotlib on the Mac): the table at 2 px/pt on the left, the numbers on the right."""
    from PIL import Image, ImageDraw, ImageFont
    S = 2.0
    TW, TH = int(L.W * S), int(L.H * S)
    PANEL = 1250
    img = Image.new("RGB", (TW + PANEL, TH), "#05060a")
    d = ImageDraw.Draw(img, "RGBA")
    def F(size, bold=False, mono=False):
        path = "/System/Library/Fonts/SFNSMono.ttf" if mono else "/System/Library/Fonts/SFNS.ttf"
        f = ImageFont.truetype(path, size)
        if bold and not mono:
            try:
                f.set_variation_by_name("Bold")
            except Exception:
                pass
        return f
    def P_(p):
        return (p[0] * S, TH - p[1] * S)
    def rgba(hexc, a=255):
        hexc = hexc.lstrip("#")
        return tuple(int(hexc[i:i + 2], 16) for i in (0, 2, 4)) + (a,)
    def line(pts, col, w=2, a=255, dash=None):
        pts = [P_(p) for p in pts]
        if not dash:
            d.line(pts, fill=rgba(col, a), width=int(w), joint="curve")
            return
        on, off = dash
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            Ls = math.hypot(x1 - x0, y1 - y0); t = 0.0
            while t < Ls:
                t1 = min(t + on, Ls)
                d.line([(x0 + (x1 - x0) * t / Ls, y0 + (y1 - y0) * t / Ls), (x0 + (x1 - x0) * t1 / Ls, y0 + (y1 - y0) * t1 / Ls)],
                       fill=rgba(col, a), width=int(w))
                t = t1 + off
    def circle(c, r, fill=None, outline=None, w=2):
        x, y = P_(c); r *= S
        d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=outline, width=int(w))
    def text(p, s, col, size=13, bold=False, anchor="mm", a=255):
        d.multiline_text(P_(p), s, fill=rgba(col, a), font=F(size, bold), anchor=anchor, align="center", spacing=2)

    d.polygon([P_(p) for p in L.outer_wall()], fill=rgba("#0e1220"))
    # the open band
    d.rectangle([P_((35, U.ORBIT_MOUTH_Y))[0], P_((35, U.ORBIT_MOUTH_Y))[1], P_((535, L.SLING_TOP_L[1]))[0],
                 P_((535, L.SLING_TOP_L[1]))[1]], fill=rgba("#59f28c", 12))
    text((L.CX, 640), "open lower table\n(no magnet, nothing across the middle)", "#59f28c", 15, a=150)
    # ramps (clear plastic later)
    for nm, path in U.ramp_paths().items():
        if "crossover" in nm:
            line(path, "#ff8a5c", 2, 210, dash=(9, 6))
        else:
            line(path, "#bfe8ff", 34, 28)
            line(path, "#bfe8ff", 2, 180, dash=(5, 5))
    text((420, 1135), "crossover wire: right ramp diverter → railgun", "#ff8a5c", 12)
    line(U.SUBWAY, "#00e5ff", 2, 200, dash=(3, 5))
    text((262, 742), "subway (under the floor)", "#00e5ff", 11)
    # railgun sweep (a scripted ride)
    piv = P_(U.RAILGUN_PIVOT); r = 340 * S
    d.pieslice([piv[0] - r, piv[1] - r, piv[0] + r, piv[1] + r], -93, -38, fill=rgba("#e3a6ff", 14))
    text((92, 572), "railgun: 55° sweep\n(fires as a ride)", "#e3a6ff", 12)
    # parts
    P = U.all_parts(mode_parts=True)
    for name, part in P.items():
        pop = "pop-up" in name
        col = ("#ff9a3d" if ("sling" in name and "post" not in name) or "gate" in name else
               "#5cf2e6" if name.startswith("grid") else "#59f28c")
        if name.startswith("tower"):
            x0, y0, x1, y1 = U.TOWERS[name]
            a_, b_ = P_((x0, y1)), P_((x1, y0))
            d.rectangle([a_, b_], fill=rgba("#3a4560"), outline=rgba("#c9d6ff"), width=3)
            text(((x0 + x1) / 2, (y0 + y1) / 2), "TOWER " + name.split()[1], "#ffffff", 14, True)
            continue
        if name == "railgun":
            x0, y0, x1, y1 = U.RAILGUN
            d.rectangle([P_((x0, y1)), P_((x1, y0))], fill=rgba("#5b3a6e"), outline=rgba("#e3a6ff"), width=2)
            continue
        if part[0] == "poly":
            line(part[1], col, 5 if name.startswith("grid") else 3, dash=(6, 5) if pop else None)
        else:
            fc = (rgba("#b3262b") if name == "kaiju jaw" else rgba("#2b6cff") if name.startswith("bumper") else rgba("#d9d9d9"))
            circle(part[1], part[2], fill=None if pop else fc, outline=rgba(col), w=2)
    for side, piv in (("L", L.PIVOT_L), ("R", L.PIVOT_R)):
        for raised, a_ in ((0.0, 235), (L.FLIP_TRAVEL, 80)):
            tip, poly = L.flipper_poly(piv, side, raised)
            d.polygon([P_(p) for p in poly], fill=rgba("#e8e8e8", a_))
    circle(U.PORTAL, U.PORTAL_R, fill=rgba("#001018"), outline=rgba("#00e5ff"), w=2)
    text(U.KAIJU, "KAIJU", "#ffffff", 13, True)
    text((U.PORTAL[0] + 40, U.PORTAL[1] - 2), "portal", "#00e5ff", 12)
    sx, sy = U.SPINNER
    line([(sx - 18, sy), (sx + 18, sy)], "#d58cff", 6)
    text((sx, sy + 22), "spinner\n(Voltjaw)", "#d58cff", 11)
    text((U.STOMP[0], U.STOMP[1] + 30), "Apex Rex stomp (pop-up)", "#ff9a3d", 11)
    text((U.HEX_POST[0] + 70, U.HEX_POST[1] - 6), "hex shield (pop-up)", "#99ffdd", 11)
    for i, x in enumerate(("D", "E", "F")):
        text(((U.TOP_LANE_POSTS_X[i] + U.TOP_LANE_POSTS_X[i + 1]) / 2, U.TOP_LANE_Y1 + 12), x, "#ffd34d", 15, True)
    text((284, 1160), "Reactor pops", "#9bb8ff", 11)
    text((128, 1060), "pops drain\nto the orbit lanes", "#8a93a6", 11)
    # tower HP lamps (3 each) + the Kaiju HP row
    for n, lamps in U.TOWER_HP_LAMPS.items():
        for p in lamps:
            circle(p, 5, fill=rgba("#ff5a3d", 230))
    # the straight fan from both sweet spots: each shot's best flipper solid, the other faint
    for fl, sp in (("left", L.SWEET_L), ("right", L.SWEET_R)):
        for k, m in aim_points().items():
            best = best_flipper(rep, k)
            if fl == best:
                line([sp, m], SHOT_COL[k], 2, 170)
            else:
                line([sp, m], SHOT_COL[k], 1, 70, dash=(3, 6))
    for k, seg in U.SHOTS.items():
        line(list(seg), SHOT_COL[k], 6, 230)
    # inserts: arrows at each mouth, numbered
    for k, (x, y) in U.inserts().items():
        c = rgba(SHOT_COL[k], 225)
        if k == "8 Power Grid":
            tri = [(x + 16, y), (x - 6, y + 11), (x - 6, y - 11)]
            body = [(x - 22, y + 4), (x - 6, y + 4), (x - 6, y - 4), (x - 22, y - 4)]
            num = (x - 34, y)
        else:
            tri = [(x, y + 18), (x - 11, y - 2), (x + 11, y - 2)]
            body = [(x - 5, y - 2), (x + 5, y - 2), (x + 5, y - 20), (x - 5, y - 20)]
            num = (x, y - 34)
        d.polygon([P_(p) for p in tri], fill=c); d.polygon([P_(p) for p in body], fill=c)
        text(num, k.split()[0], SHOT_COL[k], 22, True)
    labels = {"1 Left orbit": (46, 990, "LEFT\nORBIT\n(harbour)"), "3 Left ramp": (196, 850, "LEFT\nRAMP\n(subway)"),
              "4 Skyline": (284, 835, "SKYLINE"), "5 Right ramp": (372, 850, "RIGHT\nRAMP\n(mecha)"),
              "7 Right orbit": (522, 990, "RIGHT\nORBIT\n(airstrike)"), "2 Evac scoop": (118, 812, "EVAC"),
              "6 Mecha targets": (450, 812, "MECHA")}
    for k, (x, y, s_) in labels.items():
        text((x, y), s_, SHOT_COL[k], 13, True)
    text((462, 612), "POWER\nGRID", SHOT_COL["8 Power Grid"], 13, True)
    text((284, 12), "T13 M3 sketch · world 600 × 1300 pt · ball r 15", "#6f7891", 13)

    # the panel
    x0 = TW + 40; y = 40
    def row(s_, col="#e8e8e8", size=20, bold=False, mono=False, gap=8):
        nonlocal y
        d.text((x0, y), s_, fill=rgba(col), font=F(size, bold, mono))
        y += size + gap
    row("Table 13 · Kaiju Protocol: Claude Cut", "#ffffff", 34, True)
    row("M3 upper table: a sketch for Aaron's approval (no code yet)", "#c9d6ff", 22)
    y += 10
    for s_ in ["• The skyline shields the Kaiju: 3 towers, 60 pt (2 balls) wide, 10 pt apart (closed).",
               "• A tower falls → its own channel to the jaw opens → only then can the Kaiju be hurt.",
               "• Towers sit behind the skyline mouth (70 % up), not in a row across the shot line.",
               "• Lower table open: railgun and Power Grid hug the side walls; hex shield / stomp pop up.",
               "• Ramps run over the plaza's edges, clear plastic later: the towers show through them."]:
        row(s_, "#c9d6ff", 18)
    y += 14
    row("Straight-line fan (degrees from each flipper's sweet spot)", "#ffffff", 22, True)
    row(f"{'shot':18s}{'left':>8s}{'right':>8s}", "#8a93a6", 18, mono=True)
    order = U.SHOT_ORDER
    for k in order:
        row(f"{k:18s}{fan['left'][k]:8.1f}{fan['right'][k]:8.1f}", SHOT_COL[k], 18, mono=True, gap=4)
    y += 16
    row("Flip-timing windows, ms (Kc flipper model)", "#ffffff", 22, True)
    row("ball rolling down the flipper from an inlane at 0 (cradle), 300, 550 pt/s", "#8a93a6", 16)
    head = f"{'':16s}" + "".join(f"{k.split()[0]:>6s}" for k in order) + "  on flipper"
    row(head, "#8a93a6", 18, mono=True)
    for key, r in rep.items():
        sh = r["shots"]
        lab = key.replace(" flipper, feed ", " ").replace(" pt/s", "")
        vals = "".join(f"{sh[k]['ms']:6.0f}" if k in sh else f"{'·':>6s}" for k in order)
        row(f"{lab:16s}{vals}{r['on the flipper ms']:9.0f}", "#e8e8e8", 18, mono=True, gap=4)
    y += 8
    row("1 L orbit · 2 Evac · 3 L ramp · 4 skyline · 5 R ramp · 6 Mecha · 7 R orbit · 8 Power Grid", "#8a93a6", 16)
    y += 16
    row("Gap check", "#ffffff", 22, True)
    rows = gap_check()
    wedges = [r_ for r_ in rows if r_[1] == "WEDGE"]
    row(f"WEDGES: {len(wedges)}   (closed < 30, passage ≥ 45; 30–45 would be a wedge)", "#7dff9a" if not wedges else "#ff5a5a", 18)
    for n, g, v in named_passages():
        row(f"{g:6.1f}  {v:8s} {n}", "#c9d6ff", 16, mono=True, gap=3)
    img.save(out)


def best_flipper(rep, k):
    best, ms = "left", -1
    for key, r in rep.items():
        if "550" not in key:
            continue
        v = r["shots"].get(k, {}).get("ms", 0)
        if v > ms:
            best, ms = key.split()[0], v
    return best


if __name__ == "__main__":
    args = [x for x in sys.argv[1:] if not x.startswith("--")]
    if "--render-only" in sys.argv:                     # redraw from a saved report (the timing sweep takes ~2 min)
        saved = json.load(open(args[1]))
        render(args[0], saved["timing"], saved["fan"])
        sys.exit(0)
    rows = gap_check()
    bad = [r for r in rows if r[1] == "WEDGE"]
    print("PAIRS < 60 pt (upper table and its neighbours)")
    for g, v, a, b in rows:
        if v != "joined":
            print(f"  {g:6.1f}  {v:8s} {a} / {b}")
    print("NAMED PASSAGES")
    for n, g, v in named_passages():
        print(f"  {g:6.1f}  {v:8s} {n}")
    print("PLACEMENT (% from the flipper tips to the top)")
    for n, p in placement():
        print(f"  {p:5.1f}%  {n}")
    fan = straight_fan()
    print("STRAIGHT FAN (deg)", json.dumps(fan, indent=1))
    rep = timing_report()
    for key, r in rep.items():
        print(key, f"on flipper {r['on the flipper ms']} ms")
        for k, v in sorted(r["shots"].items(), key=lambda kv: -kv[1]["ms"]):
            print(f"   {v['ms']:6.1f} ms  {k}   runs {[(a, b, aa, ab) for a, b, aa, ab in v['runs']]}")
    print(f"WEDGES: {len(bad)}")
    if len(args) > 1:
        json.dump({"gaps": rows, "named": named_passages(), "placement": placement(), "fan": fan, "timing": rep},
                  open(args[1], "w"), indent=1)
    if args:
        render(args[0], rep, fan)
