"""9 to Alive (Table 10): the CONFERENCE ROOM, a middle floor (T10 Floors round 1). A room on Neon's cell kit, with:
  - THE MEETING: zombies seated round a conference table that fills the stairs' mouth (solid). A shot in just bonks
    the table ("SHHH! WE'RE IN A MEETING").
  - PROJECTOR: a standup on the right wall (the LEFT flipper's shot), the Cubicle farm's fire alarm spot (L 68 deg /
    520). Three hits, three slides: the meeting's adjourned, the table's cleared away and the stairs are open for
    25 s (counted only while the ball is on this floor), then everyone files back in.
  - BARRICADE B.A.R: the Cubicle farm's filing cabinets, upper left (the RIGHT flipper's shot).
World points, origin bottom-left."""
from nl_kit import *
import nta_room_lobby as LOB
import nta_room_cubicle as CUB

NAME = "conference"
EXITS = ("top",)
MEETING_FRONT_Y = LOB.STAIR_MOUTH_Y + 8.0      # 588: the table's front edge, just inside the mouth posts
MEETING_TOP_Y = 650.0
MEETING_HALF = 32.0                            # 268..332: overlaps the U's walls above the flare (static on static)
OPEN_SECONDS = 25.0

def meeting_block():
    x0, x1 = CX - MEETING_HALF, CX + MEETING_HALF
    return [(x0, MEETING_FRONT_Y), (x1, MEETING_FRONT_Y), (x1, MEETING_TOP_Y), (x0, MEETING_TOP_Y), (x0, MEETING_FRONT_Y)]

def seats():
    """Drawn zombie heads round the table (not solid on their own)."""
    return [(CX - 20, 600.0), (CX + 20, 600.0), (CX - 22, 625.0), (CX + 22, 625.0), (CX, 642.0)]

def room_parts(meeting=True):
    P = {}
    base = CUB.room_parts(walls_up=False)
    for k in ("stairs U (floor-solid)", "stairs mouth post L", "stairs mouth post R", "filing cabinets"): P[k] = base[k]
    P["projector"] = base["fire alarm"]
    if meeting: P["meeting table"] = ("poly", meeting_block())
    return P

JOINED = [("stairs U (floor-solid)", "stairs mouth post L"), ("stairs U (floor-solid)", "stairs mouth post R"),
          ("filing cabinets", "outer wall"), ("projector", "outer wall"), ("meeting table", "stairs U (floor-solid)")]
