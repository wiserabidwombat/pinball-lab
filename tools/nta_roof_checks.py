"""9 to Alive ROOF round 1: gap checks (every pair of parts: closed < 30, passage >= 45, 30-45 a wedge risk) and the
curved fan with the flares in place (what each 0.5 deg of each flipper's real-shot sweep hits first)."""
import math, itertools
import nl_kit as K
import nta_room_roof as R
from nta_lobby_checks import gap
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R

def parts():
    P = K.kit_parts(R.EXITS); P.update(R.room_parts()); return P

if __name__ == "__main__":
    P = parts()
    print("== gaps 30-45 (wedge risk) and the flares' nearest neighbours")
    for a, b in itertools.combinations(P, 2):
        if not (a.startswith("flare") or b.startswith("flare")): continue
        g = gap(P[a], P[b])[0]
        if 0.5 < g < 60: print(f"   {a:18s} {b:22s} {g:6.1f} {'WEDGE' if 30 <= g < 45 else 'ok'}")
    print("== fan (1,600 pt/s), first part hit")
    for side, o, lo, hi in (("L", LAUNCH_L, 55.0, 90.0), ("R", LAUNCH_R, 90.0, 125.0)):
        runs, cur = [], None
        a = lo
        while a <= hi:
            h = fly(P, o, a)[0]
            h = h if h.startswith("flare") else ("middle" if h in ("-", "top lane post L", "top lane post R", "top lane wall L", "top lane wall R") else h)
            if cur and cur[0] == h: cur[2] = a
            else: cur = [h, a, a]; runs.append(cur)
            a += 0.5
        print(side, "  ".join(f"{r[0]} {r[1]:.1f}-{r[2]:.1f}" for r in runs))
