"""9 to Alive (Table 10): the EXECUTIVE SUITE, the floor under the Roof (T10 Floors round 1). A room on Neon's cell
kit, with:
  - STAIRS: the Lobby's, shut behind the CEO's private door until the safe is cracked (the keycard's inside).
  - THE SAFE: four numbered dial targets on the Roof's flare spots (1 = H, low left; 2 = E, high left; 3 = L, high
    right; 4 = P, low right: the same shots and Shot Lab windows). The combination is three of them in a shown order;
    a wrong number starts it over. Cracked: the keycard, the stairs open.
  - No B.A.R here: the four dial spots use both flippers' side shots (a barricade wouldn't fit).
World points, origin bottom-left."""
from nl_kit import *
import nta_room_roof as ROOF
import nta_room_cubicle as CUB

NAME = "exec"
EXITS = ("top",)
DIALS = {"H": "1", "E": "2", "L": "3", "P": "4"}

def room_parts():
    P = {}
    base = CUB.room_parts(walls_up=False)
    for k in ("stairs U (floor-solid)", "stairs mouth post L", "stairs mouth post R"): P[k] = base[k]
    for f in ROOF.flares(): P[f"dial {DIALS[f[0]]}"] = ("poly", ROOF.flare_block(f))
    return P

JOINED = [("stairs U (floor-solid)", "stairs mouth post L"), ("stairs U (floor-solid)", "stairs mouth post R")] + \
         [(f"dial {d}", "outer wall") for d in DIALS.values()]
