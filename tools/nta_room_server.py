"""9 to Alive (Table 10): the SERVER ROOM, a middle floor (T10 Floors round 1, Aaron 2026-12-19 "Let's do a few more
levels so I can test them all together"). A room on Neon's shared cell kit (nl_kit.py), with:
  - STAIRS: the Lobby's centre ramp and top exit, shut behind a security door until the lock is cracked.
  - DOOR LOCK: a standup on the left wall (the RIGHT flipper's shot), on the Roof's H flare spot (R 115 deg / 500,
    its Shot Lab window 0.685-0.748 s). Three hits unlock the stairs.
  - LASER GATE: a security laser across the lock, on 1.5 s, off 1.5 s. Drawn only (not solid): a lock hit while it's
    on doesn't count ("ZAP!"), so the shot is timed.
  - BARRICADE B.A.R: the Lobby's reception desk, upper right (the LEFT flipper's shot), as server racks.
World points, origin bottom-left."""
from nl_kit import *
import nta_room_lobby as LOB
import nta_room_roof as ROOF
import nta_room_cubicle as CUB

NAME = "server"
EXITS = ("top",)
LASER_ON, LASER_OFF = 1.5, 1.5
LASER_OFFSET = 22.0                 # the beam's line in front of the lock's face (drawn)

def lock():
    return ROOF.flares()[0]         # (name, face a, face b, normal, centre)

def room_parts():
    P = {}
    base = CUB.room_parts(walls_up=False)
    for k in ("stairs U (floor-solid)", "stairs mouth post L", "stairs mouth post R"): P[k] = base[k]
    P["door lock"] = ("poly", ROOF.flare_block(lock()))
    P["server racks (desk)"] = ("poly", LOB.desk()[2])
    return P

JOINED = [("stairs U (floor-solid)", "stairs mouth post L"), ("stairs U (floor-solid)", "stairs mouth post R"),
          ("door lock", "outer wall"), ("server racks (desk)", "outer wall")]
