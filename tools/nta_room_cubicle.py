"""9 to Alive (Table 10): the CUBICLE FARM, the first middle floor (round 1 layout sketch, no Swift).
Notion (approved floor list): "a zombie conga line snakes through; knock down cubicle walls (drop targets) to clear a
path". A room on Neon's shared cell kit (nl_kit.py), with:
  - STAIRS: the Lobby's centre ramp and top exit, unchanged (same shot, same floor-solid low end).
  - CUBICLE WALLS: a bank of three drop targets right across the stairs' mouth. While any wall stands, a stairs shot
    hits the bank; with all three down the stairs are open.
  - THE CONGA LINE: four zombies shuffle back and forth along a snaking path over the upper middle (under the drawn
    stairs). They're solid while they walk. When the line's leader passes the stairs, one knocked-down wall pops back up
    ("someone put the cubicle back"). A bonk on a zombie knocks the line back to its start.
  - BARRICADE B.A.R: three filing cabinets in the upper left, the Lobby's reception desk mirrored, so on this floor it's
    the RIGHT flipper's shot (the Lobby's is the left's).
  - FIRE ALARM: a standup on the right wall, the LEFT flipper's shot (the first fan found ~25 deg of its sweep hitting
    only wall). Pulling it sets off the sprinklers: every cubicle wall drops at once and the conga line scatters back to
    its start (a hard-shot shortcut to the stairs).
World points, origin bottom-left."""
import math
from nl_kit import *
import nta_room_lobby as LOB

NAME = "cubicle"
EXITS = ("top",)

SWEET_L, SWEET_R = LOB.SWEET_L, LOB.SWEET_R
stair_outline, stair_half_at = LOB.stair_outline, LOB.stair_half_at
STAIR_MOUTH_Y, STAIR_U_TOP, STAIR_MOUTH_HALF, STAIR_POST_R = LOB.STAIR_MOUTH_Y, LOB.STAIR_U_TOP, LOB.STAIR_MOUTH_HALF, LOB.STAIR_POST_R

# ---------------------------------------------------------------- CUBICLE WALLS (drop bank across the stairs' mouth)
WALL_FACE_Y = STAIR_MOUTH_Y - 24.0  # the bank's face (556): 24 below the mouth posts
WALL_DEPTH = 8.0                    # how thick a standing wall is
WALL_W = 20.0
WALL_GAP = 3.0                      # between walls (closed: < 1 ball)
WALL_NAMES = ("W1", "W2", "W3")
def cubicle_walls():
    """[(name, face a, face b, centre)] left to right, faces pointing down (toward the flippers)."""
    total = 3 * WALL_W + 2 * WALL_GAP
    x0 = CX - total / 2
    out = []
    for i, n in enumerate(WALL_NAMES):
        a = x0 + i * (WALL_W + WALL_GAP)
        out.append((n, (a, WALL_FACE_Y), (a + WALL_W, WALL_FACE_Y), (a + WALL_W / 2, WALL_FACE_Y)))
    return out
def wall_block(w):
    _, a, b, _ = w
    return [a, b, (b[0], b[1] + WALL_DEPTH), (a[0], a[1] + WALL_DEPTH), a]

# ---------------------------------------------------------------- BARRICADE (filing cabinets: the Lobby desk, mirrored)
def cabinets():
    (l, r), targets, block = LOB.desk()
    tg = [(letter, M(fb), M(fa), M(c), (-n[0], n[1])) for letter, fa, fb, c, n in targets]
    tg = [(l2,) + t[1:] for l2, t in zip(("R", "A", "B"), tg)]   # mirrored, so B reads leftmost again
    return [M(p) for p in block], tg

# ---------------------------------------------------------------- THE CONGA LINE (walks; drawn path, sized bodies)
CONGA_COUNT = 5                     # conga v2: 4 -> 5 (a longer line covers the stairs longer)
CONGA_R = 15.0                      # each zombie's body (a ball-sized bean, solid)
CONGA_SPACING = 42.0                # along the path, centre to centre
CONGA_SPEED = 60.0                  # pt/s round the back and sides (conga v2)
CONGA_FRONT_SPEED = 22.0            # pt/s while the line's middle is on the front leg: it dawdles across the stairs
# (conga v2, nta_cubicle_checks.py: the stairs shot is blocked ~42% of a ~21 s lap; round 1's path: never)
# Conga v2 (Aaron 2026-12-19: "Conga line doesn't really block you it feels too easy"): a closed LOOP round the
# stairs instead of a back-and-forth over the upper middle. The front leg runs right across the cubicle walls and the
# stairs' mouth (zombie tops 51 below the bank: a passage, not a wedge), so while the line passes, the stairs and wall
# shots hit zombies; the side legs cross the cabinet and alarm shots; the back leg is round 1's S over the upper middle.
CONGA_FRONT_Y = 490.0
CONGA_SIDE_X = (185.0, 415.0)
CONGA_CORNER_R = 40.0
def _arc(c, r, a0, a1, n=8):
    return [(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), c[1] + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
def conga_path(n=30):
    """A closed loop (last point = first), walked clockwise as seen on the table: along the front leg left -> right,
    up the right leg, back over the upper middle right -> left (round 1's S), down the left leg."""
    xl, xr = CONGA_SIDE_X
    y0, R = CONGA_FRONT_Y, CONGA_CORNER_R
    back_y = lambda x: 735.0 + 32.0 * math.sin(2 * math.pi * (x - 175.0) / 250.0)
    pts = [(xl + R, y0)]
    pts += [(xl + R + (xr - xl - 2 * R) * i / n, y0) for i in range(1, n + 1)]
    pts += _arc((xr - R, y0 + R), R, -90, 0)[1:]
    top_r = back_y(xr) - R
    pts += [(xr, y0 + R + (top_r - y0 - R) * i / n) for i in range(1, n + 1)]
    pts += _arc((xr - R, top_r), R, 0, 90)[1:]
    pts += [(x, back_y(x)) for x in [xr - R - (xr - xl - 2 * R) * i / n for i in range(1, n + 1)]]
    top_l = back_y(xl + R)
    pts += _arc((xl + R, top_l - R), R, 90, 180)[1:]
    pts += [(xl, top_l - R - (top_l - R - y0 - R) * i / n) for i in range(1, n + 1)]
    pts += _arc((xl + R, y0 + R), R, 180, 270)[1:]
    pts[-1] = pts[0]
    return pts

def conga_positions(s):
    """Centres for a leader at arc length s (the line trails behind it)."""
    path = conga_path()
    cum = [0.0]
    for a, b in zip(path, path[1:]): cum.append(cum[-1] + math.dist(a, b))
    def at(d):
        d = max(0.0, min(cum[-1], d))
        for i in range(1, len(cum)):
            if cum[i] >= d:
                f = (d - cum[i - 1]) / max(cum[i] - cum[i - 1], 1e-9)
                a, b = path[i - 1], path[i]
                return (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)
        return path[-1]
    L = cum[-1]
    return [at((s - k * CONGA_SPACING) % L) for k in range(CONGA_COUNT)]

def conga_length():
    p = conga_path(); return sum(math.dist(a, b) for a, b in zip(p, p[1:]))

# ---------------------------------------------------------------- FIRE ALARM (right wall, left flipper)
ALARM_AIM_DEG = 68.0                # from the left flipper's measured launch point (Roof's P sits at 65)
ALARM_DIST = 520.0
ALARM_W = 40.0
def alarm():
    o = (309.0, 250.0)
    a = math.radians(ALARM_AIM_DEG)
    c = (o[0] + math.cos(a) * ALARM_DIST, o[1] + math.sin(a) * ALARM_DIST)
    n = unit(c, o)
    t = (-n[1], n[0])
    fa, fb = add(c, t, ALARM_W / 2), add(c, t, -ALARM_W / 2)
    return fa, fb, n, c
def alarm_block():
    fa, fb, n, c = alarm()
    # T10 B1 (Play Lab 12-24, a ball rested at (563, 877) in 5 games): the old top sloped DOWN into the wall, a cradle
    # for a ball falling down the wall (the Roof flare-block trap again). Now the top rises to the wall and the block
    # runs out along the face's line to the wall, so there's no pocket above it and no wedge behind it.
    inner = add(fb, n, -140.0)
    t = (WALL_R - fa[0]) / (fa[0] - fb[0])
    low = (WALL_R, fa[1] + (fa[1] - fb[1]) * t)
    return [fa, fb, inner, (WALL_R, inner[1] + 24.3), low, fa]

# ---------------------------------------------------------------- parts for the checks
def room_parts(walls_up=True, conga_s=None):
    P = {}
    left, right = stair_outline()
    u = STAIR_U_TOP
    P["stairs U (floor-solid)"] = ("poly", [p for p in left if p[1] < u] + [(CX - stair_half_at(u), u), (CX, u + 16),
                                   (CX + stair_half_at(u), u)] + list(reversed([p for p in right if p[1] < u])))
    for s, sx in (("L", -1), ("R", 1)):
        P[f"stairs mouth post {s}"] = ("circle", (CX + sx * STAIR_MOUTH_HALF, STAIR_MOUTH_Y), STAIR_POST_R)
    if walls_up:
        for w in cubicle_walls(): P[f"cubicle wall {w[0]}"] = ("poly", wall_block(w))
    P["filing cabinets"] = ("poly", cabinets()[0])
    P["fire alarm"] = ("poly", alarm_block())
    if conga_s is not None:
        for i, c in enumerate(conga_positions(conga_s)): P[f"zombie {i + 1}"] = ("circle", c, CONGA_R)
    return P

JOINED = [("stairs U (floor-solid)", "stairs mouth post L"), ("stairs U (floor-solid)", "stairs mouth post R"),
          ("filing cabinets", "outer wall"), ("fire alarm", "outer wall")]
