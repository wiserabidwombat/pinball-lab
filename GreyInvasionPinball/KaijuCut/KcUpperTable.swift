// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M3 v1: the upper table as a grey box, from the approved
// drawing (docs/TABLE13-M3-LAYOUT.png; geometry KcUpperLayout.swift, generated from tools/kc_upper.py, gap-checked
// by tools/kc_m3.py: 0 wedges).
//   - the skyline: three towers (2 balls wide, 10 pt apart) shield the Kaiju. Each takes 3 hits (staged: it gets
//     shorter and redder), then falls and opens its own channel to the Kaiju's jaw. A jaw hit raises the fallen towers
//     again, each once no ball is in its channel or slot;
//   - the subway portal behind tower C (reachable only through its slot) drops the ball under the floor to the railgun;
//   - both ramps are ridden (the scene moves the ball along the centre line): the left (subway) ramp returns to the
//     left inlane, or every 3rd one drops into the railgun; the right (mecha) ramp returns to the right inlane;
//   - the railgun (left knee) holds, sweeps and fires along an animated path at the weakest standing tower (a topple),
//     or at the jaw when no tower stands;
//   - orbits (the right one with Voltjaw's spinner), D-E-F top lanes, the Reactor pops, the Evac lock scoop, the Mecha
//     2-bank, the Power Grid 3-bank, which raises the hex shield between the flippers for 20 s.
// T13 M4 v1: the score, banners, lamps and flashers moved to the rules (KcRules): this file reports what happened
// (onEvent) and keeps the toys' own feedback (sounds, shakes, sparks). New: Apex Rex's stomp foot (a pop-up post in the
// plaza), and the railgun aims at the Kaiju when the rules say so.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

@MainActor
final class KcUpperTable {
    typealias L = KcUpperLayout

    // What the scene gives the upper table.
    /// T13 M4 v1: what happened, for the rules (KcRules scores it, says it and lights it).
    var onEvent: (KcEvent) -> Void = { _ in }
    var onSound: (MonSound) -> Void = { _ in }
    var onShake: (CGFloat) -> Void = { _ in }

    // MARK: what the rules read and set (T13 M4 v1)
    /// Towers down (fallen, or falling this frame): each opens its channel to the jaw.
    var towersDown: Int { towers.filter { $0.fallen || $0.fallPending }.count }
    /// The lowest HP of a standing tower (0 if none stands).
    var weakestTowerHP: Int { towers.filter { !$0.fallen && !$0.fallPending }.map(\.hp).min() ?? 0 }
    var railgunLoaded: Bool { railgunBall != nil }
    /// The rules: the railgun flies over the skyline at the Kaiju (in a fight); otherwise it topples the weakest tower.
    var railgunAtJaw = false
    /// Left ramps made toward the next railgun load (0, 1, 2).
    var subwayRampsTowardRailgun: Int { leftRampsMade % Self.railgunEvery }
    var scoopHolding: Bool { rides.values.contains { $0.points.count == 1 && $0.points[0] == L.scoopCentre } }
    var mechaBankLit: Bool { mechaLit.allSatisfy { $0 } }
    var hexUp: Bool { hexUntil != nil }
    private(set) var footUp = false
    private(set) var footPending = false
    /// The fallen towers rise again once their channels are clear (the rules: Tidebreaker's tide, a Kaiju beaten).
    func raiseTowers() { raiseWanted = true }
    /// Apex Rex's foot: up as soon as no ball is under it; down at once.
    func setFoot(_ up: Bool) {
        if up {
            if !footUp { footPending = true }
        } else {
            footPending = false
            footUp = false
            footNode.physicsBody = nil
            footNode.isHidden = true
        }
    }
    /// The stomp jolts every ball on the floor.
    func stompJolt(_ balls: [KcBall]) {
        for b in balls where b.isOnFloor && rides[ObjectIdentifier(b)] == nil {
            guard let body = b.physicsBody else { continue }
            body.velocity.dx += .random(in: -220...220)
            body.velocity.dy += .random(in: 150...350)
        }
    }
    /// From tools/kc_upper.py (STOMP, STOMP_R): the foot stands in the plaza, on the line to tower C.
    static let stompFoot = CGPoint(x: 284, y: 860)
    static let stompFootRadius: CGFloat = 14
    private let footNode = SKShapeNode(circleOfRadius: 14)

    /// T13 M3 v4: the ramps draw above the mood layer, so they fade with the mood instead.
    func setBrightness(_ b: CGFloat) {
        let a = 0.35 + 0.65 * b
        if abs(leftRamp.alpha - a) > 0.005 { leftRamp.alpha = a; rightRamp.alpha = a }
    }

    private weak var scene: SKScene?

    // MARK: towers
    private final class Tower {
        let rect: CGRect
        let node = SKNode()
        let body = SKNode()
        var lamps: [SKShapeNode] = []
        var hp = 3
        var fallen = false
        var fallPending = false
        var lastHit: TimeInterval = -1
        init(rect: CGRect) { self.rect = rect }
    }
    private var towers: [Tower] = []
    private var raiseWanted = false
    private static let towerHP = 3
    private static let towerHeight: CGFloat = 44

    // MARK: rides (ramps, scoop hold, subway, railgun)
    private enum RideEnd {
        case floor(CGVector)            // back on the floor with this velocity
        case railgunLoad                // into the railgun's breech
        case railgunHit(Int?)           // the railgun's shot arrives: a tower (index), or the jaw (nil)
    }
    private final class Ride {
        let ball: KcBall
        let points: [CGPoint]
        let distances: [CGFloat]
        let speed: CGFloat
        var hold: TimeInterval
        var s: CGFloat = 0
        let ramp: KcRamp?
        let lift: CGFloat              // drawn height when not on a ramp (the railgun's shot flies)
        let hidden: Bool
        let end: RideEnd
        init(ball: KcBall, points: [CGPoint], distances: [CGFloat]? = nil, speed: CGFloat, hold: TimeInterval = 0,
             ramp: KcRamp? = nil, lift: CGFloat = 0, hidden: Bool = false, end: RideEnd) {
            self.ball = ball
            self.points = points
            if let distances {
                self.distances = distances
            } else {
                var d: [CGFloat] = [0]
                for i in points.indices.dropFirst() {
                    d.append(d[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y))
                }
                self.distances = d
            }
            self.speed = speed
            self.hold = hold
            self.ramp = ramp
            self.lift = lift
            self.hidden = hidden
            self.end = end
        }
        var length: CGFloat { distances.last ?? 0 }
        func point(at s: CGFloat) -> CGPoint {
            guard points.count > 1 else { return points[0] }
            for i in 1..<points.count where distances[i] >= s {
                let t = (s - distances[i - 1]) / max(distances[i] - distances[i - 1], 0.001)
                let a = points[i - 1], b = points[i]
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            return points[points.count - 1]
        }
    }
    private var rides: [ObjectIdentifier: Ride] = [:]
    private var leftRamp: KcRamp!
    private var rightRamp: KcRamp!
    private var leftRampsMade = 0
    /// Every 3rd left ramp drops into the railgun (a placeholder for "the railgun is charged", rules M7).
    private static let railgunEvery = 3

    // MARK: railgun
    private let barrel = SKShapeNode(rectOf: CGSize(width: 46, height: 10), cornerRadius: 3)
    private static let barrelRest: CGFloat = .pi * 0.30
    private var railgunBall: KcBall?
    private var railgunAimFrom: CGFloat = .pi * 0.30
    private var railgunAimTo: CGFloat = .pi * 0.30
    private var railgunTimer: TimeInterval = 0
    private static let railgunSweep: TimeInterval = 1.4

    // MARK: targets, lanes, spinner, hex shield
    private var gridLit = [false, false, false]
    private var gridNodes: [SKShapeNode] = []
    private var mechaLit = [false, false]
    private var mechaNodes: [SKShapeNode] = []
    private var lanesLit = [false, false, false]
    private var laneNodes: [SKShapeNode] = []
    private var targetLastHit: [String: TimeInterval] = [:]
    private var spinnerNode: SKShapeNode?
    private let hexNode = SKShapeNode(circleOfRadius: L.hexShieldRadius)
    private var hexUntil: TimeInterval?
    private var hexWanted: Bool?
    private var jawNode: SKShapeNode?
    /// T13 M3 v2: the arrow inserts, pips and tower HP lamps (lit from the grey-box state until the rules).
    private(set) var inserts: KcInserts!
    /// Balls that touched a capture sensor this physics step (structural changes wait for the next update).
    private var captures: [(KcBall, String)] = []

    /// For the build tag: each tower's HP (0 = fallen) and the shots made.
    private(set) var shotsMade = 0
    var tagInfo: String {
        "T " + towers.map { $0.fallen ? "×" : "\($0.hp)" }.joined(separator: "") + " · shots \(shotsMade)"
    }

    // MARK: - Build

    init(in scene: SKScene) {
        self.scene = scene
        inserts = KcInserts(in: scene, hpLamps: L.towerHPLamps)
        buildWalls(in: scene)
        buildTowers(in: scene)
        buildChamber(in: scene)
        buildRamps(in: scene)
        buildToys(in: scene)
        footNode.position = Self.stompFoot
        footNode.fillColor = SKColor(red: 0.55, green: 0.22, blue: 0.10, alpha: 1)
        footNode.strokeColor = SKColor(red: 1, green: 0.45, blue: 0.2, alpha: 1)
        footNode.lineWidth = 2.5
        footNode.zPosition = -18.5
        footNode.isHidden = true
        scene.addChild(footNode)
        label("APEX", at: CGPoint(x: Self.stompFoot.x, y: Self.stompFoot.y - 3), size: 7, in: scene, z: -18.4)
    }

    private func wall(_ points: [CGPoint], in scene: SKScene, category: UInt32 = KcPhysicsCategory.wall,
                      color: SKColor = KcTableScene.wallColor, width: CGFloat = 3, name: String? = nil) -> SKShapeNode {
        let closed = points.count > 2 && points.first == points.last
        let path = CGMutablePath()
        if closed {
            path.addLines(between: Array(points.dropLast()))
            path.closeSubpath()
        } else {
            path.addLines(between: points)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = color
        node.lineWidth = width
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = -19.5
        node.name = name
        let body = closed ? SKPhysicsBody(edgeLoopFrom: path) : SKPhysicsBody(edgeChainFrom: path)
        body.friction = KcTableLayout.wallFriction
        body.restitution = KcTableLayout.wallRestitution
        body.categoryBitMask = category
        body.collisionBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        scene.addChild(node)
        return node
    }

    @discardableResult
    private func post(at p: CGPoint, radius r: CGFloat, in scene: SKScene, category: UInt32 = KcPhysicsCategory.wall,
                      fill: SKColor = SKColor(white: 0.85, alpha: 1), name: String? = nil,
                      restitution: CGFloat = KcTableLayout.postRestitution) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: r)
        node.position = p
        node.fillColor = fill
        node.strokeColor = KcTableScene.wallColor
        node.lineWidth = 1.5
        node.zPosition = -19
        node.name = name
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = restitution
        body.friction = 0.2
        body.categoryBitMask = category
        body.collisionBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        scene.addChild(node)
        return node
    }

    /// A sensor: the ball passes through it and reports the contact.
    @discardableResult
    private func sensor(at p: CGPoint, radius r: CGFloat, name: String, in scene: SKScene) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: r)
        node.position = p
        node.strokeColor = .clear
        node.zPosition = -19.2
        node.name = name
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.categoryBitMask = KcPhysicsCategory.rollover
        body.collisionBitMask = 0
        body.contactTestBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        scene.addChild(node)
        return node
    }

    private func label(_ text: String, at p: CGPoint, size: CGFloat = 10, color: SKColor = KcTableScene.labelColor,
                       in scene: SKScene, z: CGFloat = -18) {
        let l = SKLabelNode(text: text)
        l.fontName = "Menlo-Bold"
        l.fontSize = size
        l.fontColor = color
        l.verticalAlignmentMode = .center
        l.position = p
        l.zPosition = z
        scene.addChild(l)
    }

    private func buildWalls(in scene: SKScene) {
        for pts in [L.orbitWallL, L.orbitWallR, L.islandFaceL, L.rampWallOuterL, L.rampWallOuterR,
                    L.plazaWallL, L.plazaWallR, L.chamberRoofL, L.chamberRoofR, L.channelDividerL, L.channelDividerR,
                    L.railgun] {
            _ = wall(pts, in: scene)
        }
        // The right island's face is the Mecha 2-bank (targets) plus its short end.
        _ = wall(Array(L.islandFaceR.suffix(2)), in: scene)
        for p in [L.nosePostL, L.nosePostR] { post(at: p, radius: L.nosePostRadius, in: scene) }
        for seg in L.topLanePosts { _ = wall(seg, in: scene, width: 2 * L.topLanePostRadius) }
    }

    private func buildTowers(in scene: SKScene) {
        for (i, r) in L.towers.enumerated() {
            let t = Tower(rect: r)
            t.node.zPosition = -18.6
            scene.addChild(t.node)
            let body = SKPhysicsBody(edgeLoopFrom: CGPath(rect: r, transform: nil))
            body.categoryBitMask = KcPhysicsCategory.target
            body.collisionBitMask = KcPhysicsCategory.ball
            body.restitution = 0.35
            body.friction = 0.1
            t.body.physicsBody = body
            t.body.name = "kcTower\(i)"
            scene.addChild(t.body)
            towers.append(t)
            drawTower(t)
        }
    }

    /// The grey-box tower: its footprint plus a lighter roof lifted by its height × the table's lean. Each lost HP
    /// takes a third off its height and warms its colour; fallen, it's a dim footprint of rubble.
    private func drawTower(_ t: Tower) {
        t.node.removeAllChildren()
        let r = t.rect
        let frac = t.fallen ? 0.12 : CGFloat(t.hp) / CGFloat(Self.towerHP)
        let h = Self.towerHeight * frac * KcTableLayout.oblique
        let tint: SKColor
        switch t.fallen ? 0 : t.hp {
        case 3: tint = SKColor(red: 0.30, green: 0.38, blue: 0.55, alpha: 1)
        case 2: tint = SKColor(red: 0.55, green: 0.42, blue: 0.28, alpha: 1)
        case 1: tint = SKColor(red: 0.62, green: 0.20, blue: 0.16, alpha: 1)
        default: tint = SKColor(white: 0.18, alpha: 1)
        }
        let front = SKShapeNode(rect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.45 + h))
        front.fillColor = tint
        front.strokeColor = t.fallen ? SKColor(white: 0.4, alpha: 0.6) : SKColor(red: 0.79, green: 0.84, blue: 1, alpha: 1)
        front.lineWidth = 2
        t.node.addChild(front)
        let roof = SKShapeNode(rect: CGRect(x: r.minX, y: r.minY + r.height * 0.45 + h, width: r.width,
                                            height: r.height * 0.55))
        roof.fillColor = t.fallen ? SKColor(white: 0.12, alpha: 1) : Self.lighter(tint)
        roof.strokeColor = front.strokeColor
        roof.lineWidth = 2
        t.node.addChild(roof)
        if t.fallen {
            let rubble = SKLabelNode(text: "· · ·")
            rubble.fontName = "Menlo-Bold"
            rubble.fontSize = 14
            rubble.fontColor = SKColor(white: 0.6, alpha: 0.7)
            rubble.position = CGPoint(x: r.midX, y: r.midY - 4)
            t.node.addChild(rubble)
        }
        if let i = towers.firstIndex(where: { $0 === t }) ?? L.towers.firstIndex(of: t.rect) {
            inserts.setHP(tower: i, hp: t.hp, fallen: t.fallen)
        }
    }

    private static func lighter(_ c: SKColor) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SKColor(red: r + (1 - r) * 0.35, green: g + (1 - g) * 0.35, blue: b + (1 - b) * 0.35, alpha: a)
    }

    private func buildChamber(in scene: SKScene) {
        jawNode = post(at: L.kaijuJaw, radius: L.kaijuJawRadius, in: scene, category: KcPhysicsCategory.target,
                       fill: SKColor(red: 0.70, green: 0.15, blue: 0.17, alpha: 1), name: "kcJaw", restitution: 0.4)
        label("KAIJU", at: L.kaijuJaw, size: 11, color: .white, in: scene, z: -18.5)
        let portal = SKShapeNode(circleOfRadius: L.portalRadius)
        portal.position = L.portal
        portal.fillColor = SKColor(red: 0, green: 0.06, blue: 0.09, alpha: 1)
        portal.strokeColor = SKColor(red: 0, green: 0.9, blue: 1, alpha: 0.9)
        portal.lineWidth = 2
        portal.zPosition = -19.3
        scene.addChild(portal)
        sensor(at: L.portal, radius: 9, name: "kcPortal", in: scene)
    }

    private func buildRamps(in scene: SKScene) {
        func ramp(_ mirrored: Bool) -> KcRamp {
            let path = L.rampPath(mirrored: mirrored)
            let r = KcRamp(path: path, apexDistance: 262, mouthHalfWidth: 20, halfWidth: 18, flareLength: 40,
                           postLength: 0, ridden: true)
            scene.addChild(r)
            return r
        }
        leftRamp = ramp(false)
        rightRamp = ramp(true)
        label("SUBWAY RAMP", at: CGPoint(x: 172, y: 880), size: 8, in: scene, z: 45)
        label("MECHA RAMP", at: CGPoint(x: 396, y: 880), size: 8, in: scene, z: 45)
    }

    private func buildToys(in scene: SKScene) {
        // Reactor pops
        for (i, p) in L.bumpers.enumerated() {
            post(at: p, radius: L.bumperRadius, in: scene, category: KcPhysicsCategory.bumper,
                 fill: SKColor(red: 0.17, green: 0.42, blue: 1, alpha: 1), name: "kcBumper\(i)", restitution: 0.2)
        }
        // D-E-F lanes
        for (i, p) in L.topLaneRollovers.enumerated() {
            let lamp = SKShapeNode(circleOfRadius: 7)
            lamp.position = CGPoint(x: p.x, y: p.y - 26)
            lamp.strokeColor = SKColor(white: 0, alpha: 0.5)
            lamp.zPosition = -18.8
            scene.addChild(lamp)
            laneNodes.append(lamp)
            label(["D", "E", "F"][i], at: CGPoint(x: p.x, y: p.y + 2), size: 12,
                  color: SKColor(red: 1, green: 0.83, blue: 0.3, alpha: 0.8), in: scene)
            sensor(at: p, radius: 10, name: "kcLane\(i)", in: scene)
        }
        // Power Grid 3-bank and the Mecha 2-bank
        for (i, seg) in L.gridTargets.enumerated() {
            gridNodes.append(wall(seg, in: scene, category: KcPhysicsCategory.target,
                                  color: SKColor(red: 0.36, green: 0.95, blue: 0.9, alpha: 1), width: 6, name: "kcGrid\(i)"))
        }
        for (i, seg) in L.mechaTargets.enumerated() {
            mechaNodes.append(wall(seg, in: scene, category: KcPhysicsCategory.target,
                                   color: SKColor(red: 1, green: 0.70, blue: 0.28, alpha: 1), width: 6, name: "kcMecha\(i)"))
        }
        label("MECHA", at: CGPoint(x: 452, y: 812), size: 9, in: scene)
        label("POWER GRID", at: CGPoint(x: 466, y: 640), size: 8, in: scene)
        // Evac lock scoop
        let scoop = SKShapeNode(circleOfRadius: 13)
        scoop.position = L.scoopCentre
        scoop.fillColor = SKColor(red: 0.25, green: 0.03, blue: 0.10, alpha: 1)
        scoop.strokeColor = SKColor(red: 1, green: 0.44, blue: 0.68, alpha: 0.9)
        scoop.lineWidth = 2
        scoop.zPosition = -19.3
        scene.addChild(scoop)
        sensor(at: L.scoopCentre, radius: 12, name: "kcScoop", in: scene)
        label("EVAC", at: CGPoint(x: 104, y: 830), size: 9, in: scene)
        // Spinner (right orbit)
        let a = L.spinner[0], b = L.spinner[1]
        let spin = SKShapeNode(rectOf: CGSize(width: b.x - a.x - 8, height: 6), cornerRadius: 2)
        spin.position = CGPoint(x: (a.x + b.x) / 2, y: a.y)
        spin.fillColor = SKColor(red: 0.84, green: 0.55, blue: 1, alpha: 1)
        spin.strokeColor = .clear
        spin.zPosition = -18.7
        scene.addChild(spin)
        spinnerNode = spin
        // Railgun: the barrel turns round its pivot
        barrel.fillColor = SKColor(red: 0.89, green: 0.65, blue: 1, alpha: 1)
        barrel.strokeColor = SKColor(red: 0.36, green: 0.23, blue: 0.43, alpha: 1)
        barrel.lineWidth = 1.5
        barrel.position = L.railgunPivot
        barrel.zPosition = -18.5
        barrel.zRotation = Self.barrelRest
        // the rect is centred: shift its drawing so it turns round its back end
        barrel.path = CGPath(roundedRect: CGRect(x: -6, y: -5, width: 46, height: 10), cornerWidth: 3, cornerHeight: 3,
                             transform: nil)
        scene.addChild(barrel)
        label("RAILGUN", at: CGPoint(x: 60, y: 580), size: 8, in: scene)
        // Hex shield (pop-up): down until the Power Grid is complete
        hexNode.position = L.hexShield
        hexNode.fillColor = SKColor(red: 0.6, green: 1, blue: 0.87, alpha: 1)
        hexNode.strokeColor = KcTableScene.wallColor
        hexNode.zPosition = -18.9
        hexNode.name = "kcHex"
        hexNode.isHidden = true
        scene.addChild(hexNode)
        refreshLamps()
    }

    private func refreshLamps() {
        let on = SKColor(red: 1, green: 0.83, blue: 0.3, alpha: 1), off = SKColor(red: 0.25, green: 0.2, blue: 0.06, alpha: 1)
        for (i, n) in laneNodes.enumerated() { n.fillColor = lanesLit[i] ? on : off }
        for (i, n) in gridNodes.enumerated() {
            n.strokeColor = gridLit[i] ? .white : SKColor(red: 0.36, green: 0.95, blue: 0.9, alpha: 1)
        }
        for (i, n) in mechaNodes.enumerated() {
            n.strokeColor = mechaLit[i] ? .white : SKColor(red: 1, green: 0.70, blue: 0.28, alpha: 1)
        }
    }

    // MARK: - Game

    func reset() {
        for (_, ride) in rides { ride.ball.isHidden = false }
        rides.removeAll()
        captures.removeAll()
        railgunBall = nil
        barrel.zRotation = Self.barrelRest
        for t in towers {
            t.hp = Self.towerHP
            t.fallen = false
            t.fallPending = false
            t.body.physicsBody?.categoryBitMask = KcPhysicsCategory.target
            t.body.physicsBody?.collisionBitMask = KcPhysicsCategory.ball
            drawTower(t)
        }
        raiseWanted = false
        leftRampsMade = 0
        shotsMade = 0
        gridLit = [false, false, false]
        mechaLit = [false, false]
        lanesLit = [false, false, false]
        targetLastHit.removeAll()
        setHex(false)
        hexUntil = nil
        hexWanted = nil
        setFoot(false)
        railgunAtJaw = false
        refreshLamps()
    }

    /// A ball left the game (drained or the game was reset): drop its ride.
    func forget(_ ball: KcBall) {
        rides.removeValue(forKey: ObjectIdentifier(ball))
        if railgunBall === ball { railgunBall = nil }
    }

    func isRiding(_ ball: KcBall) -> Bool { rides[ObjectIdentifier(ball)] != nil }

    // MARK: contacts (in the physics step: velocities, score and feedback only)

    func contact(ball: KcBall, node: SKNode, at now: TimeInterval) {
        guard let name = node.name, ball.isOnFloor else { return }
        if name.hasPrefix("kcBumper") {
            kickFromBumper(ball, centre: node.position)
            onEvent(.bumper)
            onSound(.bumper)
            flash(node)
        } else if name.hasPrefix("kcTower"), let i = Int(name.dropFirst(7)) {
            hitTower(i, by: ball, at: now)
        } else if name == "kcJaw" {
            if (targetLastHit[name] ?? -1) + 0.5 < now {
                targetLastHit[name] = now
                kaijuHit(railgun: false)
            }
        } else if name.hasPrefix("kcGrid"), let i = Int(name.dropFirst(6)) {
            if hitTarget(name, at: now) { gridHit(i) }
        } else if name.hasPrefix("kcMecha"), let i = Int(name.dropFirst(7)) {
            if hitTarget(name, at: now) { mechaHit(i) }
        } else if name.hasPrefix("kcLane"), let i = Int(name.dropFirst(6)) {
            laneHit(i)
        } else if name == "kcScoop" || name == "kcPortal" {
            captures.append((ball, name))
        } else if name == "kcHex" {
            if hexUntil != nil, hexWanted == nil { onEvent(.hexSave) }
            hexWanted = false
        }
    }

    private func hitTarget(_ name: String, at now: TimeInterval) -> Bool {
        guard (targetLastHit[name] ?? -1) + 0.3 < now else { return false }
        targetLastHit[name] = now
        return true
    }

    private func kickFromBumper(_ ball: KcBall, centre: CGPoint) {
        guard let body = ball.physicsBody else { return }
        var d = CGVector(dx: ball.position.x - centre.x, dy: ball.position.y - centre.y)
        let len = max(hypot(d.dx, d.dy), 0.001)
        d = CGVector(dx: d.dx / len, dy: d.dy / len)
        let v = body.velocity
        let speed = max(hypot(v.dx, v.dy) * 0.6, 620)
        body.velocity = CGVector(dx: d.dx * speed, dy: d.dy * speed)
    }

    private func flash(_ node: SKNode) {
        node.run(.sequence([.fadeAlpha(to: 0.35, duration: 0.04), .fadeAlpha(to: 1, duration: 0.12)]))
    }

    private func hitTower(_ i: Int, by ball: KcBall, at now: TimeInterval, damage: Int = 1, railgun: Bool = false) {
        let t = towers[i]
        guard !t.fallen, !t.fallPending else { return }
        if damage == 1 {
            let v = ball.physicsBody?.velocity ?? .zero
            guard hypot(v.dx, v.dy) > 140 || ball.isHidden, t.lastHit + 0.3 < now else { return }
        }
        t.lastHit = now
        t.hp = max(0, t.hp - damage)
        onEvent(.towerHit(i))
        if t.hp == 0 {
            t.fallPending = true
            onEvent(.towerFall(i, railgun: railgun))
            onSound(.jackpot)
            onShake(5)
        } else {
            onSound(.standup)
            onShake(2)
        }
        drawTower(t)
        if let scene { Effects.burst(in: scene, at: CGPoint(x: t.rect.midX, y: t.rect.minY), color: .orange, count: 10,
                                     speed: 180, lifetime: 0.3, size: 0.25) }
    }

    private func kaijuHit(railgun: Bool) {
        onEvent(.jaw(railgun: railgun))
        onSound(.jackpot)
        onShake(7)
        if let jaw = jawNode {
            jaw.run(.sequence([.scale(to: 1.25, duration: 0.06), .scale(to: 1, duration: 0.18)]))
            if let scene { Effects.burst(in: scene, at: jaw.position, color: .red, count: 18, speed: 240) }
        }
    }

    private func gridHit(_ i: Int) {
        onEvent(.grid(i))
        onSound(.standup)
        gridLit[i] = true
        if gridLit.allSatisfy({ $0 }) {
            gridLit = [false, false, false]
            onEvent(.gridComplete)
            hexWanted = true
        }
        refreshLamps()
    }

    private func mechaHit(_ i: Int) {
        onEvent(.mecha(i))
        onSound(.standup)
        mechaLit[i] = true
        if mechaLit.allSatisfy({ $0 }) {
            mechaLit = [false, false]
            onEvent(.mechaComplete)
        }
        refreshLamps()
    }

    private func laneHit(_ i: Int) {
        guard !lanesLit[i] else { return }
        lanesLit[i] = true
        onEvent(.lane(i))
        onSound(.lane)
        if lanesLit.allSatisfy({ $0 }) {
            lanesLit = [false, false, false]
            onEvent(.lanesComplete)
            onSound(.lanesComplete)
        }
        refreshLamps()
    }

    // MARK: after the physics step: line crossings for each floor ball (shots, ramp entries, the spinner)

    func afterPhysics(_ ball: KcBall, from p0: CGPoint, now: TimeInterval) {
        guard ball.isOnFloor, let body = ball.physicsBody else { return }
        let p1 = ball.position
        guard p0 != p1 else { return }
        let up = p1.y > p0.y
        if up, crosses(p0, p1, L.leftRampEntry), body.velocity.dy > L.rampMinUpSpeed {
            startRamp(ball, left: true)
            return
        }
        if up, crosses(p0, p1, L.rightRampEntry), body.velocity.dy > L.rampMinUpSpeed {
            startRamp(ball, left: false)
            return
        }
        if up, crosses(p0, p1, L.leftOrbitLine) { shot(.orbit(left: true), .orbit) }
        if up, crosses(p0, p1, L.rightOrbitLine) { shot(.orbit(left: false), .orbit) }
        if up, crosses(p0, p1, L.skylineLine) { shot(.skyline, nil) }
        if crosses(p0, p1, L.spinner) {
            let spins = Int(min(max(abs(body.velocity.dy) / 70, 2), 30))
            onEvent(.spinner(spins))
            onSound(.spinner)
            spinnerNode?.removeAllActions()
            spinnerNode?.run(.repeat(.sequence([.scaleY(to: 0.15, duration: 0.03), .scaleY(to: 1, duration: 0.03)]),
                                     count: spins))
        }
    }

    private func shot(_ event: KcEvent, _ sound: MonSound?) {
        shotsMade += 1
        onEvent(event)
        if let sound { onSound(sound) }
    }

    private func crosses(_ p0: CGPoint, _ p1: CGPoint, _ seg: [CGPoint]) -> Bool {
        let a = seg[0], b = seg[1]
        func side(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat {
            (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x)
        }
        let d1 = side(a, b, p0), d2 = side(a, b, p1), d3 = side(p0, p1, a), d4 = side(p0, p1, b)
        return (d1 > 0) != (d2 > 0) && (d3 > 0) != (d4 > 0)
    }

    // MARK: rides

    private func begin(_ ride: Ride) {
        let ball = ride.ball
        ball.setLayer(.ride)
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.angularVelocity = 0
        ball.isHidden = ride.hidden
        rides[ObjectIdentifier(ball)] = ride
    }

    private func startRamp(_ ball: KcBall, left: Bool) {
        let ramp: KcRamp = left ? leftRamp : rightRamp
        let v = ball.physicsBody?.velocity ?? .zero
        let speed = min(max(hypot(v.dx, v.dy), 650), 1000)
        // join the centre line where the ball is (just past the entry line)
        let path = ramp.path
        var startIndex = 0
        var best = CGFloat.greatestFiniteMagnitude
        for (i, p) in path.points.enumerated() where path.distances[i] < 200 {
            let d = hypot(p.x - ball.position.x, p.y - ball.position.y)
            if d < best { best = d; startIndex = i }
        }
        var pts = Array(path.points[startIndex...])
        var dist = path.distances[startIndex...].map { $0 }
        var end: RideEnd
        shotsMade += 1
        onSound(.ramp)
        if left {
            leftRampsMade += 1
            let toRailgun = leftRampsMade % Self.railgunEvery == 0 && railgunBall == nil
            if toRailgun, let cut = pts.indices.last(where: { pts[$0].y >= L.railgunDropY && dist[$0] > 300 }) {
                pts = Array(pts[...cut])
                dist = Array(dist[...cut])
                let last = pts[pts.count - 1]
                dist.append(dist[dist.count - 1] + hypot(L.railgunPivot.x - last.x, L.railgunPivot.y - last.y))
                pts.append(L.railgunPivot)
                end = .railgunLoad
                onEvent(.ramp(left: true, toRailgun: true))
            } else {
                end = .floor(Self.exitVelocity(path))
                onEvent(.ramp(left: true, toRailgun: false))
            }
        } else {
            end = .floor(Self.exitVelocity(path))
            onEvent(.ramp(left: false, toRailgun: false))
        }
        // the ball's own position first, so it doesn't jump
        pts.insert(ball.position, at: 0)
        dist.insert(dist[0] - hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y), at: 0)
        begin(Ride(ball: ball, points: pts, distances: dist.map { $0 - dist[0] }, speed: speed, ramp: ramp, end: end))
        rampOffset[ObjectIdentifier(ball)] = dist[0]
    }
    /// Where on the ramp's own centre line a ramp ride's s = 0 is (for the drawn height).
    private var rampOffset: [ObjectIdentifier: CGFloat] = [:]

    private static func exitVelocity(_ path: KcRampPath) -> CGVector {
        let h = path.headings.last ?? -.pi / 2
        return CGVector(dx: cos(h) * 320, dy: sin(h) * 320)
    }

    /// T13 M4 v2: where a railgun shot at the jaw falls back to (the plaza, in front of tower C, clear of the foot).
    static let railgunFallBack = CGPoint(x: 284, y: 895)
    private var railgunShotBall: ObjectIdentifier?
    private var railgunQuietUntil: TimeInterval = 0
    private var clock: TimeInterval = 0

    private func capture(_ ball: KcBall, _ name: String) {
        guard ball.isOnFloor, rides[ObjectIdentifier(ball)] == nil else { return }
        if name == "kcScoop" {
            shotsMade += 1
            onEvent(.scoop)
            onSound(.scoopIn)
            let out = L.scoopOut
            begin(Ride(ball: ball, points: [L.scoopCentre], speed: 0, hold: 1.2,
                       end: .floor(CGVector(dx: out.x * 520, dy: out.y * 520))))
        } else if name == "kcPortal" {
            guard railgunBall == nil else { return }
            if railgunShotBall == ObjectIdentifier(ball), clock < railgunQuietUntil { return }   // its own shot
            onSound(.scoopIn)
            begin(Ride(ball: ball, points: L.subway, speed: 700, hold: 0.25, hidden: true, end: .railgunLoad))
        }
    }

    private func loadRailgun(_ ball: KcBall) {
        guard railgunBall == nil else {
            ball.setLayer(.floor)
            ball.isHidden = false
            ball.physicsBody?.velocity = CGVector(dx: 120, dy: -60)
            return
        }
        railgunBall = ball
        onSound(.kickback)
        onEvent(.railgunLoaded)
        railgunTimer = 0
        railgunAimFrom = barrel.zRotation
        railgunAimTo = aimAngle(for: railgunTarget())
        begin(Ride(ball: ball, points: [L.railgunPivot], speed: 0, hold: Self.railgunSweep + 0.2, end: .railgunHit(nil)))
    }

    /// The railgun's target: the jaw (nil) when the rules say so or no tower stands, else the weakest standing tower
    /// (lowest HP, left first).
    private func railgunTarget() -> Int? {
        if railgunAtJaw { return nil }
        return towers.indices.filter { !towers[$0].fallen && !towers[$0].fallPending }
            .min(by: { towers[$0].hp < towers[$1].hp })
    }

    private func targetPoint(_ i: Int?) -> CGPoint {
        guard let i else { return CGPoint(x: L.kaijuJaw.x, y: L.kaijuJaw.y - L.kaijuJawRadius - 16) }
        return CGPoint(x: towers[i].rect.midX, y: towers[i].rect.minY - 16)
    }

    private func aimAngle(for target: Int?) -> CGFloat {
        let t = targetPoint(target)
        return atan2(t.y - L.railgunPivot.y, t.x - L.railgunPivot.x)
    }

    private func fireRailgun(_ ball: KcBall) {
        railgunBall = nil
        let target = railgunTarget()
        barrel.zRotation = aimAngle(for: target)
        onSound(.upKick)
        onShake(4)
        onEvent(.railgunFired)
        var pts = [L.railgunPivot]
        if target == nil { pts.append(CGPoint(x: L.kaijuJaw.x, y: L.towers[1].minY - 16)) }   // up the centre slot
        pts.append(targetPoint(target))
        begin(Ride(ball: ball, points: pts, speed: 1500, lift: 28, end: .railgunHit(target)))
        barrel.run(.sequence([.wait(forDuration: 0.6), .rotate(toAngle: Self.barrelRest, duration: 0.5)]))
    }

    private func finish(_ ride: Ride, now: TimeInterval) {
        let ball = ride.ball
        let id = ObjectIdentifier(ball)
        rides.removeValue(forKey: id)
        rampOffset.removeValue(forKey: id)
        func land(_ v: CGVector) {
            ball.setLayer(.floor)
            ball.rampHeight = 0
            ball.isHidden = false
            ball.physicsBody?.velocity = v
        }
        switch ride.end {
        case .floor(let v):
            land(v)
            if ride.points.count == 1 { onSound(.scoopOut) }
        case .railgunLoad:
            ball.rampHeight = 0
            loadRailgun(ball)
        case .railgunHit(let target):
            if railgunBall === ball {                // the hold in the breech is over: fire
                fireRailgun(ball)
                return
            }
            // T13 M4 v2 (Aaron: "stuck in railgun charging, shooting and back to charging… loop"): a jaw shot used to
            // land behind tower C at (284, 1000), on the subway portal, which loaded the railgun again, forever. Now the
            // ball falls back over the skyline into the plaza (the drawn ball still flies), and for 2 s after a railgun
            // shot lands the portal won't take that ball.
            railgunShotBall = ObjectIdentifier(ball)
            railgunQuietUntil = now + 2
            if let target {
                hitTower(target, by: ball, at: now, damage: towers[target].hp, railgun: true)
                land(CGVector(dx: CGFloat.random(in: -60...60), dy: -260))
            } else {
                kaijuHit(railgun: true)
                let back = Self.railgunFallBack
                begin(Ride(ball: ball, points: [ball.position, back], speed: 900, lift: 28,
                           end: .floor(CGVector(dx: CGFloat.random(in: -40...40), dy: -260))))
                railgunQuietUntil = now + 2 + Double(hypot(back.x - ball.position.x, back.y - ball.position.y) / 900)
            }
        }
    }

    // MARK: - Each frame, before physics (structural changes, rides, timers)

    func step(dt: CGFloat, now: TimeInterval, balls: [KcBall]) {
        clock = now
        for (ball, name) in captures { capture(ball, name) }
        captures.removeAll()

        for (id, ride) in rides {
            let ball = ride.ball
            guard ball.parent != nil else { rides.removeValue(forKey: id); continue }
            if ride.hold > 0 {
                ride.hold -= TimeInterval(dt)
            } else {
                ride.s = min(ride.s + ride.speed * dt, ride.length)
            }
            ball.position = ride.point(at: ride.s)
            ball.physicsBody?.velocity = .zero
            if let ramp = ride.ramp {
                let s = ride.s + (rampOffset[id] ?? 0)
                ball.rampHeight = ramp.heightAlong(s)
                ball.zPosition = ramp.rideZ(at: s) + 0.5
            } else {
                ball.rampHeight = ride.lift
            }
            if ride.hold <= 0, ride.s >= ride.length { finish(ride, now: now) }
        }

        // the railgun sweeps toward its target while it holds a ball
        if railgunBall != nil {
            railgunTimer += TimeInterval(dt)
            let f = CGFloat(min(railgunTimer / Self.railgunSweep, 1))
            let e = f * f * (3 - 2 * f)
            barrel.zRotation = railgunAimFrom + (railgunAimTo - railgunAimFrom) * e
        }

        // towers: fall now (structural), rise after a Kaiju hit once their channel and slot are clear
        for t in towers where t.fallPending {
            t.fallPending = false
            t.fallen = true
            t.body.physicsBody?.categoryBitMask = KcPhysicsCategory.none
            t.body.physicsBody?.collisionBitMask = 0
            drawTower(t)
        }
        if raiseWanted {
            var still = false
            for t in towers where t.fallen {
                let r = KcTableLayout.ballRadius + 2
                let busy = balls.contains { b in
                    b.position.x > t.rect.minX - r && b.position.x < t.rect.maxX + r
                        && b.position.y > t.rect.minY - r && b.position.y < L.chamberTopY
                }
                if busy { still = true; continue }
                t.fallen = false
                t.hp = Self.towerHP
                t.body.physicsBody?.categoryBitMask = KcPhysicsCategory.target
                t.body.physicsBody?.collisionBitMask = KcPhysicsCategory.ball
                drawTower(t)
                onSound(.gate)
            }
            raiseWanted = still
        }

        // hex shield
        if let want = hexWanted {
            hexWanted = nil
            setHex(want)
            hexUntil = want ? now + 20 : nil
        }
        if let until = hexUntil, now >= until {
            hexUntil = nil
            setHex(false)
        }

        // Apex Rex's foot comes up once no ball is under it
        if footPending {
            let clear = KcTableLayout.ballRadius + Self.stompFootRadius + 2
            if !balls.contains(where: { hypot($0.position.x - Self.stompFoot.x, $0.position.y - Self.stompFoot.y) < clear }) {
                footPending = false
                footUp = true
                let body = SKPhysicsBody(circleOfRadius: Self.stompFootRadius)
                body.isDynamic = false
                body.restitution = 0.4
                body.categoryBitMask = KcPhysicsCategory.wall
                body.collisionBitMask = KcPhysicsCategory.ball
                footNode.physicsBody = body
                footNode.isHidden = false
                footNode.setScale(1.6)
                footNode.run(.scale(to: 1, duration: 0.12))
            }
        }

        inserts.update(dt: dt)
    }

    private func setHex(_ up: Bool) {
        guard up != (hexNode.physicsBody != nil) else { return }
        if up {
            let body = SKPhysicsBody(circleOfRadius: L.hexShieldRadius)
            body.isDynamic = false
            body.restitution = 0.5
            body.categoryBitMask = KcPhysicsCategory.target
            body.collisionBitMask = KcPhysicsCategory.ball
            hexNode.physicsBody = body
            hexNode.isHidden = false
            onSound(.gate)
        } else {
            hexNode.physicsBody = nil
            hexNode.isHidden = true
        }
    }

    #if DEBUG
    /// Rules Lab: a tower falls at once (as if hit out), and the left ramps made so far.
    func debugTopple(_ i: Int) {
        let t = towers[i]
        guard !t.fallen, !t.fallPending else { return }
        t.hp = 0
        t.fallPending = true
        drawTower(t)
        onEvent(.towerFall(i, railgun: false))
    }
    func debugSetLeftRamps(_ n: Int) { leftRampsMade = n }
    /// Rules Lab: a tower hit from a ball at this speed (the real hit rule: faster than 140 pt/s, 0.3 s apart).
    func debugHitTower(_ i: Int, speed: CGFloat, at now: TimeInterval) {
        let b = KcBall(at: CGPoint(x: towers[i].rect.midX, y: towers[i].rect.minY - 20))
        b.physicsBody?.velocity = CGVector(dx: 0, dy: speed)
        hitTower(i, by: b, at: now)
    }
    var debugRidingCount: Int { rides.count }
    func debugTowerHP(_ i: Int) -> Int { towers[i].fallen || towers[i].fallPending ? 0 : towers[i].hp }

    /// `-kcShotTest`: test shots from the flippers' sweet spots at 1900 pt/s, each aimed (through the point given) so its
    /// gravity arc reaches the shot (tools: the ballistic solve in docs/TABLE13-KAIJU-CLAUDE-CUT.md, M3 v1). Simulator checks.
    static let testShots: [(name: String, from: CGPoint, to: CGPoint)] = [
        ("left ramp", KcLayout.sweetRight, CGPoint(x: 320.6, y: 311.9)),
        ("skyline (tower C)", KcLayout.sweetLeft, CGPoint(x: 234.1, y: 313.7)),
        ("right ramp", KcLayout.sweetLeft, CGPoint(x: 247.4, y: 311.9)),
        ("evac scoop", KcLayout.sweetRight, CGPoint(x: 306.8, y: 308.0)),
        ("left orbit", KcLayout.sweetRight, CGPoint(x: 297.2, y: 303.9)),
        ("mecha bank", KcLayout.sweetLeft, CGPoint(x: 261.7, y: 307.8)),
        ("right orbit", KcLayout.sweetLeft, CGPoint(x: 270.8, y: 303.9)),
        ("power grid", KcLayout.sweetLeft, CGPoint(x: 281.3, y: 298.0)),
    ]
    #endif
}
