// Pinball Lab Table 10 (9 to Alive): the CAFETERIA, a middle floor (T10 Floors round 3). Notion: "food fight; hit trays to
// fling food at zombies and clear the serving line". A room on Neon Labyrinth's shared cell engine. Geometry: the
// Conference room's table spot across the stairs' mouth (NtaConferenceLayout.meetingRect) as the serving counter, the
// Lobby's desk (upper right, the LEFT flipper's) as the trays, the Cubicle farm's cabinets (upper left, the RIGHT
// flipper's) as B · A · R, and the Lobby's stairs (NtaStairs).
//
//   THE SERVING LINE — three lunch zombies queue at a counter that fills the stairs' mouth (solid while anyone's in
//     line). A shot in: "NO CUTTING!"
//   FOOD FIGHT — each tray hit flings food: the zombie at the front of the line runs off. While any are still in line,
//     one more shuffles back every 12 s. The line cleared: the counter's gone and the stairs open (for good).
//   B · A · R — the filing cabinets: the barricade.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaCafeteriaRoom: NlRoom {
    typealias LOB = NtaLobbyLayout
    typealias CUB = NtaCubicleLayout
    typealias CON = NtaConferenceLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 3)
    static let lineLength = 3
    static let backEvery: CGFloat = 12
    static let splatPoints = 2000
    static let clearPoints = 10_000
    static let returnClearance: CGFloat = 12
    static let trays: Set<String> = ["B", "A", "R"]          // the desk's targets (named as the Lobby's)
    static let cabinetNames: [String: String] = ["CB": "B", "CA": "A", "CR": "R"]

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var inLine = lineLength
    private var backIn: CGFloat = 0
    private var splats = 0
    private var cabinetHit: Set<String> = []
    private var barricades = 0
    private var noCuttingCooldown: CGFloat = 0
    private var counterNode: SKShapeNode?
    private var zombieNodes: [SKShapeNode] = []
    private var cabinetLamps: [String: SKShapeNode] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [LOB.deskBlock, CUB.cabinetBlock]
    let targetEvents = ["B": "trayB", "A": "trayA", "R": "trayR", "CB": "cabinetB", "CA": "cabinetA", "CR": "cabinetR"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [LOB.deskBlock, CUB.cabinetBlock] { cell.addWall(points: pts) }
        stairs.build(in: cell)
        for t in LOB.deskTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        for t in CUB.cabinetTargets { cell.addTarget(name: "C" + t.name, face: t.face, normal: t.normal) }
        for case let label as SKLabelNode in cell.children {      // the trays and cabinets show their letters
            if let text = label.text, let letter = Self.cabinetNames[text] { label.text = letter }
            else if let text = label.text, Self.trays.contains(text) { label.text = "🍝" }
        }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        inLine = Self.lineLength
        backIn = Self.backEvery
        splats = 0
        cabinetHit = []
        barricades = 0
        noCuttingCooldown = 0
        stairs.setOpen(false)
        refreshLine()
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        noCuttingCooldown = max(0, noCuttingCooldown - dt)
        guard let cell, !stairs.isOpen, inLine < Self.lineLength,
              cell.children.contains(where: { $0 is NlBall }) else { return }
        backIn = max(0, backIn - dt)
        guard backIn == 0 else { return }
        let r = NlTableLayout.ballRadius + Self.returnClearance
        let zone = CON.meetingRect.insetBy(dx: -r, dy: -r)
        for case let ball as NlBall in cell.children where zone.contains(ball.position) { return }
        inLine += 1
        backIn = Self.backEvery
        cell.showBanner("ANOTHER ONE IN LINE FOR SECONDS!")
        cell.labEvent("lineBack")
        refreshLine()
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor, ball.parent === cell else { return }
        if inLine > 0 {
            let p = ball.position, rect = CON.meetingRect
            if noCuttingCooldown == 0, p.x > rect.minX - 4, p.x < rect.maxX + 4,
               p.y > rect.minY - NlTableLayout.ballRadius - 6, p.y < rect.minY {
                noCuttingCooldown = 1.2
                cell.showBanner("NO CUTTING! \(inLine) IN LINE")
                cell.sfx(.standup)
                cell.labEvent("stairs")
            }
            return
        }
        stairs.checkEntry(ball, lockedBanner: "STAIRS BLOCKED")
    }

    func targetHit(_ name: String) -> String {
        guard let cell else { return name }
        if Self.trays.contains(name) {
            guard !cell.isTilted else { return "TRAY" }
            guard inLine > 0 else { cell.score(Self.splatPoints / 4); return "SPLAT!" }
            inLine -= 1
            splats += 1
            backIn = Self.backEvery
            cell.score(Self.splatPoints)
            cell.labEvent("splat")
            fling()
            if inLine == 0 {
                stairs.setOpen(true)
                cell.score(Self.clearPoints)
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("stairsOpen")
                refreshLine()
                return "FOOD FIGHT! LINE CLEARED · STAIRS OPEN"
            }
            cell.sfx(.standup)
            refreshLine()
            return "SPLAT! \(inLine) LEFT IN LINE"
        }
        guard let letter = Self.cabinetNames[name] else { return name }
        cabinetHit.insert(letter)
        if cabinetHit.count == 3 {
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
        return ["B", "A", "R"].map { cabinetHit.contains($0) ? $0 : "_" }.joined(separator: " · ")
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 F3 v1 CAFE · \(horde?.tagText ?? "no horde") · line \(inLine)\(stairs.isOpen ? " · OPEN" : " · back \(Int(backIn.rounded(.up)))s") · splats \(splats) · bar \(barricades)"
    }

    var status: String? {
        stairs.isOpen ? "STAIRS OPEN ▲  ·  GO UP!" : "FOOD FIGHT! HIT THE TRAYS  ·  \(inLine) IN LINE"
    }

    // MARK: The line

    private func refreshLine() {
        let solid = inLine > 0
        counterNode?.physicsBody?.categoryBitMask = solid ? NlPhysicsCategory.wall : 0
        counterNode?.physicsBody?.collisionBitMask = solid ? NlPhysicsCategory.ball : 0
        counterNode?.alpha = solid ? 1 : 0
        // Review: the front (index 0, where the food lands) goes first; the rest shuffle down.
        for (k, z) in zombieNodes.enumerated() { z.isHidden = k >= inLine }
        zombieNodes.prefix(inLine).enumerated().forEach { k, z in
            z.position = CGPoint(x: CON.meetingRect.midX + (k % 2 == 0 ? -8 : 8), y: CON.meetingRect.minY + 12 + CGFloat(k) * 17)
        }
    }

    /// A splat of food flies from the trays to the front of the line.
    private func fling() {
        guard let cell, let tray = LOB.deskTargets.first else { return }
        let food = SKShapeNode(circleOfRadius: 7)
        food.fillColor = SKColor(red: 0.95, green: 0.55, blue: 0.15, alpha: 1)
        food.strokeColor = .clear
        food.position = tray.center
        food.zPosition = 20
        cell.addChild(food)
        let front = CGPoint(x: CON.meetingRect.midX, y: CON.meetingRect.minY + 14)
        food.run(.sequence([.move(to: front, duration: 0.35), .scale(to: 2.5, duration: 0.1), .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        let r = CON.meetingRect.offsetBy(dx: -CON.meetingRect.midX, dy: -CON.meetingRect.midY)
        let counter = SKShapeNode(rect: r.insetBy(dx: 3, dy: 3), cornerRadius: 4)
        counter.fillColor = SKColor(white: 0.78, alpha: 1)
        counter.strokeColor = ink
        counter.lineWidth = 2
        counter.zPosition = 2
        counter.position = CGPoint(x: CON.meetingRect.midX, y: CON.meetingRect.midY)
        let body = SKPhysicsBody(polygonFrom: CGPath(rect: r, transform: nil))
        body.isDynamic = false
        body.restitution = NlTableLayout.postRestitution
        body.friction = 0.2
        counter.physicsBody = body
        cell.addChild(counter)
        counterNode = counter
        for k in 0..<Self.lineLength {             // the line, front (lowest) first
            let z = SKShapeNode(ellipseOf: CGSize(width: 20, height: 24))
            z.position = CGPoint(x: CON.meetingRect.midX + (k % 2 == 0 ? -8 : 8), y: CON.meetingRect.minY + 12 + CGFloat(k) * 17)
            z.fillColor = SKColor(red: 0.61, green: 0.77, blue: 0.24, alpha: 1)
            z.strokeColor = ink
            z.lineWidth = 1.5
            z.zPosition = 3
            let tray = SKShapeNode(rectOf: CGSize(width: 16, height: 4), cornerRadius: 1)
            tray.position = CGPoint(x: 0, y: -6)
            tray.fillColor = .white
            tray.strokeColor = ink
            z.addChild(tray)
            NtaZombieArt.dress(z, size: 28, variant: k + 2)   // T10 F1
            cell.addChild(z)
            zombieNodes.append(z)
        }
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
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in cabinetLamps {
            let on = cabinetHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["trayB", "trayA", "trayR", "cabinetB", "cabinetA", "cabinetR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "mouth", y: 580), ShotLab.Probe(name: "upper", y: 800)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "splat", text: "Hit a tray: food at the line (left flipper, upper right)"),
         PlayObjective(name: "stairsOpen", text: "The line's cleared: the stairs open"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade"),
         PlayObjective(name: "lineBack", text: "A zombie comes back for seconds (not a goal)")]
    }

    var playLabShotObjectives: Set<String> { ["splat", "stairsOpen", "stairs", "exitTop", "barricade"] }

    // This floor's Shot Lab (`-ntaOrder cafeteria`): shotlab-alive-2026-12-22T01-06-59Z. Left: trays B 0.659–0.674,
    // A 0.676–0.697, R 0.700–0.714; right: cabinets R 0.660–0.671, A 0.678–0.698, B 0.701–0.714; the counter 0.483–0.625.
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.553), ("trayB", 0.667), ("trayA", 0.686), ("trayR", 0.707)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.556), ("cabinetR", 0.665), ("cabinetA", 0.688), ("cabinetB", 0.708)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] { stairs.isOpen ? ["stairs"] : ["trayR", "trayA", "trayB"] }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["cabinetB", "cabinetA", "cabinetR"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [PlayGoal(name: stairs.isOpen ? "goUpstairs" : "foodFight", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaCafeteriaRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        guard name == "backSoon" else { return false }
        backIn = min(backIn, 0.3)                           // the next one shuffles back in 0.3 s
        return true
    }
    func rulesValue(_ key: String) -> Int? { key == "inLine" ? inLine : nil }
    func rulesFlags() -> Set<String> { stairs.isOpen ? ["stairsOpen"] : [] }
}
#endif
