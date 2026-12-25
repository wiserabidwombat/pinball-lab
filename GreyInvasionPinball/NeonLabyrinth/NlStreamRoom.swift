// Pinball Lab Table 08 (Neon Labyrinth): the DATA STREAM room (T8 M8 v6, a Junction; Aaron 2026-12-22: "Go ahead and
// create all 3."). The Switchyard's ramp and blocks, with a current of light flowing out from the hub along one of the
// cell's open exit rails. FLOW ◄ turns the current one exit to the left (right → top → left), FLOW ► one to the right.
// A ramp shot drops the ball onto the hub and the current carries it out whichever way it's flowing. The current starts
// on the way on (the open exit the ball didn't come in by).
import SpriteKit
import CoreGraphics

@MainActor
final class NlStreamRoom: NlRoom {
    typealias Y = NlSwitchyardLayout
    typealias C = NlCellLayout

    static let flowPoints = 1_000
    static let rampMinSpeed: CGFloat = 400
    static let rampRideSpeeds: ClosedRange<CGFloat> = 450...900
    static let streamRideSpeed: CGFloat = 820
    static let chevronSpacing: CGFloat = 30
    /// The current's pulse: chevrons light in a wave running outward from the hub.
    static let pulseRate: CGFloat = 7

    private enum Tag {
        static let onHub = 1
        static let exitBase = 10
    }

    private weak var cell: NlCellFloor?
    private var flow: NlExit?
    private var phase: CGFloat = 0
    private var railNodes: [NlExit: [SKShapeNode]] = [:]
    private var chevrons: [NlExit: [SKShapeNode]] = [:]

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = [Y.switchBlockLeft, Y.switchBlockRight]
    let targetEvents = ["FLOW ◄": "switchLeft", "FLOW ►": "switchRight"]   // the Switchyard's shots (same geometry)

    func build(in cell: NlCellFloor) {
        self.cell = cell
        let c = C.centerX
        for pts in [Y.switchBlockLeft, Y.switchBlockRight, Y.rampU] { cell.addWall(points: pts) }
        for p in Y.rampMouthPosts { cell.addPost(at: p, radius: Y.rampMouthPostRadius) }
        cell.addPost(at: Y.hubCenter, radius: Y.hubBaseRadius, fill: SKColor(red: 0.08, green: 0.16, blue: 0.11, alpha: 1))
        cell.addTarget(name: "FLOW ◄", face: Y.switchLeftFace, normal: Y.switchLeftNormal)
        cell.addTarget(name: "FLOW ►", face: Y.switchRightFace, normal: Y.switchRightNormal)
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
        let disc = SKShapeNode(circleOfRadius: Y.hubTrackRadius)
        disc.position = Y.hubCenter
        disc.fillColor = SKColor(white: 0.06, alpha: 1)
        disc.lineWidth = 2
        disc.zPosition = 16
        if cell.neon { NlNeon.core(disc, NlNeon.cyan, width: 2, alpha: 0.9) } else { disc.strokeColor = NlTableScene.wireColor }
        cell.addChild(disc)
        let label = SKLabelNode(text: "DATA STREAM")
        label.fontName = "Menlo-Bold"
        label.fontSize = 11
        label.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.7)
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: c, y: Y.hubCenter.y)
        label.zPosition = 16.5
        cell.addChild(label)
        for (exit, rail) in [(NlExit.left, Y.railW), (.top, Y.railN), (.right, Y.railE)] where !cell.walled.contains(exit) {
            let nodes = cell.addRails([Y.hubCenter] + rail, halfWidth: Y.railHalfWidth, z: 15.5, bakeHalo: false)
            if cell.neon { nodes.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.2) } }
            railNodes[exit] = nodes
            chevrons[exit] = Self.chevronPoints(along: [Y.hubCenter] + rail, skip: Y.hubTrackRadius + 8).map { p, angle in
                let path = CGMutablePath()
                path.addLines(between: [CGPoint(x: -6, y: -8), CGPoint(x: 5, y: 0), CGPoint(x: -6, y: 8)])
                let n = SKShapeNode(path: path)
                n.position = p
                n.zRotation = angle
                n.lineWidth = 2.5
                n.zPosition = 15.8
                if cell.neon { n.blendMode = .add }
                cell.addChild(n)
                return n
            }
        }
        newGame()
    }

    /// Points every `chevronSpacing` along a polyline (past `skip` from its start), with the direction there.
    static func chevronPoints(along pts: [CGPoint], skip: CGFloat) -> [(CGPoint, CGFloat)] {
        var out: [(CGPoint, CGFloat)] = []
        var travelled: CGFloat = 0
        var next = skip
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            let len = hypot(b.x - a.x, b.y - a.y)
            guard len > 0 else { continue }
            let ang = atan2(b.y - a.y, b.x - a.x)
            while next <= travelled + len - 10 {
                let t = (next - travelled) / len
                out.append((CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), ang))
                next += chevronSpacing
            }
            travelled += len
        }
        return out
    }

    func newGame() {
        flow = nil
        phase = 0
        refresh()
    }

    func update(_ dt: CGFloat) {
        guard let cell else { return }
        if flow == nil || !openExits.contains(flow!) { flow = wayOn; refresh() }
        phase += dt * Self.pulseRate
        for (exit, nodes) in chevrons {
            let on = exit == flow
            for (k, n) in nodes.enumerated() {
                let wave = 0.5 + 0.5 * sin(phase - CGFloat(k) * 0.8)
                let a = on ? 0.25 + 0.75 * wave : 0.12
                if cell.neon { NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: 2.5, alpha: a) }
                else { n.strokeColor = (on ? NlTableScene.entryColor : NlTableScene.wireColor).withAlphaComponent(a) }
            }
        }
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
        if !cell.isTilted { cell.score(NlPoints.ramp) }
        cell.sfx(.ramp)
        cell.labEvent("ramp")
    }

    func targetHit(_ name: String) -> String {
        let open = openExits
        guard let cell, !open.isEmpty, !cell.isTilted else { return "NO SIGNAL" }
        let order: [NlExit] = [.left, .top, .right].filter { open.contains($0) }
        let i = order.firstIndex(of: flow ?? order[0]) ?? 0
        let step = name == "FLOW ◄" ? -1 : 1
        flow = order[min(max(i + step, 0), order.count - 1)]
        cell.score(Self.flowPoints)
        cell.sfx(.diverter)
        cell.labEvent("flow\(["Left", "Top", "Right"][flow!.rawValue])")
        refresh()
        return "FLOW \(flow!.glyph) · SHOOT THE RAMP"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        switch tag {
        case Tag.onHub:
            let exit = flow.flatMap { openExits.contains($0) ? $0 : nil } ?? wayOn
            guard let exit else {                         // nowhere to flow: drop the ball back down the ramp
                cell.ride(ball, path: [Y.hubCenter, CGPoint(x: C.centerX, y: Y.rampMouthY - 14)], speed: 650,
                          height: NlTableLayout.rampTopHeight, heightEnd: 0, release: CGVector(dx: 0, dy: -380))
                return
            }
            let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
            cell.ride(ball, path: [Y.hubCenter] + rail, speed: Self.streamRideSpeed, height: NlTableLayout.rampTopHeight,
                      release: .zero, end: .room(Tag.exitBase + exit.rawValue))
            cell.sfx(.launch)
            cell.showBanner("STREAM \(exit.glyph)")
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
        flow = nil                                          // back to the way on for the next ball in
        refresh()
    }

    var tagText: String { "flow \(flow?.glyph ?? "-")" }
    var status: String? { flow.map { "FLOW \($0.glyph) · SHOOT THE RAMP" } }

    private var openExits: [NlExit] {
        guard let cell else { return [] }
        return [NlExit.left, .top, .right].filter { exits.contains($0) && !cell.walled.contains($0) }
    }

    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func refresh() {
        guard let cell else { return }
        for (exit, nodes) in railNodes {
            let on = exit == flow
            for n in nodes {
                if cell.neon {
                    NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.2)
                } else {
                    n.strokeColor = on ? NlTableScene.entryColor : NlTableScene.wireColor.withAlphaComponent(0.4)
                }
            }
        }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == flow) }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["ramp", "switchLeft", "switchRight"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shot line", y: 590)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "switchLeft", text: "Hit FLOW ◄"),
         PlayObjective(name: "switchRight", text: "Hit FLOW ►"),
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
    /// Flowing toward the robot's goal (or no goal): the ramp; else the FLOW target that turns it that way.
    func robotWanted(saveNeeds: [String]) -> [String] {
        let order: [NlExit] = [.left, .top, .right].filter { openExits.contains($0) }
        guard let goal = cell?.robotGoal, let g = order.firstIndex(of: goal), let f = flow, let i = order.firstIndex(of: f),
              g != i else { return ["ramp"] }
        return [g < i ? "switchLeft" : "switchRight"]
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "stream", shots: robotWanted(saveNeeds: saveNeeds))] }
    #endif
}
