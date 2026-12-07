"""pymunk checks for each location of the adaptive Naturalist (nat_world.py). Same physics as nat_sim.py (real scale:
gravity 900, ball r 15, walls e 0.3, 1/120 s), flippers static at rest, slings passive, bumpers kick 900 outward,
the launch gate solid, the crystals solid faces. Per location:
  fan      curved shot fan from both sweet spots, 40-130 deg at 1,600 and 2,000 pt/s: the first event (the switch rules)
  stuck    1,000 random drops in the upper table: rests outside a catch zone
  follow   what happens after each shot (orbit round? lane fall-backs: where do they land?)
Usage: python3 nat_world_sim.py [pond|cave] [fan|stuck|follow ...]
"""
import math, random, sys
import pymunk
import nat_layout as K
import nat_world as W

G, STEP, KICK = 900.0, 1 / 120, 900.0


def build(space, loc, extra=()):
    for nm, part in W.floor_parts(loc, mode_parts=False).items():
        if part[0] == "poly":
            for a, b in zip(part[1], part[1][1:]):
                s = pymunk.Segment(space.static_body, a, b, 0.5); s.elasticity, s.friction = 0.3, 0.1; space.add(s)
        elif part[0] == "circle":
            c = pymunk.Circle(space.static_body, part[2], part[1]); c.elasticity, c.friction = 0.3, 0.1; space.add(c)
    for piv, side in ((K.PIVOT_L, "L"), (K.PIVOT_R, "R")):
        tip, poly = K.flipper_poly(piv, side)
        s = pymunk.Poly(space.static_body, poly); s.elasticity, s.friction = 0.3, 0.4
        space.add(s, pymunk.Circle(space.static_body, K.FLIP_RP, piv), pymunk.Circle(space.static_body, K.FLIP_RT, tip))
    for c, r in extra:
        sh = pymunk.Circle(space.static_body, r, c); sh.elasticity, sh.friction = 0.3, 0.1; space.add(sh)


def new_space(loc, extra=()):
    sp = pymunk.Space(); sp.gravity = (0, -G); sp.iterations = 20
    build(sp, loc, extra)
    return sp


def ball(space, pos, vel):
    b = pymunk.Body(0.08, pymunk.moment_for_circle(0.08, 0, W.BALL_R))
    b.position, b.velocity = pos, vel
    s = pymunk.Circle(b, W.BALL_R); s.elasticity, s.friction = 0.1, 0.1
    space.add(b, s)
    return b


def bump(b, loc):
    for c in loc.BUMPERS:
        d = math.dist(b.position, c)
        if d < loc.BUMPER_R + W.BALL_R + 1.0:
            u = ((b.position.x - c[0]) / d, (b.position.y - c[1]) / d)
            b.velocity = (u[0] * KICK, u[1] * KICK)
            return True
    return False


SWEETS = {"left": W.SWEET_L, "right": W.SWEET_R}


def shoot(loc, fl, ang, spd, seconds=3.0, track=None, follow=False):
    sp = new_space(loc)
    u = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
    b = ball(sp, SWEETS[fl], (spd * u[0], spd * u[1]))
    prev, risen, first, path = (b.position.x, b.position.y), False, None, []
    for _ in range(int((7.0 if follow else seconds) / STEP)):
        sp.step(STEP); bump(b, loc)
        p = (b.position.x, b.position.y); path.append(p)
        if track is not None:
            track.append(p)
        e = loc.event(prev, p)
        if e and not first:
            first = e
            if not follow:
                return first, path
        risen = risen or p[1] > 500
        if follow and first and p[1] < 440:
            return first, path
        if not follow and risen and p[1] < 330:
            return None, path
        prev = p
    return first, path


def fan(loc, speeds=(1600, 2000), lo=40.0, hi=130.0, step=0.25):
    res = {}
    for fl in ("left", "right"):
        for spd in speeds:
            row, a = [], lo
            while a <= hi + 1e-9:
                row.append((round(a, 2), shoot(loc, fl, a, spd)[0])); a += step
            res[(fl, spd)] = row
    return res


def windows(row):
    out, cur, start, last = {}, None, None, None
    for a, e in row + [(999, "_end")]:
        if e != cur:
            if cur:
                out.setdefault(cur, []).append((start, last))
            cur, start = e, a
        last = a
    return out


def main_window(row, shot):
    runs = [r for r in windows(row).get(shot, []) if r[1] - r[0] >= 0.75]
    return max(runs, key=lambda r: r[1] - r[0]) if runs else None


def landing(x):
    return ("left outlane" if x < K.GUIDE_X else "left inlane" if x < K.SLING_X else
            "right outlane" if x > K.M((K.GUIDE_X, 0))[0] else "right inlane" if x > K.M((K.SLING_X, 0))[0]
            else "left flipper side" if x < W.CX else "right flipper side")


def follow_all(loc, F):
    """Every shot in its window followed on: orbit round? where does it come down?"""
    out = {}
    for (fl, spd), row in F.items():
        for a, e in row:
            if e is None:
                continue
            first, path = shoot(loc, fl, a, spd, follow=True)
            r = out.setdefault(e, {"n": 0, "round": 0, "canopy": 0, "lands": {}})
            r["n"] += 1
            if any(p[1] > 1150 and 150 < p[0] < 480 for p in path):
                r["canopy"] += 1
            if e in ("Tunnel orbit",) and any(p[0] > W.LANE_R_X and p[1] < 1000 for p in path[len(path) // 4:]) \
                    and max(p[1] for p in path) > 1250:
                r["round"] += 1
            if path and path[-1][1] < 440:
                k = landing(path[-1][0])
                r["lands"][k] = r["lands"].get(k, 0) + 1
    return out


def _seg_d(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = 0.0 if dx == dy == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.dist(p, (a[0] + dx * t, a[1] + dy * t))


def in_table(loc, p, parts):
    x, y = p
    if not (W.WALL_L + W.BALL_R < x < W.WALL_R - W.BALL_R) or y > 1312:
        return False
    if y > 1150:
        t = (y - 1150) / 180
        inset = 180 * (1 - math.sqrt(max(0, 1 - t)))
        if x < W.WALL_L + inset + 20 or x > K.SHOOT_OUT - inset - 20:
            return False
    if K.point_in_poly(p, loc.island()):
        return False
    if loc is W.Pond and x < 75 and 560 < y < 730:
        return False                                  # inside the Reed Bed pocket
    for nm, part in parts.items():
        if part[0] == "poly":
            if any(_seg_d(p, a, b) < W.BALL_R + 1.5 for a, b in zip(part[1], part[1][1:])):
                return False
        elif part[0] == "circle" and math.dist(p, part[1]) < part[2] + W.BALL_R + 1.5:
            return False
    if loc is W.Cave and x < W.WALL_L + 44 + W.BALL_R and 515 < y < 760:
        return False                                  # behind the left knee
    return True


def stuck(loc, n=1000, seed=11, extra=()):
    random.seed(seed)
    parts = W.floor_parts(loc, mode_parts=False)
    rows, caught = [], 0
    for _ in range(n):
        while True:
            p = (random.uniform(30, 570), random.uniform(480, 1310))
            if in_table(loc, p, parts) and not any(math.dist(p, c) < r + W.BALL_R + 2 for c, r in extra):
                break
        sp = new_space(loc, extra)
        a = random.uniform(0, 2 * math.pi); s = random.uniform(0, 600)
        b = ball(sp, p, (s * math.cos(a), s * math.sin(a)))
        slow = 0.0
        for _ in range(int(8 / STEP)):
            sp.step(STEP); bump(b, loc)
            q = (b.position.x, b.position.y)
            if loc.catch_zone(q):
                caught += 1; break
            if q[1] < 330:
                break
            if b.velocity.length < 5:
                slow += STEP
                if slow > 2.0:
                    rows.append((p, q)); break
            else:
                slow = 0.0
    return len(rows), caught, n, rows


if __name__ == "__main__":
    loc = {"pond": W.Pond, "cave": W.Cave}[sys.argv[1]]
    what = sys.argv[2:] or ["fan", "follow", "stuck"]
    if "fan" in what or "follow" in what:
        F = fan(loc)
        print(f"{loc.TITLE}: CURVED FAN (main window per shot, deg)")
        for (fl, spd), row in F.items():
            ws = []
            for shot in loc.SHOTS:
                w = main_window(row, shot)
                if w:
                    ws.append(f"{shot} {w[0]:.2f}-{w[1]:.2f} ({w[1] - w[0] + 0.25:.2f})")
            print(f"  {fl} @ {spd}: " + " · ".join(ws))
    if "follow" in what:
        for e, r in follow_all(loc, F).items():
            print(f"  {e:16s} n {r['n']:3d}  round {r['round']:3d}  canopy {r['canopy']:3d}  lands {r['lands']}")
    if "stuck" in what:
        s, c, n, rows = stuck(loc)
        print(f"  STUCK {s}/{n} (caught {c})")
        for p, q in rows[:12]:
            print(f"     dropped ({p[0]:.0f}, {p[1]:.0f}) -> rests ({q[0]:.0f}, {q[1]:.0f})")
