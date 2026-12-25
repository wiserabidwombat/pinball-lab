"""Writes KcUpperLayout.swift (Kaiju Protocol: Claude Cut, Table 13: the upper table's geometry) from kc_upper.py.
Usage: python3 tools/kc_gen_swift_upper.py <path>/KcUpperLayout.swift
Gap check first: python3 -c "import kc_m3 as K; print([r for r in K.gap_check() if r[1] == 'WEDGE'])" (in tools/).
"""
import sys
import kc_upper as U
from kc_layout import M


def p(pt):
    return f"CGPoint(x: {pt[0]:.2f}, y: {pt[1]:.2f})"


def arr(name, pts, doc=None):
    s = f"    /// {doc}\n" if doc else ""
    return s + f"    static let {name}: [CGPoint] = [" + ", ".join(p(q) for q in pts) + "]\n"


def pt(name, q, doc=None):
    s = f"    /// {doc}\n" if doc else ""
    return s + f"    static let {name} = {p(q)}\n"


def num(name, v, doc=None):
    s = f"    /// {doc}\n" if doc else ""
    return s + f"    static let {name}: CGFloat = {v:.2f}\n"


P = U.upper_parts(mode_parts=True)
g = U.scoop_geometry()
out = []
out.append("    // MARK: walls (floor balls)\n")
for s in ("L", "R"):
    lo = s.lower() if False else s
    out.append(arr(f"orbitWall{s}", P[f"orbit wall {s}"][1]))
    out.append(arr(f"islandFace{s}", P[f"island face {s}"][1]))
    out.append(arr(f"rampWallOuter{s}", P[f"ramp wall outer {s}"][1]))
    out.append(arr(f"plazaWall{s}", P[f"plaza wall {s}"][1]))
    out.append(arr(f"chamberRoof{s}", P[f"chamber roof {s}"][1]))
    out.append(arr(f"channelDivider{s}", P[f"channel divider {s}"][1]))
    out.append(pt(f"nosePost{s}", P[f"nose post {s}"][1]))
out.append(num("nosePostRadius", U.NOSE_R))
out.append("\n    // MARK: the skyline (towers L, C, R) and the Kaiju\n")
out.append("    static let towers: [CGRect] = [" + ", ".join(
    f"CGRect(x: {x0:.2f}, y: {y0:.2f}, width: {x1 - x0:.2f}, height: {y1 - y0:.2f})"
    for (x0, y0, x1, y1) in U.TOWERS.values()) + "]\n")
out.append(pt("kaijuJaw", U.KAIJU))
out.append(num("kaijuJawRadius", U.KAIJU_R))
out.append(pt("portal", U.PORTAL, "the subway portal, just behind tower C"))
out.append(num("portalRadius", U.PORTAL_R))
out.append(num("chamberTopY", U.ROOF_PEAK[1], "a ball below this and above the tower fronts, in a tower's x span, is in its channel"))
out.append("\n    // MARK: top lanes D-E-F and the Reactor pops\n")
out.append("    static let topLanePosts: [[CGPoint]] = [" + ", ".join(
    "[" + ", ".join(p(q) for q in P[f"top lane post {i}"][1]) + "]" for i in range(4)) + "]\n")
out.append(num("topLanePostRadius", U.TOP_LANE_POST_R))
xs = U.TOP_LANE_POSTS_X
out.append(arr("topLaneRollovers", [((xs[i] + xs[i + 1]) / 2, (U.TOP_LANE_Y0 + U.TOP_LANE_Y1) / 2) for i in range(3)]))
out.append(arr("bumpers", U.BUMPERS))
out.append(num("bumperRadius", U.BUMPER_R))
out.append("\n    // MARK: side-wall toys and targets\n")
out.append(arr("railgun", U.RAILGUN_POLY, "the railgun's wedge on the left knee (sloped top: nothing rests on it)"))
out.append(pt("railgunPivot", U.RAILGUN_PIVOT))
out.append("    static let gridTargets: [[CGPoint]] = [" + ", ".join(
    "[" + ", ".join(p(q) for q in P[f"grid{i}"][1]) + "]" for i in range(3)) + "]\n")
mt = U.mecha_targets()
out.append("    static let mechaTargets: [[CGPoint]] = [" + ", ".join(
    "[" + ", ".join(p(q) for q in mt[k]) + "]" for k in ("mecha0", "mecha1")) + "]\n")
sx, sy = U.SPINNER
out.append(arr("spinner", [(M((U.ORBIT_IN_X, 0))[0], sy), (U.WALL_R, sy)], "across the right orbit lane"))
out.append(pt("hexShield", U.HEX_POST, "pop-up post between the flipper tips"))
out.append(num("hexShieldRadius", U.HEX_R))
out.append(pt("scoopCentre", g["centre"], "the Evac lock scoop (left island)"))
out.append(pt("scoopOut", g["out"], "unit vector: the scoop's eject direction"))
out.append(arr("scoopMouth", [g["o0"], g["o1"]]))
out.append("\n    // MARK: shot lines (a ball crossing one going up makes the shot)\n")
out.append(arr("leftOrbitLine", [(U.WALL_L, 900.0), (U.ORBIT_IN_X, 900.0)]))
out.append(arr("rightOrbitLine", [M((U.ORBIT_IN_X, 900.0)), M((U.WALL_L, 900.0))]))
out.append(arr("skylineLine", [(U.CEN_X0, U.CEN_MOUTH_Y), (U.CEN_X1, U.CEN_MOUTH_Y)]))
plaza_x = lambda y: U.NOSE_POST[0] + (U.PLAZA_X0 - U.NOSE_POST[0]) * (y - U.NOSE_POST[1]) / (U.TOWER_Y0 - U.NOSE_POST[1])
out.append(arr("leftRampEntry", [(U.RAMP_X0, U.RAMP_ENTRY_Y), (plaza_x(U.RAMP_ENTRY_Y), U.RAMP_ENTRY_Y)]))
out.append(arr("rightRampEntry", [M((plaza_x(U.RAMP_ENTRY_Y), U.RAMP_ENTRY_Y)), M((U.RAMP_X0, U.RAMP_ENTRY_Y))]))
out.append(num("rampMinUpSpeed", U.RAMP_MIN_VY))
out.append(num("railgunDropY", U.RAILGUN_DROP_Y))
out.append(arr("subway", U.SUBWAY, "under the floor, portal to railgun (the ball is hidden)"))
out.append("    static let towerHPLamps: [[CGPoint]] = [" + ", ".join(
    "[" + ", ".join(p(q) for q in v) + "]" for v in U.TOWER_HP_LAMPS.values()) + "]\n")

steps = []
for st in U.RAMP_STEPS:
    if st[0] == "line":
        steps.append(f"        path.line({st[1]:.2f})")
    else:
        steps.append(f"        path.arc(radius: {st[1]:.2f}, turn: {st[2]:.6f})")
ramp = f'''
    // MARK: ramps (ridden: the scene moves the ball along the centre line)
    /// The left (subway) ramp's centre line; the right (mecha) ramp is its mirror.
    static func rampPath(mirrored: Bool) -> KcRampPath {{
        let start = {p(U.RAMP_START)}
        var path = KcRampPath(start: mirrored ? CGPoint(x: 2 * KcLayout.centerX - start.x, y: start.y) : start,
                              heading: .pi / 2)
        let s: CGFloat = mirrored ? -1 : 1
''' + "\n".join(l.replace("turn: ", "turn: s * ") for l in steps) + '''
        return path
    }
'''
swift = f'''//
//  KcUpperLayout.swift
//  Kaiju Protocol: Claude Cut (Table 13) — the upper table's geometry (M3).
//
//  GENERATED by tools/kc_gen_swift_upper.py from tools/kc_upper.py (gap-checked by tools/kc_m3.py: 0 wedges).
//  Don't hand-edit: change the Python and regenerate. Approved drawing: docs/TABLE13-M3-LAYOUT.png.
//

import CoreGraphics

enum KcUpperLayout {{
{"".join(out)}{ramp}}}
'''
open(sys.argv[1], "w").write(swift)
print("wrote", sys.argv[1])
