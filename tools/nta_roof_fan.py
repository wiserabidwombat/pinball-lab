"""9 to Alive ROOF (T10 M4 round 1 sketch): curved shots up the kit's empty upper table (pymunk, gravity 900, from
the Lobby's measured launch points), to place the S.O.S flares and size the ladder's swing.
Prints, per launch angle: the first wall hit, and where the ball crosses the ladder rung's height going up."""
import math, sys
import pymunk
import nl_kit as K
from nta_lobby_checks import gap

LAUNCH_L, LAUNCH_R = (309.0, 250.0), (291.0, 250.0)    # measured real-shot launch points (Lobby Shot Lab, T10 M2)
RUNG_Y = 845.0
DT = 1 / 240.0

def space(parts):
    sp = pymunk.Space(); sp.gravity = (0, -900)
    for name, part in parts.items():
        if name.startswith("flipper"): continue
        shapes = [pymunk.Segment(sp.static_body, a, b, 0.5) for a, b in zip(part[1], part[1][1:])] if part[0] == "poly" \
            else [pymunk.Circle(sp.static_body, part[2], part[1])]
        for s in shapes: s.elasticity, s.friction = 0.55, 0.25; s.name_ = name; sp.add(s)
    return sp

def fly(parts, origin, ang, v=1600):
    sp = space(parts)
    b = pymunk.Body(1, pymunk.moment_for_circle(1, 0, K.BALL_R)); b.position = origin
    b.velocity = (v * math.cos(math.radians(ang)), v * math.sin(math.radians(ang)))
    c = pymunk.Circle(b, K.BALL_R); c.elasticity, c.friction = 0.55, 0.25; sp.add(b, c)
    hit = []
    sp.on_collision(None, None, begin=lambda arb, s, d: hit.append(arb.shapes[1].name_ if arb.shapes[0] is c else arb.shapes[0].name_) if not hit else None)
    path, cross = [tuple(b.position)], None
    prev = b.position.y
    for i in range(int(3 / DT)):
        sp.step(DT)
        p = b.position; path.append((p.x, p.y))
        if cross is None and prev < RUNG_Y <= p.y and b.velocity.y > 0: cross = (round(p.x, 1), round(b.velocity.length), round(i * DT, 3))
        prev = p.y
        if hit: return hit[0], tuple(round(q, 1) for q in p), cross, path
    return "-", None, cross, path

if __name__ == "__main__":
    parts = K.kit_parts(())
    for side, o, angs in (("L", LAUNCH_L, range(48, 90, 3)), ("R", LAUNCH_R, range(91, 128, 3))):
        for a in angs:
            h, at, cross, _ = fly(parts, o, a)
            print(side, a, h, at, "rung", cross)
