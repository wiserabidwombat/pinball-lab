// Pinball Lab Table 08 (Neon Labyrinth): the BUMPER CLUSTER room (T8 M8 v5, a Corridor; from the Notion room list:
// "charge up a pop-bumper cluster"; Aaron 2026-12-19: "Let's do a few more levels so I can test them all together.").
// Three pop bumpers in the upper table. Every pop charges the cluster; at 25 pops it OVERLOADS and lights the way on
// (the Vault's rule), and the next pop throws the ball out along that exit's rail. The charge resets when the ball leaves.
import SpriteKit
import CoreGraphics

@MainActor
final class NlBumperRoom: NlRoom {
    typealias Y = NlSwitchyardLayout

    static let bumpers: [CGPoint] = [CGPoint(x: 235, y: 770), CGPoint(x: 365, y: 770), CGPoint(x: 300, y: 870)]
    static let radius: CGFloat = 26
    /// A pop throws the ball straight out from the bumper's centre at this speed (Grey Invasion's bumpers: ~650).
    static let kickSpeed: CGFloat = 650
    static let cooldown: CGFloat = 0.08
    static let popsToOverload = 25
    static let popPoints = 250
    static let overloadPoints = 10_000
    static let railRideSpeed: CGFloat = 700

    private enum Tag { static let exitBase = 10 }

    private weak var cell: NlCellFloor?
    private var pops = 0
    private var overloaded: Bool { pops >= Self.popsToOverload }
    private var way: NlExit?
    private var lastPop: [CGFloat] = [-1, -1, -1]
    private var clock: CGFloat = 0
    private var caps: [SKShapeNode] = []
    private var flash: [CGFloat] = [0, 0, 0]
    private var meter: [SKShapeNode] = []
    private var railNodes: [NlExit: [SKShapeNode]] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    let targetEvents: [String: String] = [:]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for p in Self.bumpers {
            let node = SKShapeNode(circleOfRadius: Self.radius)
            node.position = p
            node.lineWidth = 3
            node.zPosition = -10
            let body = SKPhysicsBody(circleOfRadius: Self.radius)
            body.isDynamic = false
            body.restitution = 0.2
            body.friction = 0
            body.categoryBitMask = NlPhysicsCategory.wall
            body.collisionBitMask = NlPhysicsCategory.ball
            node.physicsBody = body
            if cell.neon {
                node.blendMode = .add
                node.fillColor = NlNeon.cyan.withAlphaComponent(0.12)
                NlNeon.core(node, NlNeon.cyan, width: 3)
                NlNeon.addHalo(to: node, NlNeon.cyan, width: 14, alpha: 0.35)
            } else {
                node.strokeColor = NlTableScene.targetColor
            }
            let inner = SKShapeNode(circleOfRadius: Self.radius * 0.45)
            inner.lineWidth = 1.5
            if cell.neon { NlNeon.core(inner, NlNeon.white, width: 1.5, alpha: 0.7) } else { inner.strokeColor = .white }
            node.addChild(inner)
            cell.addChild(node)
            caps.append(node)
        }
        // The charge meter: 10 bars across the open lower table.
        for i in 0..<10 {
            let bar = SKShapeNode(rectOf: CGSize(width: 14, height: 6), cornerRadius: 2)
            bar.position = CGPoint(x: 300 - 4.5 * 18 + CGFloat(i) * 18, y: 505)
            bar.lineWidth = 1.5
            bar.zPosition = -18
            if cell.neon { bar.blendMode = .add }
            cell.addChild(bar)
            meter.append(bar)
        }
        let label = SKLabelNode(text: "BUMPER CLUSTER")
        label.fontName = "Menlo-Bold"
        label.fontSize = 11
        label.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.7)
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 300, y: 690)
        label.zPosition = -17.9
        cell.addChild(label)
        for (exit, rail) in [(NlExit.left, Y.railW), (.top, Y.railN), (.right, Y.railE)] where !cell.walled.contains(exit) {
            let nodes = cell.addRails([Y.hubCenter] + rail, halfWidth: Y.railHalfWidth, z: 14, bakeHalo: false)
            if cell.neon { nodes.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.15) } }
            railNodes[exit] = nodes
        }
        newGame()
    }

    func newGame() {
        pops = 0
        way = nil
        refresh()
    }

    func update(_ dt: CGFloat) {
        clock += dt
        for i in flash.indices where flash[i] > 0 {
            flash[i] = max(0, flash[i] - dt)
            if let cell, cell.neon {
                NlNeon.setColor(caps[i], flash[i] > 0 ? NlNeon.white : (overloaded ? NlNeon.magenta : NlNeon.cyan))
            }
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor, let body = ball.physicsBody else { return }
        for (i, c) in Self.bumpers.enumerated() {
            let dx = ball.position.x - c.x, dy = ball.position.y - c.y
            let d = hypot(dx, dy)
            guard clock - lastPop[i] > Self.cooldown, d > 0.01 else { continue }
            // T8 M9 (Shot Lab): a fast ball bounces off the bumper and is past the touch distance by the next frame (3 pops
            // in 314 cradle shots). So a pop is also a ball near the bumper whose velocity just turned from towards its
            // centre to away from it with a real kick (a near miss changes velocity only by gravity).
            let touch = Self.radius + NlCellLayout.ballRadius + 2
            var hit = d < touch
            if !hit, d < touch + min(hypot(body.velocity.dx, body.velocity.dy) / 60, 20) + 4 {
                let pv = ball.previousVelocity, v = body.velocity
                let pdx = ball.previousPosition.x - c.x, pdy = ball.previousPosition.y - c.y
                // (review) only a bounce whose last step came close to THIS bumper (not a neighbour or a wall)
                let sx = ball.position.x - ball.previousPosition.x, sy = ball.position.y - ball.previousPosition.y
                let l2 = sx * sx + sy * sy
                let t = l2 > 0 ? max(0, min(1, -(pdx * sx + pdy * sy) / l2)) : 0
                guard hypot(pdx + sx * t, pdy + sy * t) < touch + 6 else { continue }
                let wasIn = pv.dx * pdx + pv.dy * pdy < 0, nowOut = v.dx * dx + v.dy * dy > 0
                hit = wasIn && nowOut && hypot(v.dx - pv.dx, v.dy - pv.dy) > 250
            }
            guard hit else { continue }
            lastPop[i] = clock
            if overloaded, let exit = way ?? wayOn {        // overloaded: this pop throws the ball out the way on
                let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
                cell.ride(ball, path: [ball.position, Y.hubCenter] + rail, speed: Self.railRideSpeed,
                          height: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.exitBase + exit.rawValue))
                cell.sfx(.launch)
                cell.showBanner("OVERLOAD · EXIT \(exit.glyph)")
                return
            }
            body.velocity = CGVector(dx: dx / d * Self.kickSpeed, dy: dy / d * Self.kickSpeed)
            flash[i] = 0.1
            cell.sfx(.bumper)
            cell.haptic(0.5)
            cell.labEvent("bumper")
            guard !cell.isTilted else { return }
            cell.score(Self.popPoints)
            pops += 1
            if pops == Self.popsToOverload {
                way = wayOn
                cell.score(Self.overloadPoints)
                cell.showBanner("CLUSTER OVERLOAD · NEXT POP FIRES")
                cell.sfx(.lanesComplete)
                cell.labEvent("overload")
            }
            refresh()
            return
        }
    }

    func targetHit(_ name: String) -> String { name }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, let exit = NlExit(rawValue: tag - Tag.exitBase) else { return }
        cell.leave(ball, by: exit)
    }

    func ballLeft(by exit: NlExit) {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NlPoints.exit) }
        cell.showBanner("EXIT \(exit.glyph) · \(NlPoints.exit)")
        cell.sfx(.jackpot)
        cell.haptic(1)
        newGame()                                          // the cluster discharges behind the ball
    }

    var tagText: String { "pops \(pops)/\(Self.popsToOverload)" }
    var status: String? { overloaded ? "CLUSTER OVERLOAD · HIT A BUMPER" : pops > 0 ? "CHARGE \(min(pops, Self.popsToOverload))/\(Self.popsToOverload)" : nil }

    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func refresh() {
        guard let cell else { return }
        let lit = min(pops, Self.popsToOverload) * meter.count / Self.popsToOverload
        for (i, bar) in meter.enumerated() {
            let on = i < lit
            let col = overloaded ? NlNeon.magenta : NlNeon.cyan
            bar.strokeColor = on ? col : col.withAlphaComponent(0.3)
            bar.fillColor = on ? col.withAlphaComponent(0.5) : .clear
        }
        if cell.neon { caps.forEach { NlNeon.setColor($0, overloaded ? NlNeon.magenta : NlNeon.cyan) } }
        let w = overloaded ? (way ?? wayOn) : nil
        for (exit, nodes) in railNodes {
            let on = exit == w
            for n in nodes {
                if cell.neon { NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.15) }
            }
        }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == w) }
    }

    // MARK: Labs

    #if DEBUG
    func debugPose() { pops = 15; refresh() }                           // T8 M9: the meter part charged
    var shotLabMajorEvents: Set<String> { ["bumper"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "cluster", y: 740)] }
    /// T8 M9: the Shot Lab doesn't run the rooms' update(), so the pop cooldown's clock stands still: without this reset
    /// only the run's first pop counted (2–3 bumper hits in 314 cradle shots).
    func shotLabReset() {
        newGame()
        lastPop = [-1, -1, -1]
        clock = 0
    }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "bumper", text: "Pop a bumper"),
         PlayObjective(name: "overload", text: "Cluster overload (25 pops)"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["bumper", "overload"] }
    // T8 M8 v5: NOT MEASURED. The cluster sits on the centre line, like the Vault's uplink (M6 v7).
    // T8 M9 Shot Lab (cradle, 120 Hz, 2026-12-24): either flipper pops a bumper anywhere in 0.27–0.66 s.
    let leftShots: [(name: String, delay: Double)] = [("bumper", 0.466)]
    let rightShots: [(name: String, delay: Double)] = [("bumper", 0.467)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] { ["bumper"] }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "overload", shots: ["bumper"])] }
    #endif
}
