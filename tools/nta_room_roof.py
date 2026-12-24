"""9 to Alive (Table 10): the ROOF, the run's last floor (T10 M4 round 1 layout sketch, no Swift).
A room on Neon's shared cell kit (nl_kit.py): the kit's lower half plus
  - H.E.L.P: four flare standups on small wall blocks, where the flippers' side shots land (nta_roof_fan.py, the
    Lobby's measured launch points at 1,600 pt/s): H on the left wall (right flipper ~115 deg), E on the upper-left arch
    (right ~104), L on the upper-right arch (left ~76), P on the right wall (left ~65). All four call the helicopter
    (and, proposed, stall the horde like a barricade).
  - THE HELICOPTER hovers over the top lane (drawn; the top lane is a closed bay: nothing is above the Roof).
  - THE ROPE LADDER hangs from it and swings across the upper middle once called. Not a solid part: a ball crossing its
    bottom rung going up is caught (a scripted ride up into the helicopter) -> ESCAPE MULTIBALL.
World points, origin bottom-left."""
import math
from nl_kit import *

NAME = "roof"
EXITS = ()                          # the top floor: no exits; the escape is the ladder

LAUNCH_L, LAUNCH_R = (309.0, 250.0), (291.0, 250.0)

# ---------------------------------------------------------------- the ladder
LADDER_PIVOT = (CX, 1065.0)         # the helicopter's winch, over the top lane
LADDER_LEN = 220.0                  # to the bottom rung
LADDER_SWING_DEG = 25.0             # swing amplitude each way
LADDER_PERIOD = 2.6                 # seconds per full swing
RUNG_W = 56.0                       # the bottom rung's width (the catch)
def rung(theta_deg):
    t = math.radians(theta_deg)
    c = (LADDER_PIVOT[0] + LADDER_LEN * math.sin(t), LADDER_PIVOT[1] - LADDER_LEN * math.cos(t))
    u = (math.cos(t), math.sin(t))
    return c, add(c, u, -RUNG_W / 2), add(c, u, RUNG_W / 2)

# ---------------------------------------------------------------- the flares H.E.L.P
FLARE_W = 36.0
def _wall_x(y, side):
    """x of the outer wall's inner line at height y on that side (the straight side wall below the arch)."""
    return WALL_L if side == "L" else WALL_R

def _flare_on_ray(name, launch, ang, dist):
    a = math.radians(ang)
    c = (launch[0] + math.cos(a) * dist, launch[1] + math.sin(a) * dist)
    n = unit(c, launch)
    t = (-n[1], n[0])
    return (name, add(c, t, FLARE_W / 2), add(c, t, -FLARE_W / 2), n, c)

def flares():
    return [_flare_on_ray("H", LAUNCH_R, 115.0, 500.0),
            _flare_on_ray("E", LAUNCH_R, 104.0, 700.0),
            _flare_on_ray("L", LAUNCH_L, 76.0, 700.0),
            _flare_on_ray("P", LAUNCH_L, 65.0, 500.0)]

def flare_block(f):
    """A closed block from the flare's face back to the wall behind it (so nothing passes behind)."""
    name, a, b, n, c = f
    back = 140.0                    # runs past the wall: the part in play is flush with it
    if name in ("H", "P"):
        # T10 R3 v2 (Play Lab 2026-12-23, flight ...-g3-incident-stuck-1: a ball rested at (564, 854) for good): the
        # side blocks' tops sloped DOWN into the side wall, a cradle for a ball falling down the wall. Now the top
        # rises toward the wall (55 deg), so a ball on it rolls back into play; the lower side stops at the wall.
        # Drop test (60 balls along both walls): 2 stuck before, 0 after. The face doesn't move.
        wx = WALL_R if name == "P" else WALL_L
        # the face's end nearer the middle (P: b, H: a) carries the block's inner top corner; the other end's side
        # runs back to the wall
        top_end, low_end = (b, a) if name == "P" else (a, b)
        inner = add(top_end, n, -back)
        t = (wx - low_end[0]) / (-n[0])
        low = (wx, low_end[1] - n[1] * t)
        pts = [low_end, top_end, inner, (wx, inner[1] + 24.3), low]
        return pts + [pts[0]]
    return [a, b, add(b, n, -back), add(a, n, -back), a]

def room_parts():
    P = {}
    for f in flares():
        P[f"flare {f[0]}"] = ("poly", flare_block(f))
    return P

JOINED = []
