// Pinball Lab Table 08 (Neon Labyrinth): the GRAVITY WELL room (T8 M8 v1, a Junction; Aaron 2026-12-11 picked it from
// the room sketches, tools/nl_render_rooms_r2.py: "Love all three."). Three COIL targets power the well: two standups
// at the sides of the upper table and one behind the well. Once powered, a floor ball rolling into the well is caught
// and orbits it while an AIM BEAM sweeps across the cell's open exits; press a flipper to fling the ball out the way
// the beam points. The coils go dark again when the ball leaves.
import SpriteKit
import CoreGraphics

@MainActor
final class NlGravityWellRoom: NlRoom {
    typealias Y = NlSwitchyardLayout                   // the light-rails out are the Switchyard's (from the hub)

    // MARK: Geometry (cell coordinates)
    /// The well sits where the Switchyard's turntable does, so the Switchyard's rails carry the ball out.
    static let well = NlSwitchyardLayout.hubCenter     // (300, 790)
    static let wellRadius: CGFloat = 18
    static let wellCatch: CGFloat = 28
    static let orbitRadius: CGFloat = 22
    static let orbitSpeed: CGFloat = 420
    /// The coils: (name, face centre, half width). Faces look down the table; each has a wall box behind it so only
    /// the front counts (the Vault's M7 v4 fix).
    static let coils: [(name: String, x: CGFloat, y: CGFloat)] = [("L", 200, 712), ("B", 300, 900), ("R", 400, 712)]
    static let coilHalf: CGFloat = 22
    static let coilDepth: CGFloat = 20
    /// How long the beam rests on each exit, and how long the well holds a ball before it lets go on its own.
    static let beamDwell: CGFloat = 0.55
    static let maxHold: CGFloat = 6.0
    static let railRideSpeed: CGFloat = 700
    static let powerPoints = 10_000
    static let flingPoints = 5_000

    private enum Tag {
        static let caught = 1
        static let orbit = 2
        static let exitBase = 10                       // + exit raw value
    }

    private weak var cell: NlCellFloor?
    private var lit: Set<String> = []
    private var powered: Bool { lit.count == Self.coils.count }
    private var lamps: [SKShapeNode] = []
    private var rings: [SKShapeNode] = []
    private var core: SKShapeNode?
    private var beams: [NlExit: SKShapeNode] = [:]
    private var railNodes: [NlExit: [SKShapeNode]] = [:]
    /// The ball the well holds (orbiting), and for how long; nil when it holds none.
    private weak var held: NlBall?
    private var holdTime: CGFloat = 0
    /// A ball let go with no way out stays un-catchable until it's clear of the well.
    private var cooling = false
    private var beamIndex = 0
    private var beamDir = 1
    private var beamClock: CGFloat = 0
    /// A flipper press counts only once it's let go and pressed again (a held cradle doesn't fling the ball).
    private var pressArmed = false

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = []
    var targetEvents: [String: String] {
        Dictionary(uniqueKeysWithValues: Self.coils.map { ($0.name, "coil\($0.name)") })
    }

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for c in Self.coils {
            let a = CGPoint(x: c.x - Self.coilHalf + 2, y: c.y), b = CGPoint(x: c.x + Self.coilHalf - 2, y: c.y)
            cell.addTarget(name: c.name, face: (a, b), normal: CGVector(dx: 0, dy: -1))
            guard let node = cell.targets.last?.body else { continue }
            // A peaked back (sides 6 high, ridge 20): a ball that comes down behind a coil rolls off it instead of
            // resting on a flat top (Play Lab 12-11, v1a: two stuck balls on the left coil's flat back).
            let roof = [CGPoint(x: c.x - Self.coilHalf, y: c.y + 1), CGPoint(x: c.x - Self.coilHalf, y: c.y + 6),
                        CGPoint(x: c.x, y: c.y + Self.coilDepth), CGPoint(x: c.x + Self.coilHalf, y: c.y + 6),
                        CGPoint(x: c.x + Self.coilHalf, y: c.y + 1)]
            let outline = CGMutablePath()
            outline.addLines(between: [CGPoint(x: c.x - Self.coilHalf, y: c.y)] + roof + [CGPoint(x: c.x + Self.coilHalf, y: c.y)])
            outline.closeSubpath()
            let box = SKShapeNode(path: outline)
            box.fillColor = (cell.neon ? NlNeon.cyan : NlTableScene.targetColor).withAlphaComponent(0.10)
            box.strokeColor = cell.neon ? NlNeon.cyan : NlTableScene.targetColor
            box.lineWidth = 2
            if cell.neon { box.blendMode = .add }
            box.zPosition = 0.1
            let back = CGMutablePath()
            back.addLines(between: roof)
            let body = SKPhysicsBody(edgeChainFrom: back)
            body.restitution = NlTableLayout.wallRestitution
            body.friction = NlTableLayout.wallFriction
            body.categoryBitMask = NlPhysicsCategory.wall
            body.collisionBitMask = NlPhysicsCategory.ball
            box.physicsBody = body
            node.addChild(box)
        }
        // The well: rings that warp the grid, and its core (orange while unpowered, magenta once powered).
        for (r, a) in [(CGFloat(95), CGFloat(0.18)), (72, 0.28), (50, 0.4), (32, 0.6)] {
            let ring = SKShapeNode(circleOfRadius: r)
            ring.position = Self.well
            ring.lineWidth = 1.2
            ring.zPosition = -18.5
            if cell.neon { NlNeon.core(ring, NlNeon.cyan, width: 1.2, alpha: a) } else { ring.strokeColor = NlTableScene.wireColor.withAlphaComponent(a) }
            cell.addChild(ring)
            rings.append(ring)
        }
        let c = SKShapeNode(circleOfRadius: Self.wellRadius)
        c.position = Self.well
        c.lineWidth = 2.5
        c.zPosition = -18
        cell.addChild(c)
        if cell.neon { NlNeon.core(c, NlNeon.orange, width: 2.5); NlNeon.addHalo(to: c, NlNeon.orange, width: 12, alpha: 0.35) }
        core = c
        let label = SKLabelNode(text: "GRAVITY WELL")
        label.fontName = "Menlo-Bold"
        label.fontSize = 11
        label.fontColor = (cell.neon ? NlNeon.cyan : NlTableScene.exitColor).withAlphaComponent(0.7)
        label.position = CGPoint(x: Self.well.x, y: Self.well.y - 112)
        label.verticalAlignmentMode = .center
        label.zPosition = -17.9
        cell.addChild(label)
        // The rails out (dim), and the aim beams from the well toward each open exit (hidden until a ball is held).
        let rails: [(NlExit, [CGPoint])] = [(.left, Y.railW), (.top, Y.railN), (.right, Y.railE)]
        for (exit, rail) in rails where !cell.walled.contains(exit) {
            let nodes = cell.addRails([Self.well] + rail, halfWidth: Y.railHalfWidth, z: 16, bakeHalo: false)
            if cell.neon { nodes.forEach { NlNeon.core($0, NlNeon.cyan, width: 1.1, alpha: 0.25) } }
            railNodes[exit] = nodes
            let path = CGMutablePath()
            path.addLines(between: [Self.well, rail[rail.count - 2]])
            let beam = SKShapeNode(path: path)
            beam.lineWidth = 3
            beam.lineCap = .round
            beam.zPosition = 17
            if cell.neon { beam.blendMode = .add; NlNeon.core(beam, NlNeon.magenta, width: 3) } else { beam.strokeColor = NlTableScene.entryColor }
            beam.isHidden = true
            cell.addChild(beam)
            beams[exit] = beam
        }
        // Three lamps in the open lower table, one per coil.
        for i in Self.coils.indices {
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
        held = nil
        cooling = false
        resetCoils()
    }

    func update(_ dt: CGFloat) {
        guard let ball = held, let cell else { return }
        holdTime += dt
        let open = openExits
        guard !open.isEmpty else { letGo(ball); return }
        // The beam: rests on each open exit in turn, back and forth (left, top, right, top, left ...).
        beamClock += dt
        if beamClock >= Self.beamDwell, open.count > 1 {
            beamClock = 0
            if !(0..<open.count).contains(beamIndex + beamDir) { beamDir = -beamDir }
            beamIndex = min(max(beamIndex + beamDir, 0), open.count - 1)
            cell.sfx(.lane)
        }
        beamIndex = min(beamIndex, open.count - 1)
        refreshBeam()
        let pressed = cell.leftFlipper.isPressed || cell.rightFlipper.isPressed
        if cell.isRobotGame {
            // The Play Lab robot can't time a press: it lets go when the beam points at its way on (or any after 1 s).
            let want = cell.robotGoal.flatMap { open.contains($0) ? $0 : nil }
            if holdTime > 0.3, want == nil ? holdTime > 1 : open[beamIndex] == want { fling(ball, by: open[beamIndex]) }
        } else if pressed && pressArmed {
            fling(ball, by: open[beamIndex])
        } else if holdTime >= Self.maxHold {
            fling(ball, by: open[beamIndex])
        }
        if !pressed { pressArmed = true }
    }

    func ballMoved(_ ball: NlBall) {
        let d = hypot(ball.position.x - Self.well.x, ball.position.y - Self.well.y)
        if cooling, ball.isOnFloor, d > Self.wellCatch + 20 { cooling = false }
        guard powered, held == nil, !cooling, ball.isOnFloor, !openExits.isEmpty, let cell, d < Self.wellCatch else { return }
        held = ball
        holdTime = 0
        beamClock = 0
        beamIndex = 0
        beamDir = 1
        pressArmed = !(cell.leftFlipper.isPressed || cell.rightFlipper.isPressed)
        cell.ride(ball, path: [ball.position, CGPoint(x: Self.well.x - Self.orbitRadius, y: Self.well.y)], speed: 300, height: 0,
                  heightEnd: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.caught))
        cell.sfx(.scoopIn)
        cell.labEvent("wellCatch")
        cell.showBanner("CAPTURED · PRESS A FLIPPER")
        refreshBeam()
    }

    func targetHit(_ name: String) -> String {
        guard Self.coils.contains(where: { $0.name == name }), !lit.contains(name) else {
            return powered ? "WELL CHARGED" : "COIL \(lit.count)/\(Self.coils.count)"
        }
        lit.insert(name)
        refreshLamps()
        if powered {
            cell?.score(Self.powerPoints)
            cell?.labEvent("wellPowered")
            cell?.sfx(.lanesComplete)
            refreshWell()
            return "GRAVITY WELL CHARGED"
        }
        return "COIL \(lit.count)/\(Self.coils.count)"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        switch tag {
        case Tag.caught, Tag.orbit:
            guard held === ball else { return }
            cell.ride(ball, path: orbitPath(from: ball.position), speed: Self.orbitSpeed, height: NlTableLayout.rampTopHeight,
                      release: .zero, end: .room(Tag.orbit))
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
        held = nil
        cooling = false
        resetCoils()                                       // the coils go dark behind the ball
    }

    var tagText: String { "well \(lit.count)/\(Self.coils.count)\(powered ? " on" : "")\(held != nil ? " held" : "")" }
    var status: String? { held != nil ? "PRESS A FLIPPER TO FLING" : nil }

    // MARK: The well

    /// The open exits in left-to-right order (the beam sweeps across them).
    private var openExits: [NlExit] {
        guard let cell else { return [] }
        return [NlExit.left, .top, .right].filter { exits.contains($0) && !cell.walled.contains($0) }
    }

    /// One lap round the well, starting from the ball's angle.
    private func orbitPath(from p: CGPoint) -> [CGPoint] {
        let a0 = atan2(p.y - Self.well.y, p.x - Self.well.x)
        return (0...16).map { k in
            let a = a0 - CGFloat(k) * .pi / 8                  // clockwise
            return CGPoint(x: Self.well.x + Self.orbitRadius * cos(a), y: Self.well.y + Self.orbitRadius * sin(a))
        }
    }

    private func fling(_ ball: NlBall, by exit: NlExit) {
        guard let cell else { return }
        held = nil
        let rail = [Y.railW, Y.railN, Y.railE][exit.rawValue]
        cell.ride(ball, path: [ball.position, Self.well] + rail, speed: Self.railRideSpeed,
                  height: NlTableLayout.rampTopHeight, release: .zero, end: .room(Tag.exitBase + exit.rawValue))
        if !cell.isTilted { cell.score(Self.flingPoints) }
        cell.sfx(.launch)
        cell.haptic(0.8)
        cell.labEvent("wellFling")
        cell.showBanner("FLING \(exit.glyph)")
        refreshBeam(fixed: exit)
    }

    /// No way out: back onto the floor, pushed clear (not caught again until it's away).
    private func letGo(_ ball: NlBall) {
        held = nil
        cooling = true
        ball.setLayer(.floor)
        ball.rampHeight = 0
        ball.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        ball.previousPosition = ball.position
        refreshBeam()
    }

    private func resetCoils() {
        lit = []
        refreshLamps()
        refreshWell()
        refreshBeam()
    }

    private func refreshLamps() {
        let neon = cell?.neon ?? false
        for (i, lamp) in lamps.enumerated() {
            let on = lit.contains(Self.coils[i].name)
            let onCol = neon ? NlNeon.magenta : SKColor(red: 0.45, green: 1, blue: 0.55, alpha: 1)
            let off = neon ? NlNeon.cyan.withAlphaComponent(0.35) : SKColor(white: 0.3, alpha: 1)
            lamp.strokeColor = on ? onCol : off
            lamp.fillColor = on ? onCol.withAlphaComponent(0.5) : .clear
        }
    }

    private func refreshWell() {
        guard let cell, let c = core else { return }
        if cell.neon {
            NlNeon.setColor(c, powered ? NlNeon.magenta : NlNeon.orange)
        } else {
            c.strokeColor = powered ? NlTableScene.entryColor : NlTableScene.exitColor
        }
        c.fillColor = (powered ? NlNeon.magenta : NlNeon.orange).withAlphaComponent(powered ? 0.35 : 0.08)
        for (i, ring) in rings.enumerated() {
            let a: CGFloat = [0.18, 0.28, 0.4, 0.6][i] * (powered ? 1.6 : 1)
            if cell.neon { NlNeon.core(ring, powered ? NlNeon.magenta : NlNeon.cyan, width: 1.2, alpha: min(a, 1)) }
        }
    }

    /// The beam on the exit it points at while a ball is held (or the exit it was flung out of); the rest hidden.
    private func refreshBeam(fixed: NlExit? = nil) {
        guard let cell else { return }
        let open = openExits
        let aim: NlExit? = fixed ?? (held != nil && !open.isEmpty ? open[min(beamIndex, open.count - 1)] : nil)
        for (exit, beam) in beams { beam.isHidden = exit != aim }
        for (exit, nodes) in railNodes {
            let on = exit == aim
            for n in nodes {
                if cell.neon {
                    NlNeon.core(n, on ? NlNeon.magenta : NlNeon.cyan, width: on ? 1.8 : 1.1, alpha: on ? 1 : 0.25)
                } else {
                    n.strokeColor = on ? NlTableScene.entryColor : NlTableScene.wireColor.withAlphaComponent(0.4)
                }
            }
        }
        for exit in NlExit.allCases { cell.setExitLit(exit, exit == aim) }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["coilL", "coilB", "coilR", "wellCatch"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "coils", y: 712)] }
    /// `-shotlab-scenario powered` sweeps with every coil lit (the well shot).
    func shotLabReset() {
        newGame()
        guard ShotLab.launchScenario == "powered" else { return }
        lit = Set(Self.coils.map(\.name))
        refreshLamps()
        refreshWell()
    }
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "coilL", text: "Light the left coil"),
         PlayObjective(name: "coilB", text: "Light the back coil (over the well)"),
         PlayObjective(name: "coilR", text: "Light the right coil"),
         PlayObjective(name: "wellPowered", text: "All three coils (GRAVITY WELL CHARGED)"),
         PlayObjective(name: "wellCatch", text: "Into the charged well"),
         PlayObjective(name: "wellFling", text: "Flung out an exit")]
    }
    var playLabShotObjectives: Set<String> { ["coilL", "coilB", "coilR", "wellPowered", "wellCatch"] }
    // T8 M8 v1: NOT MEASURED yet. Guesses from the Vault's measured windows (M6 v7): the side coils sit where its outer
    // blocks do (block1 x 222 / block4 x 378), and the back coil and the well lie on the uplink's centre line.
    // T8 M9 Shot Lab (powered, cradle, 120 Hz, 2026-12-24): coil windows ~20 ms (B ~20, far coil ~40), well 0.437–0.591.
    let leftShots: [(name: String, delay: Double)] =
        [("coilL", 0.290), ("coilB", 0.355), ("wellCatch", 0.514), ("coilR", 0.653)]
    let rightShots: [(name: String, delay: Double)] =
        [("coilR", 0.285), ("coilB", 0.351), ("wellCatch", 0.513), ("coilL", 0.655)]
    var leftShots60: [(name: String, delay: Double)] { leftShots }
    var rightShots60: [(name: String, delay: Double)] { rightShots }
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    /// The coils still dark (the back one last: it's behind the well), then the well once it's charged.
    func robotWanted(saveNeeds: [String]) -> [String] {
        powered ? ["wellCatch"] : ["L", "R", "B"].filter { !lit.contains($0) }.map { "coil\($0)" }
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        powered ? [PlayGoal(name: "well", shots: ["wellCatch"])]
            : [PlayGoal(name: "chargeWell", shots: ["L", "R", "B"].filter { !lit.contains($0) }.map { "coil\($0)" })]
    }
    #endif
}

