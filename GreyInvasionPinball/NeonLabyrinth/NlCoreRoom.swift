// Pinball Lab Table 08 (Neon Labyrinth): THE CORE, the maze's finish (T8 M6 v1; Aaron 2026-11-27: same size as the
// other rooms, and play goes on after it; sketch tools/nl_render_rooms_r1.py). The Core sits in the upper table
// inside FIREWALL rings that turn opposite ways (M6 v2: the inner ring first, the outer after the first multiball). 3 hits =
// CORE BREACHED (jackpot and a second ball). When the multiball is over the Core resets with faster rings.
// The room never sends the ball on: its portals stay locked (the left one is only there so B3 can come in).
import SpriteKit
import CoreGraphics

@MainActor
final class NlCoreRoom: NlRoom {
    // MARK: Geometry (cell coordinates)
    static let center = CGPoint(x: 300, y: 780)
    static let coreRadius: CGFloat = 34              // the hexagon's corners
    /// The rings: radius, starting gap angle (deg), turn rate (rad/s). Ball-clear: core → inner 58, inner → outer 58.
    /// T8 M6 v2 (Aaron 2026-11-28, option 1): the Core starts with the INNER ring only; the OUTER ring comes up after
    /// the first breach's multiball ("NEW FIREWALL"), and after that each multiball makes the rings faster.
    static let rings: [(r: CGFloat, gap: CGFloat, rate: CGFloat)] = [(92, 250, 0.55), (150, 290, -0.4)]
    /// Each ring's gaps (evenly spaced, the first at the ring's angle) and their length along the arc. Shot Lab
    /// (2026-11-27, robot flips 0.3–0.8 s, rings at random angles): both rings with one 50 pt gap 0%, one 80 pt 0%,
    /// two 110 pt 2%, three 110 pt 7%, three 140 pt 12%; no rings about 64%. The inner ring ALONE (2026-11-28):
    /// two 110 pt gaps 16%, three 110 pt 27% (Aaron's aim: about 1 in 4), so three 110 pt gaps. Labs: `-override "Nl.coreInnerGap=110,Nl.coreInnerGaps=2,
    /// Nl.coreOuterGap=140,Nl.coreOuterGaps=3"`.
    static var innerGap: CGFloat { LabOverrides.cg("Nl.coreInnerGap", 110) }
    static var innerGaps: Int { gapCount(LabOverrides.cg("Nl.coreInnerGaps", 3)) }
    static var outerGap: CGFloat { LabOverrides.cg("Nl.coreOuterGap", 140) }
    static var outerGaps: Int { gapCount(LabOverrides.cg("Nl.coreOuterGaps", 3)) }
    private static func gapCount(_ v: CGFloat) -> Int { v.isFinite ? min(4, max(1, Int(v.rounded()))) : 1 }
    static let hitsToBreach = 3
    static let hitPoints = 25_000
    static let breachPoints = 500_000
    /// After each breach the rings turn this much faster.
    static let speedUp: CGFloat = 1.25

    private weak var cell: NlCellFloor?
    private var ringNodes: [SKNode] = []
    private var hits = 0
    private var breaches = 0
    private var multiballOn = false
    private var lamps: [SKShapeNode] = []
    /// How many times the rings have sped up (after each multiball, capped by `maxSpeed`).
    private var speedLevel = 0
    static let maxSpeed: CGFloat = 2.5
    /// A breach's second ball waits for the next frame (not inside the physics contact).
    private var pendingExtraBall = false
    /// The outer firewall: up after the first breach's multiball (`outerPending` until no ball is on its line).
    private var outerOn = false
    private var outerPending = false
    private var ballOnOuterLine = false
    /// T8 M6 v1 (review): a ball resting inside the rings for `stuckAfter` s makes them turn their gaps to the bottom.
    private var slowInside = false
    private var stuckFor: CGFloat = 0
    private var ejectFor: CGFloat = 0
    static let stuckAfter: CGFloat = 0.8
    static let ejectTime: CGFloat = 1.6
    static let ejectRate: CGFloat = 4

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    let targetEvents = ["CORE": "coreHit"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        let c = Self.center
        // The Core: a target whose body and drawing are the hexagon.
        let hex = CGMutablePath()
        for k in 0..<6 {
            let a = CGFloat.pi / 6 + CGFloat(k) * .pi / 3
            let p = CGPoint(x: c.x + Self.coreRadius * cos(a), y: c.y + Self.coreRadius * sin(a))
            if k == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
        }
        hex.closeSubpath()
        cell.addTarget(name: "CORE", face: (CGPoint(x: c.x - 10, y: c.y - Self.coreRadius), CGPoint(x: c.x + 10, y: c.y - Self.coreRadius)),
                       normal: CGVector(dx: 0, dy: -1))
        if let node = cell.targets.last?.body as? SKShapeNode {
            node.path = hex
            node.fillColor = NlNeon.magenta.withAlphaComponent(0.3)
            let body = SKPhysicsBody(polygonFrom: hex)
            body.isDynamic = false
            body.restitution = 0.5
            body.friction = NlTableLayout.wallFriction
            body.categoryBitMask = NlPhysicsCategory.target
            body.collisionBitMask = NlPhysicsCategory.ball
            node.physicsBody = body
            for case let h as SKShapeNode in node.children { h.path = hex }    // its halos and bloom follow the shape
        }
        // The firewall rings: arcs with one gap, edge chains on a node turned every frame (their bodies turn with it).
        for (ri, ring) in Self.rings.enumerated() {
            let node = SKNode()
            node.position = c
            node.zPosition = -17.5
            let n = ri == 0 ? Self.innerGaps : Self.outerGaps
            let gapLength = ri == 0 ? Self.innerGap : Self.outerGap
            let half = min((gapLength / 2) / ring.r, .pi / CGFloat(n) - 0.05)        // half a gap, radians
            let arc = CGMutablePath()
            var bodies: [SKPhysicsBody] = []
            for k in 0..<n {                                                // one arc between each pair of gaps
                let a0 = CGFloat(k) * 2 * .pi / CGFloat(n) + half
                let a1 = CGFloat(k + 1) * 2 * .pi / CGFloat(n) - half
                let piece = CGMutablePath()
                piece.addArc(center: .zero, radius: ring.r, startAngle: a0, endAngle: a1, clockwise: false)
                arc.addPath(piece)
                bodies.append(SKPhysicsBody(edgeChainFrom: piece))
            }
            let shape = SKShapeNode(path: arc)
            shape.lineWidth = 3
            shape.lineCap = .round
            shape.strokeColor = cell.neon ? NlNeon.orange : NlTableScene.exitColor
            if cell.neon { NlNeon.core(shape, NlNeon.orange, width: 3); NlNeon.addHalo(to: shape, NlNeon.orange, width: 12, alpha: 0.35) }
            node.addChild(shape)
            let body = bodies.count == 1 ? bodies[0] : SKPhysicsBody(bodies: bodies)
            body.isDynamic = false
            body.affectedByGravity = false
            body.friction = NlTableLayout.wallFriction
            body.restitution = NlTableLayout.wallRestitution
            body.categoryBitMask = NlPhysicsCategory.wall
            body.collisionBitMask = NlPhysicsCategory.ball
            node.physicsBody = body
            node.zRotation = ring.gap * .pi / 180                         // the gap starts at its angle
            cell.addChild(node)
            ringNodes.append(node)
        }
        // Three hit lamps.
        for i in 0..<Self.hitsToBreach {
            let lamp = SKShapeNode(circleOfRadius: 10)
            lamp.position = CGPoint(x: 260 + CGFloat(i) * 40, y: 505)
            lamp.lineWidth = 1.6
            lamp.zPosition = -18
            if cell.neon { lamp.blendMode = .add }
            cell.addChild(lamp)
            lamps.append(lamp)
        }
        newGame()
    }

    func newGame() {
        hits = 0
        breaches = 0
        speedLevel = 0
        multiballOn = false
        pendingExtraBall = false
        stuckFor = 0
        ejectFor = 0
        outerPending = false
        setOuter(on: false)
        for (i, n) in ringNodes.enumerated() { n.zRotation = Self.rings[i].gap * .pi / 180 }
        refreshLamps()
    }

    /// The outer ring up (drawn and solid) or down (hidden, no body contact).
    private func setOuter(on: Bool) {
        guard ringNodes.count > 1 else { return }
        outerOn = on
        ringNodes[1].isHidden = !on
        ringNodes[1].physicsBody?.categoryBitMask = on ? NlPhysicsCategory.wall : 0
        ringNodes[1].physicsBody?.collisionBitMask = on ? NlPhysicsCategory.ball : 0
    }

    func update(_ dt: CGFloat) {
        if pendingExtraBall {
            pendingExtraBall = false
            cell?.extraBall()
        }
        // The new firewall comes up only when no ball is on its line (it would trap or jam it).
        if outerPending, !ballOnOuterLine {
            outerPending = false
            setOuter(on: true)
            cell?.sfx(.lanesComplete)
        }
        ballOnOuterLine = false
        // A ball resting inside the rings: after a moment, turn both gaps to the bottom so it drops out.
        stuckFor = slowInside ? stuckFor + dt : 0
        slowInside = false
        if stuckFor > Self.stuckAfter, ejectFor <= 0 { ejectFor = Self.ejectTime }
        if ejectFor > 0 {
            ejectFor -= dt
            for n in ringNodes {                           // the gap (at the node's angle 0) toward straight down
                var d = (-CGFloat.pi / 2 - n.zRotation).truncatingRemainder(dividingBy: 2 * .pi)
                if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
                n.zRotation += max(-Self.ejectRate * dt, min(Self.ejectRate * dt, d))
            }
        } else {
            let fast = min(pow(Self.speedUp, CGFloat(speedLevel)), Self.maxSpeed)
            for (i, n) in ringNodes.enumerated() { n.zRotation += Self.rings[i].rate * fast * dt }
        }
        // The multiball is over when only one ball is left in play: the Core is ready again.
        if multiballOn, (cell?.ballsInPlay ?? 1) <= 1 {
            multiballOn = false
            hits = 0
            refreshLamps()
            if !outerOn, !outerPending {                   // the first reboot: the second firewall
                outerPending = true
                cell?.showBanner("CORE REBOOTING · NEW FIREWALL")
            } else {
                speedLevel += 1
                cell?.showBanner("CORE REBOOTING · FIREWALLS FASTER")
            }
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, let v = ball.physicsBody?.velocity else { return }
        let c = Self.center
        let d = hypot(ball.position.x - c.x, ball.position.y - c.y)
        if abs(d - Self.rings[1].r) < NlTableLayout.ballRadius + 6 { ballOnOuterLine = true }
        let reach = (outerOn ? Self.rings[1].r : Self.rings[0].r) + 10
        if d < reach, hypot(v.dx, v.dy) < 60 {
            slowInside = true
        }
    }

    func targetHit(_ name: String) -> String {
        guard name == "CORE", let cell else { return name }
        if multiballOn { cell.score(Self.hitPoints); return "CORE HIT" }
        hits += 1
        cell.score(Self.hitPoints)
        refreshLamps()
        guard hits >= Self.hitsToBreach else { return "CORE HIT \(hits)/\(Self.hitsToBreach)" }
        breaches += 1
        multiballOn = true
        cell.score(Self.breachPoints)
        cell.sfx(.superJackpot)
        cell.haptic(1)
        cell.labEvent("coreBreach")
        cell.coreBreached()                                // T8 M7 v3: the 4 × 4 unlock
        pendingExtraBall = true
        if cell.isTilted { return "CORE BREACHED · MULTIBALL" }   // T8 M10 v2: a tilted ball is paid nothing
        return "CORE BREACHED · JACKPOT \(Self.breachPoints.formatted()) · MULTIBALL"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {}
    func ballLeft(by exit: NlExit) {}

    var tagText: String { "core \(hits)/\(Self.hitsToBreach) ×\(breaches) \(outerOn ? "2" : "1")r" }
    var status: String? { nil }

    private func refreshLamps() {
        for (i, lamp) in lamps.enumerated() {
            let lit = i < hits
            let col = cell?.neon == true ? NlNeon.magenta : NlTableScene.exitColor
            lamp.strokeColor = lit ? col : col.withAlphaComponent(0.35)
            lamp.fillColor = lit ? col.withAlphaComponent(0.5) : .clear
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["coreHit"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "rings", y: 630)] }
    /// T8 M6 v2: each trial meets the rings at a random turn (in a game the ball reaches them at any angle; reset to
    /// the start angles, every trial saw nearly the same gaps).
    /// `-shotlab-scenario outer`: both rings up (the Core after its first multiball).
    func shotLabReset() {
        newGame()
        if ShotLab.launchScenario == "outer" { setOuter(on: true) }
        for n in ringNodes { n.zRotation = CGFloat.random(in: 0..<(2 * .pi)) }
    }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "coreHit", text: "Hit the Core through the firewalls"),
         PlayObjective(name: "coreBreach", text: "Breach the Core (3 hits): jackpot and multiball")]
    }
    var playLabShotObjectives: Set<String> { ["coreHit", "coreBreach"] }
    // T8 M6 v9: measured on C3 with the Shot Lab's ball where play balls rest, rings at random angles
    // (build/t8m4v1/sl_core_v8.json, sl_core_v8_outer.json). Inner ring alone, both flippers: 0.45–0.55 s hits about
    // half the time (0.621, the old guess, about 1 in 3). Both rings: best at 0.50–0.55 s, about 1 in 4. 0.52 suits
    // both. No inlane band (unmeasured; guessed bands did badly): a feed is caught and shot from the cradle.
    let leftShots: [(name: String, delay: Double)] = [("coreHit", 0.52)]
    let rightShots: [(name: String, delay: Double)] = [("coreHit", 0.52)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] { ["coreHit"] }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "coreHit", shots: ["coreHit"])] }
    #endif
}
