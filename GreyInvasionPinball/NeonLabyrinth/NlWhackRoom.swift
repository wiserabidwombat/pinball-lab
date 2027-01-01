// Pinball Lab Table 08 (Neon Labyrinth): the WHACK-A-MOLE room (T8 M8 v5, a Corridor; Aaron's room idea in Notion:
// "pop-up targets on an otherwise empty table. Hit enough of them before a timer runs out, or the ball drains (drops a
// cell)"; 2026-12-19: "Let's do a few more levels so I can test them all together."). Five pop-up LIGHT PILLARS in the
// upper table; one is up at a time and moves on after 4 s. The 60 s clock starts at the first hit. Five hits before it
// runs out = SECTOR CLEAR: the UPLINK at the hub opens and carries a ball out the way on (the Vault's rule). Time out =
// PURGE: the system takes the ball down the drain (a drop to the cell below; a lost ball on the bottom row).
import SpriteKit
import CoreGraphics

@MainActor
final class NlWhackRoom: NlRoom {
    typealias Y = NlSwitchyardLayout

    /// The pillars' faces (centre x, y), looking down the table; each has a peaked wall box behind it (no resting).
    static let pillars: [CGPoint] = [CGPoint(x: 180, y: 690), CGPoint(x: 300, y: 690), CGPoint(x: 420, y: 690),
                                     CGPoint(x: 240, y: 800), CGPoint(x: 360, y: 800)]
    static let half: CGFloat = 20
    static let depth: CGFloat = 18
    static let upTime: CGFloat = 4.0             // T8 M9 v2: was 3 s, 45 s, 6 hits (the Play Lab's experts purged every ball)
    static let gap: CGFloat = 0.3
    static let timeLimit: CGFloat = 60
    static let hitsToClear = 5
    static let hitPoints = 2_500
    static let clearPoints = 10_000
    static let uplink = NlSwitchyardLayout.hubCenter
    static let uplinkCatch: CGFloat = 28
    static let railRideSpeed: CGFloat = 700

    private enum Tag {
        static let lifted = 1
        static let purged = 2
        static let exitBase = 10
    }

    private weak var cell: NlCellFloor?
    private var nodes: [SKNode] = []
    private var boxes: [SKNode] = []
    private var labels: [SKNode] = []
    private var up: Int?
    private var upLeft: CGFloat = 0
    private var gapLeft: CGFloat = 0
    private var hits = 0
    private var cleared: Bool { hits >= Self.hitsToClear }
    /// Seconds left on the clock once it's running (nil until the first hit).
    private var clockLeft: CGFloat?
    private var purgeNext = false
    private var seenAgo: CGFloat = 99
    private var lamps: [SKShapeNode] = []
    private var saucer: SKShapeNode?
    private var timerLabel: SKLabelNode?
    private var railNodes: [NlExit: [SKShapeNode]] = [:]
    private var carrying = false
    private var way: NlExit?
    private var lastPick = -1
    /// The last floor ball's place, so a pillar never rises under it.
    private var lastBallAt: CGPoint?

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    var targetEvents: [String: String] {
        Dictionary(uniqueKeysWithValues: Self.pillars.indices.map { ("\($0 + 1)", "mole\($0 + 1)") })
    }

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for (i, c) in Self.pillars.enumerated() {
            cell.addTarget(name: "\(i + 1)", face: (CGPoint(x: c.x - Self.half + 2, y: c.y), CGPoint(x: c.x + Self.half - 2, y: c.y)),
                           normal: CGVector(dx: 0, dy: -1))
            if let label = cell.children.last as? SKLabelNode, label.text == "\(i + 1)" { labels.append(label) }
            guard let node = cell.targets.last?.body else { continue }
            let roof = [CGPoint(x: c.x - Self.half, y: c.y + 1), CGPoint(x: c.x - Self.half, y: c.y + 6),
                        CGPoint(x: c.x, y: c.y + Self.depth), CGPoint(x: c.x + Self.half, y: c.y + 6),
                        CGPoint(x: c.x + Self.half, y: c.y + 1)]
            let outline = CGMutablePath()
            outline.addLines(between: [CGPoint(x: c.x - Self.half, y: c.y)] + roof + [CGPoint(x: c.x + Self.half, y: c.y)])
            outline.closeSubpath()
            let box = SKShapeNode(path: outline)
            box.fillColor = (cell.neon ? NlNeon.white : NlTableScene.targetColor).withAlphaComponent(0.15)
            box.strokeColor = cell.neon ? NlNeon.white : NlTableScene.targetColor
            box.lineWidth = 2
            if cell.neon { box.blendMode = .add }
            box.zPosition = 0.1
            let back = CGMutablePath()
            back.addLines(between: roof)
            let body = SKPhysicsBody(edgeChainFrom: back)
            body.restitution = NlTableLayout.wallRestitution
            body.friction = NlTableLayout.wallFriction
            body.categoryBitMask = NlPhysicsCategory.wall
            body.collisionBitMask = NlPhysicsCategory.ball
            box.physicsBody = body
            node.addChild(box)
            nodes.append(node)
            boxes.append(box)
            // The pillar's hole in the floor (always shown).
            let hole = SKShapeNode(rect: CGRect(x: c.x - Self.half, y: c.y, width: 2 * Self.half, height: Self.depth), cornerRadius: 3)
            hole.lineWidth = 1
            hole.zPosition = -18
            if cell.neon { NlNeon.core(hole, NlNeon.cyan, width: 1, alpha: 0.25) } else { hole.strokeColor = NlTableScene.wireColor.withAlphaComponent(0.4) }
            cell.addChild(hole)
        }
        let s = SKShapeNode(circleOfRadius: 20)
        s.position = Self.uplink
        s.lineWidth = 2.5
        s.zPosition = -18
        cell.addChild(s)
        if cell.neon { NlNeon.core(s, NlNeon.orange, width: 2.5); NlNeon.addHalo(to: s, NlNeon.orange, width: 12, alpha: 0.3) }
        saucer = s
        let t = SKLabelNode(text: "")
        t.fontName = "Menlo-Bold"
        t.fontSize = 18
        t.verticalAlignmentMode = .center
        t.position = CGPoint(x: 300, y: 600)
        t.zPosition = -17.9
        cell.addChild(t)
        timerLabel = t
        for i in 0..<Self.hitsToClear {
            let lamp = SKShapeNode(circleOfRadius: 8)
            lamp.position = CGPoint(x: 300 - 2.5 * 24 + CGFloat(i) * 24, y: 505)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            if cell.neon { lamp.blendMode = .add }
            cell.addChild(lamp)
            lamps.append(lamp)
        }
        for (exit, rail) in [(NlExit.left, Y.railW), (.top, Y.railN), (.right, Y.railE)] where !cell.walled.contains(exit) {
            let ns = cell.addRails([Self.uplink] + rail, halfWidth: Y.railHalfWidth, z: 14, bakeHalo: false)
            if cell.neon { ns.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.15) } }
            railNodes[exit] = ns
        }
        newGame()
    }

    func newGame() {
        #if DEBUG
        shotLabAllUp = false                               // shotLabReset sets it again after this
        #endif
        carrying = false
        resetRoom()
    }

    func update(_ dt: CGFloat) {
        seenAgo += dt
        #if DEBUG
        if shotLabAllUp { return }                         // Shot Lab: every pillar stays up, nothing cycles
        #endif
        // The ball drained out (no ballLeft): the room resets behind it instead of resuming a half-run clock.
        if seenAgo >= 0.5, seenAgo - dt < 0.5, !cleared, hits > 0 || purgeNext || up != nil { resetRoom() }
        guard !cleared, seenAgo < 0.5 else { return }      // only while a ball is in this cell
        if let left = clockLeft {
            let now = max(0, left - dt)
            clockLeft = now
            timerLabel?.text = String(format: "%02d", Int(now.rounded(.up)))
            if now == 0, !purgeNext {
                purgeNext = true
                cell?.showBanner("TIME OUT · PURGE")
                cell?.labEvent("purge")
            }
        }
        if let i = up {
            upLeft -= dt
            if upLeft <= 0 { setUp(i, false); up = nil; gapLeft = Self.gap }
        } else {
            gapLeft -= dt
            if gapLeft <= 0 { popNext() }
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell else { return }
        seenAgo = 0
        if ball.isOnFloor { lastBallAt = ball.position }
        if carrying, ball.isOnFloor, hypot(ball.position.x - Self.uplink.x, ball.position.y - Self.uplink.y) > Self.uplinkCatch + 20 {
            carrying = false
        }
        guard ball.isOnFloor else { return }
        if purgeNext {                                     // down the drain: the cell below (or a lost ball)
            purgeNext = false
            resetRoom()
            cell.ride(ball, path: [ball.position, CGPoint(x: 300, y: 110), CGPoint(x: 300, y: 25)], speed: 900,
                      height: NlTableLayout.rampTopHeight, heightEnd: 0, release: CGVector(dx: 0, dy: -300))
            cell.sfx(.drain)
            return
        }
        guard cleared, !carrying,
              hypot(ball.position.x - Self.uplink.x, ball.position.y - Self.uplink.y) < Self.uplinkCatch else { return }
        carrying = true
        cell.ride(ball, path: [ball.position, Self.uplink], speed: 300, height: 0, heightEnd: NlTableLayout.rampTopHeight,
                  release: .zero, end: .room(Tag.lifted), hold: 0.4)
        cell.sfx(.scoopIn)
        cell.labEvent("uplink")
    }

    func targetHit(_ name: String) -> String {
        #if DEBUG
        if shotLabAllUp { return "" }                      // Shot Lab: the hit is the trial's event; the pillar stays up
        #endif
        guard let i = Int(name).map({ $0 - 1 }), i == up, !cleared else { return "" }
        setUp(i, false)
        up = nil
        gapLeft = Self.gap
        hits += 1
        if clockLeft == nil { clockLeft = Self.timeLimit }
        if !(cell?.isTilted ?? false) { cell?.score(Self.hitPoints) }
        refresh()
        if cleared {
            way = wayOn
            clockLeft = nil
            timerLabel?.text = ""
            cell?.score(Self.clearPoints)
            cell?.labEvent("sectorClear")
            cell?.sfx(.lanesComplete)
            return "SECTOR CLEAR · UPLINK OPEN"
        }
        return "WHACK \(hits)/\(Self.hitsToClear)"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        switch tag {
        case Tag.lifted:
            guard let exit = way ?? wayOn else {
                ball.setLayer(.floor)
                ball.rampHeight = 0
                ball.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
                ball.previousPosition = ball.position
                return
            }
            let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
            cell.ride(ball, path: [Self.uplink] + rail, speed: Self.railRideSpeed, height: NlTableLayout.rampTopHeight,
                      release: .zero, end: .room(Tag.exitBase + exit.rawValue))
            cell.sfx(.launch)
        case Tag.exitBase...(Tag.exitBase + 2):
            if let exit = NlExit(rawValue: tag - Tag.exitBase) { cell.leave(ball, by: exit) }
        default:
            break
        }
    }

    func ballLeft(by exit: NlExit) {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NlPoints.exit) }
        cell.showBanner("EXIT \(exit.glyph) · \(NlPoints.exit)")
        cell.sfx(.jackpot)
        cell.haptic(1)
        carrying = false
        resetRoom()
    }

    var tagText: String { "whack \(hits)/\(Self.hitsToClear)\(clockLeft.map { " \(Int($0))s" } ?? "")" }
    var status: String? { cleared ? "SECTOR CLEAR · INTO THE UPLINK" : clockLeft.map { "WHACK \(hits)/\(Self.hitsToClear) · \(Int($0.rounded(.up)))s" } }

    // MARK: The pillars

    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func popNext() {
        guard !cleared else { return }
        let free = Self.pillars.indices.filter { k in
            k != lastPick && (lastBallAt.map { hypot($0.x - Self.pillars[k].x, $0.y - Self.pillars[k].y - Self.depth / 2) > 45 } ?? true)
        }
        guard let i = free.randomElement(using: &labRandom) else { gapLeft = 0.2; return }   // the ball is on them: try again shortly
        lastPick = i
        up = i
        upLeft = Self.upTime
        setUp(i, true)
        cell?.sfx(.upKick)
    }

    /// A pillar up (solid, drawn) or down (no bodies, hidden).
    private func setUp(_ i: Int, _ on: Bool) {
        guard nodes.indices.contains(i) else { return }
        nodes[i].isHidden = !on
        if labels.indices.contains(i) { labels[i].isHidden = !on }
        nodes[i].physicsBody?.categoryBitMask = on ? NlPhysicsCategory.target : 0
        nodes[i].physicsBody?.collisionBitMask = on ? NlPhysicsCategory.ball : 0
        boxes[i].physicsBody?.categoryBitMask = on ? NlPhysicsCategory.wall : 0
        boxes[i].physicsBody?.collisionBitMask = on ? NlPhysicsCategory.ball : 0
    }

    private func resetRoom() {
        hits = 0
        way = nil
        clockLeft = nil
        purgeNext = false
        up = nil
        gapLeft = 0.5
        for i in nodes.indices { setUp(i, false) }
        timerLabel?.text = ""
        refresh()
    }

    private func refresh() {
        guard let cell else { return }
        for (i, lamp) in lamps.enumerated() {
            let on = i < hits
            let col = cleared ? NlNeon.magenta : NlNeon.white
            lamp.strokeColor = on ? col : NlNeon.cyan.withAlphaComponent(0.35)
            lamp.fillColor = on ? col.withAlphaComponent(0.5) : .clear
        }
        if let s = saucer, cell.neon { NlNeon.setColor(s, cleared ? NlNeon.magenta : NlNeon.orange) }
        timerLabel?.fontColor = NlNeon.orange
        let w = cleared ? (way ?? wayOn) : nil
        for (exit, ns) in railNodes {
            let on = exit == w
            for n in ns where cell.neon { NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.15) }
        }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == w) }
    }

    // MARK: Labs

    #if DEBUG
    var rulesUp: Int? { up }
    var shotLabMajorEvents: Set<String> { Set(Self.pillars.indices.map { "mole\($0 + 1)" } + ["uplink"]) }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "pillars", y: 690)] }
    /// T8 M9: the Shot Lab measures every pillar, so all five stand up and stay up (in play one is up at a time, at
    /// random, which left the lab's cradle sweep hitting none).
    private var shotLabAllUp = false
    func shotLabReset() {
        newGame()
        shotLabAllUp = true
        for i in nodes.indices { setUp(i, true) }
    }
    var playLabObjectives: [PlayObjective] {
        Self.pillars.indices.map { PlayObjective(name: "mole\($0 + 1)", text: "Whack pillar \($0 + 1)") } +
            [PlayObjective(name: "sectorClear", text: "Five whacks in time (SECTOR CLEAR)"),
             PlayObjective(name: "uplink", text: "Into the open uplink"),
             PlayObjective(name: "purge", text: "Timed out (PURGE)")]
    }
    var playLabShotObjectives: Set<String> { Set(Self.pillars.indices.map { "mole\($0 + 1)" } + ["sectorClear", "uplink"]) }
    // T8 M9 Shot Lab (all pillars up, cradle, 120 Hz, 2026-12-24): near outer ~10 ms, near back ~70 ms, centre ~190 ms,
    // far back / far outer ~20 ms. The uplink (pillars down) is the centre line.
    let leftShots: [(name: String, delay: Double)] =
        [("mole1", 0.290), ("mole4", 0.338), ("mole2", 0.529), ("uplink", 0.529), ("mole5", 0.638), ("mole3", 0.661)]
    let rightShots: [(name: String, delay: Double)] =
        [("mole3", 0.292), ("mole5", 0.335), ("mole2", 0.528), ("uplink", 0.528), ("mole4", 0.637), ("mole1", 0.665)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] {
        cleared ? ["uplink"] : up.map { ["mole\($0 + 1)"] } ?? ["mole2"]
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "whack", shots: robotWanted(saveNeeds: saveNeeds))] }
    #endif
}
