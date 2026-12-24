// Pinball Lab Table 10 (9 to Alive): the EXECUTIVE SUITE, the floor under the Roof (T10 Floors round 1). A room on Neon
// Labyrinth's shared cell engine. Geometry: the Roof's four flare spots (NtaRoofLayout) for the dials, the Lobby's
// stairs (NtaStairs); checked together by tools/nta_floors3_checks.py.
//
//   THE SAFE — four numbered dial targets: 1 low left and 2 high left (the RIGHT flipper's shots), 3 high right and
//     4 low right (the LEFT flipper's). The combination is three different numbers in a shown order (a new one each
//     game); the next number's lamp blinks. A wrong number takes back one click (T10 B1). Cracked: the CEO's keycard, and the stairs
//     open (they stay open).
//   No B · A · R here: the four dials take both flippers' side shots.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaExecRoom: NlRoom {
    typealias R = NtaRoofLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 1)
    static let comboLength = 3
    static let dialPoints = 2000
    static let crackPoints = 25000
    /// The flares in NtaRoofLayout order (H, E, L, P) are dials 1–4.
    static let dialNames = ["1", "2", "3", "4"]

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var combo: [Int] = [2, 4, 1]          // dial numbers 1–4
    private var progress = 0
    private var wrongs = 0
    private var blink: CGFloat = 0
    private var dialLamps: [SKShapeNode] = []
    private var comboLabel: SKLabelNode?

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = R.flareBlocks
    let targetEvents = ["1": "dial1", "2": "dial2", "3": "dial3", "4": "dial4"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in R.flareBlocks { cell.addWall(points: pts) }
        stairs.build(in: cell)
        for (i, f) in R.flares.enumerated() { cell.addTarget(name: Self.dialNames[i], face: f.face, normal: f.normal) }
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        combo = Array([1, 2, 3, 4].shuffled().prefix(Self.comboLength))
        progress = 0
        wrongs = 0
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        blink += dt
        guard !stairs.isOpen, progress < combo.count else { return }
        let next = combo[progress] - 1                  // the next number's lamp blinks
        dialLamps[next].alpha = 0.35 + 0.65 * abs(sin(blink * 5))
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "PRIVATE STAIRS · CRACK THE SAFE")
    }

    func targetHit(_ name: String) -> String {
        guard let cell, let i = Self.dialNames.firstIndex(of: name) else { return name }
        let dial = i + 1
        guard !cell.isTilted else { return "DIAL \(dial)" }
        if stairs.isOpen { cell.score(Self.dialPoints / 2); return "SAFE'S OPEN · GO UP!" }
        if dial == combo[progress] {
            progress += 1
            cell.score(Self.dialPoints)
            cell.labEvent("dialRight")
            if progress == combo.count {
                stairs.setOpen(true)
                cell.score(Self.crackPoints)
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("stairsOpen")
                refreshLook()
                return "SAFE CRACKED! KEYCARD · STAIRS OPEN"
            }
            cell.sfx(.standup)
            refreshLook()
            return "CLICK! \(progress) OF \(combo.count)"
        }
        wrongs += 1
        cell.sfx(.gate)
        cell.labEvent("dialWrong")
        // T10 B1 (Play Lab 12-24: no robot visit cracked the safe): a wrong number takes back one click, like the HR
        // form's wrong letter, instead of starting over. The first number still counts as a click when that's where
        // it leaves you.
        progress = max(0, progress - 1)
        if progress == 0, dial == combo[0] {
            progress = 1
            cell.score(Self.dialPoints)
            cell.labEvent("dialRight")
            refreshLook()
            return "WRONG NUMBER · CLICK! 1 OF \(combo.count)"
        }
        refreshLook()
        return progress == 0 ? "WRONG NUMBER · START OVER" : "WRONG NUMBER · BACK TO \(progress) OF \(combo.count)"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 B1 v1 EXEC · \(horde?.tagText ?? "no horde") · combo \(combo.map(String.init).joined(separator: "-")) at \(progress)\(stairs.isOpen ? " · OPEN" : "") · wrong \(wrongs)"
    }

    var status: String? {
        stairs.isOpen ? "STAIRS OPEN ▲  ·  TO THE ROOF!" : "CRACK THE SAFE  \(comboText)"
    }

    private var comboText: String {
        combo.enumerated().map { $0.offset < progress ? "✓" : String($0.element) }.joined(separator: " · ")
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        // A numbered lamp in front of each dial.
        for (i, f) in R.flares.enumerated() {
            let lamp = SKShapeNode(circleOfRadius: 12)
            lamp.position = CGPoint(x: f.center.x + f.normal.dx * 34, y: f.center.y + f.normal.dy * 34)
            lamp.lineWidth = 2
            lamp.zPosition = -18
            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.text = Self.dialNames[i]
            label.fontSize = 15
            label.verticalAlignmentMode = .center
            label.fontColor = .white
            lamp.addChild(label)
            cell.addChild(lamp)
            dialLamps.append(lamp)
        }
        // The safe: a dial face in the lower middle with the combination on it.
        let safe = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - 46, y: 395, width: 92, height: 44), cornerRadius: 6)
        safe.fillColor = SKColor(white: 0.22, alpha: 1)
        safe.strokeColor = ink
        safe.lineWidth = 2
        safe.zPosition = -18.5
        cell.addChild(safe)
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.fontSize = 20
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: NlCellLayout.centerX, y: 417)
        label.zPosition = -18
        cell.addChild(label)
        comboLabel = label
    }

    private func refreshLook() {
        let gold = SKColor(red: 1.0, green: 0.82, blue: 0.3, alpha: 1)
        let green = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
        let done = Set(combo.prefix(progress))
        let next = progress < combo.count ? combo[progress] : nil
        for (i, lamp) in dialLamps.enumerated() {
            let n = i + 1
            lamp.alpha = 1
            if stairs.isOpen || done.contains(n) {
                lamp.fillColor = green.withAlphaComponent(0.8); lamp.strokeColor = .white
            } else if n == next {
                lamp.fillColor = gold.withAlphaComponent(0.85); lamp.strokeColor = .white
            } else {
                lamp.fillColor = SKColor(white: 0.08, alpha: 1); lamp.strokeColor = gold.withAlphaComponent(0.4)
            }
        }
        comboLabel?.text = stairs.isOpen ? "OPEN" : combo.enumerated().map { $0.offset < progress ? "✓" : String($0.element) }.joined(separator: "-")
        comboLabel?.fontColor = stairs.isOpen ? green : gold
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["dial1", "dial2", "dial3", "dial4", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "low dials", y: 703), ShotLab.Probe(name: "high dials", y: 929)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "dialRight", text: "Hit the next number of the combination"),
         PlayObjective(name: "stairsOpen", text: "Crack the safe: the stairs open"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs to the Roof"),
         PlayObjective(name: "dialWrong", text: "A wrong number (not a goal)")]
    }

    var playLabShotObjectives: Set<String> { ["dialRight", "stairsOpen", "stairs", "exitTop"] }

    // Floors round 1: the dials are the Roof's flare spots (Roof Shot Lab shotlab-alive-2026-12-04T00-46-00Z: 1 = H right
    // 0.685–0.748, 2 = E right 0.643–0.664, 3 = L left 0.643–0.663, 4 = P left 0.687–0.747); the stairs the Lobby's.
    // This floor's Shot Lab (`-nlShotCell 6`): shotlab-alive-2026-12-19T15-13-22Z, 313 trials. Left: stairs 0.521–0.621,
    // dial 3 0.651–0.671 (20 ms), dial 4 0.688–0.746; right: stairs 0.519–0.623, dial 2 0.645–0.664 (19 ms), dial 1 0.695–0.749.
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.571), ("dial3", 0.661), ("dial4", 0.717)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.571), ("dial2", 0.655), ("dial1", 0.722)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] {
        if stairs.isOpen { return ["stairs"] }
        return progress < combo.count ? ["dial\(combo[progress])"] : []
    }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [stairs.isOpen ? PlayGoal(name: "goUpstairs", shots: ["stairs"]) : PlayGoal(name: "crackSafe", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaExecRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    /// "combo=241": that combination.
    func rulesAct(_ name: String) -> Bool {
        guard name.hasPrefix("combo=") else { return false }
        let digits = name.dropFirst(6).compactMap { Int(String($0)) }
        guard digits.count == Self.comboLength, digits.allSatisfy({ (1...4).contains($0) }) else { return false }
        combo = digits
        progress = 0
        refreshLook()
        return true
    }
    func rulesValue(_ key: String) -> Int? { key == "progress" ? progress : nil }
    func rulesFlags() -> Set<String> { stairs.isOpen ? ["stairsOpen"] : [] }
}
#endif
