// Midnight Coaster as a Shot Lab table, for the Mac runner (tools/lab_mac). Lab side only: it reads the table and drives it,
// and every place comes from McLayout, McTune or the scene, so a moved layout needs no change here.
import SpriteKit

/// The Mac runner has no Play Lab; LabLayout.swift only asks it for the ball's size.
@MainActor protocol PlayLabHost { var playLabBallRadius: CGFloat { get } }

/// What the adapter remembers between steps.
@MainActor enum McLab {
    static var lab: ShotLab?
    static var lost: CGPoint?                    // the ball drained here
    static var riding: String?                   // over the top of this ride and still on it
    static var inGate: String?, gateMade = false // in this loop (or under the High Striker)
    static var before: CGPoint?
    static var held: (ball: McBall, at: CGPoint)?   // the table pushed a resting ball: put it back, so the lab sees the rest
    static var cradles: [CGPoint?] = []
    static let names = ["left", "right", "leftB", "rightB", "leftC", "rightC"]

    /// The loops and the High Striker have no mouth in McLayout.mouths: a loop's is the gap between the foot of its inner rail
    /// and the outside rail.
    static let gates: [ShotLab.Ride] = {
        func wall(_ n: String) -> [CGPoint] { McLayout.walls.first { $0.name == n }?.points ?? [] }
        let outside = wall("outside")
        var out: [ShotLab.Ride] = []
        for (name, rail) in [("loopL", "orbit L"), ("loopR", "orbit R")] {
            guard let foot = wall(rail).min(by: { $0.y < $1.y }) else { print("LAB: no wall \"\(rail)\", so no \(name)"); continue }
            // the outer rail at that height, on the same side (the plunger lane's inner wall is nearer on the right)
            let rails = McLayout.walls.filter { $0.name == "outside" || $0.name == "plunger lane" }.map(\.points) + [outside]
            let xs = rails.flatMap { zip($0, $0.dropFirst()) }.compactMap { a, b -> CGFloat? in
                guard (a.y > foot.y) != (b.y > foot.y) else { return nil }
                return a.x + (b.x - a.x) * (foot.y - a.y) / (b.y - a.y)
            }.filter { name == "loopL" ? $0 < foot.x - 2 * McTune.ballRadius : $0 > foot.x + 2 * McTune.ballRadius }
            guard let x = xs.min(by: { abs($0 - foot.x) < abs($1 - foot.x) }) else { print("LAB: no outer rail beside \(name)"); continue }
            out.append(.init(name: name, mouth: CGPoint(x: (x + foot.x) / 2, y: foot.y), way: CGVector(dx: 0, dy: 1), halfWidth: abs(x - foot.x) / 2))
        }
        out.append(.init(name: "striker", mouth: CGPoint(x: McLayout.striker.x, y: McLayout.striker.y - 60), way: CGVector(dx: 0, dy: 1), halfWidth: 30))
        return out
    }()

    static func attach(_ scene: McScene) {
        scene.onDrain = { lost = $0 }
        scene.onShot = { name, _ in
            lab?.event(name, at: scene.time)
            lab?.ride(.made, name, at: scene.time)
            if McPath.tracks[name] != nil { riding = name }
            if name == inGate { gateMade = true; if name == "striker" { lab?.ride(.out, name, at: scene.time) } }
        }
        scene.onEvent = { text, p in
            let w = text.split(separator: " ").map(String.init)
            switch w[0] {
            case "enter": lab?.ride(.enter, w[1], speed: CGFloat(Double(w[2]) ?? 0), at: scene.time)
            case "rolled": lab?.ride(.back, w[2], at: scene.time)
            case "hole", "outside": lab?.event(w[0], at: scene.time)
            case "target": lab?.event(w[1], at: scene.time)
            case "off": break                        // off a ride: `watch` sees it itself
            case "stuck": if let b = scene.balls.first { held = (b, p) }
            default: lab?.event(text, at: scene.time)
            }
        }
    }

    /// Before each step of the lab.
    static func watch(_ scene: McScene) {
        guard let b = scene.balls.first else { before = nil; return }
        if let h = held { if h.ball === b { b.position = h.at; b.previousPosition = h.at; b.physicsBody?.velocity = .zero }; held = nil }
        if let r = riding, b.ride == nil { riding = nil; lab?.ride(.out, r, at: scene.time) }
        let p = b.position
        defer { before = p }
        guard b.ride == nil, let q = before else { return }
        if let name = inGate, let g = gates.first(where: { $0.name == name }) {
            if gateMade, name != "striker", let far = gates.first(where: { $0.name.hasPrefix("loop") && $0.name != name }), p.y < far.mouth.y {
                lab?.ride(.out, name, at: scene.time); inGate = nil
            } else if !gateMade, p.y < g.mouth.y - 5 { lab?.ride(.back, name, at: scene.time); inGate = nil }
        } else if let g = gates.first(where: { q.y < $0.mouth.y && p.y >= $0.mouth.y && abs(p.x - $0.mouth.x) <= $0.halfWidth }) {
            inGate = g.name; gateMade = false
            lab?.ride(.enter, g.name, speed: b.physicsBody?.velocity.dy ?? 0, at: scene.time)
        }
    }
    /// Every rolling ball the same would only ever try the same few flips (a step is 1/120 s), so each starts a little further
    /// along and at its own speed.
    static var rng = LabRNG(seed: LabRNG.launchSeed ?? 7)
    static let rolling = ShotLab.launchStart == "inlane"
    /// `-lab-aims rides`: only the rides end a flip, so a ball that knocks a target first is still followed into one.
    static let ridesOnly = UserDefaults.standard.string(forKey: "lab-aims") == "rides"
    static func forget() { lost = nil; riding = nil; inGate = nil; gateMade = false; before = nil; held = nil }

    /// Where a ball really comes to rest on each raised flipper (nil: it doesn't stay).
    static func findCradles(_ scene: McScene, step: () -> Void) {
        cradles = scene.flippers.map { f in
            scene.labStart(); forget()
            for g in scene.flippers { g.isPressed = g === f }
            for _ in 0..<40 { step() }
            let up = Double(McTune.flipperTravel - McTune.flipperRestAngle), d = f.side == .left ? 1.0 : -1.0, along = 30.0, off = 30.0
            let b = scene.labBall(at: CGPoint(x: f.position.x + d * (along * cos(up) - off * sin(up)), y: f.position.y + along * sin(up) + off * cos(up)))
            for _ in 0..<360 { step(); watch(scene) }
            let v = b.physicsBody?.velocity ?? .zero
            f.isPressed = false
            if CommandLine.arguments.contains("-lab-debug") { print("  held:", b.position, v, b.ride?.path.name ?? "", b.parent != nil) }
            return b.parent != nil && b.ride == nil && hypot(v.dx, v.dy) < 40 && hypot(b.position.x - f.position.x, b.position.y - f.position.y) < 90 ? b.position : nil
        }
        scene.labStart(); forget()
        for (n, c) in zip(names, cradles) { print("cradle \(n):", c.map { String(format: "(%.1f, %.1f)", $0.x, $0.y) } ?? "a ball doesn't stay on it") }
    }
}

extension McScene: ShotLabHost {
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        flippers.enumerated().map { i, f in
            let s: CGFloat = f.side == .left ? 1 : -1, c = cos(McTune.flipperRestAngle), n = sin(McTune.flipperRestAngle), h: CGFloat = 27
            // A moving start: the ball rolls down the resting flipper from its pivot.
            let roll = ShotLab.Start(point: CGPoint(x: f.position.x + s * (4 * c + h * n), y: f.position.y - 4 * n + h * c), velocity: CGVector(dx: s * 60, dy: -35))
            return .init(name: McLab.names[i], pivot: f.position, cradle: (McLab.cradles.count > i ? McLab.cradles[i] : nil) ?? CGPoint(x: f.position.x, y: f.position.y + 35),
                         starts: .init(inlane: roll, drop: roll), pair: i / 2,
                         heights: .init(risen: f.position.y + 220, back: f.position.y + 100, lost: ShotLab.drainY),
                         lies: CGVector(dx: s * c * McTune.flipperLength, dy: -n * McTune.flipperLength))
        }
    }
    var shotLabTableName: String { "Midnight Coaster" }
    func shotLabSetFlipper(_ i: Int, pressed: Bool) { flippers[i].isPressed = pressed }
    func shotLabPlaceBall(at p: CGPoint) { McLab.forget(); labBall(at: p) }
    func shotLabPlaceBall(at p: CGPoint, velocity: CGVector) { 
        // Several balls together: labBall takes the others away, so the ones after the first are added.
        if UserDefaults.standard.integer(forKey: "shotlab-balls") > 1, !balls.isEmpty { add(at: p).physicsBody?.velocity = velocity; return }
        McLab.forget()
        guard McLab.rolling else { labBall(at: p, v: velocity); return }
        let on = CGFloat.random(in: 0...3, using: &McLab.rng) / 69.5, k = CGFloat.random(in: 0.6...3.5, using: &McLab.rng)      // 69.5: the start's own speed
        labBall(at: CGPoint(x: p.x + velocity.dx * on, y: p.y + velocity.dy * on), v: CGVector(dx: velocity.dx * k, dy: velocity.dy * k))
    }
    func shotLabResetTable() { McLab.forget(); labStart(); flippers.forEach { $0.isPressed = false } }
    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        if McLab.lost != nil { return (CGPoint(x: McLab.lost!.x, y: ShotLab.drainY - 50), .zero) }
        return balls.first.map { ($0.position, $0.physicsBody?.velocity ?? .zero) }
    }
    var shotLabMajorEvents: Set<String> {
        let rides = Set(McLayout.mouths.keys).union(McLab.gates.map(\.name))
        return McLab.ridesOnly ? rides : rides.union(McLayout.targets.map(\.bank)).union(["carousel"])
    }
    var shotLabCradleDelays: ClosedRange<Double> { 0.2...1.4 }       // a held ball takes its time to leave the side pairs' pivots
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.02...0.70 }
    var shotLabWorld: CGRect { CGRect(origin: .zero, size: McLayout.worldSize) }
    var shotLabBallRadius: CGFloat? { McTune.ballRadius }
    var shotLabPlungerRest: CGPoint? { CGPoint(x: McTune.plungerRest.x, y: McTune.plungerRestTop + McTune.ballRadius) }
    var shotLabDrains: [ShotLab.Line] {
        func foot(_ n: String) -> CGPoint { McLayout.walls.first { $0.name == n }?.points.min { $0.y < $1.y } ?? .zero }
        // the drain, the two holes under the side pairs, and the plunger's floor
        return [.init(a: foot("outer L"), b: foot("outer R")), .init(a: foot("side L"), b: foot("div L")), .init(a: foot("side R"), b: foot("div R")),
                .init(a: foot("plunger lane"), b: CGPoint(x: McTune.laneRight, y: foot("plunger lane").y))]
    }
    var shotLabLossEvents: Set<String> { ["hole"] }
    var shotLabRides: [ShotLab.Ride] {
        McLayout.mouths.sorted { $0.key < $1.key }.map { .init(name: $0.key, mouth: $0.value.at, way: $0.value.way, halfWidth: $0.value.half) } + McLab.gates
    }
}
