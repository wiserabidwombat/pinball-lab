"""pymunk checks for the Naturalist's round 4 (nat_deck.py): the FLOOR and the DECK as separate layers. Same physics as
nat_world_sim.py: gravity 900, ball r 15, walls e 0.3, 1/120 s, flippers static at rest, pops kick 900 outward.
  floor fan / follow / stuck      the main table's five shots, where they come down, 1,000 random drops
  deck fan / stuck / drop         the deck's shots from its own flippers, 1,000 drops, the ramp's drop-on
Usage: python3 nat_deck_sim.py [floor|deck] [what ...]"""
import math, random, sys
import pymunk
import nat_layout as K
import nat_deck as N

G, STEP, KICK = 900.0, 1 / 120, 900.0


class Layer:
    def __init__(self, name):
        self.name = name
        if name == "floor":
            self.parts = N.floor_parts
            self.pivots = ((K.PIVOT_L, "L"), (K.PIVOT_R, "R"))
            self.pops, self.pop_r = N.POPS, N.POP_R
            self.event, self.catch = N.floor_event, N.floor_catch
            self.shots, self.flippers = N.FLOOR_SHOTS, N.FLOOR_FLIPPERS
            self.sweets = {"left": K.SWEET_L, "right": K.SWEET_R}
            self.out_y = 330.0
        else:
            self.parts = lambda: N.deck_parts(mode_parts=False)
            self.pivots = ((N.DPIVOT_L, "L"), (N.DPIVOT_R, "R"))
            self.pops, self.pop_r = N.DPOPS, N.DPOP_R
            self.event, self.catch = N.deck_event, N.deck_catch
            self.shots, self.flippers = N.DECK_SHOTS, N.DECK_FLIPPERS
            self.sweets = {"left": N.DSWEET_L, "right": N.DSWEET_R}
            self.out_y = N.DRAIN_Y - 10

    def space(self, raised=None):
        sp = pymunk.Space(); sp.gravity = (0, -G); sp.iterations = 20
        for nm, part in self.parts().items():
            if part[0] == "poly":
                for a, b in zip(part[1], part[1][1:]):
                    s = pymunk.Segment(sp.static_body, a, b, 0.5); s.elasticity, s.friction = 0.3, 0.1; sp.add(s)
            elif part[0] == "circle":
                c = pymunk.Circle(sp.static_body, part[2], part[1]); c.elasticity, c.friction = 0.3, 0.1; sp.add(c)
        for piv, side in self.pivots:
            tip, poly = K.flipper_poly(piv, side, raised.get(side, 0.0) if raised else 0.0)
            s = pymunk.Poly(sp.static_body, poly); s.elasticity, s.friction = 0.3, 0.4
            sp.add(s, pymunk.Circle(sp.static_body, K.FLIP_RP, piv), pymunk.Circle(sp.static_body, K.FLIP_RT, tip))
        return sp


def ball(space, pos, vel):
    b = pymunk.Body(0.08, pymunk.moment_for_circle(0.08, 0, N.BALL_R))
    b.position, b.velocity = pos, vel
    s = pymunk.Circle(b, N.BALL_R); s.elasticity, s.friction = 0.1, 0.1
    space.add(b, s)
    return b


def bump(b, L):
    for c in L.pops:
        d = math.dist(b.position, c)
        if d < L.pop_r + N.BALL_R + 1.0:
            u = ((b.position.x - c[0]) / d, (b.position.y - c[1]) / d)
            b.velocity = (u[0] * KICK, u[1] * KICK)
            return True
    return False


def shoot(L, fl, ang, spd, follow=False, seconds=3.0):
    sp = L.space()
    u = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
    b = ball(sp, L.sweets[fl], (spd * u[0], spd * u[1]))
    prev, risen, first, path = (b.position.x, b.position.y), False, None, []
    for _ in range(int((7.0 if follow else seconds) / STEP)):
        sp.step(STEP); bump(b, L)
        p = (b.position.x, b.position.y); path.append(p)
        e = L.event(prev, p)
        if e and not first:
            first = e
            if not follow:
                return first, path
        risen = risen or p[1] > L.sweets[fl][1] + 250
        if follow and first and (p[1] < (440 if L.name == "floor" else L.out_y) or L.catch(p)):
            return first, path
        if not follow and risen and p[1] < L.sweets[fl][1] + 120:
            return None, path
        prev = p
    return first, path


def fan(L, speeds=(1600, 2000), lo=40.0, hi=135.0, step=0.25):
    res = {}
    for fl in ("left", "right"):
        for spd in speeds:
            row, a = [], lo
            while a <= hi + 1e-9:
                row.append((round(a, 2), shoot(L, fl, a, spd)[0])); a += step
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
            else "left flipper side" if x < N.CX else "right flipper side")


def follow_all(L, F):
    out = {}
    for (fl, spd), row in F.items():
        for a, e in row:
            if e is None or e in ("Field station", "Boardwalk ramp", "Reed Bed"):
                continue
            first, path = shoot(L, fl, a, spd, follow=True)
            r = out.setdefault(e, {"n": 0, "round": 0, "pops": 0, "lands": {}})
            r["n"] += 1
            if L.name == "floor":
                if any(math.dist(p, c) < N.POP_R + N.BALL_R + 2 for p in path for c in N.POPS):
                    r["pops"] += 1
                if e == "Left orbit" and max(p[1] for p in path) > 1250 and any(p[0] > N.ORBIT_R_X and p[1] < 960 for p in path):
                    r["round"] += 1
                if path and path[-1][1] < 440:
                    k = landing(path[-1][0]); r["lands"][k] = r["lands"].get(k, 0) + 1
            else:
                k = None
                seen = False
                for p in path:
                    seen = seen or bool(L.event(p, p) is None and False)
                for i, p in enumerate(path[1:], 1):
                    if N.in_reed_pocket(p) or math.dist(p, N.REED_HOLE) < N.REED_CAPTURE_R:
                        k = "reed"; break
                    if path[i - 1][1] >= 1095 > p[1]:
                        k = ("down the middle" if 205 < p[0] < 245 else
                             "left flipper" if p[0] < N.DECK_CX else "right flipper"); break
                k = k or "still up"
                r["lands"][k] = r["lands"].get(k, 0) + 1
    return out


def _seg_d(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = 0.0 if dx == dy == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.dist(p, (a[0] + dx * t, a[1] + dy * t))


def free(L, p, parts):
    for nm, part in parts.items():
        if part[0] == "poly":
            if any(_seg_d(p, a, b) < N.BALL_R + 1.5 for a, b in zip(part[1], part[1][1:])):
                return False
        elif math.dist(p, part[1]) < part[2] + N.BALL_R + 1.5:
            return False
    return True


def inside_floor(p):
    x, y = p
    if not (N.WALL_L + N.BALL_R < x < N.WALL_R - N.BALL_R) or y > 1312:
        return False
    if y > 1150:
        t = (y - 1150) / 180
        inset = 180 * (1 - math.sqrt(max(0, 1 - t)))
        if x < N.WALL_L + inset + 20 or x > K.SHOOT_OUT - inset - 20:
            return False
    for poly in (N.left_divider(), N.station(), N.right_divider()):
        if K.point_in_poly(p, poly):
            return False
    if x < N.WALL_L + 44 + N.BALL_R and 515 < y < 760:
        return False
    if x > N.WALL_R - 44 - N.BALL_R and 515 < y < 760:
        return False
    return True


def inside_deck(p):
    x, y = p
    if not (N.DECK_L + N.BALL_R < x < N.DECK_R - N.BALL_R) or y < 1080:
        return False
    top = N.deck_top_arc()
    ty = min(q[1] for q in top if abs(q[0] - x) < 15) if any(abs(q[0] - x) < 15 for q in top) else 1300
    if y > ty - N.BALL_R - 2:
        return False
    if x < 130 and y > 1180:
        return False                          # the Reed Bed pocket
    feed_y = N.DFEED_TOP_L[1] - (x - N.DECK_L) * math.tan(N.DFEED_SLANT) if x < N.DECK_CX else \
        N.DFEED_TOP_L[1] - (N.DECK_R - x) * math.tan(N.DFEED_SLANT)
    return y > feed_y + N.BALL_R + 2


def stuck(L, n=1000, seed=11):
    random.seed(seed)
    parts = L.parts()
    inside = inside_floor if L.name == "floor" else inside_deck
    ylo, yhi = (480, 1310) if L.name == "floor" else (1080, 1310)
    rows, caught = [], 0
    for _ in range(n):
        while True:
            p = (random.uniform(30, 570), random.uniform(ylo, yhi))
            if inside(p) and free(L, p, parts):
                break
        sp = L.space()
        a = random.uniform(0, 2 * math.pi); s = random.uniform(0, 600)
        b = ball(sp, p, (s * math.cos(a), s * math.sin(a)))
        slow = 0.0
        for _ in range(int(8 / STEP)):
            sp.step(STEP); bump(b, L)
            q = (b.position.x, b.position.y)
            if L.catch(q):
                caught += 1; break
            if q[1] < (330 if L.name == "floor" else 1035):
                break
            if b.velocity.length < 5:
                slow += STEP
                if slow > 2.0:
                    rows.append((p, q)); break
            else:
                slow = 0.0
    return len(rows), caught, n, rows


def ramp_drop(speeds=range(150, 751, 50), seed=3, per=8):
    """The ramp's plastic ends over the deck at RAMP_DROP moving left (a little down). Where does the ball go?
    Flippers raised = held (a player who catches), at rest = not touched."""
    random.seed(seed)
    L = Layer("deck")
    out = {}
    for v in speeds:
        for i in range(per):
            ang = math.radians(180 + random.uniform(5, 25))
            sp = L.space()
            b = ball(sp, N.RAMP_DROP, (v * math.cos(ang), v * math.sin(ang)))
            res, popped = None, False
            for _ in range(int(6 / STEP)):
                sp.step(STEP); popped = bump(b, L) or popped
                q = (b.position.x, b.position.y)
                c = L.catch(q)
                if c:
                    res = c; break
                if q[1] < 1095:
                    side = "down the middle" if 205 < q[0] < 245 else "left flipper" if q[0] < N.DECK_CX else "right flipper"
                    res = f"{side} ({math.hypot(*b.velocity):.0f} pt/s)"; break
            key = res.split(" (")[0] if res else "still up"
            out.setdefault(v, {}).setdefault(key, []).append(res)
    return out


def dock_release(speeds=(0, 40, 80, 120, 160, 200)):
    """The dock lets the ball go down the right feed: arrival speed at the right deck flipper."""
    L = Layer("deck")
    out = {}
    for v in speeds:
        sp = L.space()
        b = ball(sp, N.DOCK, (v * N.DOCK_RELEASE[0], v * N.DOCK_RELEASE[1]))
        res = None
        for _ in range(int(4 / STEP)):
            sp.step(STEP)
            q = (b.position.x, b.position.y)
            if q[1] < 1095:
                side = "down the middle" if 205 < q[0] < 245 else "left flipper" if q[0] < N.DECK_CX else "right flipper"
                res = f"{side} at {math.hypot(*b.velocity):.0f} pt/s"; break
        out[v] = res
    return out


if __name__ == "__main__":
    L = Layer(sys.argv[1] if len(sys.argv) > 1 else "floor")
    what = sys.argv[2:] or ["fan", "follow", "stuck"] + (["drop"] if L.name == "deck" else [])
    if "fan" in what or "follow" in what:
        F = fan(L)
        print(f"{L.name.upper()}: CURVED FAN (main window per shot, deg)")
        for (fl, spd), row in F.items():
            ws = []
            for shot in L.shots:
                w = main_window(row, shot)
                if w:
                    ws.append(f"{shot} {w[0]:.2f}-{w[1]:.2f} ({w[1] - w[0] + 0.25:.2f})")
            print(f"  {fl} @ {spd}: " + " · ".join(ws))
    if "follow" in what:
        for e, r in follow_all(L, F).items():
            print(f"  {e:16s} n {r['n']:3d}  round {r['round']:3d}  pops {r['pops']:3d}  ends {r['lands']}")
    if "stuck" in what:
        s, c, n, rows = stuck(L)
        print(f"  STUCK {s}/{n} (caught {c})")
        for p, q in rows[:12]:
            print(f"     dropped ({p[0]:.0f}, {p[1]:.0f}) -> rests ({q[0]:.0f}, {q[1]:.0f})")
    if "dock" in what:
        for v, r in dock_release().items():
            print(f"  dock release {v:3d} pt/s -> {r}")
    if "drop" in what:
        for v, d in ramp_drop().items():
            sp = sorted(int(r.split("(")[1].split()[0]) for x in d.values() for r in x if r and "(" in r)
            print(f"  ramp drop {v:4d}: " + ", ".join(f"{k} {len(x)}" for k, x in d.items()) +
                  (f"   arrives {sp[0]}-{sp[-1]} pt/s (median {sp[len(sp)//2]})" if sp else ""))
