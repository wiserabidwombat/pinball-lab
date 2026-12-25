import CoreGraphics
import Foundation

/// Keeps the balls on the table (Grey Invasion Lab v12, Cthulhu T3 M11 v7, Monsoon T4 M11 v10).
/// A hard flip moves a ball 10–16 pt in one physics step, more than its 9 pt radius, so it could land with its centre past
/// a wall that is only a line, and SpriteKit then pushed it out the far side. After every step the table asks this whether
/// the ball's centre crossed a line; if so the ball goes back in front of it and bounces, as on Chomp and Grand Tour.
nonisolated struct TableWallKeeper {
    private let segments: [(a: CGPoint, b: CGPoint)]
    private let outline: [CGPoint]
    private let left: CGFloat, right: CGFloat, drainY: CGFloat
    private let ballRadius: CGFloat
    private let restitution: CGFloat

    /// `outerWall` runs from the drain's left lip round the table to the plunger lane's floor and up the lane's inner wall.
    init(outerWall: [CGPoint], rightApron: [CGPoint], laneFloorY: CGFloat, drainY: CGFloat, ballRadius: CGFloat, restitution: CGFloat) {
        segments = [outerWall, rightApron].flatMap { w in zip(w, w.dropFirst()).map { (a: $0, b: $1) } }
        let floor = outerWall.lastIndex { $0.y == laneFloorY } ?? outerWall.count - 1
        outline = Array(outerWall[...floor])
        left = outline.map(\.x).min() ?? 0
        right = outline.map(\.x).max() ?? 0
        self.drainY = drainY
        self.ballRadius = ballRadius
        self.restitution = restitution
    }

    /// Where the ball belongs and its velocity, if its centre crossed a wall going from `p0` to `p`; nil if it didn't.
    func kept(from p0: CGPoint, to p: CGPoint, velocity v: CGVector) -> (position: CGPoint, velocity: CGVector)? {
        let d = CGVector(dx: p.x - p0.x, dy: p.y - p0.y)
        let step = hypot(d.dx, d.dy)
        guard step > 0, step < 80 else { return nil }                  // 80 pt or more: placed there (a lab, a hole), not a step
        var first: (t: CGFloat, n: CGVector)?
        for s in segments {
            let e = CGVector(dx: s.b.x - s.a.x, dy: s.b.y - s.a.y)
            let den = d.dx * e.dy - d.dy * e.dx
            guard abs(den) > 1e-6 else { continue }
            let w = CGVector(dx: s.a.x - p0.x, dy: s.a.y - p0.y)
            let t = (w.dx * e.dy - w.dy * e.dx) / den                  // along the ball's step
            let u = (w.dx * d.dy - w.dy * d.dx) / den                  // along the wall
            guard t >= 0, t <= 1, u >= 0, u <= 1, t < first?.t ?? 2 else { continue }
            let len = max(hypot(e.dx, e.dy), 1e-6)
            var n = CGVector(dx: -e.dy / len, dy: e.dx / len)
            if n.dx * d.dx + n.dy * d.dy > 0 { n = CGVector(dx: -n.dx, dy: -n.dy) }    // back toward where it came from
            first = (t, n)
        }
        guard let (t, n) = first else { return nil }
        let out = ballRadius + 0.5
        let spot = CGPoint(x: p0.x + d.dx * t + n.dx * out, y: p0.y + d.dy * t + n.dy * out)
        let vn = v.dx * n.dx + v.dy * n.dy
        let k = vn < 0 ? (1 + restitution) * vn : 0
        return (spot, CGVector(dx: v.dx - n.dx * k, dy: v.dy - n.dy * k))
    }

    /// Whether a point is off the table. Not the way out through the drain: only the sides and what is above the drain count.
    func isOutside(_ p: CGPoint) -> Bool {
        guard p.x.isFinite, p.y.isFinite else { return true }
        if p.x < left || p.x > right { return true }
        guard p.y > drainY else { return false }
        var inside = false
        var j = outline.count - 1
        for i in outline.indices {
            let a = outline[i], b = outline[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return !inside
    }
}
