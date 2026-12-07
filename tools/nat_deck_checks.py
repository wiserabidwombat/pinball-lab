"""Gap checks for round 4 (nat_deck.py): the floor and the deck, each layer on its own (a ball on one layer never
touches the other's parts). Named passages, then every other pair under 60 pt not joined by design.
Usage: python3 nat_deck_checks.py"""
import math
import nat_layout as K
import nat_deck as N
from nat_checks import gap, verdict, J

FLOOR_JOINED = set()
for s in "LR":
    FLOOR_JOINED |= J((f"sling {s}", f"sling top post {s}"), (f"sling {s}", f"sling tip post {s}"),
                      (f"lane guide {s}", f"lane guide post {s}"), (f"outlane post {s}", f"outlane post rail {s}"),
                      (f"lane guide post {s}", f"outlane post rail {s}"), (f"lane guide {s}", f"outlane post rail {s}"),
                      (f"lane guide post {s}", f"outlane post {s}"), (f"lane guide {s}", f"outlane post {s}"),
                      (f"lane guide {s}", f"flipper pivot {s}"))
FLOOR_JOINED |= J(("launch gate", "outer wall"), ("launch gate", "right wall"), ("right wall", "outer wall"),
                  ("shooter lane wall", "outer wall"), ("shooter lane wall", "right wall"), ("left knee", "outer wall"),
                  ("left divider", "orbit post L"), ("left divider", "culvert post L"), ("station", "culvert post R"),
                  ("station", "jar post L"), ("station", "jar post R"), ("station", "ramp post L"),
                  ("right divider", "ramp post R"), ("right divider", "orbit post R"), ("station", "ramp lip"),
                  ("right divider", "ramp lip"))
DECK_JOINED = set()
for s in "LR":
    DECK_JOINED |= J((f"deck apron {s}", f"deck flipper pivot {s}"), (f"deck feed {s}", f"deck flipper pivot {s}"),
                     (f"deck apron {s}", f"deck feed {s}"))
DECK_JOINED |= J(("deck left wall", "deck feed L"), ("deck right wall", "deck feed R"), ("deck left wall", "reed back"),
                 ("deck left wall", "reed post lo"), ("reed roof", "reed post hi"), ("reed roof", "reed back"),
                 ("reed roof", "deck top"), ("reed back", "deck top"), ("deck top", "deck right wall"),
                 ("heron 1", "heron 2"), ("heron 2", "heron 3"), ("heron 1", "heron 3"),
                 ("heron backboard", "heron 1"), ("heron backboard", "heron 3"), ("heron backboard R", "heron 1"),
                 ("heron backboard R", "heron 3"), ("heron backboard", "deck top"), ("heron backboard R", "deck top"),
                 ("heron backboard R", "deck right wall"), ("heron backboard", "heron 2"), ("heron backboard R", "heron 2"),
                 ("heron backboard", "heron backboard R"), ("reed post lo", "reed back"), ("reed post hi", "reed back"),
                 # joined along the deck's left wall (the 31 is along the wall, not across a gap)
                 ("deck feed L", "reed back"),
                 # behind the heron bank: sealed by its two backboards
                 ("deck top", "heron 1"), ("deck top", "heron 2"), ("deck top", "heron 3"),
                 ("deck right wall", "heron 1"), ("deck right wall", "heron 2"), ("deck right wall", "heron 3"))


def named():
    P = N.floor_parts()
    D = N.deck_parts()
    out = []

    def add(layer, name, a, b, kind="passage"):
        S = P if layer == "floor" else D
        g, *_ = gap(S[a] if isinstance(a, str) else a, S[b] if isinstance(b, str) else b)
        out.append((layer, name, g, verdict(g, kind)))

    add("floor", "outlane L: mouth", "outlane post L", "left knee")
    add("floor", "outlane R: mouth", "outlane post R", "right wall")
    for s in "LR":
        add("floor", f"inlane {s}: guide post to sling top post", f"lane guide post {s}", f"sling top post {s}")
    add("floor", "drain: flipper tips", ("circle", K.TIP_L_REST, K.FLIP_RT), ("circle", K.TIP_R_REST, K.FLIP_RT))
    add("floor", "left orbit: post to the knee", "orbit post L", "left knee")
    add("floor", "left orbit: divider to the wall (narrowest)", "left divider", "outer wall")
    add("floor", "culvert: mouth (posts)", "culvert post L", "culvert post R")
    add("floor", "culvert: walls (narrowest)", "left divider", "station")
    add("floor", "station scoop: mouth (posts)", "jar post L", "jar post R")
    add("floor", "ramp: mouth (posts)", "ramp post L", "ramp post R")
    add("floor", "right orbit: post to the right wall", "orbit post R", "right wall")
    add("floor", "right orbit: divider to the right wall (narrowest)", "right divider", "right wall")
    add("floor", "right orbit top: divider to the launch gate", "right divider", "launch gate")
    add("floor", "branch end to the outer wall", ("circle", K.BRANCH[0], 0.0), P["outer wall"])
    add("floor", "back: station roof to the arch", "station", "outer wall")
    pops = [n for n in P if n.startswith("pop")]
    for i, a in enumerate(pops):
        for b in ("outer wall", "station", "left divider", "right divider", "branch"):
            add("floor", f"{a} to {b}", a, b, "auto")
        for b in pops[i + 1:]:
            add("floor", f"{a} to {b}", a, b)
    add("deck", "spillway: deck flipper tips (the deck's drain)", ("circle", N.deck_flipper_tip("L"), K.FLIP_RT),
        ("circle", N.deck_flipper_tip("R"), K.FLIP_RT))
    add("deck", "Reed Bed: mouth (posts)", "reed post lo", "reed post hi")
    add("deck", "lily pop to the top arc", "lily pop 1", "deck top")
    add("deck", "lily pop to the reed roof", "lily pop 1", "reed roof", "auto")
    add("deck", "lily pop to the heron bank", "lily pop 1", "heron 1", "auto")
    add("deck", "heron backboard R to the right wall (joined: seals the corner)", "heron backboard R", "deck right wall", "auto")
    add("deck", "heron backboard to the top arc", "heron backboard", "deck top", "auto")
    add("deck", "reed post hi to the lily pop", "reed post hi", "lily pop 1", "auto")
    return out


def scan(layer, limit=60.0):
    P = N.floor_parts() if layer == "floor" else N.deck_parts(mode_parts=False)
    joined = FLOOR_JOINED if layer == "floor" else DECK_JOINED
    names, rows = list(P), []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if frozenset((a, b)) in joined:
                continue
            g, *_ = gap(P[a], P[b])
            if g < limit:
                rows.append((a, b, g, verdict(g)))
    return sorted(rows, key=lambda r: r[2])


def straight_fan():
    out = {}
    for layer, shots, fls, sw in (("floor", N.FLOOR_SHOTS, N.FLOOR_FLIPPERS, {"left": K.SWEET_L, "right": K.SWEET_R}),
                                  ("deck", N.DECK_SHOTS, N.DECK_FLIPPERS, {"left": N.DSWEET_L, "right": N.DSWEET_R})):
        for fl, sp in sw.items():
            out[(layer, fl)] = {k: round(math.degrees(math.atan2(v[1] - sp[1], v[0] - sp[0])), 1)
                                for k, v in shots.items() if fl in fls[k]}
    return out


if __name__ == "__main__":
    print("NAMED PASSAGES")
    for layer, n, g, v in named():
        print(f"  {layer:5s} {n:52s} {g:7.1f}  {v}")
    for layer in ("floor", "deck"):
        print(f"  {layer.upper()}: OTHER PAIRS < 60 (not joined by design)")
        for a, b, g, v in scan(layer):
            print(f"    {a:26s} | {b:26s} {g:7.1f}  {v}")
    print("  STRAIGHT FAN", straight_fan())
