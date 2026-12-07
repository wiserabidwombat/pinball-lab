"""The Naturalist (Table 11), M1 round 3: an ADAPTIVE table — one fixed frame, an upper table that rebuilds itself for
each location (Aaron, 2026-11-27: "you move to areas to find the critters and the table completely redraws itself for
the new location. Our first adaptive or modifying table.").

Decisions (Aaron, 11:10): only the upper table changes; finish a location's goal to open the trail, then shoot it to
travel; a fifth location, the field-station BASE, that grows as you collect (later); the first build has two
locations: POND and CAVE.

  FRAME (never changes): Neon's lower kit with the angled feeds (flippers, slings, inlanes, outlanes), the outer wall and
      arch, the right wall's deep knee, the shooter lane, plunger and launch gate, the island's ROOF line and the
      SPECIMEN JAR (the centre channel's catch zone, also the trail when it's lit). The ball is held in the jar while
      the table changes, so no ball is ever inside a part that rises.
  SLOTS (each location fills them):
      S1 left wall (y 515-760)    pond: the Reed Bed pocket           cave: a rock knee (Neon's deep knee, mirrored)
      S2 left lane (x 20-72)      pond: closed (the pond bank)        cave: the tunnel orbit, round the top
      S3 left-centre (x 160-222)  pond: lily-pad lane into the basin  cave: the burrow, a lane to a kick-out hole
      S4 centre                   the specimen jar (both)
      S5 right-centre             pond: the boardwalk ramp + wire     cave: the crystal bank (3 standups)
      S6 right lane (x 520-580)   pond: reed spinner lane             cave: the chimney (the orbit's way down; shots
                                  + branch into the back                up it turn into the chamber off a crystal)
      S7 back, under the arch     pond: three lily-pad pops           cave: the chamber: two stalagmite pops + the
                                                                        glow grub's perch
Geometry helpers and the frame come from nat_layout.py (the round 1-2 pond sketch, with the M1 v1 guide-end fix).
"""
import math
import nat_layout as K

BALL_R, D, CLOSED_MAX, PASSAGE_MIN = K.BALL_R, K.D, K.CLOSED_MAX, K.PASSAGE_MIN
M, add, unit, quad = K.M, K.add, K.unit, K.quad
CX, WALL_L, WALL_R = K.CX, K.WALL_L, K.WALL_R
SWEET_L, SWEET_R = K.SWEET_L, K.SWEET_R

# ---------------------------------------------------------------- the frame
ROOF_L, ROOF_R = K.ROOF_L, K.ROOF_R          # (72, 1160) -> (520, 1110): the island's roof, the same everywhere
JAR_L_X, JAR_R_X, JAR_MOUTH_Y = K.CABIN_L_X, K.CABIN_R_X, K.CABIN_MOUTH_Y
JAR_CATCH_Y, JAR_BACK_Y, JAR_HOLE = K.CABIN_CATCH_Y, K.CABIN_BACK_Y, K.SPECIMEN_HOLE
LANE_R_X = K.GROVE_INNER_X                   # 520: the right lane's inner edge (every location has a right lane)
LANE_R_BOTTOM = K.GROVE_BOTTOM_Y


def frame_parts():
    P = {}
    P["outer wall"] = ("poly", K.outer_wall())
    P["right wall"] = ("poly", K.right_wall())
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
    P["jar post L"] = ("circle", (JAR_L_X, JAR_MOUTH_Y), 5.0)
    P["jar post R"] = ("circle", (JAR_R_X, JAR_MOUTH_Y), 5.0)
    P["right lane post"] = ("circle", (LANE_R_X, LANE_R_BOTTOM), 5.0)
    P["right lane deflector"] = ("poly", list(K.BRANCH))
    return P


def jar_cut():
    """The specimen jar's channel as island outline points (left post -> back gable -> right post)."""
    return [(JAR_L_X, JAR_MOUTH_Y), (JAR_L_X, JAR_BACK_Y), (CX, JAR_BACK_Y + 18), (JAR_R_X, JAR_BACK_Y),
            (JAR_R_X, JAR_MOUTH_Y)]


def right_lane_cut():
    """From the S5 slot's right end to the right lane's post, then up the lane's inner edge to the roof."""
    return [(LANE_R_X, LANE_R_BOTTOM), ROOF_R, ROOF_L]


# ---------------------------------------------------------------- POND
class Pond:
    NAME = "pond"
    TITLE = "THE POND"
    REED_HOLE = K.REED_HOLE
    LILY = (K.LILY_L_X, K.LILY_R_X, K.LILY_MOUTH_Y)
    BUMPERS = K.BUMPERS
    BUMPER_R = K.BUMPER_R
    PADS = K.LILY_PADS
    BANK_TOP = (WALL_L, 790.0)                  # S2 closed: the island meets the left wall here (the pond bank)

    @classmethod
    def island(cls):
        u_top = K.RAMP_MOUTH_Y + K.RAMP_U_LEN
        # the pond bank: from the left wall, down-right to the lily lane's left post (a slope, so nothing rests on it)
        pts = [cls.BANK_TOP, (100.0, 800.0)]
        pts += K.pond_basin()
        pts += jar_cut()
        pts += [(K.RAMP_C_X - K.RAMP_MOUTH_HALF, K.RAMP_MOUTH_Y), (K.RAMP_C_X - K.ramp_half_at(u_top), u_top),
                (K.RAMP_C_X, u_top + 16), (K.RAMP_C_X + K.ramp_half_at(u_top), u_top),
                (K.RAMP_C_X + K.RAMP_MOUTH_HALF, K.RAMP_MOUTH_Y)]
        pts += right_lane_cut()
        pts += [(WALL_L, ROOF_L[1] + (ROOF_L[1] - ROOF_R[1]) * (ROOF_L[0] - WALL_L) / (ROOF_R[0] - ROOF_L[0])), cls.BANK_TOP]
        return pts

    @classmethod
    def parts(cls, mode_parts=True):
        P = {}
        P["reed bed lower rim"] = ("poly", [K.REED_WALL_LO, K.REED_POST_LO])
        P["reed bed roof"] = ("poly", [K.REED_POST_HI, K.REED_ROOF_TOP])
        P["reed post lo"] = ("circle", K.REED_POST_LO, K.REED_POST_R)
        P["reed post hi"] = ("circle", K.REED_POST_HI, K.REED_POST_R)
        P["island"] = ("poly", cls.island())
        P["lily post L"] = ("circle", (K.LILY_L_X, K.LILY_MOUTH_Y), 5.0)
        P["lily post R"] = ("circle", (K.LILY_R_X, K.LILY_MOUTH_Y), 5.0)
        P["ramp post L"] = ("circle", (K.RAMP_C_X - K.RAMP_MOUTH_HALF, K.RAMP_MOUTH_Y), 5.0)
        P["ramp post R"] = ("circle", (K.RAMP_C_X + K.RAMP_MOUTH_HALF, K.RAMP_MOUTH_Y), 5.0)
        for i, b in enumerate(cls.BUMPERS):
            P[f"bumper {i + 1}"] = ("circle", b, cls.BUMPER_R)
        if mode_parts:
            for i, p in enumerate(cls.PADS):
                P[f"frog on pad {i + 1} (mode)"] = ("circle", p, K.CREATURE_R)
        return P

    SHOTS = {"Reed Bed": K.REED_HOLE, "Lily-pad lane": ((K.LILY_L_X + K.LILY_R_X) / 2, K.LILY_MOUTH_Y + 10),
             "Specimen jar": (CX, JAR_MOUTH_Y + 10), "Boardwalk ramp": (K.RAMP_C_X, K.RAMP_MOUTH_Y + 10),
             "Reed lane": ((LANE_R_X + WALL_R) / 2, LANE_R_BOTTOM + 10)}
    FLIPPERS = {"Reed Bed": ["right"], "Lily-pad lane": ["left", "right"], "Specimen jar": ["left", "right"],
                "Boardwalk ramp": ["left", "right"], "Reed lane": ["left", "right"]}

    @staticmethod
    def event(prev, p):
        ax, ay = prev; dx, dy = p[0] - ax, p[1] - ay
        t = 0 if dx == dy == 0 else max(0, min(1, ((K.REED_HOLE[0] - ax) * dx + (K.REED_HOLE[1] - ay) * dy) / (dx * dx + dy * dy)))
        if math.dist((ax + dx * t, ay + dy * t), K.REED_HOLE) < K.REED_CAPTURE_R:
            return "Reed Bed"
        up = prev[1] < p[1]
        if up and prev[1] < K.LILY_SWITCH_Y <= p[1] and K.LILY_L_X < p[0] < K.LILY_R_X:
            return "Lily-pad lane"
        if up and prev[1] < JAR_CATCH_Y <= p[1] and JAR_L_X < p[0] < JAR_R_X:
            return "Specimen jar"
        if up and prev[1] < K.RAMP_MOUTH_Y + 12 <= p[1] and abs(p[0] - K.RAMP_C_X) < K.RAMP_MOUTH_HALF:
            return "Boardwalk ramp"
        if up and prev[1] < K.GROVE_SWITCH_Y <= p[1] and LANE_R_X < p[0] < WALL_R:
            return "Reed lane"
        return None

    @staticmethod
    def catch_zone(p):
        x, y = p
        if JAR_L_X < x < JAR_R_X and JAR_CATCH_Y < y < JAR_BACK_Y + 20:
            return "jar"
        if x < 70 and 560 < y < 720:
            return "reed bed"
        return None


# ---------------------------------------------------------------- CAVE
class Cave:
    NAME = "cave"
    TITLE = "THE CAVE"
    TUNNEL_X = K.CAVE_INNER_X                     # S2: the tunnel orbit, x 20-72 from y 790 (round 1's cave lane)
    TUNNEL_BOTTOM = K.CAVE_BOTTOM_Y
    # S3: the burrow — Quest's Hollow Log pattern: a short lane to a kick-out hole that sends the ball back down the
    # lane onto the left flipper. The Echo Shrew darts between this hole and the chamber's.
    BURROW_L_X, BURROW_R_X, BURROW_MOUTH_Y = 160.0, 222.0, 805.0
    BURROW_HOLE = (191.0, 905.0)
    BURROW_BACK_Y = 935.0
    # S5: the crystal bank — three standups in one straight row on a backboard, facing the left flipper's sweet spot.
    BANK_C = (434.0, 838.0)
    BANK_W, BANK_GAP, BANK_DEPTH = 26.0, 3.0, 10.0
    # S7: the chamber — two stalagmite pops (r 22) and the glow grub's perch.
    BUMPERS = [(262.0, 1212.0), (372.0, 1214.0)]
    BUMPER_R = 22.0
    GRUB = (316.0, 1290.0)                         # hangs from the ceiling: < 30 to the arch, ~60 to each pop
    BAT_ARC = quad((46.0, 940.0), (120.0, 1060.0), (46.0, 1120.0), 16)   # the bat swoops out of the tunnel and back

    @classmethod
    def bank(cls):
        n = unit(cls.BANK_C, SWEET_L)                       # facing the left flipper
        t = (-n[1], n[0])
        span = 3 * cls.BANK_W + 2 * cls.BANK_GAP
        a = add(cls.BANK_C, t, -span / 2)
        b = add(cls.BANK_C, t, span / 2)
        faces = []
        for i in range(3):
            s0 = -span / 2 + i * (cls.BANK_W + cls.BANK_GAP)
            faces.append((add(cls.BANK_C, t, s0), add(cls.BANK_C, t, s0 + cls.BANK_W)))
        return a, b, n, faces

    @classmethod
    def island(cls):
        a, b, n, _ = cls.bank()
        lo, hi = (a, b) if a[0] < b[0] else (b, a)          # the row's left and right ends (x)
        pts = [(cls.TUNNEL_X, cls.TUNNEL_BOTTOM), (cls.BURROW_L_X, cls.BURROW_MOUTH_Y),
               (cls.BURROW_L_X, cls.BURROW_BACK_Y), (cls.BURROW_HOLE[0], cls.BURROW_BACK_Y + 14),
               (cls.BURROW_R_X, cls.BURROW_BACK_Y), (cls.BURROW_R_X, cls.BURROW_MOUTH_Y)]
        pts += jar_cut()
        # the bank's face is part of the island's front: jar post R -> the row's left end -> the row -> its right end
        pts += [lo, hi]
        pts += right_lane_cut()
        pts += [(cls.TUNNEL_X, cls.TUNNEL_BOTTOM)]
        return pts

    @staticmethod
    def left_knee():
        return K.bulge("L")                                 # Neon's deep knee on the left wall (no pocket here)

    @classmethod
    def parts(cls, mode_parts=True):
        P = {}
        P["left knee"] = ("poly", cls.left_knee())
        P["island"] = ("poly", cls.island())
        P["tunnel post"] = ("circle", (cls.TUNNEL_X, cls.TUNNEL_BOTTOM), 5.0)
        P["burrow post L"] = ("circle", (cls.BURROW_L_X, cls.BURROW_MOUTH_Y), 5.0)
        P["burrow post R"] = ("circle", (cls.BURROW_R_X, cls.BURROW_MOUTH_Y), 5.0)
        for i, (fa, fb) in enumerate(cls.bank()[3]):
            P[f"crystal {i + 1}"] = ("poly", [fa, fb])
        for i, b in enumerate(cls.BUMPERS):
            P[f"stalagmite {i + 1}"] = ("circle", b, cls.BUMPER_R)
        if mode_parts:
            P["bat patrol (mode)"] = ("capsule", K.CAVE_PATROL, K.CREATURE_R)
            P["glow grub (mode)"] = ("circle", cls.GRUB, K.CREATURE_R)
        return P

    SHOTS = {"Tunnel orbit": ((WALL_L + K.CAVE_INNER_X) / 2, K.CAVE_BOTTOM_Y + 10),
             "Burrow": ((160 + 222) / 2, 815.0), "Specimen jar": (CX, JAR_MOUTH_Y + 10),
             "Crystal bank": BANK_C, "Chimney": ((LANE_R_X + WALL_R) / 2, LANE_R_BOTTOM + 10)}
    FLIPPERS = {"Tunnel orbit": ["right"], "Burrow": ["left", "right"], "Specimen jar": ["left", "right"],
                "Crystal bank": ["left", "right"], "Chimney": ["left", "right"]}

    @classmethod
    def event(cls, prev, p):
        ax, ay = prev; dx, dy = p[0] - ax, p[1] - ay
        h = cls.BURROW_HOLE
        t = 0 if dx == dy == 0 else max(0, min(1, ((h[0] - ax) * dx + (h[1] - ay) * dy) / (dx * dx + dy * dy)))
        if math.dist((ax + dx * t, ay + dy * t), h) < 18:
            return "Burrow"
        up = prev[1] < p[1]
        if up and prev[1] < 830 <= p[1] and p[0] < cls.TUNNEL_X:
            return "Tunnel orbit"
        if up and prev[1] < JAR_CATCH_Y <= p[1] and JAR_L_X < p[0] < JAR_R_X:
            return "Specimen jar"
        if up and prev[1] < K.GROVE_SWITCH_Y <= p[1] and LANE_R_X < p[0] < WALL_R:
            return "Chimney"
        # the crystal bank: the ball's centre within r + 1.5 of a face, moving towards it
        a, b, n, faces = cls.bank()
        for i, (fa, fb) in enumerate(faces):
            ux, uy = fb[0] - fa[0], fb[1] - fa[1]
            L2 = ux * ux + uy * uy
            s = ((p[0] - fa[0]) * ux + (p[1] - fa[1]) * uy) / L2
            if 0 <= s <= 1:
                q = (fa[0] + ux * s, fa[1] + uy * s)
                if math.dist(p, q) < BALL_R + 12 and (dx * n[0] + dy * n[1]) < 0:   # a 2,000 pt/s ball moves ~17 a step
                    return "Crystal bank"
        return None

    @staticmethod
    def catch_zone(p):
        x, y = p
        if JAR_L_X < x < JAR_R_X and JAR_CATCH_Y < y < JAR_BACK_Y + 20:
            return "jar"
        if 160 < x < 222 and y > 880 and y < 960:
            return "burrow"
        return None


LOCATIONS = [Pond, Cave]


def floor_parts(loc, mode_parts=True):
    P = frame_parts()
    P.update(loc.parts(mode_parts))
    return P
