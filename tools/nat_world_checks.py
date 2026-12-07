"""Gap checks for each location of the adaptive Naturalist (frame + that location's upper table), with nat_checks.py's
gap() and verdicts. Prints the named passages, every other pair under 60 pt that isn't joined by design, and the
creature stages. Usage: python3 nat_world_checks.py [pond|cave]"""
import math, sys
import nat_layout as K
import nat_world as W
from nat_checks import gap, verdict, J

FRAME_JOINED = set()
for s in "LR":
    FRAME_JOINED |= J((f"sling {s}", f"sling top post {s}"), (f"sling {s}", f"sling tip post {s}"),
                      (f"lane guide {s}", f"lane guide post {s}"), (f"outlane post {s}", f"outlane post rail {s}"),
                      (f"lane guide post {s}", f"outlane post rail {s}"), (f"lane guide {s}", f"outlane post rail {s}"),
                      (f"lane guide post {s}", f"outlane post {s}"), (f"lane guide {s}", f"outlane post {s}"),
                      (f"lane guide {s}", f"flipper pivot {s}"))
FRAME_JOINED |= J(("launch gate", "outer wall"), ("launch gate", "right wall"), ("right wall", "outer wall"),
                  ("shooter lane wall", "outer wall"), ("shooter lane wall", "right wall"), ("launch gate", "island"),
                  ("island", "jar post L"), ("island", "jar post R"), ("island", "right lane post"))
POND_JOINED = J(("reed bed lower rim", "reed post lo"), ("reed bed roof", "reed post hi"),
                ("reed bed lower rim", "outer wall"), ("reed bed roof", "outer wall"), ("island", "outer wall"),
                ("island", "lily post L"), ("island", "lily post R"), ("island", "ramp post L"), ("island", "ramp post R"),
                ("frog on pad 1 (mode)", "frog on pad 2 (mode)"), ("frog on pad 2 (mode)", "frog on pad 3 (mode)"),
                ("frog on pad 1 (mode)", "frog on pad 3 (mode)"))
CAVE_JOINED = J(("left knee", "outer wall"), ("island", "tunnel post"), ("island", "burrow post L"),
                ("island", "burrow post R"), ("island", "crystal 1"), ("island", "crystal 2"), ("island", "crystal 3"),
                ("crystal 1", "crystal 2"), ("crystal 2", "crystal 3"), ("crystal 1", "crystal 3"),
                ("crystal 3", "right lane post"), ("crystal 1", "jar post R"),   # on the island face between them
                ("bat patrol (mode)", "island"), ("bat patrol (mode)", "outer wall"), ("bat patrol (mode)", "tunnel post"))


def named(loc):
    P = W.floor_parts(loc)
    out = []

    def add(name, a, b, kind="passage"):
        g, *_ = gap(P[a] if isinstance(a, str) else a, P[b] if isinstance(b, str) else b)
        out.append((name, g, verdict(g, kind)))

    wallL = "left knee" if loc is W.Cave else "outer wall"
    add("outlane L: mouth", "outlane post L", wallL)
    add("outlane R: mouth", "outlane post R", "right wall")
    for s in "LR":
        add(f"inlane {s}: guide post to sling top post", f"lane guide post {s}", f"sling top post {s}")
    add("drain: flipper tips", ("circle", K.TIP_L_REST, K.FLIP_RT), ("circle", K.TIP_R_REST, K.FLIP_RT))
    add("jar: mouth (posts)", "jar post L", "jar post R")
    add("right lane: post to right wall", "right lane post", "right wall")
    add("right lane top: roof corner to launch gate", ("circle", W.ROOF_R, 0.0), P["launch gate"])
    add("right lane: deflector end to the outer wall", ("circle", K.BRANCH[0], 0.0), P["outer wall"])
    add("back: roof to the arch (narrowest)", ("poly", [W.ROOF_L, W.ROOF_R]), P["outer wall"])
    bl = [n for n in P if n.startswith(("bumper", "stalagmite"))]
    for i, a in enumerate(bl):
        add(f"{a} to the arch", a, "outer wall")
        add(f"{a} to the island roof", a, "island")
        add(f"{a} to the deflector", a, "right lane deflector", "auto")
        for b in bl[i + 1:]:
            add(f"{a} to {b}", a, b)
    if loc is W.Pond:
        add("Reed Bed: mouth (rim posts)", "reed post lo", "reed post hi")
        add("Reed Bed roof to the pond bank (wedge?)", "reed bed roof", "island", "auto")
        add("lily lane: mouth (posts)", "lily post L", "lily post R")
        add("lily post R to jar post L", "lily post R", "jar post L", "auto")
        add("ramp: mouth (posts)", "ramp post L", "ramp post R")
        add("jar post R to ramp post L", "jar post R", "ramp post L", "auto")
        add("ramp post R to right lane post", "ramp post R", "right lane post", "auto")
        for i in range(3):
            add(f"frog on pad {i + 1} to the basin (mode)", f"frog on pad {i + 1} (mode)", "island")
    else:
        add("tunnel: lane (post to wall)", "tunnel post", "outer wall")
        add("tunnel: knee to the tunnel post", "left knee", "tunnel post")
        add("tunnel: knee to the lane guide post L", "left knee", "lane guide post L", "auto")
        add("burrow: mouth (posts)", "burrow post L", "burrow post R")
        add("burrow post R to jar post L", "burrow post R", "jar post L", "auto")
        add("jar post R to crystal 1", "jar post R", "crystal 1", "auto")
        add("crystal 3 to right lane post (island face between)", "crystal 3", "right lane post", "auto")
        add("glow grub to the arch (mode; hangs from it: closed)", "glow grub (mode)", "outer wall", "auto")
        for b in bl:
            add(f"glow grub to {b} (mode)", "glow grub (mode)", b)
    return out


def scan(loc, limit=60.0):
    P = W.floor_parts(loc)
    joined = FRAME_JOINED | (POND_JOINED if loc is W.Pond else CAVE_JOINED)
    names, rows = list(P), []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if frozenset((a, b)) in joined:
                continue
            g, *_ = gap(P[a], P[b])
            if g < limit:
                rows.append((a, b, g, verdict(g)))
    return sorted(rows, key=lambda r: r[2])


def straight_fan(loc):
    out = {}
    for fl, sp in (("left", W.SWEET_L), ("right", W.SWEET_R)):
        out[fl] = {k: math.degrees(math.atan2(v[1] - sp[1], v[0] - sp[0])) for k, v in loc.SHOTS.items()
                   if fl in loc.FLIPPERS[k]}
    return out


if __name__ == "__main__":
    loc = {"pond": W.Pond, "cave": W.Cave}[sys.argv[1] if len(sys.argv) > 1 else "pond"]
    print(loc.TITLE, "NAMED PASSAGES")
    for n, g, v in named(loc):
        print(f"  {n:52s} {g:7.1f}  {v}")
    print("  OTHER PAIRS < 60 (not joined by design)")
    for a, b, g, v in scan(loc):
        print(f"  {a:26s} | {b:26s} {g:7.1f}  {v}")
    print("  STRAIGHT FAN", {fl: {k: round(a, 1) for k, a in d.items()} for fl, d in straight_fan(loc).items()})
