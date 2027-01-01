// Pinball Lab Table 08 (Neon Labyrinth): the SENTINEL room (T8 M8 v4, a Corridor; Aaron 2026-12-11 picked it from the
// room sketches, tools/nl_render_rooms_r2.py: "Love all three."). A short centre ramp (the Switchyard's) fires the ball up
// across a firing line where a SENTINEL patrols left and right. Time the ramp shot so the ball reaches the line as the
// sentinel crosses the middle: a hit or a miss sends the ball on up and down a return wire to an
// inlane. Three hits (SENTINEL DOWN) open the way on (the Vault's rule), and the next ramp shot rides out that exit. The
// sentinel comes back when the ball leaves.
import SpriteKit
import CoreGraphics

@MainActor
final class NlSentinelRoom: NlRoom {
    typealias Y = NlSwitchyardLayout
    typealias C = NlCellLayout

    // MARK: Geometry (cell coordinates)
    static let lineY: CGFloat = 820                    // the firing line the sentinel patrols
    static let patrolHalf: CGFloat = 130               // it swings x 170 … 430
    static let period: CGFloat = 2.6                   // seconds for a full there-and-back
    /// A hit: the sentinel's centre within this of the ball's line (x 300) as the ball reaches the firing line.
    static let hitHalf: CGFloat = 30
    static let hitsToClear = 3
    static let hitPoints = 5_000
    static let clearPoints = 10_000
    static let rampMinSpeed: CGFloat = 400
    static let rampRideSpeeds: ClosedRange<CGFloat> = 450...900
    static let fireSpeed: CGFloat = 700
    static let railRideSpeed: CGFloat = 700

    private enum Tag {
        static let rampTop = 1
        static let atLine = 2
        static let knockedBack = 3
        static let exitBase = 10
    }

    private weak var cell: NlCellFloor?
    private var clock: CGFloat = 0
    private var hits = 0
    private var cleared: Bool { hits >= Self.hitsToClear }
    private var sentinel: SKShapeNode?
    private var lamps: [SKShapeNode] = []
    private var railNodes: [NlExit: [SKShapeNode]] = [:]
    private var way: NlExit?
    private var flashLeft: CGFloat = 0
    /// Misses go down the left and right return wires in turn.
    private var missRight = false

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    let targetEvents: [String: String] = [:]

    #if DEBUG
    var rulesX: CGFloat?                                       // Rules Lab: the Sentinel held here
    #endif
    var sentinelX: CGFloat {
        #if DEBUG
        if let x = rulesX { return x }
        #endif
        return C.centerX + Self.patrolHalf * sin(2 * .pi * clock / Self.period)
    }

    func build(in cell: NlCellFloor) {
        self.cell = cell
        let c = C.centerX
        cell.addWall(points: Y.rampU)
        for p in Y.rampMouthPosts { cell.addPost(at: p, radius: Y.rampMouthPostRadius) }
        // The ramp's plastic above its solid low end (as the Switchyard draws it).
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
            let chev = CGMutablePath()
            var y = Y.rampUTopY + 8
            while y < Y.rampTopY - 4 {
                let h = (c - Y.rampLeftRail.last!.x) - 7
                chev.addLines(between: [CGPoint(x: c - h, y: y - 6), CGPoint(x: c, y: y + 2), CGPoint(x: c + h, y: y - 6)])
                y += 16
            }
            let n = SKShapeNode(path: chev)
            NlNeon.core(n, NlNeon.cyan, width: 1.0, alpha: 0.35)
            n.zPosition = 15.1
            cell.addChild(n)
        }
        // The firing line and the sentinel's track.
        let track = CGMutablePath()
        track.addLines(between: [CGPoint(x: c - Self.patrolHalf - 26, y: Self.lineY), CGPoint(x: c + Self.patrolHalf + 26, y: Self.lineY)])
        let trackNode = SKShapeNode(path: track)
        trackNode.lineWidth = 1
        trackNode.zPosition = 16
        if cell.neon { NlNeon.core(trackNode, NlNeon.orange, width: 1, alpha: 0.3) } else { trackNode.strokeColor = NlTableScene.exitColor.withAlphaComponent(0.3) }
        cell.addChild(trackNode)
        let tri = CGMutablePath()
        tri.addLines(between: [CGPoint(x: 0, y: -20), CGPoint(x: -24, y: 20), CGPoint(x: 24, y: 20)])
        tri.closeSubpath()
        let s = SKShapeNode(path: tri)
        s.lineWidth = 3
        s.zPosition = 17
        s.position = CGPoint(x: c, y: Self.lineY)
        if cell.neon {
            s.blendMode = .add
            s.fillColor = NlNeon.orange.withAlphaComponent(0.3)
            NlNeon.core(s, NlNeon.orange, width: 3)
            NlNeon.addHalo(to: s, NlNeon.orange, width: 14, alpha: 0.4)
        } else {
            s.strokeColor = NlTableScene.exitColor
        }
        cell.addChild(s)
        sentinel = s
        let label = SKLabelNode(text: "SENTINEL")
        label.fontName = "Menlo-Bold"
        label.fontSize = 11
        label.fontColor = (cell.neon ? NlNeon.orange : NlTableScene.exitColor).withAlphaComponent(0.75)
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: c, y: Self.lineY + 46)
        label.zPosition = 16
        cell.addChild(label)
        // The rails out (dim); the way on lights once the sentinel is down.
        for (exit, rail) in [(NlExit.left, Y.railW), (.top, Y.railN), (.right, Y.railE)] where !cell.walled.contains(exit) {
            let nodes = cell.addRails([CGPoint(x: c, y: Y.rampTopY), Y.hubCenter] + rail, halfWidth: Y.railHalfWidth, z: 14,
                                      bakeHalo: false)
            if cell.neon { nodes.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.2) } }
            railNodes[exit] = nodes
        }
        // Three hit lamps in the open lower table.
        for i in 0..<Self.hitsToClear {
            let lamp = SKShapeNode(circleOfRadius: 9)
            lamp.position = CGPoint(x: 270 + CGFloat(i) * 30, y: 505)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            if cell.neon { lamp.blendMode = .add }
            cell.addChild(lamp)
            lamps.append(lamp)
        }
        newGame()
    }

    func newGame() {
        clock = 0
        resetSentinel()
    }

    func update(_ dt: CGFloat) {
        guard let s = sentinel else { return }
        if !cleared { clock += dt }
        s.position.x = sentinelX
        if flashLeft > 0 {
            flashLeft = max(0, flashLeft - dt)
            if let cell, cell.neon { NlNeon.setColor(s, flashLeft > 0 ? NlNeon.white : NlNeon.orange) }
        }
    }

    /// A floor ball crossing into the ramp's mouth going up fast enough is taken up the ramp.
    func ballMoved(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let c = C.centerX
        let p0 = ball.previousPosition, p = ball.position
        let entryY = Y.rampMouthY + 12
        guard p0.y < entryY, p.y >= entryY, abs(p.x - c) < Y.rampMouthPosts[1].x - c,
              let v = ball.physicsBody?.velocity, v.dy >= Self.rampMinSpeed else { return }
        let speed = min(max(hypot(v.dx, v.dy) * 0.7, Self.rampRideSpeeds.lowerBound), Self.rampRideSpeeds.upperBound)
        cell.ride(ball, path: [p, CGPoint(x: c, y: Y.rampUTopY), CGPoint(x: c, y: Y.rampTopY)],
                  speed: speed, height: 0, heightEnd: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.rampTop))
        cell.score(NlPoints.ramp)
        cell.sfx(.ramp)
        cell.labEvent("gallery")
    }

    func targetHit(_ name: String) -> String { name }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        let c = C.centerX, h = NlTableLayout.rampTopHeight
        let top = CGPoint(x: c, y: Y.rampTopY)
        switch tag {
        case Tag.rampTop:
            if cleared, let exit = way ?? wayOn {          // the way is open: out along its rail
                let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
                cell.ride(ball, path: [top, Y.hubCenter] + rail, speed: Self.railRideSpeed, height: h, release: .zero,
                          end: .room(Tag.exitBase + exit.rawValue))
                cell.sfx(.launch)
            } else {                                       // fired up at the firing line
                cell.ride(ball, path: [top, CGPoint(x: c, y: Self.lineY - 20)], speed: Self.fireSpeed, height: h,
                          release: .zero, end: .room(Tag.atLine))
            }
        case Tag.atLine:
            if cleared, let exit = way ?? wayOn {          // cleared while this ball was on its way (multiball): out
                let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
                cell.ride(ball, path: [ball.position, Y.hubCenter] + rail, speed: Self.railRideSpeed, height: h,
                          release: .zero, end: .room(Tag.exitBase + exit.rawValue))
                cell.sfx(.launch)
            } else if !cleared, abs(sentinelX - c) < Self.hitHalf + 15 {
                hit(ball)
            } else {                                       // a miss: on up and down a return wire to an inlane
                sendDownWire(ball)
                cell.showBanner("MISSED")
                cell.labEvent("galleryMiss")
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
        resetSentinel()                                    // a new sentinel takes its post behind the ball
    }

    var tagText: String { "sentinel \(hits)/\(Self.hitsToClear)\(cleared ? " down" : "")" }
    var status: String? { cleared ? "SENTINEL DOWN · SHOOT THE RAMP" : hits > 0 ? "SENTINEL \(hits)/\(Self.hitsToClear)" : nil }

    // MARK: The sentinel

    private func hit(_ ball: NlBall) {
        guard let cell, !cleared else { return }
        hits += 1
        flashLeft = 0.15
        if !cell.isTilted { cell.score(Self.hitPoints) }
        cell.labEvent("sentinelHit")
        cell.sfx(.standup)
        cell.haptic(0.9)
        refreshLamps()
        if cleared {
            way = wayOn
            if !cell.isTilted { cell.score(Self.clearPoints) }
            cell.labEvent("sentinelDown")
            cell.sfx(.lanesComplete)
            cell.showBanner("SENTINEL DOWN · WAY OPEN")
            sentinel?.isHidden = true
            refreshRails()
        } else {
            cell.showBanner("SENTINEL HIT \(hits)/\(Self.hitsToClear)")
        }
        // T8 M9: off the sentinel, on up and down a return wire to an inlane, like a miss. (It was knocked back down
        // the ramp and let go at (300, 546) going straight down: the Play Lab drained it down the middle every time.)
        sendDownWire(ball)
    }

    /// On up past the firing line and down a return wire to an inlane, alternating left / right.
    private func sendDownWire(_ ball: NlBall) {
        guard let cell else { return }
        let wire = C.returnWireLeft
        var path = [ball.position, CGPoint(x: C.centerX, y: 960)] + Array(wire.dropFirst())
        if missRight { path = path.map { CGPoint(x: NlTableLayout.mirrorSum - $0.x, y: $0.y) } }
        missRight.toggle()
        cell.ride(ball, path: path, speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                  release: CGVector(dx: 0, dy: -C.wireReleaseSpeed))
        cell.sfx(.orbit)
    }

    /// The open exit the ball didn't come in by (top first, then right, then left); the way it came if that's all.
    private var wayOn: NlExit? {
        guard let cell else { return nil }
        let open = [NlExit.top, .right, .left].filter { exits.contains($0) && !cell.walled.contains($0) }
        return open.first(where: { $0 != cell.cameFrom }) ?? open.first
    }

    private func resetSentinel() {
        hits = 0
        way = nil
        flashLeft = 0
        sentinel?.isHidden = false
        if let cell, let s = sentinel, cell.neon { NlNeon.setColor(s, NlNeon.orange) }
        refreshLamps()
        refreshRails()
    }

    private func refreshLamps() {
        let neon = cell?.neon ?? false
        for (i, lamp) in lamps.enumerated() {
            let on = i < hits
            let onCol = neon ? NlNeon.orange : NlTableScene.exitColor
            let off = neon ? NlNeon.orange.withAlphaComponent(0.3) : SKColor(white: 0.3, alpha: 1)
            lamp.strokeColor = on ? onCol : off
            lamp.fillColor = on ? onCol.withAlphaComponent(0.5) : .clear
        }
    }

    private func refreshRails() {
        guard let cell else { return }
        let lit = cleared ? (way ?? wayOn) : nil
        for (exit, nodes) in railNodes {
            let on = exit == lit
            for n in nodes {
                if cell.neon {
                    NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.2)
                } else {
                    n.strokeColor = on ? NlTableScene.entryColor : NlTableScene.wireColor.withAlphaComponent(0.4)
                }
            }
        }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == lit) }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["gallery"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "ramp", y: 560)] }
    func shotLabReset() { newGame() }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "gallery", text: "Up the sentinel ramp"),
         PlayObjective(name: "sentinelHit", text: "Hit the sentinel"),
         PlayObjective(name: "sentinelDown", text: "Sentinel down (3 hits)"),
         PlayObjective(name: "exitLeft", text: "Out the left exit"),
         PlayObjective(name: "exitTop", text: "Out the top exit"),
         PlayObjective(name: "exitRight", text: "Out the right exit")]
    }
    var playLabShotObjectives: Set<String> { ["gallery", "sentinelHit", "sentinelDown"] }
    // T8 M8 v4: the Switchyard's measured ramp windows (M6 v7: left 0.522–0.621, right 0.517–0.625), the centres. The
    // robot doesn't time the sentinel, so about 1 ramp shot in 7 hits it.
    let leftShots: [(name: String, delay: Double)] = [("gallery", 0.571)]
    let rightShots: [(name: String, delay: Double)] = [("gallery", 0.571)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    func robotWanted(saveNeeds: [String]) -> [String] { ["gallery"] }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] { [PlayGoal(name: "sentinel", shots: ["gallery"])] }
    #endif
}
