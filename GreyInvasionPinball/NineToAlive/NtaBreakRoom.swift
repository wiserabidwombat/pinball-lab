// Pinball Lab Table 10 (9 to Alive): the BREAK ROOM, a middle floor (T10 Floors round 2; Aaron 2026-12-22: "let's keep
// going on 9 to Alive for the rest of the floors"). Notion: "water-cooler bumpers charge the vending machine, which
// spits out the stairwell key". A room on Neon Labyrinth's shared cell engine. Geometry: tools/nta_room_break.py
// (checked by nta_floors4_checks.py); the cabinets are the Cubicle farm's, the stairs the Lobby's (NtaStairs).
//
//   WATER COOLERS — three pop bumpers round the stairs' upper end (left flipper ~78–82°, right ~98–102°).
//   VENDING MACHINE — every pop charges it (a meter on the machine in the lower middle). Full: CLUNK, it spits out
//     the stairwell key and the stairs open (they stay open).
//   B · A · R — the filing cabinets, upper left (the RIGHT flipper's shot): the barricade.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaBreakRoom: NlRoom {
    typealias CUB = NtaCubicleLayout

    weak var horde: NtaHorde?

    // MARK: Layout (tools/nta_room_break.py) and tuning (Floors round 2)
    static let coolers: [CGPoint] = [CGPoint(x: 225, y: 745), CGPoint(x: 375, y: 745), CGPoint(x: 300, y: 845)]   // F2 v2: in from 212/388 (cabinet R was 3 ms)
    static let coolerRadius: CGFloat = 26
    /// A pop throws the ball straight out from the cooler's centre (Neon's bumper room: 650).
    static let kickSpeed: CGFloat = 650
    static let cooldown: CGFloat = 0.08
    static let popsForKey = 20
    static let popPoints = 250
    static let keyPoints = 10_000

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var pops = 0
    private var cabinetHit: Set<String> = []
    private var barricades = 0
    private var clock: CGFloat = 0
    private var lastPop: [CGFloat] = [-1, -1, -1]
    private var flash: [CGFloat] = [0, 0, 0]
    private var coolerNodes: [SKShapeNode] = []
    private var meterBars: [SKShapeNode] = []
    private var cabinetLamps: [String: SKShapeNode] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [CUB.cabinetBlock]
    let targetEvents = ["B": "cabinetB", "A": "cabinetA", "R": "cabinetR"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        cell.addWall(points: CUB.cabinetBlock)
        stairs.build(in: cell)
        for t in CUB.cabinetTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        pops = 0
        cabinetHit = []
        barricades = 0
        lastPop = [-1, -1, -1]
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        clock += dt
        let blue = SKColor(red: 0.45, green: 0.8, blue: 1.0, alpha: 1)
        for i in flash.indices {
            flash[i] = max(0, flash[i] - dt)
            coolerNodes[i].fillColor = flash[i] > 0 ? .white : blue.withAlphaComponent(0.55)
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor, ball.parent === cell, let body = ball.physicsBody else { return }
        stairs.checkEntry(ball, lockedBanner: "STAIRWELL LOCKED · THE KEY'S IN THE VENDING MACHINE")
        for (i, c) in Self.coolers.enumerated() {
            let dx = ball.position.x - c.x, dy = ball.position.y - c.y
            let d = hypot(dx, dy)
            guard d < Self.coolerRadius + NlTableLayout.ballRadius + 2, clock - lastPop[i] > Self.cooldown, d > 0.01 else { continue }
            lastPop[i] = clock
            guard !cell.isTilted else { return }      // review: dead coolers while tilted (no kick, no count)
            body.velocity = CGVector(dx: dx / d * Self.kickSpeed, dy: dy / d * Self.kickSpeed)
            flash[i] = 0.1
            cell.sfx(.bumper)
            cell.haptic(0.5)
            cell.labEvent("cooler")
            cell.score(Self.popPoints)
            guard !stairs.isOpen else { return }
            pops += 1
            if pops >= Self.popsForKey {
                stairs.setOpen(true)
                cell.score(Self.keyPoints)
                cell.showBanner("CLUNK! THE STAIRWELL KEY · STAIRS OPEN")
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("stairsOpen")
            }
            refreshLook()
            return
        }
    }

    func targetHit(_ name: String) -> String {
        guard let cell, CUB.cabinetTargets.contains(where: { $0.name == name }) else { return name }
        cabinetHit.insert(name)
        if cabinetHit.count == CUB.cabinetTargets.count {
            cabinetHit = []
            barricades += 1
            cell.score(NtaPoints.barricade)
            cell.sfx(.lanesComplete)
            cell.haptic(0.9)
            cell.labEvent("barricade")
            refreshLook()
            if cell.isTilted { return "BARRICADE!" }
            return horde?.barricade() ?? "BARRICADE!"
        }
        refreshLook()
        return CUB.cabinetTargets.map { cabinetHit.contains($0.name) ? $0.name : "_" }.joined(separator: " · ")
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 F2 v2 BREAK · \(horde?.tagText ?? "no horde") · pops \(pops)/\(Self.popsForKey)\(stairs.isOpen ? " · OPEN" : "") · bar \(barricades)"
    }

    var status: String? {
        stairs.isOpen ? "STAIRS OPEN ▲  ·  GO UP!" : "CHARGE THE VENDING MACHINE  \(pops) / \(Self.popsForKey)"
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        for c in Self.coolers {                   // water coolers: a blue jug on a white base
            let node = SKShapeNode(circleOfRadius: Self.coolerRadius)
            node.position = c
            node.strokeColor = ink
            node.lineWidth = 3
            node.zPosition = 3
            let body = SKPhysicsBody(circleOfRadius: Self.coolerRadius)
            body.isDynamic = false
            body.restitution = 0.2
            body.friction = 0
            body.categoryBitMask = NlPhysicsCategory.wall
            body.collisionBitMask = NlPhysicsCategory.ball
            node.physicsBody = body
            let cap = SKShapeNode(circleOfRadius: Self.coolerRadius * 0.4)
            cap.fillColor = .white
            cap.strokeColor = ink
            cap.lineWidth = 1.5
            node.addChild(cap)
            cell.addChild(node)
            coolerNodes.append(node)
        }
        // The vending machine in the lower middle, with a 10-bar charge meter.
        let machine = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - 40, y: 385, width: 80, height: 58), cornerRadius: 5)
        machine.fillColor = SKColor(red: 0.80, green: 0.18, blue: 0.20, alpha: 1)
        machine.strokeColor = ink
        machine.lineWidth = 2
        machine.zPosition = -18.5
        cell.addChild(machine)
        for i in 0..<10 {
            let bar = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - 33 + CGFloat(i) * 6.8, y: 393, width: 5, height: 22), cornerRadius: 1)
            bar.strokeColor = .clear
            bar.zPosition = -18
            cell.addChild(bar)
            meterBars.append(bar)
        }
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = "SNACKS"
        label.fontSize = 11
        label.fontColor = .white
        label.position = CGPoint(x: NlCellLayout.centerX, y: 425)
        label.zPosition = -18
        cell.addChild(label)
        for t in CUB.cabinetTargets {
            let lamp = SKShapeNode(circleOfRadius: 7)
            lamp.position = CGPoint(x: t.center.x + t.normal.dx * 26, y: t.center.y + t.normal.dy * 26)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            cabinetLamps[t.name] = lamp
        }
    }

    private func refreshLook() {
        let lit = stairs.isOpen ? meterBars.count : pops * meterBars.count / Self.popsForKey
        let yellow = SKColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 1)
        for (i, bar) in meterBars.enumerated() { bar.fillColor = i < lit ? yellow : SKColor(white: 0.1, alpha: 1) }
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in cabinetLamps {
            let on = cabinetHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["cooler", "cabinetB", "cabinetA", "cabinetR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "coolers", y: 735), ShotLab.Probe(name: "upper", y: 800)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "cooler", text: "Pop a water cooler"),
         PlayObjective(name: "stairsOpen", text: "20 pops: the vending machine spits out the key"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "cabinetB", text: "Hit B"),
         PlayObjective(name: "cabinetA", text: "Hit A"),
         PlayObjective(name: "cabinetR", text: "Hit R"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade")]
    }

    var playLabShotObjectives: Set<String> { ["cooler", "stairsOpen", "stairs", "exitTop", "cabinetB", "cabinetA", "cabinetR", "barricade"] }

    // This floor's Shot Lab (`-ntaOrder break -nlShotCell 1`, coolers at 212/388): shotlab-alive-2026-12-22T00-47-47Z.
    // Coolers 0.279–0.371 both flippers (~95 ms), stairs 0.518–0.624; right cabinets R 0.669–0.672 (3 ms: the coolers
    // moved in to free it), A 0.676–0.699, B 0.705–0.716.
    let leftShots: [(name: String, delay: Double)] = [("cooler", 0.325), ("stairs", 0.571)]
    let rightShots: [(name: String, delay: Double)] = [("cooler", 0.325), ("stairs", 0.571), ("cabinetR", 0.671), ("cabinetA", 0.688), ("cabinetB", 0.710)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] { stairs.isOpen ? ["stairs"] : ["cooler"] }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["cabinetB", "cabinetA", "cabinetR", "cooler", "stairs"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [stairs.isOpen ? PlayGoal(name: "goUpstairs", shots: ["stairs"]) : PlayGoal(name: "chargeVending", shots: ["cooler"])]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaBreakRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        guard name.hasPrefix("pops="), let n = Int(name.dropFirst(5)) else { return false }
        pops = n
        refreshLook()
        return true
    }
    func rulesValue(_ key: String) -> Int? { key == "pops" ? pops : nil }
    func rulesFlags() -> Set<String> { stairs.isOpen ? ["stairsOpen"] : [] }
    /// "cooler1"-"cooler3": from below a water cooler, straight up at it.
    func rulesCannon(_ name: String) -> (CGPoint, CGVector)? {
        guard name.hasPrefix("cooler"), let i = Int(name.dropFirst(6)), Self.coolers.indices.contains(i - 1) else { return nil }
        let c = Self.coolers[i - 1]
        return (CGPoint(x: c.x, y: c.y - Self.coolerRadius - 45), CGVector(dx: 0, dy: 700))
    }
}
#endif
