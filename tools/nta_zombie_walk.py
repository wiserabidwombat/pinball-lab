"""9 to Alive T10 M3 v5: where GARY and PAM walk to block a lane, and the gaps along the walk.
GARY: from his home on the door block's underside to across the door lane (inside the flare's end), facing down the lane.
PAM: from her block on the right wall to just in front of the stairs mouth (below the stairs' entry line, y 592).
Checks every sample of each walk against every floor part: closed (< 30) or passage (>= 45); 30-45 is a wedge risk."""
import math, sys
import nl_kit as K
import nta_room_lobby as R
from nta_lobby_checks import floor_parts
from nta_lobby_checks import gap

def lerp(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
def ang(v): return math.atan2(v[1], v[0])
def face_at(c, normal_angle, w):
    n = (math.cos(normal_angle), math.sin(normal_angle)); t = (-n[1], n[0])
    return (c[0] + t[0] * w / 2, c[1] + t[1] * w / 2), (c[0] - t[0] * w / 2, c[1] - t[1] * w / 2)

GARY_T = 55.0
g_in, g_out = R.door_pt(GARY_T, "in"), R.door_pt(GARY_T, "out")
GARY_BLOCK = lerp(g_in, g_out, 0.5)
GARY_BLOCK_N = ang((-R.DOOR_U[0], -R.DOOR_U[1]))          # facing down the lane, toward the flippers
PAM_BLOCK = (K.CX, 566.0)            # as built (T10 M3 v5): angled -115 so a bonk goes down the left, not the middle
PAM_BLOCK_N = math.radians(-115)
_, ga, gb, gn, gc = R.ZOMBIE_DOOR
_, pa, pb, pn, pc = R.ZOMBIE_WALL
WALKS = {"GARY": (gc, ang(gn), GARY_BLOCK, GARY_BLOCK_N, 50.0, "door block"),
         "PAM": (pc, ang(pn), PAM_BLOCK, PAM_BLOCK_N, 40.0, "zombie wall block")}

def walk(name, s):
    c0, n0, c1, n1, w, _ = WALKS[name]
    d = (n1 - n0 + math.pi) % (2 * math.pi) - math.pi
    return face_at(lerp(c0, c1, s), n0 + d * s, w)

if __name__ == "__main__":
    P = floor_parts()
    print("GARY block centre", tuple(round(v, 1) for v in GARY_BLOCK), "lane in/out", [tuple(round(v,1) for v in p) for p in (g_in, g_out)])
    bad = 0
    for name, (c0, n0, c1, n1, w, home) in WALKS.items():
        worst = {}
        for i in range(41):
            s = i / 40
            a, b = walk(name, s)
            for pname, part in P.items():
                if pname.startswith("target") or "zombie" in pname.lower() and name == "PAM" and s < 0.15: continue
                if name == "GARY" and pname == "door block" and s < 0.2: continue
                if name == "PAM" and pname == "zombie wall block" and s < 0.2: continue
                g, _, _ = gap(("poly", [a, b]), part)
                if 30 <= g < 45 or (s >= 0.999 and g < 45):
                    worst.setdefault(pname, []).append((round(s, 3), round(g, 1)))
        print(name, "walk", tuple(round(v,1) for v in c0), "->", tuple(round(v,1) for v in c1))
        for pname, v in sorted(worst.items()):
            print(f"   {pname:34s} {v[:6]}{' ...' if len(v) > 6 else ''}")
