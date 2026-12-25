"""Kaiju Protocol: Claude Cut (Table 13), M1: the lower table and the cabinet (the grey box's floor).

World points, origin bottom-left. Same world and physics family as Table 12 (the Gemini table) and CHOMP!:
600 x 1300, ball r 15, flippers 80 (pivot r 12, tip r 6), gravity -6.0 (900 pt/s^2), 51 deg stroke.
Gap rules at this scale: closed < 30 (1 ball), passages >= 45 (1.5 balls), 30-45 = wedge risk.

Playfield walls x 20 / 548 (centred on x 284), shooter lane x 548-593 (45 wide, Quest's / the Naturalist's).
The lower table is Neon Labyrinth's cell kit as the Naturalist uses it (T11 M1 r2): the angled inlane feeds
(straight guide, sharp corner, 20 deg slant; Aaron 2026-11-24 "the traditional angled feeds"), the guide end at
105 deg round the pivot (clear of the raised flipper), the 90 pt drain chute, and Neon's deep-knee bulge on BOTH
sides (the T8 M1 v3 outlane fix; the Naturalist's left one was replaced by its Reed Bed).
The upper table is empty in M1: its layout is M3 (Python layout + shot fan render, approved before any Swift).
"""
import math

# ---------------------------------------------------------------- scale + world
BALL_R = 15.0
D = 2 * BALL_R
CLOSED_MAX = 30.0
PASSAGE_MIN = 45.0

W, H = 600, 1300
CX = 284.0
WALL_L, WALL_R = 20.0, 548.0
SHOOT_IN, SHOOT_OUT = 548.0, 593.0
ARCH_START, TOP_Y = 1090.0, 1270.0
ARCH_MID_X = (WALL_L + SHOOT_OUT) / 2   # 306.5


def M(p):
    """Mirror across the playfield's centre line (x 284)."""
    return (2 * CX - p[0], p[1])


def quad(p0, c, p1, n=24):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1])
            for t in (i / n for i in range(n + 1))]


def add(a, b, s=1.0):
    return (a[0] + b[0] * s, a[1] + b[1] * s)


def unit(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dy)
    return (dx / L, dy / L)


# ================================================================ LOWER TABLE: Neon's cell kit (the Naturalist's)
FLIP_LEN, FLIP_RP, FLIP_RT = 80.0, 12.0, 6.0
FLIP_REST = math.radians(30)
FLIP_TRAVEL = math.radians(51)
PIVOT_L = (CX - 99.0, 200.0)            # 185, as the kit's 201 round x 300
PIVOT_R = M(PIVOT_L)


def flipper_tip(pivot, side, raised=0.0):
    a = FLIP_REST - raised
    sx = 1 if side == "L" else -1
    return (pivot[0] + sx * FLIP_LEN * math.cos(a), pivot[1] - FLIP_LEN * math.sin(a))


TIP_L_REST = flipper_tip(PIVOT_L, "L")
TIP_R_REST = flipper_tip(PIVOT_R, "R")

OUTLANE_W = 50.0
INLANE_W = 50.0
GUIDE_POST_R = 5.0
GUIDE_X = WALL_L + OUTLANE_W + GUIDE_POST_R            # 75
GUIDE_TOP_Y = 470.0
GUIDE_END_ANGLE = math.radians(105)
GUIDE_END_L = (PIVOT_L[0] + (FLIP_RP + 1) * math.cos(GUIDE_END_ANGLE),
               PIVOT_L[1] + (FLIP_RP + 1) * math.sin(GUIDE_END_ANGLE))
SLANT = math.radians(20)
GUIDE_BEND_L = (GUIDE_X, GUIDE_END_L[1] + (GUIDE_END_L[0] - GUIDE_X) * math.tan(SLANT))
OUTLANE_POST_L = (GUIDE_X - 3.0, GUIDE_TOP_Y + 12.0)


def lane_guide_path():
    """The left lane guide: top post, straight down to the corner, straight slant to the end."""
    return [(GUIDE_X, GUIDE_TOP_Y), GUIDE_BEND_L, GUIDE_END_L]


# T13 M3 v3: the guide's slant cuts 1.35 pt into the flipper's pivot cap, so the cap's crown pokes ~0.7 pt above the
# guide's line where they meet. A ball rolling down the inlane slowly climbs onto that crown, stops on its near-flat top
# (10 deg off level) and goes to sleep (the M3 v2 stuck run; Window Seat had the same notch, 1ddcfba). The bridge is a
# short straight from the guide, 10 pt before its end, tangent over the cap's crown to the cap's far side, so the
# surface only ever falls toward the flipper. The guide itself, the pivot and the flipper are unchanged.
GUIDE_BRIDGE_BACK = 10.0


def guide_bridge_l():
    """[on the guide, tangent point on the pivot cap] for the left side."""
    (bx, by), (ex, ey) = GUIDE_BEND_L, GUIDE_END_L
    L_ = math.hypot(ex - bx, ey - by)
    q = (ex - (ex - bx) / L_ * GUIDE_BRIDGE_BACK, ey - (ey - by) / L_ * GUIDE_BRIDGE_BACK)
    dx, dy = q[0] - PIVOT_L[0], q[1] - PIVOT_L[1]
    d = math.hypot(dx, dy)
    a = math.atan2(dy, dx) - math.acos(FLIP_RP / d)      # the tangent over the crown (left side: clockwise from q)
    return [q, (PIVOT_L[0] + FLIP_RP * math.cos(a), PIVOT_L[1] + FLIP_RP * math.sin(a))]


SLOPE_TOP = (WALL_L, 230.0)

# Neon's deep-knee bulge (nl_kit.BULGE): in from y 760 to 44 pt at y 539.5, back to the wall at y 515.
BULGE = (515.0, 760.0, 44.0, 0.1)


def bulge(side="L", n=24):
    y0, y1, inset, pf = BULGE
    yp = y0 + pf * (y1 - y0)
    pts = []
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        t = (y - y0) / (yp - y0) if y <= yp else (y1 - y) / (y1 - yp)
        pts.append((WALL_L + inset * math.sin(t * math.pi / 2) ** 1.5, y))
    pts.append((WALL_L + inset, yp))
    pts.sort(key=lambda p: p[1])
    return pts if side == "L" else [M(p) for p in pts]


SLING_POST_TOP, SLING_POST_TIP, SLING_POST_CORNER = 7.0, 6.0, 5.5
SLING_X = GUIDE_X + INLANE_W + SLING_POST_TOP          # 132
_u = unit(GUIDE_BEND_L, GUIDE_END_L)
SLING_CORNER_L = (SLING_X, 300.0)   # Naturalist M1 r2: the lowest corner keeping the inlane 50 clear of the angled guide
SLING_TIP_L = add(SLING_CORNER_L, _u, 64.0)
SLING_TOP_L = (SLING_X, 445.0)

INLANE_X = (GUIDE_X + SLING_X) / 2                     # 103.5
INLANE_RELEASE_L = (INLANE_X, 470.0)
INLANE_RELEASE_R = M(INLANE_RELEASE_L)

CHUTE_X = CX - 45.0                                    # the 90 pt drain chute (kit: 255 round x 300)
APRON_END = (CHUTE_X, 100.0)
CHUTE_BOTTOM = 30.0

SWEET_L = (PIVOT_L[0] + 42.0, 214.0)   # where a cradled / mid-swing ball leaves (the Shot Lab measures the real ones)
SWEET_R = M(SWEET_L)

KICKBACK = (WALL_L + 25.0, 300.0)      # left outlane (lit by the rules later)

# ================================================================ SHOOTER LANE + ARCH (Quest's / the Naturalist's)
SHOOT_FLOOR_Y = 60.0
SHOOT_IN_TOP = ARCH_START - 60.0       # 1030
LAUNCH_GATE = ((SHOOT_IN, SHOOT_IN_TOP), (SHOOT_OUT, SHOOT_IN_TOP + 34))   # one-way: plunges up, orbits deflected


def arch():
    left = quad((WALL_L, ARCH_START), (WALL_L, TOP_Y), (ARCH_MID_X, TOP_Y), 32)
    right = quad((ARCH_MID_X, TOP_Y), (SHOOT_OUT, TOP_Y), (SHOOT_OUT, ARCH_START), 32)
    return left + right[1:]


def outer_wall():
    """Chute lip -> left slope -> left wall with its knee -> arch -> the shooter lane's outer wall -> its floor."""
    pts = [(CHUTE_X, CHUTE_BOTTOM), APRON_END, SLOPE_TOP, (WALL_L, BULGE[0])]
    pts += bulge("L")[1:-1]
    pts += [(WALL_L, BULGE[1]), (WALL_L, ARCH_START)]
    pts += arch()[1:]
    pts += [(SHOOT_OUT, SHOOT_FLOOR_Y), (SHOOT_IN, SHOOT_FLOOR_Y)]
    return pts


def right_wall():
    """The shooter lane's inner wall from the table's side, with the right knee, then the right slope to the chute."""
    return ([(SHOOT_IN, SHOOT_IN_TOP), (SHOOT_IN, BULGE[1])] + list(reversed(bulge("R")))[1:] +
            [M(SLOPE_TOP), M(APRON_END), M((CHUTE_X, CHUTE_BOTTOM))])


def flipper_poly(pivot, side, raised=0.0):
    a = FLIP_REST - raised
    sx = 1 if side == "L" else -1
    dx, dy = sx * math.cos(a), -math.sin(a)
    tip = (pivot[0] + dx * FLIP_LEN, pivot[1] + dy * FLIP_LEN)
    nx, ny = -dy, dx
    return tip, [(pivot[0] + nx * FLIP_RP, pivot[1] + ny * FLIP_RP), (tip[0] + nx * FLIP_RT, tip[1] + ny * FLIP_RT),
                 (tip[0] - nx * FLIP_RT, tip[1] - ny * FLIP_RT), (pivot[0] - nx * FLIP_RP, pivot[1] - ny * FLIP_RP)]


def floor_parts():
    P = {}
    P["outer wall"] = ("poly", outer_wall())
    P["right wall"] = ("poly", right_wall())
    P["shooter lane wall"] = ("poly", [(SHOOT_IN, SHOOT_FLOOR_Y), (SHOOT_IN, 232.0)])
    for s, f in (("L", lambda p: p), ("R", M)):
        P[f"lane guide {s}"] = ("poly", [f(p) for p in lane_guide_path()])
        P[f"lane guide post {s}"] = ("circle", f((GUIDE_X, GUIDE_TOP_Y)), GUIDE_POST_R)
        P[f"guide bridge {s}"] = ("poly", [f(p) for p in guide_bridge_l()])
        P[f"outlane post {s}"] = ("circle", f(OUTLANE_POST_L), GUIDE_POST_R)
        P[f"outlane post rail {s}"] = ("poly", [f((GUIDE_X, GUIDE_TOP_Y)), f(OUTLANE_POST_L)])
        P[f"sling {s}"] = ("poly", [f(SLING_TOP_L), f(SLING_CORNER_L), f(SLING_TIP_L), f(SLING_TOP_L)])
        P[f"sling top post {s}"] = ("circle", f(SLING_TOP_L), SLING_POST_TOP)
        P[f"sling tip post {s}"] = ("circle", f(SLING_TIP_L), SLING_POST_TIP)
        P[f"flipper pivot {s}"] = ("circle", PIVOT_L if s == "L" else PIVOT_R, FLIP_RP)
    P["launch gate"] = ("poly", list(LAUNCH_GATE))
    return P
