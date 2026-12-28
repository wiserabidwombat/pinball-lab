// Pinball Lab Table 10 (9 to Alive): the GYM, a middle floor (T10 Floors round 3). Notion: "treadmill lanes push the
// ball back; time a shot up the climbing-wall ramp". A room on Neon Labyrinth's shared cell engine. Geometry: the
// Lobby's (NtaLobbyLayout) without the spinner and the zombies: the stairs are the climbing wall (NtaStairs), the lane up
// the left (the RIGHT flipper's shot) the cool-down lane, the desk upper right (the LEFT flipper's) the weight rack.
//
//   THE TREADMILL — a belt across the climbing wall's foot runs 2 s, stops 1.5 s (its lamps chase while it runs). A
//     shot in while it runs is thrown back; while it's stopped, the ball climbs the wall and out the top. So: time it.
//   COOL DOWN — a shot through the left lane (it rides the left return wire to the inlane) stops the belt for 8 s.
//   B · A · R — the weight rack: the barricade.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaGymRoom: NlRoom {
    typealias Y = NtaLobbyLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 3)
    static let beltRuns: CGFloat = 2.0
    static let beltRests: CGFloat = 1.5
    static let coolDown: CGFloat = 8
    static let coolDownPoints = 2000

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var beltClock: CGFloat = 0
    private var coolLeft: CGFloat = 0
    /// The Shot Lab measures the bare floor: the belt stays stopped.
    private var beltDisabled = false
    private var coolDowns = 0
    private var deskHit: Set<String> = []
    private var barricades = 0
    private var chevrons: [SKShapeNode] = []
    private var deskLamps: [String: SKShapeNode] = [:]
    private var coolLabel: SKLabelNode?

    private var beltRunning: Bool { !beltDisabled && coolLeft == 0 && beltClock < Self.beltRuns }

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [Y.doorBlock, Y.deskBlock]
    let targetEvents = ["B": "deskB", "A": "deskA", "R": "deskR"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [Y.doorBlock, Y.doorInnerWall, Y.deskBlock] { cell.addWall(points: pts) }
        cell.addPost(at: Y.doorMouthPost, radius: Y.doorPostRadius)
        stairs.build(in: cell)
        for t in Y.deskTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        beltClock = 0
        coolLeft = 0
        beltDisabled = false
        coolDowns = 0
        deskHit = []
        barricades = 0
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        guard let cell else { return }
        if cell.children.contains(where: { $0 is NlBall }) {     // the belt runs only while the ball's here
            if coolLeft > 0 {
                coolLeft = max(0, coolLeft - dt)
                if coolLeft == 0 { beltClock = 0; cell.showBanner("BREAK'S OVER · THE TREADMILL'S BACK ON") }
            } else {
                beltClock += dt
                if beltClock >= Self.beltRuns + Self.beltRests { beltClock -= Self.beltRuns + Self.beltRests }
            }
        }
        let open = !beltRunning
        if open != stairs.isOpen { stairs.setOpen(open) }
        for (i, c) in chevrons.enumerated() {      // chasing chevrons while it runs
            c.alpha = beltRunning ? (Int(beltClock * LessFlashing.blink(10)) % 3 == i % 3 ? 1 : 0.25) : 0.12
        }
        coolLabel?.isHidden = coolLeft == 0
        coolLabel?.text = "COOL DOWN \(Int(coolLeft.rounded(.up)))"
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "THE TREADMILL THROWS YOU BACK!")
        checkLane(ball)
    }

    /// A ball through the left lane's end rides the left return wire, and the belt stops for a while.
    private func checkLane(_ ball: NlBall) {
        guard let cell, let v = ball.physicsBody?.velocity, v.dx * Y.doorAxis.dx + v.dy * Y.doorAxis.dy > 0,
              NtaCopyRoom.crossed(ball.previousPosition, ball.position, Y.doorTrigger.0, Y.doorTrigger.1) else { return }
        cell.labEvent("coolLane")
        cell.ride(ball, path: [ball.position] + Y.doorRide, speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                  release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed), event: "coolWire")
        cell.sfx(.orbit)
        guard !cell.isTilted else { return }
        coolDowns += 1
        coolLeft = Self.coolDown
        cell.score(Self.coolDownPoints)
        cell.labEvent("coolDown")
        cell.showBanner("COOL DOWN! TREADMILL OFF FOR \(Int(Self.coolDown)) s")
    }

    func targetHit(_ name: String) -> String {
        guard let cell, Y.deskTargets.contains(where: { $0.name == name }) else { return name }
        deskHit.insert(name)
        if deskHit.count == Y.deskTargets.count {
            deskHit = []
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
        return Y.deskTargets.map { deskHit.contains($0.name) ? $0.name : "_" }.joined(separator: " · ")
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 F3 v1 GYM · \(horde?.tagText ?? "no horde") · belt \(beltDisabled ? "off (lab)" : coolLeft > 0 ? "cool \(Int(coolLeft.rounded(.up)))s" : beltRunning ? "RUNNING" : "stopped") · cool \(coolDowns) · bar \(barricades)"
    }

    var status: String? {
        if coolLeft > 0 { return "TREADMILL OFF  ·  CLIMB!  \(Int(coolLeft.rounded(.up)))s" }
        return "TIME YOUR CLIMB: SHOOT WHEN THE TREADMILL STOPS"
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        // The belt's chevrons across the climbing wall's foot (pointing down: it throws you back).
        for i in 0..<4 {                           // inside the climbing wall's foot (the stairs' U)
            let y = 642 - CGFloat(i) * 14
            let p = CGMutablePath()
            p.addLines(between: [CGPoint(x: NlCellLayout.centerX - 16, y: y + 6), CGPoint(x: NlCellLayout.centerX, y: y - 3),
                                 CGPoint(x: NlCellLayout.centerX + 16, y: y + 6)])
            let c = SKShapeNode(path: p)
            c.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1)
            c.lineWidth = 4
            c.zPosition = 16
            cell.addChild(c)
            chevrons.append(c)
        }
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.fontSize = 16
        label.fontColor = SKColor(red: 0.45, green: 0.85, blue: 1.0, alpha: 1)
        label.position = CGPoint(x: NlCellLayout.centerX, y: 410)
        label.zPosition = -17
        label.isHidden = true
        cell.addChild(label)
        coolLabel = label
        for t in Y.deskTargets {
            let lamp = SKShapeNode(circleOfRadius: 7)
            lamp.position = CGPoint(x: t.center.x + t.normal.dx * 26, y: t.center.y + t.normal.dy * 26)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            deskLamps[t.name] = lamp
        }
    }

    private func refreshLook() {
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in deskLamps {
            let on = deskHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["coolLane", "deskB", "deskA", "deskR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shotLine", y: 590), ShotLab.Probe(name: "laneDesk", y: 800)] }

    func shotLabReset() {
        newGame()
        beltDisabled = true
    }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "coolDown", text: "Shoot the cool-down lane: the treadmill stops (right flipper)"),
         PlayObjective(name: "stairs", text: "Shoot into the climbing wall"),
         PlayObjective(name: "exitTop", text: "Climb the wall and out the top"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade")]
    }

    var playLabShotObjectives: Set<String> { ["coolDown", "stairs", "exitTop", "barricade"] }

    // This floor's Shot Lab (`-ntaOrder gym`, belt off): shotlab-alive-2026-12-22T01-11-36Z: lane 0.642–0.672, as the Copy room.
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.571), ("deskB", 0.667), ("deskA", 0.684), ("deskR", 0.704)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.568), ("coolLane", 0.658)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] { beltRunning ? ["coolLane"] : ["stairs"] }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["deskB", "deskA", "deskR", "coolLane", "stairs"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [PlayGoal(name: "climb", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaGymRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        switch name {
        case "beltOn": beltDisabled = false; beltClock = 0; coolLeft = 0; return true   // runs for the next 2 s
        case "beltOff": beltDisabled = true; return true
        default: return false
        }
    }
    func rulesValue(_ key: String) -> Int? { key == "coolLeft" ? Int(coolLeft.rounded(.up)) : nil }
    func rulesFlags() -> Set<String> {
        var f: Set<String> = []
        if stairs.isOpen { f.insert("stairsOpen") }
        if beltRunning { f.insert("beltRunning") }
        return f
    }
}
#endif
