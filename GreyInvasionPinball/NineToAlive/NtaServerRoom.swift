// Pinball Lab Table 10 (9 to Alive): the SERVER ROOM, a middle floor (T10 Floors round 1; Aaron 2026-12-19: "Let's do a
// few more levels so I can test them all together"). A room on Neon Labyrinth's shared cell engine. Geometry: the
// Roof's H flare spot (NtaRoofLayout) for the lock, the Lobby's desk (NtaLobbyLayout) for the racks, the Lobby's stairs
// (NtaStairs); checked together by tools/nta_floors3_checks.py.
//
//   DOOR LOCK — a standup on the left wall (the RIGHT flipper's shot, ~110–116°). Three hits unlock the stairs.
//   LASER GATE — a security laser across the lock, on 1.5 s, off 1.5 s (it flickers just before it comes on). It's
//     drawn only, not solid: a lock hit while it's on doesn't count ("ZAP!"), so the shot has to be timed.
//   B · A · R — the server racks, upper right (the LEFT flipper's shot): the barricade, as on the Lobby.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaServerRoom: NlRoom {
    typealias R = NtaRoofLayout
    typealias LOB = NtaLobbyLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 1)
    static let lockHitsNeeded = 3
    static let lockPoints = 2000
    static let laserOn: CGFloat = 1.5
    static let laserOff: CGFloat = 1.5
    /// The laser flickers this long before it comes on (a warning).
    static let laserWarn: CGFloat = 0.35

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var lockHits = 0
    private var zaps = 0
    private var deskHit: Set<String> = []
    private var barricades = 0
    private var laserClock: CGFloat = 0
    /// The Shot Lab measures the bare floor: no laser.
    private var laserDisabled = false
    private var laserNode: SKShapeNode?
    private var lockLamps: [SKShapeNode] = []
    private var deskLamps: [String: SKShapeNode] = [:]

    private var lock: (name: String, face: (CGPoint, CGPoint), normal: CGVector, center: CGPoint) { R.flares[0] }
    private var laserIsOn: Bool { !laserDisabled && laserClock >= Self.laserOff }

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [R.flareBlocks[0], LOB.deskBlock]
    let targetEvents = ["LOCK": "lock", "B": "deskB", "A": "deskA", "R": "deskR"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [R.flareBlocks[0], LOB.deskBlock] { cell.addWall(points: pts) }
        stairs.build(in: cell)
        cell.addTarget(name: "LOCK", face: lock.face, normal: lock.normal)
        for t in LOB.deskTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        lockHits = 0
        zaps = 0
        deskHit = []
        barricades = 0
        laserClock = 0
        laserDisabled = false                          // review: the Shot Lab's reset turns it off again after this
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        guard let cell else { return }
        if cell.children.contains(where: { $0 is NlBall }) {        // the laser cycles only while the ball is here
            laserClock += dt
            if laserClock >= Self.laserOff + Self.laserOn { laserClock -= Self.laserOff + Self.laserOn }
        }
        guard let laser = laserNode else { return }
        if laserDisabled || stairs.isOpen {
            laser.isHidden = true
        } else if laserIsOn {
            laser.isHidden = false
            laser.alpha = 0.85 + 0.15 * sin(laserClock * 40)
        } else if laserClock > Self.laserOff - Self.laserWarn {
            laser.isHidden = false                                  // the warning flicker
            laser.alpha = sin(laserClock * 60) > 0 ? 0.5 : 0.05
        } else {
            laser.isHidden = true
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "STAIRS LOCKED · CRACK THE DOOR LOCK")
    }

    func targetHit(_ name: String) -> String {
        guard let cell else { return name }
        if name == "LOCK" {
            guard !cell.isTilted else { return "DOOR LOCK" }
            if stairs.isOpen { cell.score(Self.lockPoints / 2); return "ACCESS GRANTED" }
            if laserIsOn {
                zaps += 1
                cell.sfx(.gate)
                cell.haptic(0.5)
                cell.labEvent("laserZap")
                return "ZAP! WAIT FOR THE LASER"
            }
            lockHits += 1
            cell.score(Self.lockPoints)
            cell.labEvent("lockHit")
            if lockHits >= Self.lockHitsNeeded {
                stairs.setOpen(true)
                cell.score(NtaPoints.stairsOpen)
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("stairsOpen")
                refreshLook()
                return "ACCESS GRANTED! STAIRS OPEN"
            }
            cell.sfx(.standup)
            refreshLook()
            return "DOOR LOCK \(lockHits) OF \(Self.lockHitsNeeded)"
        }
        guard LOB.deskTargets.contains(where: { $0.name == name }) else { return name }
        deskHit.insert(name)
        if deskHit.count == LOB.deskTargets.count {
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
        return LOB.deskTargets.map { deskHit.contains($0.name) ? $0.name : "_" }.joined(separator: " · ")
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 F1 v3 SERVER · \(horde?.tagText ?? "no horde") · lock \(lockHits)/\(Self.lockHitsNeeded)\(stairs.isOpen ? " · OPEN" : "") · laser \(laserDisabled ? "off (lab)" : laserIsOn ? "ON" : "off") · zap \(zaps) · bar \(barricades)"
    }

    var status: String? {
        stairs.isOpen ? "STAIRS OPEN ▲  ·  GO UP!" : "CRACK THE DOOR LOCK  \(lockHits) / \(Self.lockHitsNeeded)  ·  DODGE THE LASER"
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        // The laser: a red beam across the lock's approach, 22 pt in front of its face and a bit wider than it.
        let n = lock.normal, a = lock.face.0, b = lock.face.1
        let ux = (b.x - a.x) / max(hypot(b.x - a.x, b.y - a.y), 0.001), uy = (b.y - a.y) / max(hypot(b.x - a.x, b.y - a.y), 0.001)
        let off: CGFloat = 22, ext: CGFloat = 14
        let p0 = CGPoint(x: a.x + n.dx * off - ux * ext, y: a.y + n.dy * off - uy * ext)
        let p1 = CGPoint(x: b.x + n.dx * off + ux * ext, y: b.y + n.dy * off + uy * ext)
        let path = CGMutablePath()
        path.move(to: p0)
        path.addLine(to: p1)
        let beam = SKShapeNode(path: path)
        beam.strokeColor = SKColor(red: 1.0, green: 0.12, blue: 0.18, alpha: 1)
        beam.lineWidth = 4
        beam.glowWidth = 3
        beam.zPosition = 4
        beam.isHidden = true
        cell.addChild(beam)
        laserNode = beam
        for p in [p0, p1] {                      // the emitters
            let e = SKShapeNode(circleOfRadius: 4)
            e.position = p
            e.fillColor = SKColor(white: 0.25, alpha: 1)
            e.strokeColor = SKColor(red: 1.0, green: 0.3, blue: 0.3, alpha: 1)
            e.zPosition = 4.5
            cell.addChild(e)
        }
        // Three lock lamps in a row in front of the laser.
        for i in 0..<Self.lockHitsNeeded {
            let lamp = SKShapeNode(circleOfRadius: 6)
            let along = CGFloat(i - 1) * 16
            lamp.position = CGPoint(x: lock.center.x + n.dx * 48 + ux * along, y: lock.center.y + n.dy * 48 + uy * along)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            lockLamps.append(lamp)
        }
        for t in LOB.deskTargets {
            let lamp = SKShapeNode(circleOfRadius: 7)
            lamp.position = CGPoint(x: t.center.x + t.normal.dx * 26, y: t.center.y + t.normal.dy * 26)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            deskLamps[t.name] = lamp
        }
    }

    private func refreshLook() {
        let green = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
        for (i, lamp) in lockLamps.enumerated() {
            let on = i < lockHits || stairs.isOpen
            lamp.fillColor = on ? green : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : green.withAlphaComponent(0.5)
        }
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in deskLamps {
            let on = deskHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["lock", "deskB", "deskA", "deskR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "lock", y: 703), ShotLab.Probe(name: "desk", y: 800)] }

    func shotLabReset() {
        newGame()
        laserDisabled = true
    }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "lockHit", text: "Hit the door lock with the laser off (right flipper, left wall)"),
         PlayObjective(name: "stairsOpen", text: "Three lock hits: the stairs open"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "deskB", text: "Hit B"),
         PlayObjective(name: "deskA", text: "Hit A"),
         PlayObjective(name: "deskR", text: "Hit R"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade"),
         PlayObjective(name: "laserZap", text: "Zapped by the laser (not a goal)")]
    }

    var playLabShotObjectives: Set<String> { ["lockHit", "stairsOpen", "stairs", "exitTop", "deskB", "deskA", "deskR", "barricade"] }

    // Floors round 1, this floor's Shot Lab (`-nlShotCell 2`, 120 Hz, cradle, laser off): shotlab-alive-2026-12-19T14-56-07Z,
    // 312 trials. Right: stairs 0.514–0.622, lock 0.689–0.746 (57 ms). Left: stairs 0.517–0.625, desk B 0.661–0.674,
    // A 0.680–0.689, R 0.693–0.715 (tight, like the Lobby's desk).
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.571), ("deskB", 0.667), ("deskA", 0.684), ("deskR", 0.704)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.568), ("lock", 0.718)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] { stairs.isOpen ? ["stairs"] : ["lock"] }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["deskB", "deskA", "deskR", "lock", "stairs"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [stairs.isOpen ? PlayGoal(name: "goUpstairs", shots: ["stairs"]) : PlayGoal(name: "crackLock", shots: ["lock"])]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaServerRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        switch name {
        case "laserOn": laserDisabled = false; laserClock = Self.laserOff; return true     // on for the next 1.5 s
        case "laserOff": laserDisabled = true; return true
        default: return false
        }
    }
    func rulesValue(_ key: String) -> Int? { key == "lockHits" ? lockHits : nil }
    func rulesFlags() -> Set<String> {
        var f: Set<String> = []
        if stairs.isOpen { f.insert("stairsOpen") }
        if laserIsOn { f.insert("laserOn") }
        return f
    }
}
#endif
