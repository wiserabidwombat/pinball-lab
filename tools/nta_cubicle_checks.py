"""9 to Alive CUBICLE FARM round 1: gap checks (closed < 30, passage >= 45, 30-45 a wedge risk) and the curved fan
(pymunk, 1,600 pt/s from the Lobby's measured launch points): what each 0.5 deg of each flipper's sweep hits first,
with the cubicle walls up and down, and with the conga line at a few spots along its path."""
import math, itertools, sys
import nl_kit as K
import nta_room_cubicle as C
from nta_lobby_checks import gap
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R

MIDDLE = ("-", "top lane post L", "top lane post R", "top lane wall L", "top lane wall R")

def parts(**kw):
    P = K.kit_parts(C.EXITS); P.update(C.room_parts(**kw)); return P

def label(h):
    if h.startswith("cubicle wall"): return "WALLS"
    if h.startswith("stairs"): return "STAIRS"
    if h.startswith("zombie"): return "CONGA"
    if h in MIDDLE: return "middle"
    if h == "fire alarm": return "ALARM"
    return h

def fan(P, side):
    o, lo, hi = (LAUNCH_L, 55.0, 90.0) if side == "L" else (LAUNCH_R, 90.0, 125.0)
    runs, cur, a = [], None, lo
    while a <= hi:
        h, at, _, path = fly(P, o, a)
        h = label(h)
        # a shot into the open stairs' mouth: the ball reaches the ramp entry (12 in) going up
        if h in ("middle", "outer wall") and any(abs(q[0] - K.CX) < C.STAIR_MOUTH_HALF - 4 and C.STAIR_MOUTH_Y + 8 < q[1] < C.STAIR_MOUTH_Y + 20 for q in path[:200]):
            h = "STAIRS"
        if cur and cur[0] == h: cur[2] = a
        else: cur = [h, a, a]; runs.append(cur)
        a += 0.5
    return "  ".join(f"{r[0]} {r[1]:.1f}-{r[2]:.1f}" for r in runs)

def cabinet_hits(P, side):
    """Which cabinet letter each angle hits (by the hit point's nearest target)."""
    _, tg = C.cabinets()
    o, lo, hi = (LAUNCH_L, 55.0, 90.0) if side == "L" else (LAUNCH_R, 90.0, 125.0)
    out, a = {}, lo
    while a <= hi:
        h, at, _, _ = fly(P, o, a)
        if h == "filing cabinets" and at:
            best = min(tg, key=lambda t: math.dist(t[3], at))
            if math.dist(best[3], at) < 17 + K.BALL_R + 4: out.setdefault(best[0], []).append(a)
        a += 0.5
    return {k: (min(v), max(v), len(v)) for k, v in out.items()}

if __name__ == "__main__":
    P = parts()
    print("== gaps under 60 between the room's parts and anything (joined pairs skipped)")
    J = {frozenset(j) for j in C.JOINED}
    for a, b in itertools.combinations(P, 2):
        if not any(k in a + b for k in ("cubicle", "cabinet", "stairs", "alarm")) or frozenset((a, b)) in J: continue
        g = gap(P[a], P[b])[0]
        if 0.5 < g < 60: print(f"   {a:26s} {b:26s} {g:6.1f} {'WEDGE' if 30 <= g < 45 else 'closed' if g < 30 else 'ok'}")
    print("== conga line (loop): closest it comes to anything solid, along its whole lap")
    L = C.conga_length()
    worst = {}
    for i in range(0, 120):
        sp = L * i / 120
        Q = parts(conga_s=sp)
        for z in [k for k in Q if k.startswith("zombie")]:
            for k, v in Q.items():
                if k.startswith("zombie") or k.startswith("flipper"): continue
                g = gap(Q[z], v)[0]
                if g < worst.get(k, (1e9,))[0]: worst[k] = (g, sp)
    for k, (g, sp) in sorted(worst.items(), key=lambda kv: kv[1][0])[:8]:
        print(f"   {k:26s} {g:6.1f} {'WEDGE' if 30 <= g < 45 else 'closed' if g < 30 else 'ok'}  (lap {sp:.0f})")
    for walls in (True, False):
        print(f"== fan, walls {'UP' if walls else 'DOWN'}, no conga")
        Q = parts(walls_up=walls)
        print("L", fan(Q, "L")); print("R", fan(Q, "R"))
    print("== cabinet letters (right flipper)", cabinet_hits(P, "R"))
    print("== cabinet letters (left flipper)", cabinet_hits(P, "L"))
    print("== how often the line is in the way (walls DOWN): share of the lap each shot's aim is blocked")
    def hits(Q, side, lo, hi):
        o = LAUNCH_L if side == "L" else LAUNCH_R
        out, a = [], lo
        while a <= hi:
            h, at, _, path = fly(Q, o, a); out.append(label(h)); a += 1.0
        return out
    N = 24
    tally = {"stairs L 83-90": 0, "stairs R 90-97": 0, "cabinets R 101-113": 0, "alarm L 67-73": 0}
    for i in range(N):
        Q = parts(walls_up=False, conga_s=L * i / N)
        st_l = hits(Q, "L", 83, 90); st_r = hits(Q, "R", 90, 97)
        cab = hits(Q, "R", 101, 113); al = hits(Q, "L", 67, 73)
        tally["stairs L 83-90"] += st_l.count("CONGA") / len(st_l)
        tally["stairs R 90-97"] += st_r.count("CONGA") / len(st_r)
        tally["cabinets R 101-113"] += cab.count("CONGA") / len(cab)
        tally["alarm L 67-73"] += al.count("CONGA") / len(al)
    for k, v in tally.items(): print(f"   {k:22s} blocked {v / N:5.0%} of the time")
