"""T10 Floors round 1: gap checks and the curved fan for the Server room, Conference room and Executive suite."""
import itertools, sys
import nl_kit as K
from nta_lobby_checks import gap
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R
import nta_room_server as SV, nta_room_conference as CF, nta_room_exec as EX

MIDDLE = ("-", "top lane post L", "top lane post R", "top lane wall L", "top lane wall R")
def label(h):
    if h.startswith("stairs"): return "STAIRS"
    if h in MIDDLE: return "middle"
    return h

def fan(P, side, stairs_open=True):
    o, lo, hi = (LAUNCH_L, 55.0, 90.0) if side == "L" else (LAUNCH_R, 90.0, 125.0)
    runs, cur, a = [], None, lo
    while a <= hi:
        h, at, _, path = fly(P, o, a)
        h = label(h)
        if stairs_open and h in ("middle", "outer wall", "STAIRS") and any(abs(q[0] - K.CX) < 29 and 588 < q[1] < 600 for q in path[:200]):
            h = "STAIRS-IN"
        if cur and cur[0] == h: cur[2] = a
        else: cur = [h, a, a]; runs.append(cur)
        a += 0.5
    return "  ".join(f"{r[0]} {r[1]:.1f}-{r[2]:.1f}" for r in runs)

def gaps(P, J, own):
    J = {frozenset(j) for j in J}
    for a, b in itertools.combinations(P, 2):
        if not any(k in a + b for k in own) or frozenset((a, b)) in J: continue
        g = gap(P[a], P[b])[0]
        if 0.5 < g < 60: print(f"   {a:26s} {b:26s} {g:6.1f} {'WEDGE' if 30 <= g < 45 else 'closed' if g < 30 else 'ok'}")

for mod, own, kw in ((SV, ("stairs", "lock", "racks"), [{}]), (CF, ("stairs", "projector", "cabinet", "meeting"), [{"meeting": True}, {"meeting": False}]),
                     (EX, ("stairs", "dial"), [{}])):
    for k in kw:
        P = K.kit_parts(mod.EXITS); P.update(mod.room_parts(**k))
        print(f"===== {mod.NAME} {k}")
        print("== gaps under 60"); gaps(P, mod.JOINED, own)
        print("L", fan(P, "L")); print("R", fan(P, "R"))
