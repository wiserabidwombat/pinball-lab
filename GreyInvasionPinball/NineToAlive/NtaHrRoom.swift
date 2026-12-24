// Pinball Lab Table 10 (9 to Alive): the HR OFFICE, a middle floor (T10 Floors round 2). Notion: "fill in the form by
// hitting lettered targets in order; a wrong letter sends you back a step". A room on Neon Labyrinth's shared cell
// engine. Geometry: the Cubicle farm's drop bank across the stairs' mouth (NtaCubicleLayout.walls), the Lobby's desk
// (NtaLobbyLayout) and stairs (NtaStairs).
//
//   THE FORM — the three drop targets across the stairs' mouth each carry a letter; together they spell a short office
//     word, shuffled (FAX, PEN, INK, …). Spell it: hit the letters in order and each one drops. A wrong letter sends you
//     back a step (the last dropped letter pops back up). All three down: FORM FILED, the stairs open.
//   B · A · R — the reception desk, upper right (the LEFT flipper's shot): the barricade.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaHrRoom: NlRoom {
    typealias CUB = NtaCubicleLayout
    typealias LOB = NtaLobbyLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 2)
    static let words = ["FAX", "PEN", "INK", "CEO", "JOB", "TAX", "PAY", "MOP"]
    static let letterPoints = 1500
    static let filedPoints = 10_000
    static let popUpClearance: CGFloat = 40

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var word = "FAX"
    /// The letter on each wall (W1, W2, W3).
    private var letters: [String: Character] = [:]
    /// The walls knocked down, in the order they went.
    private var dropped: [String] = []
    private var pendingDrops: [String] = []
    private var pendingUp: [String] = []           // review: every wall waiting to pop back up
    private var wrongs = 0
    private var deskHit: Set<String> = []
    private var barricades = 0
    private var blink: CGFloat = 0
    private var wallBlocks: [String: SKShapeNode] = [:]
    private var wallLabels: [String: SKLabelNode] = [:]
    private var formLabel: SKLabelNode?
    private var deskLamps: [String: SKShapeNode] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [LOB.deskBlock]
    let targetEvents = ["W1": "wall1", "W2": "wall2", "W3": "wall3", "B": "deskB", "A": "deskA", "R": "deskR"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        cell.addWall(points: LOB.deskBlock)
        stairs.build(in: cell)
        for w in CUB.walls { cell.addTarget(name: w.name, face: w.face, normal: w.normal) }
        for t in LOB.deskTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        for w in CUB.walls {
            for case let label as SKLabelNode in cell.children where label.text == w.name { label.isHidden = true }
        }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        word = Self.words.randomElement() ?? "FAX"
        let shuffled = Array(word).shuffled()
        letters = [:]
        for (w, l) in zip(CUB.walls, shuffled) { letters[w.name] = l }
        dropped = []
        pendingDrops = []
        pendingUp = []
        wrongs = 0
        deskHit = []
        barricades = 0
        for w in CUB.walls { setWall(w.name, up: true) }
        stairs.setOpen(false)
        refreshLook()
    }

    private var progress: Int { dropped.count }
    private var nextLetter: Character? { progress < word.count ? Array(word)[progress] : nil }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        blink += dt
        if !pendingDrops.isEmpty {                 // hit last frame: falls now (the ball has bounced off)
            for name in pendingDrops { setWall(name, up: false) }
            pendingDrops = []
            refreshLook()
        }
        for name in pendingUp where wallIsClear(name) {
            pendingUp.removeAll { $0 == name }
            setWall(name, up: true)
            refreshLook()
        }
        if let next = nextLetter, let w = letters.first(where: { $0.value == next })?.key {
            wallBlocks[w]?.alpha = 0.55 + 0.45 * abs(sin(blink * 5))   // the next letter's wall blinks
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "STAIRS BLOCKED · FILL IN THE FORM")
    }

    func targetHit(_ name: String) -> String {
        guard let cell else { return name }
        if let letter = letters[name] {
            guard !cell.isTilted, !dropped.contains(name), !pendingUp.contains(name) else { return formText }
            if letter == nextLetter {
                dropped.append(name)
                pendingDrops.append(name)
                cell.score(Self.letterPoints)
                cell.labEvent("letter")
                if dropped.count == word.count {
                    stairs.setOpen(true)
                    cell.score(Self.filedPoints)
                    cell.sfx(.lanesComplete)
                    cell.haptic(1)
                    cell.labEvent("stairsOpen")
                    refreshLook()
                    return "FORM FILED! STAIRS OPEN"
                }
                cell.sfx(.standup)
                refreshLook()
                return "\(letter)! · \(formText)"
            }
            wrongs += 1
            cell.sfx(.gate)
            cell.labEvent("wrongLetter")
            if let last = dropped.popLast() {
                if pendingDrops.contains(last) {
                    pendingDrops.removeAll { $0 == last }   // review: it never went down, so it just stays up
                } else {
                    pendingUp.append(last)
                }
            }
            refreshLook()
            return "WRONG LETTER · BACK A STEP"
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
        "T10 F2 v2 HR · \(horde?.tagText ?? "no horde") · \(word) at \(progress)\(stairs.isOpen ? " · OPEN" : "") · wrong \(wrongs) · bar \(barricades)"
    }

    var status: String? { stairs.isOpen ? "STAIRS OPEN ▲  ·  GO UP!" : "FILL IN THE FORM:  \(formText)" }

    /// The word with the letters done so far, e.g. "F A _".
    private var formText: String {
        Array(word).enumerated().map { $0.offset < progress ? String($0.element) : "_" }.joined(separator: " ")
    }

    // MARK: The letter walls (the Cubicle farm's drop bank)

    private func setWall(_ name: String, up: Bool) {
        guard let t = cell?.targets.first(where: { $0.name == name }) else { return }
        t.face.isHidden = !up
        t.face.physicsBody?.categoryBitMask = up ? NlPhysicsCategory.target : 0
        t.face.physicsBody?.collisionBitMask = up ? NlPhysicsCategory.ball : 0
        wallBlocks[name]?.isHidden = !up
        wallBlocks[name]?.alpha = 1
        wallLabels[name]?.isHidden = !up
    }

    /// Never pop a wall up onto a ball, or shut one into the stairs' mouth behind the bank.
    private func wallIsClear(_ name: String) -> Bool {
        guard let cell, let w = CUB.walls.first(where: { $0.name == name }) else { return false }
        for case let ball as NlBall in cell.children {
            let p = ball.position, r = NlTableLayout.ballRadius
            if hypot(p.x - w.center.x, p.y - w.center.y) < Self.popUpClearance { return false }
            if p.y > w.center.y - r, p.y < LOB.stairsUTopY + r,
               abs(p.x - NlCellLayout.centerX) < LOB.stairsMouthPosts[1].x - NlCellLayout.centerX + r { return false }
        }
        return true
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        for w in CUB.walls {                       // a form-field card behind each face, with its letter
            let r = CGRect(x: w.face.0.x, y: w.face.0.y, width: w.face.1.x - w.face.0.x, height: CUB.wallDepth + 10)
            let block = SKShapeNode(rect: r, cornerRadius: 1.5)
            block.fillColor = SKColor(red: 0.96, green: 0.94, blue: 0.86, alpha: 1)
            block.strokeColor = ink
            block.lineWidth = 1.5
            block.zPosition = -18.5
            cell.addChild(block)
            wallBlocks[w.name] = block
            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.fontSize = 14
            label.fontColor = ink
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: w.center.x, y: w.center.y + (CUB.wallDepth + 10) / 2)
            label.zPosition = -18
            cell.addChild(label)
            wallLabels[w.name] = label
        }
        // The form, in the lower middle: the word with blanks.
        let card = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - 50, y: 395, width: 100, height: 40), cornerRadius: 3)
        card.fillColor = SKColor(red: 0.96, green: 0.94, blue: 0.86, alpha: 1)
        card.strokeColor = ink
        card.lineWidth = 2
        card.zPosition = -18.5
        cell.addChild(card)
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.fontSize = 18
        label.fontColor = ink
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: NlCellLayout.centerX, y: 415)
        label.zPosition = -18
        cell.addChild(label)
        formLabel = label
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
        for (name, label) in wallLabels { label.text = letters[name].map(String.init) ?? "" }
        for (name, block) in wallBlocks where !dropped.contains(name) { block.alpha = 1 }
        formLabel?.text = stairs.isOpen ? "FILED ✓" : formText
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in deskLamps {
            let on = deskHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["wall1", "wall2", "wall3", "deskB", "deskA", "deskR", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "walls", y: 556), ShotLab.Probe(name: "desk", y: 800)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "letter", text: "Hit the next letter of the form"),
         PlayObjective(name: "stairsOpen", text: "Spell the word: the form's filed, the stairs open"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade"),
         PlayObjective(name: "wrongLetter", text: "A wrong letter (not a goal)")]
    }

    var playLabShotObjectives: Set<String> { ["letter", "stairsOpen", "stairs", "exitTop", "barricade"] }

    // The walls are the Cubicle farm's (its Shot Lab, shotlab-alive-2026-12-11T19-55-46Z), the desk and stairs the Server
    // room's (shotlab-alive-2026-12-19T14-56-07Z). Re-measured: see the handoff.
    // This floor's Shot Lab (`-ntaOrder hr -nlShotCell 1`): shotlab-alive-2026-12-22T00-56-41Z. Left: wall1 0.395–0.522,
    // wall2 0.558–0.615 (57 ms), wall3 0.621–0.638, desk B 0.659–0.672, A 0.676–0.686, R 0.692–0.715; right mirrored.
    let leftShots: [(name: String, delay: Double)] = [("wall1", 0.459), ("stairs", 0.571), ("wall2", 0.587), ("wall3", 0.629),
                                                       ("deskB", 0.665), ("deskA", 0.681), ("deskR", 0.704)]
    let rightShots: [(name: String, delay: Double)] = [("wall3", 0.459), ("stairs", 0.568), ("wall2", 0.588), ("wall1", 0.629)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] {
        if stairs.isOpen { return ["stairs"] }
        guard let next = nextLetter, let w = letters.first(where: { $0.value == next })?.key else { return [] }
        return ["wall" + String(w.dropFirst())]
    }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds + ["deskB", "deskA", "deskR"] where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [PlayGoal(name: stairs.isOpen ? "goUpstairs" : "fillForm", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaHrRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    /// "word=FAX": that word, its letters on the walls left to right (W1 W2 W3).
    func rulesAct(_ name: String) -> Bool {
        guard name.hasPrefix("word="), name.count == 8 else { return false }
        word = String(name.dropFirst(5))
        letters = [:]
        for (w, l) in zip(CUB.walls, Array(word)) { letters[w.name] = l }
        dropped = []
        pendingDrops = []
        pendingUp = []
        for w in CUB.walls { setWall(w.name, up: true) }
        refreshLook()
        return true
    }
    func rulesValue(_ key: String) -> Int? { key == "letters" ? dropped.count : nil }
    func rulesFlags() -> Set<String> { stairs.isOpen ? ["stairsOpen"] : [] }
}
#endif
