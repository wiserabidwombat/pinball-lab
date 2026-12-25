// Pinball Lab Table 08 (Neon Labyrinth): the WORD room (T8 M8 v6, a Corridor; from the Notion room list: "light lanes to
// spell a word"; Aaron 2026-12-22: "Go ahead and create all 3."). Four rollover lanes under the top portal spell H-A-C-K.
// A ball rolling down through a lane lights its letter; each fresh flipper press shifts the lit letters one lane that way
// (a real table's lane change). All four lit = the word's made: the way on lights (the Vault's rule), and the next ball
// down a lane is carried out that exit. The letters reset when the ball leaves.
import SpriteKit
import CoreGraphics

@MainActor
final class NlWordRoom: NlRoom {
    static let word = Array("HACK")
    /// Lane guides (x), from lane top to bottom; lane i runs between guides i and i + 1. The C lane (265-335) sits
    /// under the top portal (270-330), so no guide or post is on the portal's centre line.
    static let guides: [CGFloat] = [125, 195, 265, 335, 405]
    static let laneTop: CGFloat = 900
    static let laneBottom: CGFloat = 820
    static let rolloverY: CGFloat = 860
    static let postRadius: CGFloat = 5
    static let rolloverPoints = 500
    static let letterPoints = 1_000
    static let wordPoints = 10_000
    static let exitRideSpeed: CGFloat = 700

    private enum Tag { static let exitBase = 10 }

    private weak var cell: NlCellFloor?
    private var lit = [false, false, false, false]
    private var made: Bool { !lit.contains(false) }
    private var way: NlExit?
    private var leftArmed = true, rightArmed = true
    private var lamps: [SKShapeNode] = []
    private var letters: [SKLabelNode] = []
    private var flash: [CGFloat] = [0, 0, 0, 0]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    let targetEvents: [String: String] = [:]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for x in Self.guides {
            cell.addWall(points: [CGPoint(x: x, y: Self.laneBottom), CGPoint(x: x, y: Self.laneTop)])
            cell.addPost(at: CGPoint(x: x, y: Self.laneTop), radius: Self.postRadius)
            cell.addPost(at: CGPoint(x: x, y: Self.laneBottom), radius: Self.postRadius)
        }
        for i in 0..<4 {
            let c = CGPoint(x: (Self.guides[i] + Self.guides[i + 1]) / 2, y: Self.rolloverY)
            let lamp = SKShapeNode(circleOfRadius: 16)
            lamp.position = c
            lamp.lineWidth = 2
            lamp.zPosition = -18
            if cell.neon { lamp.blendMode = .add }
            cell.addChild(lamp)
            lamps.append(lamp)
            let l = SKLabelNode(text: String(Self.word[i]))
            l.fontName = "Menlo-Bold"
            l.fontSize = 16
            l.verticalAlignmentMode = .center
            l.position = c
            l.zPosition = -17.9
            cell.addChild(l)
            letters.append(l)
        }
        let label = SKLabelNode(text: "FLIPPERS SHIFT THE LIT LETTERS")
        label.fontName = "Menlo-Bold"
        label.fontSize = 9
        label.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.6)
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 300, y: 790)
        label.zPosition = -17.9
        cell.addChild(label)
        newGame()
    }

    func newGame() {
        lit = [false, false, false, false]
        flash = [0, 0, 0, 0]
        way = nil
        leftArmed = !(cell?.leftFlipper.isPressed ?? false)      // a flipper held as the ball comes in doesn't shift
        rightArmed = !(cell?.rightFlipper.isPressed ?? false)
        refresh()
    }

    func update(_ dt: CGFloat) {
        guard let cell else { return }
        for i in flash.indices where flash[i] > 0 { flash[i] = max(0, flash[i] - dt); if flash[i] == 0 { refresh() } }
        // Lane change: a fresh press (let go, pressed again) shifts the lit letters one lane toward that flipper's side.
        let l = cell.leftFlipper.isPressed, r = cell.rightFlipper.isPressed
        if l && leftArmed, !made { lit = Array(lit[1...]) + [lit[0]]; flash = Array(flash[1...]) + [flash[0]]; refresh() }
        if r && rightArmed, !made { lit = [lit[3]] + Array(lit[..<3]); flash = [flash[3]] + Array(flash[..<3]); refresh() }
        leftArmed = !l
        rightArmed = !r
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let p0 = ball.previousPosition, p = ball.position
        guard p0.y >= Self.rolloverY, p.y < Self.rolloverY,
              p.x > Self.guides[0], p.x < Self.guides[4] else { return }
        let i = min(3, max(0, Int((p.x - Self.guides[0]) / 70)))
        let tilted = cell.isTilted
        if made, !tilted, let exit = way ?? wayOn {                  // the word's made: this lane carries the ball out
            let path: [CGPoint]
            switch exit {
            case .left: path = [p, CGPoint(x: 150, y: 800), CGPoint(x: 70, y: 827), CGPoint(x: 14, y: 835)]
            case .right: path = [p, CGPoint(x: 450, y: 800), CGPoint(x: 530, y: 827), CGPoint(x: 586, y: 835)]
            case .top: path = [p, CGPoint(x: 300, y: 940), CGPoint(x: 300, y: 1046)]
            }
            cell.ride(ball, path: path, speed: Self.exitRideSpeed, height: NlTableLayout.rampTopHeight, release: .zero,
                      end: .room(Tag.exitBase + exit.rawValue))
            cell.sfx(.launch)
            cell.showBanner("ACCESS GRANTED · EXIT \(exit.glyph)")
            return
        }
        cell.labEvent("lane")
        cell.sfx(.lane)
        flash[i] = 0.15
        guard !tilted else { refresh(); return }
        cell.score(Self.rolloverPoints)
        if !lit[i] {
            lit[i] = true
            cell.score(Self.letterPoints)
            cell.labEvent("letter")
            if made {
                way = wayOn
                cell.score(Self.wordPoints)
                cell.showBanner("H-A-C-K · ROLL A LANE TO EXIT")
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("hack")
            } else {
                cell.showBanner(String(lit.indices.map { lit[$0] ? Self.word[$0] : "·" }))
            }
        }
        refresh()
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
        newGame()
    }

    var tagText: String { "word " + String(lit.indices.map { lit[$0] ? Self.word[$0] : "·" }) }
    var status: String? {
        made ? "H-A-C-K · ROLL A LANE" : lit.contains(true) ? String(lit.indices.map { lit[$0] ? Self.word[$0] : "·" }) : nil
    }

    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func refresh() {
        guard let cell else { return }
        for i in 0..<4 {
            let on = lit[i] || flash[i] > 0
            let col = flash[i] > 0 ? NlNeon.white : made ? NlNeon.magenta : lit[i] ? NlNeon.magenta : NlNeon.cyan
            if cell.neon {
                NlNeon.core(lamps[i], col, width: on ? 2.5 : 1.5, alpha: on ? 1 : 0.35)
                lamps[i].fillColor = on ? col.withAlphaComponent(0.35) : .clear
            } else {
                lamps[i].strokeColor = on ? NlTableScene.entryColor : NlTableScene.wireColor
            }
            letters[i].fontColor = on ? .white : (cell.neon ? NlNeon.cyan : .gray).withAlphaComponent(0.5)
        }
        let w = made ? (way ?? wayOn) : nil
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == w) }
    }

    // MARK: Labs

    #if DEBUG
    func debugPose() { lit = [true, true, false, false]; refresh() }   // T8 M9: H-A lit, C-K to go
    var shotLabMajorEvents: Set<String> { ["lane"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "lanes", y: 860)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "lane", text: "Roll through a lane"),
         PlayObjective(name: "letter", text: "Light a letter"),
         PlayObjective(name: "hack", text: "Spell H-A-C-K"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["lane"] }
    // T8 M9: measured (Shot Lab on A1 with the Word room, shotlab-neon-2026-12-24T14-17-34Z, 120 Hz): almost every
    // flip from either cradle reaches a lane; the widest windows are left 0.461–0.533 s, right 0.460–0.515 s.
    let leftShots: [(name: String, delay: Double)] = [("lane", 0.497)]
    let rightShots: [(name: String, delay: Double)] = [("lane", 0.488)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] { ["lane"] }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "hack", shots: ["lane"])] }
    #endif
}
