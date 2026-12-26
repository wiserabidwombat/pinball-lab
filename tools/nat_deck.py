"""The Naturalist (Table 11), M1 round 4: THE POND DECK + THE GROWING FIELD STATION.

Aaron, 2026-11-28 (after round 3's adaptive slots: "most of the upper table is blocked in ... everything above that to
hit has almost no way to target it because it relies completely on the loop"): ideas 1 + 4 now, idea 2 (the Burrow,
a Black Hole-style lower playfield) later.

  FLOOR (the main table): Neon's lower kit with the angled feeds, the right wall's deep knee and the left knee, the
      shooter lane, plunger and launch gate. Five direct shots at the shot line, left to right:
        LEFT ORBIT      x 20-72, up the left wall, round the arch, down the right orbit       (right flipper)
        CULVERT         x 150-210, a lane straight up UNDER the deck into the pops          (both)
        FIELD STATION   x 262-338, the centre scoop: the catch; the building grows (L1-L3)  (both)
        BOARDWALK RAMP  x 399-465, climbs beside the deck and drops onto it                 (both)
        RIGHT ORBIT     x 520-580, up the right wall, the branch turns it into the pops     (left flipper)
      The back (y 1000-1330) is OPEN floor: three pop bumpers under the deck's water, fed by the culvert, the right
      orbit, plunges and short orbits; it drains down the culvert, the left orbit and the right orbit.
  DECK (the pond, raised): x 50-400, y 1000-1315, with its own two full-size flippers (both buttons fire both pairs, as
      on Haunted House). The ramp drops the ball on at the top right. Targets: the Reed Bed scoop (deck catch, right
      deck flipper), the Heron bank (three standups on the right wall, left deck flipper), two lily-pad pops, and the
      creature swimming its loop (mode). A ball lost between the deck flippers falls into the SPILLWAY: a wire
      (the waterfall) that carries it down to the main table's left inlane — losing the pond never loses the ball.
  STATION LEVELS (Doctor Who's Time Expander, kept to art + rules so no part ever rises under a ball):
      L1 Tent      the scoop catches (bank the creature)
      L2 Cabin     + two standups on the station's front faces (the "specimen shelves")
      L3 Tower     + the scoop LOCKS (expedition multiball) and the lookout lights a deck shot
      (more levels later: each one is a new picture of the same footprint, and maybe a roof rail)
"""
import math
import nat_layout as K

BALL_R, D, CLOSED_MAX, PASSAGE_MIN = K.BALL_R, K.D, K.CLOSED_MAX, K.PASSAGE_MIN
M, add, unit, quad = K.M, K.add, K.unit, K.quad
CX, WALL_L, WALL_R = K.CX, K.WALL_L, K.WALL_R
SWEET_L, SWEET_R = K.SWEET_L, K.SWEET_R
RampPath = K.RampPath

# ================================================================ FLOOR: the five lanes
ORBIT_L_X, ORBIT_L_BOTTOM, ORBIT_L_TOP = 72.0, 790.0, 1000.0
CULVERT_L_X, CULVERT_R_X, CULVERT_MOUTH_Y = 150.0, 210.0, 830.0
CULVERT_L_TOP, CULVERT_R_TOP = 950.0, 1010.0
CULVERT_SWITCH_Y = 900.0
JAR_L_X, JAR_R_X, JAR_MOUTH_Y = K.CABIN_L_X, K.CABIN_R_X, K.CABIN_MOUTH_Y      # 262 / 338 / 880
JAR_CATCH_Y, JAR_BACK_Y, JAR_HOLE = K.CABIN_CATCH_Y, K.CABIN_BACK_Y, K.SPECIMEN_HOLE
STATION_ROOF = ((409.0, 1010.0), (300.0, 1085.0), (210.0, 1010.0))
RAMP_C_X, RAMP_MOUTH_Y, RAMP_MOUTH_HALF, RAMP_HALF = K.RAMP_C_X, K.RAMP_MOUTH_Y, K.RAMP_MOUTH_HALF, K.RAMP_CHANNEL_HALF
# M2: both narrow lanes open wider at the mouth than they are inside (the robot's cradle sweep: 15 ms -> 25+ ms to flip).
CULVERT_MOUTH_L, CULVERT_MOUTH_R = (139.0, 824.0), (220.0, 840.0)
RAMP_MOUTH_L, RAMP_MOUTH_R = (389.0, 822.0), (476.0, 811.0)
RAMP_LIP = ((409.0, 1010.0), (455.0, 995.0))      # the ramp's low end: solid, sloped right, under the high part
RAMP_MADE_Y = 950.0
ORBIT_R_X, ORBIT_R_BOTTOM, ORBIT_R_TOP = K.GROVE_INNER_X, K.GROVE_BOTTOM_Y, 960.0
ORBIT_R_SWITCH_Y = 860.0
ORBIT_L_SWITCH_Y = 830.0

POP_R = 22.0
POPS = [(118.0, 1186.0), (235.0, 1210.0), (332.0, 1190.0)]   # none above the culvert (x 180): a straight shot goes between the first two


def left_divider():
    """Between the left orbit and the culvert: its top slopes down into the culvert."""
    return [(ORBIT_L_X, ORBIT_L_BOTTOM), (ORBIT_L_X, ORBIT_L_TOP), (CULVERT_L_X, CULVERT_L_TOP),
            (CULVERT_L_X, CULVERT_MOUTH_Y + 45), CULVERT_MOUTH_L, (ORBIT_L_X, ORBIT_L_BOTTOM)]


def station():
    """The field station: the culvert's right wall, the scoop channel, the ramp's left wall, the gable roof."""
    rl = RAMP_MOUTH_L
    return [CULVERT_MOUTH_R, (JAR_L_X, JAR_MOUTH_Y), (JAR_L_X, JAR_BACK_Y), (CX, JAR_BACK_Y + 18),
            (JAR_R_X, JAR_BACK_Y), (JAR_R_X, JAR_MOUTH_Y), rl, (RAMP_C_X - RAMP_HALF, RAMP_MOUTH_Y + 60),
            STATION_ROOF[0], STATION_ROOF[1], STATION_ROOF[2], (CULVERT_R_X, CULVERT_MOUTH_Y + 50), CULVERT_MOUTH_R]


def right_divider():
    rr = RAMP_MOUTH_R
    return [RAMP_LIP[1], (RAMP_C_X + RAMP_HALF, RAMP_MOUTH_Y + 60), rr, (ORBIT_R_X, ORBIT_R_BOTTOM),
            (ORBIT_R_X, ORBIT_R_TOP), RAMP_LIP[1]]


def floor_parts():
    P = {}
    P["outer wall"] = ("poly", K.outer_wall())
    P["right wall"] = ("poly", K.right_wall())
    P["left knee"] = ("poly", K.bulge("L"))
    P["shooter lane wall"] = ("poly", [(K.SHOOT_IN, K.SHOOT_FLOOR_Y), (K.SHOOT_IN, 232.0)])
    for s, f in (("L", lambda p: p), ("R", M)):
        P[f"lane guide {s}"] = ("poly", [f(p) for p in K.lane_guide_path()])
        P[f"lane guide post {s}"] = ("circle", f((K.GUIDE_X, K.GUIDE_TOP_Y)), K.GUIDE_POST_R)
        P[f"outlane post {s}"] = ("circle", f(K.OUTLANE_POST_L), K.GUIDE_POST_R)
        P[f"outlane post rail {s}"] = ("poly", [f((K.GUIDE_X, K.GUIDE_TOP_Y)), f(K.OUTLANE_POST_L)])
        P[f"sling {s}"] = ("poly", [f(K.SLING_TOP_L), f(K.SLING_CORNER_L), f(K.SLING_TIP_L), f(K.SLING_TOP_L)])
        P[f"sling top post {s}"] = ("circle", f(K.SLING_TOP_L), K.SLING_POST_TOP)
        P[f"sling tip post {s}"] = ("circle", f(K.SLING_TIP_L), K.SLING_POST_TIP)
        P[f"flipper pivot {s}"] = ("circle", K.PIVOT_L if s == "L" else K.PIVOT_R, K.FLIP_RP)
    P["launch gate"] = ("poly", list(K.LAUNCH_GATE))
    P["branch"] = ("poly", list(K.BRANCH))
    P["left divider"] = ("poly", left_divider())
    P["station"] = ("poly", station())
    P["ramp lip"] = ("poly", list(RAMP_LIP))
    P["right divider"] = ("poly", right_divider())
    for nm, c in (("orbit post L", (ORBIT_L_X, ORBIT_L_BOTTOM)), ("culvert post L", CULVERT_MOUTH_L),
                  ("culvert post R", CULVERT_MOUTH_R), ("jar post L", (JAR_L_X, JAR_MOUTH_Y)),
                  ("jar post R", (JAR_R_X, JAR_MOUTH_Y)), ("ramp post L", RAMP_MOUTH_L),
                  ("ramp post R", RAMP_MOUTH_R), ("orbit post R", (ORBIT_R_X, ORBIT_R_BOTTOM))):
        P[nm] = ("circle", c, 5.0)
    for i, b in enumerate(POPS):
        P[f"pop {i + 1}"] = ("circle", b, POP_R)
    return P


FLOOR_SHOTS = {"Left orbit": ((WALL_L + ORBIT_L_X) / 2, ORBIT_L_BOTTOM + 10),
               "Culvert": ((CULVERT_L_X + CULVERT_R_X) / 2, CULVERT_MOUTH_Y + 10),
               "Field station": (CX, JAR_MOUTH_Y + 10),
               "Boardwalk ramp": (RAMP_C_X, RAMP_MOUTH_Y + 10),
               "Right orbit": ((ORBIT_R_X + WALL_R) / 2, ORBIT_R_BOTTOM + 10)}
FLOOR_FLIPPERS = {"Left orbit": ["right"], "Culvert": ["left", "right"], "Field station": ["left", "right"],
                  "Boardwalk ramp": ["left", "right"], "Right orbit": ["left"]}


def floor_event(prev, p):
    up = prev[1] < p[1]
    if not up:
        return None
    if prev[1] < ORBIT_L_SWITCH_Y <= p[1] and p[0] < ORBIT_L_X:
        return "Left orbit"
    if prev[1] < CULVERT_SWITCH_Y <= p[1] and CULVERT_L_X < p[0] < CULVERT_R_X:
        return "Culvert"
    if prev[1] < JAR_CATCH_Y <= p[1] and JAR_L_X < p[0] < JAR_R_X:
        return "Field station"
    if prev[1] < RAMP_MADE_Y <= p[1] and RAMP_C_X - RAMP_HALF < p[0] < RAMP_C_X + RAMP_HALF:
        return "Boardwalk ramp"
    if prev[1] < ORBIT_R_SWITCH_Y <= p[1] and ORBIT_R_X < p[0] < WALL_R:
        return "Right orbit"
    return None


def floor_catch(p):
    x, y = p
    if JAR_L_X < x < JAR_R_X and JAR_CATCH_Y < y < JAR_BACK_Y + 20:
        return "station"
    if RAMP_C_X - RAMP_HALF < x < RAMP_C_X + RAMP_HALF and RAMP_MADE_Y < y < 1000:
        return "ramp"            # in the sim the ramp's plastic is not modelled: a ball this far up has made it
    return None


# ================================================================ DECK: the pond, raised, with its own flippers
DECK_L, DECK_R, DECK_CX = 50.0, 400.0, 225.0
DECK_FLIP_DY = 1060.0
DPIVOT_L = (DECK_CX - 99.0, DECK_FLIP_DY)            # the main kit's spacing (pivots 198 apart) and full flippers
DPIVOT_R = (DECK_CX + 99.0, DECK_FLIP_DY)
DM = lambda p: (2 * DECK_CX - p[0], p[1])
DSWEET_L = (DPIVOT_L[0] + 42.0, DPIVOT_L[1] + 14.0)
DSWEET_R = DM(DSWEET_L)
DGUIDE_END_L = (DPIVOT_L[0] + (K.FLIP_RP + 1) * math.cos(K.GUIDE_END_ANGLE),
                DPIVOT_L[1] + (K.FLIP_RP + 1) * math.sin(K.GUIDE_END_ANGLE))
DFEED_SLANT = math.radians(30)
DFEED_TOP_L = (DECK_L, DGUIDE_END_L[1] + (DGUIDE_END_L[0] - DECK_L) * math.tan(DFEED_SLANT))
DRAIN_Y = 1000.0
DAPRON_L = ((DPIVOT_L[0], DPIVOT_L[1] - K.FLIP_RP - 2), (DECK_CX - 25.0, DRAIN_Y))
DECK_TOP = (DECK_CX, 1318.0)
DECK_SHOULDER_Y = 1190.0


def deck_flipper_tip(side, raised=0.0):
    piv = DPIVOT_L if side == "L" else DPIVOT_R
    return K.flipper_tip(piv, side, raised)


def deck_top_arc(n=28):
    return quad((DECK_L, DECK_SHOULDER_Y), (DECK_L + 10, DECK_TOP[1] + 6), DECK_TOP, n // 2) + \
        quad(DECK_TOP, (DECK_R - 10, DECK_TOP[1] + 6), (DECK_R, DECK_SHOULDER_Y), n // 2)[1:]


# the Reed Bed: a pocket in the deck's top-left corner, its mouth facing the LEFT deck flipper (round 4 fan: from the
# right deck flipper it sat at ~143 deg, past any real flipper's reach; from the left it's ~120)
REED_HOLE = (80.0, 1225.0)
REED_CAPTURE_R = 18.0
_wu = unit(REED_HOLE, DSWEET_L)
_wt = (-_wu[1], _wu[0])
REED_MOUTH_C = add(REED_HOLE, _wu, 28.0)
REED_POST_HI = add(REED_MOUTH_C, _wt, -30.0)
REED_POST_LO = add(REED_MOUTH_C, _wt, 30.0)
if REED_POST_HI[1] < REED_POST_LO[1]:
    REED_POST_HI, REED_POST_LO = REED_POST_LO, REED_POST_HI

# the Heron bank: three standups in the deck's top-right corner, facing the gap between the deck flippers
# (on the right wall they sat ~19 deg from the left flipper: too flat to aim)
HERON_C = (352.0, 1250.0)
HERON_W, HERON_GAP = 22.0, 3.0
HERON_AIM = (DECK_CX, DSWEET_L[1])

DPOP_R = 18.0
DPOPS = [(225.0, 1255.0)]                 # one lily-pad pop, top centre (two turned the small deck into a drain)

# where the ramp's plastic ends: the DOCK, a saucer above the deck's right feed. Round 4 sim: a ramp that just dropped
# the ball onto the feed delivered it to the right deck flipper at 405-550 pt/s (CHOMP's catches: ~1 % over 500) and
# fast ramps flew across and down the middle (2-3 of 8 over 600). The dock holds the ball (the camera rises to the
# deck) and lets it roll down the feed from a stop -> a catchable feed every time.
RAMP_DROP = (378.0, 1172.0)
DOCK = (372.0, 1131.0)
DOCK_RELEASE = (-math.cos(DFEED_SLANT), -math.sin(DFEED_SLANT))

# the creature's swim (mode): a loop round the middle of the pond
SWIM = [(DECK_CX + 85 * math.cos(2 * math.pi * i / 32), 1150 + 32 * math.sin(2 * math.pi * i / 32)) for i in range(33)]
CREATURE_R = K.CREATURE_R


def heron_faces():
    n = unit(HERON_C, HERON_AIM)
    t = (-n[1], n[0])
    span = 3 * HERON_W + 2 * HERON_GAP
    faces = []
    for i in range(3):
        s0 = -span / 2 + i * (HERON_W + HERON_GAP)
        faces.append((add(HERON_C, t, s0), add(HERON_C, t, s0 + HERON_W)))
    return faces, n


def inside_deck_plan(p):
    """Inside the deck's outer boundary (walls + top arc), ignoring the parts on it."""
    x, y = p
    if not DECK_L < x < DECK_R:
        return False
    top = deck_top_arc(60)
    k = min(range(len(top)), key=lambda i: abs(top[i][0] - x))
    return y < top[k][1]


def deck_outline():
    """The deck's walls as one chain: left apron -> left feed -> left wall (with the Reed Bed) -> the top arc ->
    right wall -> right feed -> right apron. Open between the aprons: the spillway."""
    left = [DAPRON_L[1], DAPRON_L[0]]
    return left


def deck_parts(mode_parts=True):
    P = {}
    for s, f in (("L", lambda p: p), ("R", DM)):
        P[f"deck apron {s}"] = ("poly", [f(DAPRON_L[1]), f(DAPRON_L[0])])
        P[f"deck feed {s}"] = ("poly", [f(DGUIDE_END_L), f(DFEED_TOP_L)])
        P[f"deck flipper pivot {s}"] = ("circle", f(DPIVOT_L), K.FLIP_RP)
    # under the pivot the apron and the feed are joined by the pivot itself (no gap a ball fits)
    reed_lo_wall = (DECK_L, REED_POST_LO[1] - 40.0)
    top = deck_top_arc()
    # the Reed Bed's roof runs from its upper post up-left to the top arc (the pocket is the deck's top-left corner)
    k = min(range(len(top)), key=lambda i: abs(top[i][0] - (REED_POST_HI[0] - 34.0)) if top[i][0] < DECK_CX else 1e9)
    P["deck left wall"] = ("poly", [DFEED_TOP_L, reed_lo_wall, REED_POST_LO])
    P["reed back"] = ("poly", [reed_lo_wall] + top[:k + 1])
    P["reed roof"] = ("poly", [REED_POST_HI, top[k]])
    P["reed post lo"] = ("circle", REED_POST_LO, 5.0)
    P["reed post hi"] = ("circle", REED_POST_HI, 5.0)
    P["deck top"] = ("poly", top[k:])
    P["deck right wall"] = ("poly", [(DECK_R, DECK_SHOULDER_Y), DM(DFEED_TOP_L)])
    faces, n = heron_faces()
    for i, (a, b) in enumerate(faces):
        P[f"heron {i + 1}"] = ("poly", [a, b])
    # the bank's backboard: from each end straight back (away from the flippers) to the top arc / right wall
    ends = sorted([faces[0][0], faces[-1][1]], key=lambda p: p[0])
    # left end: straight back to the top arc; right end: down to the right wall's top (the corner behind is sealed)
    L = 2.0
    while L < 80 and inside_deck_plan(add(ends[0], n, -L - 2.0)):
        L += 1.0
    P["heron backboard"] = ("poly", [add(ends[0], n, -2.0), add(ends[0], n, -L - 3.0)])
    P["heron backboard R"] = ("poly", [add(ends[1], n, -2.0), (DECK_R, DECK_SHOULDER_Y)])
    for i, c in enumerate(DPOPS):
        P[f"lily pop {i + 1}"] = ("circle", c, DPOP_R)
    if mode_parts:
        P["creature swim (mode)"] = ("poly", SWIM)
    return P


DECK_SHOTS = {"Reed Bed": REED_HOLE, "Heron bank": HERON_C, "Lily pop 1": DPOPS[0]}
DECK_FLIPPERS = {"Reed Bed": ["left"], "Heron bank": ["left", "right"], "Lily pop 1": ["left", "right"]}


def deck_event(prev, p):
    ax, ay = prev; dx, dy = p[0] - ax, p[1] - ay
    t = 0 if dx == dy == 0 else max(0, min(1, ((REED_HOLE[0] - ax) * dx + (REED_HOLE[1] - ay) * dy) / (dx * dx + dy * dy)))
    if math.dist((ax + dx * t, ay + dy * t), REED_HOLE) < REED_CAPTURE_R:
        return "Reed Bed"
    faces, n = heron_faces()
    for a, b in faces:
        ux, uy = b[0] - a[0], b[1] - a[1]
        s = ((p[0] - a[0]) * ux + (p[1] - a[1]) * uy) / (ux * ux + uy * uy)
        if 0 <= s <= 1 and math.dist(p, (a[0] + ux * s, a[1] + uy * s)) < BALL_R + 12 and dx * n[0] + dy * n[1] < 0:
            return "Heron bank"
    for i, c in enumerate(DPOPS):
        if math.dist(p, c) < DPOP_R + BALL_R + 1:
            return f"Lily pop {i + 1}"
    return None


def in_reed_pocket(p):
    return p[0] < REED_POST_HI[0] and p[1] > REED_POST_LO[1] and \
        (p[0] - REED_POST_LO[0]) * (REED_POST_HI[1] - REED_POST_LO[1]) - (p[1] - REED_POST_LO[1]) * (REED_POST_HI[0] - REED_POST_LO[0]) < 0


def deck_catch(p):
    if math.dist(p, REED_HOLE) < REED_CAPTURE_R or in_reed_pocket(p):
        return "reed"
    if p[1] < DRAIN_Y - 10:
        return "spillway"
    return None


# ================================================================ the raised paths
def ramp_path():
    p = RampPath((RAMP_C_X, RAMP_MOUTH_Y), math.pi / 2)
    p.line(RAMP_DROP[1] - 40.0 - RAMP_MOUTH_Y)                      # the climb beside the deck's right wall
    p.arc(40.0, math.radians(90))                      # turn left over the wall: the boardwalk's end
    p.line(p.points[-1][0] - RAMP_DROP[0])
    return p


def waterfall_path():
    """The spillway: from under the deck's drain, a wire curls left and down to the main left inlane."""
    p = RampPath((DECK_CX, DRAIN_Y - 5.0), -math.pi / 2)
    r = (DECK_CX - K.INLANE_X) / 2
    p.arc(r, -math.radians(90))
    p.arc(r, math.radians(90))
    p.line(p.points[-1][1] - K.INLANE_RELEASE_L[1])
    return p


# ================================================================ station levels (art + rules only)
STATION_LEVELS = [
    ("L1 Tent", "the scoop catches: bank the stunned creature"),
    ("L2 Cabin", "+ specimen shelves: a standup on each front face"),
    ("L3 Tower", "+ the scoop locks (expedition multiball); the lookout lights a deck shot"),
]
SHELF_L = (CULVERT_MOUTH_R, (JAR_L_X, JAR_MOUTH_Y))
SHELF_R = ((JAR_R_X, JAR_MOUTH_Y), RAMP_MOUTH_L)


def search_pops(step=5.0):
    """Grid search for the three floor pops: every gap to walls / each other either >= 45 or a closed < 30,
    maximising the smallest passage (keep them under the deck, x 100-380)."""
    from nat_checks import gap
    base = {k: v for k, v in floor_parts().items() if not k.startswith("pop")}
    walls = [base["outer wall"], base["station"], base["left divider"], base["right divider"], base["branch"]]
    cands = []
    y = 1100.0
    while y <= 1290:
        x = 90.0
        while x <= 400:
            c = ("circle", (x, y), POP_R)
            g = min(gap(c, w)[0] for w in walls)
            if g >= 45:
                cands.append(((x, y), g))
            x += step
        y += step
    return cands


if __name__ == "__main__":
    print("deck feed top L", DFEED_TOP_L, "guide end", DGUIDE_END_L, "reed posts", REED_POST_LO, REED_POST_HI)
    print("deck flipper tips", deck_flipper_tip("L"), deck_flipper_tip("R"))
    print("ramp end", ramp_path().points[-1], "waterfall end", waterfall_path().points[-1])
