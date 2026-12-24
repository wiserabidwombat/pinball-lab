"""9 to Alive (Table 10): the BREAK ROOM, a middle floor (T10 Floors round 2). Notion: "water-cooler bumpers charge the
vending machine, which spits out the stairwell key". On Neon's cell kit:
  - WATER COOLERS: three pop bumpers round the stairs' upper end (under the drawn ramp's sides).
  - VENDING MACHINE: every pop charges it; full, it spits out the stairwell key and the stairs open.
  - BARRICADE B.A.R: the Cubicle farm's filing cabinets, upper left (the RIGHT flipper's shot).
World points, origin bottom-left."""
from nl_kit import *
import nta_room_cubicle as CUB

NAME = "break"
EXITS = ("top",)
BUMPER_R = 26.0
BUMPERS = [(212.0, 735.0), (388.0, 735.0), (300.0, 845.0)]

def room_parts():
    P = {}
    base = CUB.room_parts(walls_up=False)
    for k in ("stairs U (floor-solid)", "stairs mouth post L", "stairs mouth post R", "filing cabinets"): P[k] = base[k]
    for i, b in enumerate(BUMPERS): P[f"cooler {i + 1}"] = ("circle", b, BUMPER_R)
    return P

JOINED = [("stairs U (floor-solid)", "stairs mouth post L"), ("stairs U (floor-solid)", "stairs mouth post R"),
          ("filing cabinets", "outer wall")]
