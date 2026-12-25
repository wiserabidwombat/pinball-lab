// Pinball Lab Table 08 (Neon Labyrinth): the TOLL GATE room (T8 M8 v6, a Corridor; from the Notion room list: "spend
// points or tokens earned in earlier cells to open the exit"; Aaron 2026-12-22: "Go ahead and create all 3.").
// Every exit taken this game earns a TOKEN (NlTableScene.tokens). The toll booth sits on the centre line behind the
// Switchyard's two blocks: a ball shot up into it is held while the booth checks the toll. With enough tokens it takes
// them and carries the ball out the way on (the Vault's rule); short, it throws the ball back down. The two blocks'
// faces are TOKEN targets that earn one more each, so a player who's short is never stuck.
import SpriteKit
import CoreGraphics

@MainActor
final class NlTollRoom: NlRoom {
    typealias Y = NlSwitchyardLayout

    static let price = 3
    /// The booth: an open-bottomed box on the centre line, with a peaked roof (nothing rests on top).
    static let boothLeft: CGFloat = 255
    static let boothRight: CGFloat = 345
    static let boothBottom: CGFloat = 700
    static let boothTop: CGFloat = 790
    static let boothRidge: CGFloat = 815
    /// A ball crossing this line upward inside the booth is caught.
    static let catchY: CGFloat = 712
    static let seat = CGPoint(x: 300, y: 752)
    static let hold: CGFloat = 0.6
    static let tokenPoints = 1_000
    static let paidPoints = 5_000
    static let railRideSpeed: CGFloat = 700

    private enum Tag {
        static let seated = 1
        static let decide = 2
        static let exitBase = 10
    }

    private weak var cell: NlCellFloor?
    private var dots: [SKShapeNode] = []
    private var tokenLabel: SKLabelNode?
    private var gate: SKShapeNode?
    private var shownTokens = -1
    private var kickRight = false

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = [Y.switchBlockLeft, Y.switchBlockRight]
    let targetEvents = ["TOKEN ◄": "switchLeft", "TOKEN ►": "switchRight"]   // the Switchyard's shots (same geometry)

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [Y.switchBlockLeft, Y.switchBlockRight] { cell.addWall(points: pts) }
        for p in Y.rampMouthPosts { cell.addPost(at: p, radius: Y.rampMouthPostRadius) }
        cell.addTarget(name: "TOKEN ◄", face: Y.switchLeftFace, normal: Y.switchLeftNormal)
        cell.addTarget(name: "TOKEN ►", face: Y.switchRightFace, normal: Y.switchRightNormal)
        let l = Self.boothLeft, r = Self.boothRight, b = Self.boothBottom, t = Self.boothTop
        // The ridge sits 8 pt left of the centre line, so a ball dropped in from the top portal never balances on it.
        cell.addWall(points: [CGPoint(x: l, y: b), CGPoint(x: l, y: t), CGPoint(x: 292, y: Self.boothRidge),
                              CGPoint(x: r, y: t), CGPoint(x: r, y: b)])
        cell.addPost(at: CGPoint(x: l, y: b), radius: 4)
        cell.addPost(at: CGPoint(x: r, y: b), radius: 4)
        // The booth's gate (drawn only: orange until the toll's paid) and its scoop.
        let g = SKShapeNode()
        let gp = CGMutablePath(); gp.move(to: CGPoint(x: l + 6, y: b)); gp.addLine(to: CGPoint(x: r - 6, y: b))
        g.path = gp
        g.lineWidth = 3
        g.zPosition = -17
        if cell.neon { g.blendMode = .add }
        cell.addChild(g)
        gate = g
        let scoop = SKShapeNode(circleOfRadius: 18)
        scoop.position = Self.seat
        scoop.lineWidth = 2.5
        scoop.zPosition = -18
        if cell.neon {
            scoop.blendMode = .add
            scoop.fillColor = NlNeon.magenta.withAlphaComponent(0.25)
            NlNeon.core(scoop, NlNeon.magenta, width: 2.5)
            NlNeon.addHalo(to: scoop, NlNeon.magenta, width: 12, alpha: 0.35)
        } else {
            scoop.strokeColor = NlTableScene.entryColor
        }
        cell.addChild(scoop)
        let price = SKLabelNode(text: "TOLL: \(Self.price) TOKENS")
        price.fontName = "Menlo-Bold"
        price.fontSize = 13
        price.fontColor = (cell.neon ? NlNeon.orange : NlTableScene.exitColor).withAlphaComponent(0.9)
        price.verticalAlignmentMode = .center
        price.position = CGPoint(x: 300, y: 845)
        price.zPosition = -17.9
        cell.addChild(price)
        for i in 0..<6 {
            let d = SKShapeNode(circleOfRadius: 8)
            d.position = CGPoint(x: 300 - 2.5 * 26 + CGFloat(i) * 26, y: 905)
            d.lineWidth = 1.5
            d.zPosition = -18
            if cell.neon { d.blendMode = .add }
            cell.addChild(d)
            dots.append(d)
        }
        let tl = SKLabelNode(text: "")
        tl.fontName = "Menlo-Bold"
        tl.fontSize = 9
        tl.fontColor = (cell.neon ? NlNeon.magenta : NlTableScene.entryColor).withAlphaComponent(0.7)
        tl.verticalAlignmentMode = .center
        tl.position = CGPoint(x: 300, y: 878)
        tl.zPosition = -17.9
        cell.addChild(tl)
        tokenLabel = tl
        newGame()
    }

    func newGame() {
        shownTokens = -1
        refresh()
    }

    func update(_ dt: CGFloat) {
        if let cell, cell.tokens != shownTokens { refresh() }   // tokens are the column's (earned in other cells too)
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let p0 = ball.previousPosition, p = ball.position
        guard p0.y < Self.catchY, p.y >= Self.catchY, p.x > Self.boothLeft + 8, p.x < Self.boothRight - 8 else { return }
        cell.ride(ball, path: [p, Self.seat], speed: 400, height: 0, release: .zero, end: .room(Tag.seated))
        cell.sfx(.scoopIn)
        cell.labEvent("booth")
    }

    func targetHit(_ name: String) -> String {
        guard let cell, !cell.isTilted else { return name }
        cell.tokens += 1
        cell.score(Self.tokenPoints)
        cell.labEvent("token")
        refresh()
        return "+1 TOKEN · \(cell.tokens)/\(Self.price)"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        switch tag {
        case Tag.seated:
            cell.ride(ball, path: [Self.seat, Self.seat], speed: 0, height: 0, release: .zero, end: .room(Tag.decide),
                      hold: Self.hold)
        case Tag.decide:
            if cell.tokens >= Self.price, !cell.isTilted, let exit = wayOn {
                cell.tokens -= Self.price
                cell.score(Self.paidPoints)
                cell.labEvent("paid")
                cell.showBanner("TOLL PAID · EXIT \(exit.glyph)")
                cell.sfx(.lanesComplete)
                refresh(paid: exit)
                let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
                cell.ride(ball, path: [Self.seat, Y.hubCenter] + rail, speed: Self.railRideSpeed,
                          height: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.exitBase + exit.rawValue))
            } else {
                cell.showBanner("TOLL \(Self.price) · YOU HAVE \(cell.tokens)")
                cell.labEvent("short")
                cell.sfx(.diverter)
                kickRight.toggle()                         // thrown out to a flipper, alternating sides (not down the middle)
                cell.ride(ball, path: [Self.seat, CGPoint(x: 300, y: Self.boothBottom - 4)], speed: 500, height: 0,
                          release: CGVector(dx: kickRight ? 150 : -150, dy: -420))
            }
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
        refresh()
    }

    var tagText: String { "tokens \(cell?.tokens ?? 0)/\(Self.price)" }
    var status: String? {
        guard let cell else { return nil }
        return cell.tokens >= Self.price ? "TOLL \(Self.price) · SHOOT THE BOOTH" : "TOKENS \(cell.tokens)/\(Self.price)"
    }

    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func refresh(paid: NlExit? = nil) {
        guard let cell else { return }
        let n = cell.tokens
        shownTokens = n
        let enough = n >= Self.price
        for (i, d) in dots.enumerated() {
            let on = i < n
            let col = on ? NlNeon.magenta : NlNeon.cyan
            if cell.neon { NlNeon.core(d, col, width: 1.5, alpha: on ? 0.95 : 0.3) } else { d.strokeColor = on ? NlTableScene.entryColor : .gray }
            d.fillColor = on ? col.withAlphaComponent(0.5) : .clear
        }
        tokenLabel?.text = n > dots.count ? "YOU HAVE \(n)" : n == 0 ? "NO TOKENS · HIT THE TARGETS" : "YOU HAVE \(n)"
        if let gate {
            if cell.neon { NlNeon.core(gate, enough ? NlNeon.magenta : NlNeon.orange, width: 3) }
            else { gate.strokeColor = enough ? NlTableScene.entryColor : NlTableScene.exitColor }
        }
        let w = paid ?? (enough ? wayOn : nil)
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == w) }
    }

    // MARK: Labs

    #if DEBUG
    func debugPose() { cell?.tokens = 3; refresh() }                    // T8 M9: enough tokens to pay
    var shotLabMajorEvents: Set<String> { ["booth", "switchLeft", "switchRight"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shot line", y: 590)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "switchLeft", text: "Hit TOKEN ◄"),
         PlayObjective(name: "switchRight", text: "Hit TOKEN ►"),
         PlayObjective(name: "booth", text: "Shoot into the toll booth"),
         PlayObjective(name: "paid", text: "Pay the toll"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["switchLeft", "switchRight", "booth"] }
    // The Switchyard's measured windows (M6 v7): its ramp shot is this room's booth shot (same centre line).
    let leftShots: [(name: String, delay: Double)] = [("switchLeft", 0.325), ("booth", 0.571), ("switchRight", 0.662)]
    let rightShots: [(name: String, delay: Double)] = [("switchRight", 0.325), ("booth", 0.571), ("switchLeft", 0.661)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] {
        (cell?.tokens ?? 0) >= Self.price ? ["booth"] : ["switchLeft", "switchRight"]
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "toll", shots: robotWanted(saveNeeds: saveNeeds))] }
    #endif
}
