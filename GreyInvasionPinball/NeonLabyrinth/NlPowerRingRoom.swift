// Pinball Lab Table 08 (Neon Labyrinth): the POWER RING room (T8 M8 v2, a Corridor; Aaron 2026-12-11 picked it from the
// room sketches, tools/nl_render_rooms_r2.py: "Love all three."). Two angled lanes up the sides, each with a SPINNER:
// the right flipper shoots the left lane and the left flipper the right lane, and a lane made returns the ball down the
// return wire to that side's inlane. Every spin charges the POWER RING round the top of the cell, but the charge LEAKS
// away when the spinners stop. A full ring (RING CHARGED) opens the way on (the Vault's rule: the open exit the ball
// didn't come in by, top first): the next lane made carries the ball out that exit. The ring empties when the ball leaves.
import SpriteKit
import CoreGraphics

@MainActor
final class NlPowerRingRoom: NlRoom {
    typealias C = NlCellLayout

    // MARK: Geometry (cell coordinates; the right lane mirrors the left about x 300)
    /// The left lane runs up-left at 112° (the right flipper's widest cradle shot), 60 wide, from its mouth at (194, 600).
    static let laneOuterLeft = [CGPoint(x: 166.2, y: 588.8), CGPoint(x: 91.3, y: 774.2)]
    static let laneInnerLeft = [CGPoint(x: 221.8, y: 611.2), CGPoint(x: 146.9, y: 796.7)]
    static let spinnerLeft = (CGPoint(x: 132.5, y: 672.2), CGPoint(x: 188.1, y: 694.7))
    /// Crossing this near the lane's top end going up = the lane made.
    static let triggerLeft = (CGPoint(x: 98.8, y: 755.7), CGPoint(x: 154.4, y: 778.1))
    static let laneUpLeft = CGVector(dx: -0.3746, dy: 0.9272)
    static let ringCenter = CGPoint(x: 300, y: 880)
    static let ringRadius: CGFloat = 60
    static let ringSegments = 12
    /// Spins to fill the ring; the leak starts this long after the last spin, one spin per `leakEvery`.
    /// T8 M8 v3 (Aaron 12-12: "A single shot fills the power."): one lane shot charges at most `chargePerShot` however
    /// fast it spins (the rest still score), so filling the ring takes about five good lane shots in a row.
    static let spinsToCharge = 40
    static let chargePerShot = 8
    static let leakDelay: CGFloat = 3.0
    static let leakEvery: CGFloat = 0.75
    static let spinPoints = 100
    static let chargePoints = 10_000
    static let laneRideSpeed: CGFloat = 700

    private enum Tag { static let exitBase = 10 }

    private weak var cell: NlCellFloor?
    private var spinners: [NlSpinner] = []           // left, right
    /// What each spinner's current shot has charged so far (reset when a ball kicks it).
    private var shotCharge = [0, 0]
    private var charge = 0
    private var full = false
    private var sinceSpin: CGFloat = 0
    private var leakClock: CGFloat = 0
    private var tickCooldown: CGFloat = 0
    private var segments: [SKShapeNode] = []
    private var percent: SKLabelNode?
    /// The way on, fixed when the ring fills (so the lit exit is the one the ball takes).
    private var way: NlExit?

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    let targetEvents: [String: String] = [:]

    private static func mirror(_ p: CGPoint) -> CGPoint { CGPoint(x: NlTableLayout.mirrorSum - p.x, y: p.y) }
    private static func lane(_ side: Int) -> (outer: [CGPoint], inner: [CGPoint], spinner: (CGPoint, CGPoint),
                                              trigger: (CGPoint, CGPoint), up: CGVector) {
        if side == 0 { return (laneOuterLeft, laneInnerLeft, spinnerLeft, triggerLeft, laneUpLeft) }
        return (laneOuterLeft.map(mirror), laneInnerLeft.map(mirror), (mirror(spinnerLeft.0), mirror(spinnerLeft.1)),
                (mirror(triggerLeft.0), mirror(triggerLeft.1)), CGVector(dx: -laneUpLeft.dx, dy: laneUpLeft.dy))
    }

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for side in 0...1 {
            let l = Self.lane(side)
            cell.addWall(points: l.outer)
            cell.addWall(points: l.inner)
            cell.addPost(at: l.outer[0], radius: 5)
            cell.addPost(at: l.inner[0], radius: 5)
            let s = NlSpinner(from: l.spinner.0, to: l.spinner.1)
            s.zPosition = 6
            cell.addChild(s)
            spinners.append(s)
        }
        // The ring: 12 arcs round the top of the cell, lit magenta as it charges.
        for k in 0..<Self.ringSegments {
            let span = 2 * CGFloat.pi / CGFloat(Self.ringSegments)
            let a0 = .pi / 2 - CGFloat(k) * span - 0.05, a1 = .pi / 2 - CGFloat(k + 1) * span + 0.05
            let path = CGMutablePath()
            path.addArc(center: Self.ringCenter, radius: Self.ringRadius, startAngle: a0, endAngle: a1, clockwise: true)
            let seg = SKShapeNode(path: path)
            seg.lineWidth = 4
            seg.lineCap = .round
            seg.zPosition = -18
            if cell.neon { seg.blendMode = .add }
            cell.addChild(seg)
            segments.append(seg)
        }
        let label = SKLabelNode(text: "0%")
        label.fontName = "Menlo-Bold"
        label.fontSize = 16
        label.verticalAlignmentMode = .center
        label.position = Self.ringCenter
        label.zPosition = -17.9
        cell.addChild(label)
        percent = label
        let title = SKLabelNode(text: "POWER RING")
        title.fontName = "Menlo-Bold"
        title.fontSize = 11
        title.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.7)
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: Self.ringCenter.x, y: Self.ringCenter.y - Self.ringRadius - 18)
        title.zPosition = -17.9
        cell.addChild(title)
        newGame()
    }

    func newGame() {
        spinners.forEach { $0.stop() }
        resetRing()
    }

    func update(_ dt: CGFloat) {
        tickCooldown = max(0, tickCooldown - dt)
        for (side, s) in spinners.enumerated() {
            let n = s.update(dt: dt)
            guard n > 0 else { continue }
            let counted = min(n, max(0, Self.chargePerShot - shotCharge[side]))
            shotCharge[side] += counted
            addSpins(n, charging: counted)
        }
        guard !full, charge > 0 else { return }
        sinceSpin += dt
        guard sinceSpin >= Self.leakDelay else { return }
        leakClock += dt
        if leakClock >= Self.leakEvery {
            leakClock = 0
            charge -= 1
            refreshRing()
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, let body = ball.physicsBody, let cell else { return }
        for side in 0...1 {
            let l = Self.lane(side)
            let v = body.velocity
            let up = v.dx * l.up.dx + v.dy * l.up.dy > 0
            if Self.crossed(ball.previousPosition, ball.position, l.spinner.0, l.spinner.1) {
                spinners[side].kick(ballSpeed: hypot(v.dx, v.dy))
                shotCharge[side] = 0
                body.velocity = CGVector(dx: v.dx * NlSpinner.ballSpeedKept, dy: v.dy * NlSpinner.ballSpeedKept)
            }
            if up, Self.crossed(ball.previousPosition, ball.position, l.trigger.0, l.trigger.1) {
                cell.labEvent(side == 0 ? "laneL" : "laneR")
                if full, let exit = way ?? wayOn {
                    cell.ride(ball, path: [ball.position] + exitPath(side, exit), speed: Self.laneRideSpeed,
                              height: NlTableLayout.wireHeight, release: .zero, end: .room(Tag.exitBase + exit.rawValue))
                    cell.sfx(.launch)
                    cell.showBanner("POWER RING · EXIT \(exit.glyph)")
                } else {
                    cell.ride(ball, path: [ball.position] + inlanePath(side), speed: NlTableLayout.wireRideSpeed,
                              height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -C.wireReleaseSpeed))
                    cell.sfx(.orbit)
                }
                return
            }
        }
    }

    func targetHit(_ name: String) -> String { name }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, (Tag.exitBase...(Tag.exitBase + 2)).contains(tag),
              let exit = NlExit(rawValue: tag - Tag.exitBase) else { return }
        cell.leave(ball, by: exit)
    }

    func ballLeft(by exit: NlExit) {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NlPoints.exit) }
        cell.showBanner("EXIT \(exit.glyph) · \(NlPoints.exit)")
        cell.sfx(.jackpot)
        cell.haptic(1)
        resetRing()                                        // the ring drains behind the ball
    }

    var tagText: String { "ring \(charge)/\(Self.spinsToCharge)\(full ? " full" : "")" }
    var status: String? { full ? "RING CHARGED · SHOOT A LANE" : charge > 0 ? "POWER RING \(percentValue)%" : nil }

    // MARK: The ring

    private var percentValue: Int { charge * 100 / Self.spinsToCharge }

    private func addSpins(_ n: Int, charging: Int) {
        guard let cell, !cell.isTilted else { return }
        if charging > 0 {                                  // only a charging spin holds off the leak
            sinceSpin = 0
            leakClock = 0
        }
        cell.score(Self.spinPoints * n)
        if tickCooldown == 0 {
            cell.sfx(.spinner)
            tickCooldown = 0.05
        }
        guard !full, charging > 0 else { return }
        charge = min(charge + charging, Self.spinsToCharge)
        if charge >= Self.spinsToCharge {
            full = true
            way = wayOn
            cell.score(Self.chargePoints)
            cell.showBanner("RING CHARGED · SHOOT A LANE")
            cell.sfx(.lanesComplete)
            cell.haptic(1)
            cell.labEvent("ringFull")
        }
        refreshRing()
    }

    /// The open exit the ball didn't come in by (top first, then right, then left); the way it came if that's all.
    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func resetRing() {
        charge = 0
        full = false
        way = nil
        sinceSpin = 0
        leakClock = 0
        refreshRing()
    }

    private func refreshRing() {
        guard let cell else { return }
        let lit = full ? Self.ringSegments : charge * Self.ringSegments / Self.spinsToCharge
        for (k, seg) in segments.enumerated() {
            let on = k < lit
            if cell.neon {
                NlNeon.core(seg, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 4 : 2, alpha: on ? 1 : 0.3)
            } else {
                seg.strokeColor = on ? NlTableScene.exitColor : NlTableScene.wireColor.withAlphaComponent(0.4)
            }
        }
        percent?.text = full ? "FULL" : "\(percentValue)%"
        percent?.fontColor = (full || charge > 0 ? NlNeon.magenta : NlNeon.cyan).withAlphaComponent(full ? 1 : 0.8)
        let lit2 = full ? (way ?? wayOn) : nil
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == lit2) }
    }

    // MARK: Paths

    /// A lane made: down the side's return wire to its inlane (the left lane feeds the left flipper).
    private func inlanePath(_ side: Int) -> [CGPoint] {
        let wire = C.returnWireLeft
        let start = wire.firstIndex(where: { $0.y <= 720 }) ?? 0
        let left = [CGPoint(x: 70, y: 800), CGPoint(x: 58, y: 760)] + Array(wire[start...])
        return side == 0 ? left : left.map(Self.mirror)
    }

    /// A lane made with the ring full: up the side and round the top to the way on.
    private func exitPath(_ side: Int, _ exit: NlExit) -> [CGPoint] {
        let wire = C.returnWireLeft                          // (300, 1002) round the arch down to the inlane
        let bend = wire.firstIndex(where: { $0.y <= 860 }) ?? 0
        let upLeft = Array(wire[0...bend].reversed())        // (58, 860) up round the arch to (300, 1002)
        let near: NlExit = side == 0 ? .left : .right
        var path: [CGPoint]
        if exit == near {
            path = [CGPoint(x: 40, y: 830), CGPoint(x: 14, y: 835)]
        } else {
            path = upLeft
            if exit == .top {
                path.append(CGPoint(x: 300, y: 1046))
            } else {
                path += upLeft.reversed().dropFirst().map(Self.mirror)
                path.append(CGPoint(x: 586, y: 835))
            }
        }
        return side == 0 ? path : path.map(Self.mirror)
    }

    private static func crossed(_ p0: CGPoint, _ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Bool {
        func side(_ q: CGPoint) -> CGFloat { (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x) }
        let s0 = side(p0), s1 = side(p)
        guard (s0 < 0) != (s1 < 0) else { return false }
        let d = CGVector(dx: p.x - p0.x, dy: p.y - p0.y), e = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let den = d.dx * e.dy - d.dy * e.dx
        guard abs(den) > 1e-9 else { return false }
        let t = ((a.x - p0.x) * d.dy - (a.y - p0.y) * d.dx) / den
        return t >= 0 && t <= 1
    }

    // MARK: Labs

    #if DEBUG
    func rulesCharge(_ n: Int) { charge = n; full = false; sinceSpin = 0; leakClock = 0; refreshRing() }
    var shotLabMajorEvents: Set<String> { ["laneL", "laneR"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "lanes", y: 600)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "laneL", text: "Up the left spinner lane"),
         PlayObjective(name: "laneR", text: "Up the right spinner lane"),
         PlayObjective(name: "ringFull", text: "Power Ring charged"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["laneL", "laneR", "ringFull"] }
    // T8 M8 v2: NOT MEASURED yet. Each lane is the opposite flipper's widest cradle shot (about 112°): a late flip.
    // T8 M9 Shot Lab (cradle, 120 Hz, 2026-12-24): each flipper crosses to the far lane at 0.660–0.691 s (≈30 ms).
    let leftShots: [(name: String, delay: Double)] = [("laneR", 0.675)]
    let rightShots: [(name: String, delay: Double)] = [("laneL", 0.675)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] { ["laneL", "laneR"] }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "chargeRing", shots: ["laneL", "laneR"])] }
    #endif
}
