"""Kaiju Protocol: Claude Cut (Table 13), M3 sketch: the upper table, for Aaron's approval before any Swift.

Builds on kc_layout.py (the lower table, unchanged). World points, origin bottom-left, ball r 15.
What it has to fix from Table 12 (the Gemini table; docs/TABLE13-KAIJU-CLAUDE-CUT.md):
  - the skyline SHIELDS the boss: three towers (60 pt = 2 balls wide) stand shoulder to shoulder (10 pt gaps, closed)
    in front of the Kaiju's chamber, so the Kaiju can only be hit through the slot a fallen tower leaves;
  - the towers are one centrepiece BEHIND the centre shot (y 930-970), not a row across the shot line;
  - the lower middle stays open (nothing between the sling tops and the shot line but side-wall parts and inserts);
  - a spread shot fan: left orbit, left ramp, centre (the skyline), right ramp, right orbit, ~10-12 deg apart, plus
    the Power Grid bank on the right wall.
The layout is symmetric about x 284 (the lower kit is), except the side-wall toys: railgun left, grid bank right,
spinner in the right orbit.
"""
import math
import kc_layout as L
from kc_layout import M, CX, BALL_R, WALL_L, WALL_R, SHOOT_OUT, ARCH_START, TOP_Y

# ---------------------------------------------------------------- the shot line (where the mouths are)
ORBIT_IN_X = 72.0                   # left orbit lane: wall x 20 -> inner wall x 72 (52 wide)
ORBIT_MOUTH_Y = 770.0               # just above the knee (y 515-760)
ORBIT_WALL_TOP_Y = 860.0            # the inner wall ends here; above it the lane is open to the pops' exit pocket

RAMP_X0, RAMP_X1 = 153.0, 228.0     # left ramp's mouth (75 wide = 2.5 balls); the right ramp mirrors it (340-415)
# (v3: moved in onto each flipper's early-flip plateau from an inlane feed, and right up to the skyline: a single nose
#  post between them, so no block face eats the most common flips; see kc_m3.py's timing windows)
NOSE_POST = (234.0, 795.0)          # between the left ramp and the skyline (mirrored on the right)
NOSE_R = 6.0
# RAMP_SOLID_Y (below): the ramp's low end, solid for floor balls, up to where its outer wall meets the island slope
PLAZA_X0 = 184.0                    # the plaza (and the tower row) is wider than the gap between the ramp mouths:
                                    # its walls run on under the ramps' raised part (clear plastic: the towers show)
RAMP_MOUTH_Y = 800.0
RAMP_TOP_Y = 1000.0                 # where the left ramp turns left over the orbit lane

CEN_X0, CEN_X1 = 240.0, 328.0       # the centre (skyline) mouth: between the nose posts' edges, 88 wide
CEN_MOUTH_Y = 795.0

# ---------------------------------------------------------------- the skyline + the Kaiju's chamber
PLAZA_KNEE_Y = 900.0                # the plaza's walls splay from the mouth to the ramp channels' inner walls
TOWER_Y0, TOWER_Y1 = 930.0, 970.0
TOWER_W, TOWER_GAP = 60.0, 10.0
RAMP_SOLID_Y = ORBIT_WALL_TOP_Y + (RAMP_X0 - ORBIT_IN_X) / (PLAZA_X0 - ORBIT_IN_X) * (TOWER_Y0 - ORBIT_WALL_TOP_Y)
TOWERS = {n: (PLAZA_X0 + i * (TOWER_W + TOWER_GAP), TOWER_Y0, PLAZA_X0 + i * (TOWER_W + TOWER_GAP) + TOWER_W, TOWER_Y1)
          for i, n in enumerate(("tower L", "tower C", "tower R"))}
CHAMBER_SIDE_TOP_Y = 1010.0
ROOF_PEAK = (CX, 1070.0)            # an inverted V: balls dropping out of the pops roll off it to the sides
KAIJU = (CX, 1040.0)                # the Kaiju's jaw: catch / magnet target (r 24)
KAIJU_R = 24.0
DIVIDER_TIP = (261.0, 1000.0)       # 22 pt from the jaw (closed), 48 from the roof (a passage): the channels stay apart right up to it
PORTAL = (CX, 990.0)                # the subway portal, a hole just behind tower C with a lid (rules open it)
PORTAL_R = 17.0

# ---------------------------------------------------------------- top lanes D-E-F + the Reactor pops
TOP_LANE_POSTS_X = (216.0, 272.0, 328.0, 384.0)
TOP_LANE_Y0, TOP_LANE_Y1 = 1190.0, 1218.0   # 45+ under the arch, so an orbit passes over them
TOP_LANE_POST_R = 5.0
BUMPERS = [(226.0, 1092.0), (342.0, 1092.0), (284.0, 1118.0)]   # closed (< 30) to the roof, 45+ to the lane posts
BUMPER_R = 22.0

# ---------------------------------------------------------------- side-wall toys
# M3 v1: a wedge on the left knee, its top sloped (a ball coming down the orbit lane rolls off it, never rests on it)
RAILGUN_POLY = [(40.0, 596.0), (80.0, 604.0), (80.0, 620.0), (46.0, 652.0), (40.0, 596.0)]
RAILGUN_PIVOT = (66.0, 616.0)
RAILGUN = (40.0, 596.0, 80.0, 652.0)
GRID_Y = (575.0, 612.0, 649.0)       # Power Grid 3-bank: standups on the right knee, facing the left flipper
GRID_HALF = 13.0
SPINNER = (522.0, 830.0)            # right orbit: Voltjaw's Power Surge spinner
HEX_POST = (CX, 132.0)               # pop-up Hex-Shield between the flipper tips (only when raised)
HEX_R = 8.0
STOMP = (CX, 860.0)                  # Apex Rex's stomp: a pop-up foot in the plaza (only during his fight)
STOMP_R = 14.0


def bulge_x(y, side="L"):
    """The knee's inner edge at height y (kc_layout.BULGE)."""
    y0, y1, inset, pf = L.BULGE
    if not (y0 <= y <= y1):
        x = WALL_L
    else:
        yp = y0 + pf * (y1 - y0)
        t = (y - y0) / (yp - y0) if y <= yp else (y1 - y) / (y1 - yp)
        x = WALL_L + inset * math.sin(t * math.pi / 2) ** 1.5
    return x if side == "L" else 2 * CX - x


def grid_targets():
    """Three standups on the right knee, each a short segment parallel to the wall, 6 pt off it."""
    out = {}
    for i, y in enumerate(GRID_Y):
        x = bulge_x(y, "R") - 6.0
        out[f"grid{i}"] = ("poly", [(x, y - GRID_HALF), (x, y + GRID_HALF)])
    return out


# M3 v1: the ramp centre line as the game builds it (KcRampPath: runs and arcs), the right ramp the mirror.
# (start, heading) then ("line", length) / ("arc", radius, turn); a left turn is > 0.
RAMP_START = ((RAMP_X0 + RAMP_X1) / 2, RAMP_MOUTH_Y)
RAMP_STEPS = [("line", 160.0), ("arc", 65.0, math.pi), ("line", 300.0), ("arc", 140.0, 0.28), ("line", 131.0)]
RAMP_ENTRY_Y = 860.0                # a floor ball crossing this line up the channel, fast enough, rides the ramp
RAMP_MIN_VY = 250.0
RAILGUN_DROP_Y = 650.0              # the left ramp's diverter: the ride ends here and the ball drops into the railgun


def ramp_centre(start=None, steps=None, mirror=False):
    (x, y), h = (start or RAMP_START), math.pi / 2
    pts = [(x, y)]
    for st in (steps or RAMP_STEPS):
        if st[0] == "line":
            n = max(1, int(math.ceil(st[1] / 10)))
            for i in range(1, n + 1):
                pts.append((x + st[1] * i / n * math.cos(h), y + st[1] * i / n * math.sin(h)))
            x, y = pts[-1]
        else:
            r, turn = st[1], st[2]
            sg = 1 if turn > 0 else -1
            cx_, cy_ = x - sg * r * math.sin(h), y + sg * r * math.cos(h)
            a0 = math.atan2(y - cy_, x - cx_)
            n = max(2, int(math.ceil(abs(turn) * r / 8)))
            for i in range(1, n + 1):
                a = a0 + turn * i / n
                pts.append((cx_ + r * math.cos(a), cy_ + r * math.sin(a)))
            x, y = pts[-1]
            h += turn
    return [M(p) for p in pts] if mirror else pts


def ramp_paths():
    """Centre lines of the ramps (ridden: a floor ball never meets them), clear plastic later."""
    left = ramp_centre()
    drop = [p for p in left if p[1] >= RAILGUN_DROP_Y]
    return {"left ramp (subway ramp)": left, "right ramp (mecha ramp)": ramp_centre(mirror=True),
            "railgun diverter": [drop[-1], RAILGUN_PIVOT]}


SUBWAY = [PORTAL, (220.0, 860.0), (110.0, 720.0), RAILGUN_PIVOT]   # under the floor (drawn dashed)

# M3 v1: the Evac lock scoop, a pocket in the left island's face (it replaces the Evac 2-bank; coordinator's pick
# after Aaron's "keep on going", 12-25). It faces the right flipper (~111 deg from its sweet spot).
SCOOP_W, SCOOP_DEPTH = 40.0, 32.0


def scoop_geometry():
    a, b = (ORBIT_IN_X, ORBIT_MOUTH_Y), (RAMP_X0, RAMP_MOUTH_Y - 10.0)
    L_ = math.hypot(b[0] - a[0], b[1] - a[1])
    u = ((b[0] - a[0]) / L_, (b[1] - a[1]) / L_)
    n_in = (-u[1], u[0])                        # into the island (up-left)
    m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    o0 = (m[0] - u[0] * SCOOP_W / 2, m[1] - u[1] * SCOOP_W / 2)
    o1 = (m[0] + u[0] * SCOOP_W / 2, m[1] + u[1] * SCOOP_W / 2)
    k0 = (o0[0] + n_in[0] * SCOOP_DEPTH, o0[1] + n_in[1] * SCOOP_DEPTH)
    k1 = (o1[0] + n_in[0] * SCOOP_DEPTH, o1[1] + n_in[1] * SCOOP_DEPTH)
    centre = (m[0] + n_in[0] * 17.0, m[1] + n_in[1] * 17.0)
    out = (-n_in[0], -n_in[1])
    return {"face a": a, "face b": b, "o0": o0, "o1": o1, "k0": k0, "k1": k1, "centre": centre, "out": out}


def mecha_targets():
    a, b = M((ORBIT_IN_X, ORBIT_MOUTH_Y)), M((RAMP_X0, RAMP_MOUTH_Y - 10.0))
    m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    return {"mecha0": [a, m], "mecha1": [m, b]}


def upper_parts(mode_parts=False):
    P = {}
    for s, f in (("L", lambda p: p), ("R", M)):
        # orbit inner wall, then the island's top slope up to the plaza wall (balls from the pops roll into the lane)
        P[f"orbit wall {s}"] = ("poly", [f((ORBIT_IN_X, ORBIT_MOUTH_Y)), f((ORBIT_IN_X, ORBIT_WALL_TOP_Y)),
                                         f((PLAZA_X0, TOWER_Y0))])
        # the island's face between the orbit lane and the ramp mouth: the Evac scoop (left), the Mecha 2-bank (right)
        if s == "L":
            g = scoop_geometry()
            P["island face L"] = ("poly", [g["face a"], g["o0"], g["k0"], g["k1"], g["o1"], g["face b"],
                                           (RAMP_X0, RAMP_MOUTH_Y)])
        else:
            P["island face R"] = ("poly", [f((ORBIT_IN_X, ORBIT_MOUTH_Y)), f((RAMP_X0, RAMP_MOUTH_Y - 10.0)),
                                           f((RAMP_X0, RAMP_MOUTH_Y))])
        # the ramp's channel walls up to where it rises over the floor (the low end is solid for floor balls)
        P[f"ramp wall outer {s}"] = ("poly", [f((RAMP_X0, RAMP_MOUTH_Y)), f((RAMP_X0, RAMP_SOLID_Y))])
        P[f"nose post {s}"] = ("circle", f(NOSE_POST), NOSE_R)
        # the plaza's splayed wall: from the nose post out under the ramp to the tower row, then the chamber side
        # (it is also the ramp channel's inner wall at its solid low end)
        P[f"plaza wall {s}"] = ("poly", [f(NOSE_POST), f((PLAZA_X0, TOWER_Y0)),
                                         f((PLAZA_X0, CHAMBER_SIDE_TOP_Y))])
        P[f"chamber roof {s}"] = ("poly", [f((PLAZA_X0, CHAMBER_SIDE_TOP_Y)), f(ROOF_PEAK)])
    for n, (x0, y0, x1, y1) in TOWERS.items():
        P[n] = ("poly", [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)])
    # behind the towers: three channels converging on the jaw, split by dividers that start in the tower gaps, so a
    # ball can only be behind a tower that has fallen (never resting on a standing tower's back); each channel's
    # floor runs back down to its own slot
    for s, f in (("L", lambda p: p), ("R", M)):
        x = PLAZA_X0 + TOWER_W + TOWER_GAP / 2
        P[f"channel divider {s}"] = ("poly", [f((x, TOWER_Y1)), f(DIVIDER_TIP)])
    P["kaiju jaw"] = ("circle", KAIJU, KAIJU_R)
    for i, x in enumerate(TOP_LANE_POSTS_X):
        P[f"top lane post {i}"] = ("poly", [(x, TOP_LANE_Y0), (x, TOP_LANE_Y1)])
    for i, b in enumerate(BUMPERS):
        P[f"bumper {i}"] = ("circle", b, BUMPER_R)
    P["railgun"] = ("poly", RAILGUN_POLY)
    P.update(grid_targets())
    if mode_parts:
        P["hex shield (pop-up)"] = ("circle", HEX_POST, HEX_R)
        P["apex stomp (pop-up)"] = ("circle", STOMP, STOMP_R)
    return P


def all_parts(mode_parts=False):
    P = dict(L.floor_parts())
    P.update(upper_parts(mode_parts))
    return P


# ---------------------------------------------------------------- shots: the mouth line a made shot crosses
SHOTS = {
    "1 Left orbit": ((WALL_L, ORBIT_MOUTH_Y), (ORBIT_IN_X, ORBIT_MOUTH_Y)),
    "3 Left ramp": ((RAMP_X0, RAMP_MOUTH_Y), (RAMP_X1, RAMP_MOUTH_Y)),
    "4 Skyline": ((CEN_X0, CEN_MOUTH_Y), (CEN_X1, CEN_MOUTH_Y)),
    "5 Right ramp": (M((RAMP_X1, RAMP_MOUTH_Y)), M((RAMP_X0, RAMP_MOUTH_Y))),
    "7 Right orbit": (M((ORBIT_IN_X, ORBIT_MOUTH_Y)), M((WALL_L, ORBIT_MOUTH_Y))),
}
# target shots: first contact with one of its parts
TARGET_SHOTS = {"2 Evac scoop": ("island face L",), "6 Mecha targets": ("island face R",),
                "8 Power Grid": ("grid0", "grid1", "grid2")}
SHOT_ORDER = ["1 Left orbit", "2 Evac scoop", "3 Left ramp", "4 Skyline", "5 Right ramp", "6 Mecha targets",
              "7 Right orbit", "8 Power Grid"]


def mid(seg):
    return ((seg[0][0] + seg[1][0]) / 2, (seg[0][1] + seg[1][1]) / 2)


# arrow inserts: one per shot, a little below and in front of its mouth, pointing at it
def inserts():
    out = {}
    for k, seg in SHOTS.items():
        m = mid(seg)
        out[k] = (m[0], m[1] - 70.0)
    for k, s in (("2 Evac scoop", "L"), ("6 Mecha targets", "R")):
        f = (lambda p: p) if s == "L" else M
        out[k] = f(((ORBIT_IN_X + RAMP_X0) / 2, ORBIT_MOUTH_Y - 60.0))
    out["8 Power Grid"] = (bulge_x(612.0, "R") - 60.0, 612.0)
    return out


TOWER_HP_LAMPS = {n: [((x0 + x1) / 2 + dx, TOWER_Y0 - 26.0) for dx in (-16.0, 0.0, 16.0)]
                  for n, (x0, y0, x1, y1) in TOWERS.items()}
