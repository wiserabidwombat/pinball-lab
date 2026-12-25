// Pinball Lab Table 08 (Neon Labyrinth): the LOCK room (T8 M8 v5, a Junction; from the Notion room list: "a moving target
// sweeps between exits; whichever exit it points at when hit opens"; Aaron 2026-12-19: "Let's do a few more levels so I
// can test them all together."). The Switchyard's ramp and SWITCH blocks, but the hub carries a POINTER that sweeps
// across the cell's open exits. Hit either LOCK target to lock the exit the pointer shows (it lights magenta); then a
// ramp shot rides onto the hub and out along that exit's rail. Unlocked, a ramp shot is knocked back down the ramp.
import SpriteKit
import CoreGraphics

@MainActor
final class NlLockRoom: NlRoom {
    typealias Y = NlSwitchyardLayout
    typealias C = NlCellLayout

    static let dwell: CGFloat = 0.6                    // the pointer rests on each open exit this long
    static let lockPoints = 2_000
    static let rampMinSpeed: CGFloat = 400
    static let rampRideSpeeds: ClosedRange<CGFloat> = 450...900
    static let railRideSpeed: CGFloat = 700
    static let hold: CGFloat = 0.35

    private enum Tag {
        static let onHub = 1
        static let fire = 2
        static let knockedBack = 3
        static let exitBase = 10
    }

    private weak var cell: NlCellFloor?
    private var pointerIndex = 0
    private var pointerDir = 1
    private var clock: CGFloat = 0
    private var locked: NlExit?
    private var pointer: SKShapeNode?
    private var pointerAngle: CGFloat = .pi / 2
    private var railNodes: [NlExit: [SKShapeNode]] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = [Y.switchBlockLeft, Y.switchBlockRight]
    let targetEvents = ["LOCK ◄": "switchLeft", "LOCK ►": "switchRight"]   // the Switchyard's shots (same geometry)

    func build(in cell: NlCellFloor) {
        self.cell = cell
        let c = C.centerX
        for pts in [Y.switchBlockLeft, Y.switchBlockRight, Y.rampU] { cell.addWall(points: pts) }
        for p in Y.rampMouthPosts { cell.addPost(at: p, radius: Y.rampMouthPostRadius) }
        cell.addPost(at: Y.hubCenter, radius: Y.hubBaseRadius, fill: SKColor(red: 0.08, green: 0.16, blue: 0.11, alpha: 1))
        cell.addTarget(name: "LOCK ◄", face: Y.switchLeftFace, normal: Y.switchLeftNormal)
        cell.addTarget(name: "LOCK ►", face: Y.switchRightFace, normal: Y.switchRightNormal)
        // The ramp's plastic (as the Switchyard draws it).
        let ramp = CGMutablePath()
        let left = Y.rampLeftRail.filter { $0.y >= Y.rampUTopY }
        let right = Y.rampRightRail.filter { $0.y >= Y.rampUTopY }
        ramp.addLines(between: left + right.reversed())
        ramp.closeSubpath()
        let plastic = SKShapeNode(path: ramp)
        plastic.fillColor = NlTableScene.wallColor.withAlphaComponent(0.16)
        plastic.strokeColor = NlTableScene.wallColor.withAlphaComponent(0.5)
        plastic.lineWidth = 1.5
        plastic.zPosition = 15
        cell.addChild(plastic)
        if cell.neon {
            plastic.fillColor = NlNeon.cyan.withAlphaComponent(0.07)
            NlNeon.core(plastic, NlNeon.cyan, width: 1.6, alpha: 0.9)
            cell.halos.add(ramp, NlNeon.cyan, alpha: 0.5)
        }
        // The hub disc and its pointer.
        let disc = SKShapeNode(circleOfRadius: Y.hubTrackRadius)
        disc.position = Y.hubCenter
        disc.fillColor = SKColor(white: 0.06, alpha: 1)
        disc.lineWidth = 2
        disc.zPosition = 16
        if cell.neon { NlNeon.core(disc, NlNeon.cyan, width: 2, alpha: 0.9) } else { disc.strokeColor = NlTableScene.wireColor }
        cell.addChild(disc)
        let arrow = CGMutablePath()
        arrow.addLines(between: [CGPoint(x: -10, y: -9), CGPoint(x: 36, y: 0), CGPoint(x: -10, y: 9)])
        arrow.closeSubpath()
        let p = SKShapeNode(path: arrow)
        p.position = Y.hubCenter
        p.lineWidth = 2.5
        p.zPosition = 16.5
        if cell.neon { p.blendMode = .add; NlNeon.core(p, NlNeon.orange, width: 2.5) } else { p.strokeColor = NlTableScene.exitColor }
        cell.addChild(p)
        pointer = p
        let label = SKLabelNode(text: "LOCK")
        label.fontName = "Menlo-Bold"
        label.fontSize = 11
        label.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.7)
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: c, y: Y.hubCenter.y + Y.hubTrackRadius + 14)
        label.zPosition = 16
        cell.addChild(label)
        for (exit, rail) in [(NlExit.left, Y.railW), (.top, Y.railN), (.right, Y.railE)] where !cell.walled.contains(exit) {
            let nodes = cell.addRails([Y.hubCenter] + rail, halfWidth: Y.railHalfWidth, z: 15.5, bakeHalo: false)
            if cell.neon { nodes.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.2) } }
            railNodes[exit] = nodes
        }
        newGame()
    }

    func newGame() {
        clock = 0
        pointerIndex = 0
        pointerDir = 1
        locked = nil
        refresh()
    }

    func update(_ dt: CGFloat) {
        let open = openExits
        guard !open.isEmpty else { return }
        clock += dt
        if clock >= Self.dwell, open.count > 1 {
            clock = 0
            if !(0..<open.count).contains(pointerIndex + pointerDir) { pointerDir = -pointerDir }
            pointerIndex = min(max(pointerIndex + pointerDir, 0), open.count - 1)
        }
        pointerIndex = min(pointerIndex, open.count - 1)
        let aim = locked.flatMap { open.contains($0) ? $0 : nil } ?? open[pointerIndex]   // locked: it holds there
        let target: CGFloat = [.pi, .pi / 2, 0][aim.rawValue]
        pointerAngle += (target - pointerAngle) * min(1, dt * 14)
        pointer?.zRotation = pointerAngle
    }

    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let c = C.centerX
        let p0 = ball.previousPosition, p = ball.position
        let entryY = Y.rampMouthY + 12
        guard p0.y < entryY, p.y >= entryY, abs(p.x - c) < Y.rampMouthPosts[1].x - c,
              let v = ball.physicsBody?.velocity, v.dy >= Self.rampMinSpeed else { return }
        let speed = min(max(hypot(v.dx, v.dy) * 0.7, Self.rampRideSpeeds.lowerBound), Self.rampRideSpeeds.upperBound)
        cell.ride(ball, path: [p, CGPoint(x: c, y: Y.rampUTopY), CGPoint(x: c, y: Y.rampTopY), Y.hubCenter],
                  speed: speed, height: 0, heightEnd: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.onHub))
        cell.score(NlPoints.ramp)
        cell.sfx(.ramp)
        cell.labEvent("ramp")
    }

    func targetHit(_ name: String) -> String {
        let open = openExits
        guard !open.isEmpty else { return "NO SIGNAL" }
        let exit = open[min(pointerIndex, open.count - 1)]   // the exit the sweep shows (a re-lock moves it)
        locked = exit
        cell?.score(Self.lockPoints)
        cell?.sfx(.diverter)
        cell?.labEvent("lock\(["Left", "Top", "Right"][exit.rawValue])")
        refresh()
        return "LOCKED \(exit.glyph) · SHOOT THE RAMP"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        let c = C.centerX, h = NlTableLayout.rampTopHeight, hub = Y.hubCenter
        switch tag {
        case Tag.onHub:
            cell.ride(ball, path: [hub, hub], speed: 0, height: h, release: .zero, end: .room(Tag.fire), hold: Self.hold)
            cell.sfx(.scoopIn)
        case Tag.fire:
            if let exit = locked, !cell.walled.contains(exit) {
                let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
                cell.ride(ball, path: [hub] + rail, speed: Self.railRideSpeed, height: h, release: .zero,
                          end: .room(Tag.exitBase + exit.rawValue))
                cell.sfx(.launch)
            } else {
                cell.ride(ball, path: [hub, CGPoint(x: c, y: Y.rampTopY), CGPoint(x: c, y: Y.rampUTopY),
                                       CGPoint(x: c, y: Y.rampMouthY - 14)],
                          speed: 650, height: h, heightEnd: 0, release: .zero, end: .room(Tag.knockedBack))
                cell.showBanner("NOT LOCKED · HIT A LOCK TARGET")
                cell.labEvent("derail")
            }
        case Tag.knockedBack:
            ball.setLayer(.floor)
            ball.rampHeight = 0
            ball.physicsBody?.velocity = CGVector(dx: 0, dy: -380)
            ball.previousPosition = ball.position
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
        locked = nil
        refresh()
    }

    var tagText: String { "lock \(locked?.glyph ?? "-")" }
    var status: String? { locked.map { "LOCKED \($0.glyph) · SHOOT THE RAMP" } }

    private var openExits: [NlExit] {
        guard let cell else { return [] }
        return [NlExit.left, .top, .right].filter { exits.contains($0) && !cell.walled.contains($0) }
    }

    private func refresh() {
        guard let cell else { return }
        for (exit, nodes) in railNodes {
            let on = exit == locked
            for n in nodes {
                if cell.neon {
                    NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.2)
                } else {
                    n.strokeColor = on ? NlTableScene.entryColor : NlTableScene.wireColor.withAlphaComponent(0.4)
                }
            }
        }
        if let p = pointer, cell.neon { NlNeon.setColor(p, locked == nil ? NlNeon.orange : NlNeon.magenta) }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == locked) }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["ramp", "switchLeft", "switchRight"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shot line", y: 590)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "switchLeft", text: "Hit LOCK ◄"),
         PlayObjective(name: "switchRight", text: "Hit LOCK ►"),
         PlayObjective(name: "ramp", text: "Shoot into the ramp's mouth"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["switchLeft", "switchRight", "ramp"] }
    // The Switchyard's measured windows (M6 v7), same geometry.
    let leftShots: [(name: String, delay: Double)] = [("switchLeft", 0.325), ("ramp", 0.571), ("switchRight", 0.662)]
    let rightShots: [(name: String, delay: Double)] = [("switchRight", 0.325), ("ramp", 0.571), ("switchLeft", 0.661)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    /// Locked on the way on (or anywhere open with no way on): the ramp; else either LOCK target.
    func robotWanted(saveNeeds: [String]) -> [String] {
        let goal = cell?.robotGoal.flatMap { openExits.contains($0) ? $0 : nil }
        if let locked, goal == nil || goal == locked { return ["ramp"] }
        return ["switchLeft", "switchRight"]
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "lock", shots: robotWanted(saveNeeds: saveNeeds))] }
    #endif
}
