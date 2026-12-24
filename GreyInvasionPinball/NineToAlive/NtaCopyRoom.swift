// Pinball Lab Table 10 (9 to Alive): the COPY ROOM, a middle floor (T10 Floors round 2). Notion: "the copier jams and
// holds the ball; hit the buttons in order to free it and print your exit pass". A room on Neon Labyrinth's shared cell
// engine. Geometry: the Lobby's (NtaLobbyLayout) without the spinner and the zombies: the lane up the left side is the
// copier's feed (the RIGHT flipper's shot), the desk upper right is the copier's panel (the LEFT flipper's), and the
// stairs are the Lobby's (NtaStairs).
//
//   THE COPIER — a shot up the left lane feeds the copier: it holds the ball a moment ("COPYING…") and sends it down the
//     left return wire to the inlane, one copy made. Two copies print the exit pass: the stairs open (T10 B1 v2; was three).
//   PAPER JAM — the second copy always jams the copier. While it's jammed, a shot up the lane makes no copy; the
//     panel's three buttons light 1 · 2 · 3 and must be hit in order (a wrong one takes back one press, T10 B1). Cleared: the
//     jammed copy prints.
//   B · A · R — when the copier isn't jammed, the panel's buttons are the barricade, as on the Lobby.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaCopyRoom: NlRoom {
    typealias Y = NtaLobbyLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 2)
    /// T10 B1 v2: 3 → 2 (Play Lab 12-24: the copy room was the hardest middle floor). The jammed copy is the last one.
    static let copiesNeeded = 2
    /// The copy that jams (1-based).
    static let jamOnCopy = 2
    static let copyHold: CGFloat = 1.0
    static let copyPoints = 2000
    static let buttonPoints = 1000
    static let unjamPoints = 5000

    private enum Tag { static let copied = 1 }

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var copies = 0
    private var jammed = false
    private var jamDone = false
    private var buttonsHit = 0
    private var deskHit: Set<String> = []
    private var barricades = 0
    private var blink: CGFloat = 0
    /// Review: a ball's in the copier (a multiball's second ball up the lane rides through without a copy).
    private var copierBusy = false
    private var copyLamps: [SKShapeNode] = []
    private var deskLamps: [String: SKShapeNode] = [:]
    private var deskLabels: [String: SKLabelNode] = [:]
    private var copierNode: SKShapeNode?
    /// The copier: where the ball waits while a copy prints (the lane's end).
    private var copierSpot: CGPoint { Y.doorRide[1] }
    private static let buttonOrder = ["B", "A", "R"]          // the desk targets, as buttons 1 · 2 · 3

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
        for case let label as SKLabelNode in cell.children {
            if let t = Y.deskTargets.first(where: { $0.name == label.text }) { deskLabels[t.name] = label }
        }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        copies = 0
        jammed = false
        jamDone = false
        copierBusy = false
        buttonsHit = 0
        deskHit = []
        barricades = 0
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        blink += dt
        if copierBusy, let cell, !cell.children.contains(where: { $0 is NlBall }) { copierBusy = false }   // review: never stuck busy
        if jammed {
            copierNode?.fillColor = sin(blink * 10) > 0 ? SKColor(red: 1.0, green: 0.3, blue: 0.2, alpha: 1) : SKColor(white: 0.85, alpha: 1)
            if buttonsHit < Self.buttonOrder.count {
                deskLamps[Self.buttonOrder[buttonsHit]]?.alpha = 0.35 + 0.65 * abs(sin(blink * 5))
            }
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "STAIRS LOCKED · PRINT YOUR EXIT PASS")
        checkCopier(ball)
    }

    /// A floor ball crossing the trigger near the lane's end going up feeds the copier.
    private func checkCopier(_ ball: NlBall) {
        guard let cell, let v = ball.physicsBody?.velocity, v.dx * Y.doorAxis.dx + v.dy * Y.doorAxis.dy > 0 else { return }
        let (a, b) = Y.doorTrigger
        guard Self.crossed(ball.previousPosition, ball.position, a, b) else { return }
        cell.labEvent("copier")
        if copierBusy {                            // busy: straight past onto the wire, no copy
            cell.ride(ball, path: [ball.position] + Y.doorRide, speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                      release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed), event: "copierWire")
            return
        }
        copierBusy = true
        cell.ride(ball, path: [ball.position, copierSpot], speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                  release: .zero, end: .room(Tag.copied), hold: Self.copyHold)
        cell.sfx(.orbit)
        guard !cell.isTilted else { return }
        if jammed { cell.showBanner("PAPER JAM! PRESS 1 · 2 · 3 ON THE PANEL"); return }
        if stairs.isOpen { cell.score(Self.copyPoints / 2); cell.showBanner("COPYING…"); return }
        copies += 1
        cell.score(Self.copyPoints)
        if copies == Self.jamOnCopy && !jamDone {
            jammed = true
            buttonsHit = 0
            cell.showBanner("PAPER JAM! PRESS 1 · 2 · 3 ON THE PANEL")
            cell.sfx(.gate)
            cell.labEvent("paperJam")
        } else {
            copyDone()
        }
        refreshLook()
    }

    private func copyDone() {
        guard let cell else { return }
        cell.labEvent("copy")
        if copies >= Self.copiesNeeded {
            stairs.setOpen(true)
            cell.score(NtaPoints.stairsOpen)
            cell.sfx(.lanesComplete)
            cell.haptic(1)
            cell.labEvent("stairsOpen")
            cell.showBanner("EXIT PASS PRINTED! STAIRS OPEN")
        } else {
            cell.showBanner("COPYING… \(copies) OF \(Self.copiesNeeded)")
        }
    }

    static func crossed(_ p0: CGPoint, _ p1: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Bool {
        func side(_ p: CGPoint) -> CGFloat { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
        let s0 = side(p0), s1 = side(p1)
        guard (s0 < 0) != (s1 < 0) else { return false }
        let d = CGVector(dx: p1.x - p0.x, dy: p1.y - p0.y)
        let t0 = (a.x - p0.x) * d.dy - (a.y - p0.y) * d.dx, t1 = (b.x - p0.x) * d.dy - (b.y - p0.y) * d.dx
        return (t0 < 0) != (t1 < 0)
    }

    func targetHit(_ name: String) -> String {
        guard let cell, Y.deskTargets.contains(where: { $0.name == name }) else { return name }
        if jammed {
            guard !cell.isTilted else { return "PANEL" }
            if name == Self.buttonOrder[buttonsHit] {
                buttonsHit += 1
                cell.score(Self.buttonPoints)
                cell.labEvent("button")
                if buttonsHit == Self.buttonOrder.count {
                    jammed = false
                    jamDone = true
                    cell.score(Self.unjamPoints)
                    cell.sfx(.lanesComplete)
                    cell.haptic(0.9)
                    cell.labEvent("unjammed")
                    copyDone()
                    refreshLook()
                    return "JAM CLEARED!"
                }
                cell.sfx(.standup)
                refreshLook()
                return "BUTTON \(buttonsHit) · NOW \(buttonsHit + 1)"
            }
            // T10 B1 (Play Lab 12-24: only 3 of 14 robot visits got past the copy room): a wrong button takes back
            // one press, like the HR form's wrong letter, instead of starting over.
            buttonsHit = max(0, buttonsHit - 1)
            cell.sfx(.gate)
            refreshLook()
            return "WRONG BUTTON · PRESS \(buttonsHit + 1)"
        }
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
        guard let cell else { return }
        if tag == Tag.copied {                     // the copy's done: out of the copier onto the left return wire
            copierBusy = false
            cell.ride(ball, path: [copierSpot] + Y.doorRide.dropFirst(2), speed: NlTableLayout.wireRideSpeed,
                      height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed), event: "copierWire")
            return
        }
        guard tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 B1 v2 COPY · \(horde?.tagText ?? "no horde") · copies \(copies)/\(Self.copiesNeeded)\(jammed ? " · JAM \(buttonsHit)/3" : "")\(stairs.isOpen ? " · OPEN" : "") · bar \(barricades)"
    }

    var status: String? {
        if stairs.isOpen { return "STAIRS OPEN ▲  ·  GO UP!" }
        if jammed { return "PAPER JAM!  PRESS  1 · 2 · 3  ON THE PANEL" }
        return "PRINT YOUR EXIT PASS  ·  COPIES \(copies) / \(Self.copiesNeeded)"
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        let copier = SKShapeNode(rectOf: CGSize(width: 44, height: 30), cornerRadius: 4)
        copier.position = copierSpot
        copier.fillColor = SKColor(white: 0.85, alpha: 1)
        copier.strokeColor = ink
        copier.lineWidth = 2
        copier.zPosition = 17
        cell.addChild(copier)
        copierNode = copier
        for i in 0..<Self.copiesNeeded {           // copy lamps up the lane's mouth
            let lamp = SKShapeNode(rectOf: CGSize(width: 14, height: 10), cornerRadius: 1.5)
            lamp.position = CGPoint(x: 200 - CGFloat(i) * 9, y: 690 + CGFloat(i) * 20)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            copyLamps.append(lamp)
        }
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
        let white = SKColor(white: 0.95, alpha: 1)
        for (i, lamp) in copyLamps.enumerated() {
            let on = i < copies && !(jammed && i == copies - 1) || stairs.isOpen
            lamp.fillColor = on ? white : SKColor(white: 0.08, alpha: 1)
            lamp.strokeColor = on ? .white : white.withAlphaComponent(0.4)
        }
        if !jammed { copierNode?.fillColor = SKColor(white: 0.85, alpha: 1) }
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        let gold = SKColor(red: 1.0, green: 0.82, blue: 0.3, alpha: 1)
        for (i, name) in Self.buttonOrder.enumerated() {
            deskLabels[name]?.text = jammed ? "\(i + 1)" : name
            guard let lamp = deskLamps[name] else { continue }
            lamp.alpha = 1
            let on = jammed ? i < buttonsHit : deskHit.contains(name)
            let c = jammed ? gold : red
            lamp.fillColor = on ? c : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : c.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["copier", "deskB", "deskA", "deskR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shotLine", y: 590), ShotLab.Probe(name: "laneDesk", y: 800)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "copier", text: "Shoot the copier lane (right flipper, left side)"),
         PlayObjective(name: "copy", text: "A copy prints"),
         PlayObjective(name: "paperJam", text: "The copier jams (not a goal)"),
         PlayObjective(name: "button", text: "Press the next panel button while jammed"),
         PlayObjective(name: "unjammed", text: "Clear the paper jam"),
         PlayObjective(name: "stairsOpen", text: "Two copies: the exit pass, the stairs open"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade")]
    }

    var playLabShotObjectives: Set<String> { ["copier", "copy", "button", "unjammed", "stairsOpen", "stairs", "exitTop", "barricade"] }

    // This floor's Shot Lab (`-ntaOrder copy -nlShotCell 1`): shotlab-alive-2026-12-22T00-52-26Z. Right: copier
    // 0.644–0.672 (28 ms), stairs 0.518–0.622; left: desk B 0.660–0.673, A 0.678–0.688, R 0.692–0.714.
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.572), ("deskB", 0.667), ("deskA", 0.683), ("deskR", 0.703)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.570), ("copier", 0.658)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] {
        if stairs.isOpen { return ["stairs"] }
        if jammed { return ["desk" + Self.buttonOrder[buttonsHit]] }
        return ["copier"]
    }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["deskB", "deskA", "deskR", "copier", "stairs"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [PlayGoal(name: stairs.isOpen ? "goUpstairs" : jammed ? "clearJam" : "printPass", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaCopyRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        guard name == "idle" else { return false }
        copierBusy = false                          // the Rules Lab parks the held ball, so the copier never lets go
        return true
    }
    func rulesValue(_ key: String) -> Int? {
        switch key {
        case "copies": return copies
        case "buttonsHit": return buttonsHit
        default: return nil
        }
    }
    func rulesFlags() -> Set<String> {
        var f: Set<String> = []
        if stairs.isOpen { f.insert("stairsOpen") }
        if jammed { f.insert("jammed") }
        return f
    }
}
#endif
