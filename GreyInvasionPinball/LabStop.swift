#if DEBUG
import SpriteKit

/// 2026-12-29: why a ball lies still, as the physics sees it at that moment. The Shot Lab writes it beside every stuck ball, the
/// Play Lab beside every stuck-ball incident, and tools/lab_why.py puts it into words.
nonisolated struct LabStop: Codable {
    struct Touch: Codable {
        let part: String            // the part's name, "ball", "flipper" or "wall"
        let category: UInt32        // its own, which the table's PhysicsCategory names
        let toward: Double          // from the ball's middle to where it touches, degrees (270 = straight below it)
        let gap: Double             // pt between them (below 0: pushed in)
        let at: [Double]
        let moves: Bool             // the part can move, or something is moving it
    }

    var touches: [Touch] = []
    var body = true                 // false: the table has taken the ball's body away
    var gravity = true
    var moves = true                // false: pinned down or not dynamic
    var walls = true                // false: nothing can stop it (a ball being carried, or in a hole)
    var actions = false             // the ball itself is being animated
    var speed = 0.0
    var state: [String] = []        // the ball's own facts that are set, by name: "heldIn", "ride", "activeRamp" …
    var way: [Int]?                 // Shot Lab: its speed every tenth of a second before it lay still, pt/s, the last one newest

    @MainActor static func look(at p: CGPoint, in host: AnyObject) -> LabStop? {
        guard let scene = host as? SKScene, let ball = ball(near: p, in: scene) else { return nil }
        return look(at: ball, in: scene)
    }

    /// The ball at a point: the nearest loose round body, or the node that was one until a hole took its body.
    @MainActor private static func ball(near p: CGPoint, in scene: SKScene) -> SKNode? {
        var best: (SKNode, CGFloat)?
        func visit(_ n: SKNode) {
            let named = String(describing: type(of: n)).hasSuffix("Ball")
            if named || n.physicsBody.map({ $0.isDynamic && !$0.pinned && $0.mass > 0 }) ?? false {
                let q = n.parent.map { scene.convert(n.position, from: $0) } ?? n.position, d = hypot(q.x - p.x, q.y - p.y)
                if d < 4, d < (best?.1 ?? 4) { best = (n, d) }
            }
            n.children.forEach(visit)
        }
        visit(scene)
        return best?.0
    }

    @MainActor static func look(at ball: SKNode, in scene: SKScene) -> LabStop {
        var s = LabStop()
        s.actions = ball.hasActions()
        for (name, value) in Mirror(reflecting: ball).children.compactMap({ c in c.label.map { ($0, c.value) } }) {
            let m = Mirror(reflecting: value)
            if m.displayStyle == .optional ? !m.children.isEmpty : (value as? Bool) == true { s.state.append(name) }
        }
        s.state.sort()
        guard let body = ball.physicsBody else { s.body = false; return s }
        s.gravity = body.affectedByGravity
        s.moves = body.isDynamic && !body.pinned
        s.walls = body.collisionBitMask != 0
        s.speed = Double(hypot(body.velocity.dx, body.velocity.dy)).rounded()
        let c = ball.parent.map { scene.convert(ball.position, from: $0) } ?? ball.position
        let r = (body.area / .pi).squareRoot() * 150      // SpriteKit measures area in metres, 150 pt each
        var found: [(body: SKPhysicsBody, touch: Touch)] = []
        for i in 0..<120 {
            let a = CGFloat(i) * .pi / 60, far = r + 6
            scene.physicsWorld.enumerateBodies(alongRayStart: c, end: CGPoint(x: c.x + cos(a) * far, y: c.y + sin(a) * far)) { other, hit, n, _ in
                guard other !== body, body.collisionBitMask & other.categoryBitMask != 0 || other.pinned else { return }     // some tables' flippers move the ball themselves
                let size = max(hypot(n.dx, n.dy), 0.001), normal = CGVector(dx: n.dx / size, dy: n.dy / size)      // SpriteKit's is 150 long
                // How far the flat piece it hit is from the ball, straight across; a corner has no flat piece, so there the ray counts.
                let across = abs((hit.x - c.x) * normal.dx + (hit.y - c.y) * normal.dy), along = hypot(hit.x - c.x, hit.y - c.y)
                guard along - r < 2.5 else { return }
                let flat = across > 0.9 * along
                let gap = (flat ? across : along) - r
                let side: CGFloat = (hit.x - c.x) * normal.dx + (hit.y - c.y) * normal.dy < 0 ? -1 : 1        // a line's normal can point either way
                let toward = flat ? atan2(normal.dy * side, normal.dx * side) : a
                let degrees = (Double(toward) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                let t = Touch(part: name(other, ball, scene), category: other.categoryBitMask, toward: degrees.rounded(), gap: (Double(gap) * 100).rounded() / 100,
                              at: [Double(hit.x).rounded(), Double(hit.y).rounded()], moves: isMoved(other, scene))
                if let k = found.firstIndex(where: { $0.body === other && abs(remainder($0.touch.toward - degrees, 360)) < 25 }) {
                    if t.gap < found[k].touch.gap { found[k].touch = t }
                } else { found.append((other, t)) }
            }
        }
        s.touches = found.map(\.touch).sorted { $0.toward < $1.toward }
        return s
    }

    /// A part's name: its own, or that of the part it belongs to.
    @MainActor private static func name(_ body: SKPhysicsBody, _ ball: SKNode, _ scene: SKScene) -> String {
        guard let node = body.node else { return "wall" }
        if type(of: node) == type(of: ball), type(of: node) != SKNode.self { return "ball" }
        if body.pinned || (body.isDynamic && body.mass > 0 && String(describing: type(of: node)).contains("Flipper")) { return "flipper" }
        var n: SKNode? = node
        while let m = n, m !== scene {
            let kind = String(describing: type(of: m))
            if kind.contains("Flipper") { return "flipper" }
            if let s = m.name, !s.isEmpty { return s }
            if !kind.hasPrefix("SK") { return kind }
            n = m.parent
        }
        return "wall"
    }

    @MainActor private static func isMoved(_ body: SKPhysicsBody, _ scene: SKScene) -> Bool {
        if body.isDynamic, body.mass > 0 { return true }
        var n = body.node
        while let m = n, m !== scene {
            if m.hasActions() { return true }
            n = m.parent
        }
        return false
    }
}
#endif
