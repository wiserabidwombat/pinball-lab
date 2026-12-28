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
    /// T13 T1 v2: the ball in the railgun came in through the subway portal (an aimed centre-channel shot).
    private(set) var railgunFromPortal = false
    /// T13 T1 v2: the shot now flying (or just landed) was loaded through the portal: read by the rules' jaw hit.
    private(set) var railgunShotFromPortal = false
    private var portalRiders: Set<ObjectIdentifier> = []
    /// The rules: the railgun flies over the skyline at the Kaiju (in a fight); otherwise it topples the weakest tower.
    var railgunAtJaw = false
    /// Left ramps made toward the next railgun load (0, 1, 2).
    var subwayRampsTowardRailgun: Int { leftRampsMade % KcTuning.railgunEvery }
    var scoopHolding: Bool { rides.values.contains { $0.points.count == 1 && $0.points[0] == L.scoopCentre } }
    var mechaBankLit: Bool { mechaLit.allSatisfy { $0 } }
    var hexUp: Bool { hexUntil != nil }
    /// True while a Rules Lab topple reports its fall (the rules don't count it toward Evac's two-tower start).
    /// Declared in every build (always false in Release) because KcRules reads it.
    private(set) var debugToppling = false
    /// T13 M5 v1: Mecha Deployment: the right ramp's diverter sends every ball across the crossover wire to the railgun.
    var mechaRampToRailgun = false
    /// T13 M6 v1: the Omega Core is ready: every subway ramp goes to the railgun as well.
    var subwayRampToRailgun = false
    /// The railgun holds a ball, or one is already on its way in (two balls never load at once).
    var railgunBusy: Bool {
        railgunBall != nil || rides.values.contains { if case .railgunLoad = $0.end { return true }; return false }
    }
    /// Balls held in the Evac scoop (one ejects at a time).
    var scoopCount: Int { rides.values.filter { $0.points.count == 1 && $0.points[0] == L.scoopCentre }.count }
    private(set) var footUp = false
    private(set) var footPending = false
    /// The fallen towers rise again once their channels are clear (the rules: Tidebreaker's tide, a Kaiju beaten).
    func raiseTowers() { raiseWanted = true }
    /// T13 M7 v1: City Rebuild: one fallen tower rises (when no ball is in its way). False if every tower stands.
    @discardableResult
    func rebuildOne() -> Bool {
        guard towersDown > 0 else { return false }
        raiseOneWanted = true
        return true
    }
    /// T13 M7 v1: the skill shot's lane pulses (nil: none).
    var skillLane: Int? { didSet { if skillLane == nil, oldValue != nil { refreshLamps() } } }
    /// T13 M7 v1: the tilt: the hex shield drops and a ball held in the railgun falls out unfired.
    func tiltCancel() {
        hexWanted = false
        if let b = railgunBall {
            railgunBall = nil
            railgunFromPortal = false
            rides.removeValue(forKey: ObjectIdentifier(b))
            begin(Ride(ball: b, points: [b.position], speed: 0, hold: 0.05, end: .floor(CGVector(dx: 120, dy: -60))))
        }
    }
    /// T13 T1 v1: a Kaiju surfaced: the subway ramps toward the railgun count from zero again (KcTuning).
    func resetRailgunCount() { leftRampsMade = 0 }
    /// The next subway ramp loads the railgun (the skill shot's award).
    func chargeRailgun() {
        let r = leftRampsMade % KcTuning.railgunEvery
        leftRampsMade += (KcTuning.railgunEvery - 1 - r + KcTuning.railgunEvery) % KcTuning.railgunEvery
    }
    /// T13 M6 v1: Omega Protocol: every standing tower falls at once (no tower events: the rules start the mode).
    func toppleAll() {
        for t in towers where !t.fallen && !t.fallPending {
            t.hp = 0
            t.fallPending = true
            drawTower(t)
        }
    }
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
            body.velocity.dx += .random(in: -220...220, using: &labRandom)
            body.velocity.dy += .random(in: 150...350, using: &labRandom)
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
        var sprite: SKSpriteNode?          // T13 G1 v2: the rendered toy (nil: the grey-box drawing)
        var shown = -1                     // the stage on show: 3…1 standing, 0 rubble
        init(rect: CGRect) { self.rect = rect }
    }
    /// T13 G1 v2: the towers' rendered stages (tools/kc_render_towers.py): kc_tower_<L|C|R>_<3|2|1|0> intact, cracked,
    /// broken, rubble, and _rise1…3 (scaffolded, 25/50/75 % tall) played when the tide or a rebuild raises one; each
    /// with a normal map (_n) for the live lights. Box (−10, −12)–(70, 62) around the tower rect's bottom-left corner.
    private static let towerArtBox = CGRect(x: -10, y: -12, width: 80, height: 74)
    private static let towerArtNames = ["L", "C", "R"]
    private static var towerTextures: [String: SKTexture] = [:]
    private static func towerTexture(_ name: String) -> SKTexture {
        if let t = towerTextures[name] { return t }
        let t = SKTexture(imageNamed: name)
        towerTextures[name] = t
        return t
    }
    private static var hasTowerArt: Bool { UIImage(named: "kc_tower_L_3") != nil }

    /// T13 G1 v3: the Kaiju in the lair (tools/kc_render_kaiju.py): kc_kaiju_<T|V|A>_<hidden|up|hit|down> for
    /// Tidebreaker, Voltjaw and Apex Rex (submerged while no fight, the next one waiting; surfaced for the fight; a hit
    /// reaction; slumped when beaten), each with a normal map; kc_kaiju_foot is Apex Rex's stomp post. Art only: the
    /// jaw's catch post and the foot's body are unchanged. Box (−60, −34)–(60, 54) around the jaw.
    private static let kaijuArtBox = CGRect(x: -60, y: -34, width: 120, height: 88)
    private static let footArtBox = CGRect(x: -22, y: -20, width: 44, height: 46)
    private static var hasKaijuArt: Bool { UIImage(named: "kc_kaiju_T_up") != nil }
    private let kaijuSprite = SKSpriteNode()
    private var kaijuShown = ""
    private var kaijuFighting: Int?
    private var kaijuDefeated = 0
    private var kaijuDownUntil: TimeInterval = 0
    private var kaijuHitUntil: TimeInterval = 0
    private var kaijuClock: TimeInterval = 0

    /// The scene tells the lair who's fighting and how many are beaten, every frame.
    func setKaiju(fighting: Int?, defeated: Int) {
        guard Self.hasKaijuArt else { return }
        let letters = ["T", "V", "A"]
        if let was = kaijuFighting, fighting == nil, defeated > kaijuDefeated {
            kaijuDownUntil = kaijuClock + 3.0                      // beaten: slumped for a while
            kaijuDownWho = was
        }
        if fighting != nil { kaijuDownUntil = 0 }
        kaijuFighting = fighting
        kaijuDefeated = defeated
        let name: String
        if kaijuClock < kaijuDownUntil {
            name = letters[kaijuDownWho] + "_down"
        } else if let f = fighting {
            name = letters[f] + (kaijuClock < kaijuHitUntil ? "_hit" : "_up")
        } else {
            name = letters[defeated % letters.count] + "_hidden"
        }
        guard name != kaijuShown else { return }
        kaijuShown = name
        kaijuSprite.texture = Self.towerTexture("kc_kaiju_" + name)
        if kaijuSprite.normalTexture != nil { kaijuSprite.normalTexture = Self.towerTexture("kc_kaiju_" + name + "_n") }
    }
    private var kaijuDownWho = 0
    private var towers: [Tower] = []
    private var raiseWanted = false
    private var raiseOneWanted = false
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

    // T13 G1 v5: the remaining toys rendered in Blender (tools/kc_render_toys.py), each with a normal map: the railgun
    // (base, barrel, charged barrel, muzzle flash), the Evac scoop, the Power Grid and Mecha standups (lit / unlit),
    // the Reactor pops (and their hit flash), the spinner's spin frames, the D-E-F rollovers and the Hex-Shield post.
    // Art only: every physics body and sensor is the one it was. Boxes are the renderer's, in world pt.
    private static var hasToyArt: Bool { UIImage(named: "kc_pop") != nil }
    private func toyArt(_ name: String, rect: CGRect, z: CGFloat, in parent: SKNode, at origin: CGPoint = .zero,
                        lit normal: Bool = true) -> SKSpriteNode {
        let s = SKSpriteNode(texture: Self.towerTexture(name))
        s.size = rect.size
        s.position = CGPoint(x: rect.midX - origin.x, y: rect.midY - origin.y)
        s.zPosition = z
        if normal { KcLightRig.light(s, normal: name + "_n") }
        parent.addChild(s)
        return s
    }
    private var barrelArt: SKSpriteNode?
    private var barrelCharged = false
    private var gridArt: [SKSpriteNode] = []
    private var mechaArt: [SKSpriteNode] = []
    private var laneArt: [SKSpriteNode] = []
    private var spinnerFrames: [SKTexture] = []
    private var spinnerArt: SKSpriteNode?
    private let hexNode = SKShapeNode(circleOfRadius: L.hexShieldRadius)
    private var hexUntil: TimeInterval?
    private var hexWanted: Bool?
    private var jawNode: SKShapeNode?
    /// T13 M3 v2: the arrow inserts, pips and tower HP lamps (lit from the grey-box state until the rules).
    private(set) var inserts: KcInserts!
    /// Balls that touched a capture sensor this physics step (structural changes wait for the next update).
    private var captures: [(KcBall, String)] = []
    /// T13 T1 v11: a ball the scoop has just thrown out isn't taken back (by the funnel line or the scoop's sensor) until
    /// this clock time, 0.3 s after its eject. A ball the funnel took in never touched the sensor, so the eject, which
    /// starts at the sensor's centre, began a contact with it and was taken straight back in (the rules checks).
    private var scoopQuiet: [ObjectIdentifier: TimeInterval] = [:]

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
        if Self.hasKaijuArt {                                         // T13 G1 v3: the rendered foot rides the post
            footNode.fillColor = .clear; footNode.strokeColor = .clear
            let f = SKSpriteNode(texture: Self.towerTexture("kc_kaiju_foot"))
            f.size = Self.footArtBox.size
            f.position = CGPoint(x: Self.footArtBox.midX, y: Self.footArtBox.midY)
            KcLightRig.light(f, normal: "kc_kaiju_foot_n")
            footNode.addChild(f)
        }
        label("APEX", at: CGPoint(x: Self.stompFoot.x, y: Self.stompFoot.y - 3), size: 7, in: scene, z: -18.4)
    }

    private func wall(_ points: [CGPoint], in scene: SKScene, category: UInt32 = KcPhysicsCategory.wall,
                      color: SKColor = KcTableScene.wallColor, width: CGFloat = 3, name: String? = nil,
                      physics: Bool = true) -> SKShapeNode {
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
        guard physics else { scene.addChild(node); return node }      // T13 T1 v3: drawn only (a solid does the work)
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
        // T13 G1 v6: the placards (EVAC, MECHA, POWER GRID, RAILGUN, APEX, D/E/F) are printed in the bakes
        // (tools/kc_placards.py), so no floating labels over the art
        if KcTableScene.hasUpperArt { return }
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
        // T13 T1 v3: where a solid island backs a wall, the wall is drawn only: a thin edge in front of a solid
        // traps a fast ball whose centre crosses it (edge and solid push it opposite ways; the fast-shot test held one
        // still at (430, 788)). The orbit walls keep a thin edge only past the islands, (153, 910.6) → (184, 930).
        for pts in [L.orbitWallL, L.orbitWallR, L.islandFaceL, L.rampWallOuterL, L.rampWallOuterR] {
            _ = wall(pts, in: scene, physics: false)
        }
        _ = wall([CGPoint(x: 153, y: 910.62), L.orbitWallL[2]], in: scene)
        _ = wall([CGPoint(x: 415, y: 910.62), L.orbitWallR[2]], in: scene)
        for pts in [L.plazaWallL, L.plazaWallR, L.chamberRoofL, L.chamberRoofR, L.channelDividerL, L.channelDividerR,
                    L.railgun] {
            _ = wall(pts, in: scene)
        }
        // The right island's face is the Mecha 2-bank (targets) plus its short end.
        _ = wall(Array(L.islandFaceR.suffix(2)), in: scene, physics: false)
        buildSolids(in: scene)
        for p in [L.nosePostL, L.nosePostR] {
            let n = post(at: p, radius: L.nosePostRadius, in: scene)
            if KcTableScene.hasUpperArt { n.fillColor = .clear; n.strokeColor = .clear }   // T13 G1 v1: in the bake
        }
        for seg in L.topLanePosts { _ = wall(seg, in: scene, width: 2 * L.topLanePostRadius) }
    }

    private func buildTowers(in scene: SKScene) {
        for (i, r) in L.towers.enumerated() {
            let t = Tower(rect: r)
            t.node.zPosition = -18.6
            scene.addChild(t.node)
            // T13 T1 v2: a solid block, not an edge loop (a fast ball got inside one and lay there, (368, 946))
            let body = SKPhysicsBody(polygonFrom: CGPath(rect: r, transform: nil))
            body.isDynamic = false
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
        if Self.hasTowerArt, let i = towers.firstIndex(where: { $0 === t }) ?? L.towers.firstIndex(of: t.rect) {
            showTowerArt(t, index: i)
            inserts.setHP(tower: i, hp: t.hp, fallen: t.fallen)
            return
        }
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

    /// T13 G1 v2: the stage for its HP (a tower waiting to fall already shows its rubble); risen from rubble, it plays
    /// the scaffold frames up to the intact tower.
    private func showTowerArt(_ t: Tower, index i: Int) {
        let stage = (t.fallen || t.fallPending) ? 0 : max(0, min(Self.towerHP, t.hp))
        guard stage != t.shown else { return }
        let base = "kc_tower_\(Self.towerArtNames[i])_"
        let sprite: SKSpriteNode
        if let s = t.sprite { sprite = s } else {
            sprite = SKSpriteNode(texture: Self.towerTexture(base + "3"))
            let b = Self.towerArtBox
            sprite.size = b.size
            sprite.position = CGPoint(x: t.rect.minX + b.midX, y: t.rect.minY + b.midY)
            KcLightRig.light(sprite, normal: base + "3_n")
            t.node.removeAllChildren()
            t.node.addChild(sprite)
            t.sprite = sprite
        }
        let lit = sprite.normalTexture != nil
        func set(_ name: String) {
            sprite.texture = Self.towerTexture(base + name)
            if lit { sprite.normalTexture = Self.towerTexture(base + name + "_n") }
        }
        sprite.removeAction(forKey: "rise")
        if t.shown == 0 && stage == Self.towerHP {
            var steps: [SKAction] = []
            for f in ["rise1", "rise2", "rise3", "3"] {
                steps.append(.run { set(f) })
                if f != "3" { steps.append(.wait(forDuration: 0.14)) }
            }
            sprite.run(.sequence(steps), withKey: "rise")
        } else {
            set("\(stage)")
        }
        t.shown = stage
    }

    private static func lighter(_ c: SKColor) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SKColor(red: r + (1 - r) * 0.35, green: g + (1 - g) * 0.35, blue: b + (1 - b) * 0.35, alpha: a)
    }

    private func buildChamber(in scene: SKScene) {
        jawNode = post(at: L.kaijuJaw, radius: L.kaijuJawRadius, in: scene, category: KcPhysicsCategory.target,
                       fill: SKColor(red: 0.70, green: 0.15, blue: 0.17, alpha: 1), name: "kcJaw", restitution: 0.4)
        if Self.hasKaijuArt {
            jawNode?.fillColor = .clear; jawNode?.strokeColor = .clear
            kaijuSprite.texture = Self.towerTexture("kc_kaiju_T_hidden")
            kaijuSprite.size = Self.kaijuArtBox.size
            kaijuSprite.position = CGPoint(x: L.kaijuJaw.x + Self.kaijuArtBox.midX,
                                           y: L.kaijuJaw.y + Self.kaijuArtBox.midY - 14)   // kept under the roof's peak
            kaijuSprite.zPosition = -18.55
            KcLightRig.light(kaijuSprite, normal: "kc_kaiju_T_hidden_n")
            scene.addChild(kaijuSprite)
            kaijuShown = "T_hidden"
        } else {
            label("KAIJU", at: L.kaijuJaw, size: 11, color: .white, in: scene, z: -18.5)
        }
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
        // T13 G1 v4: the clear polycarbonate ramps rendered in Blender (tools/kc_render_ramps.py) from this same path and
        // height profile: the ramp over floor balls and under a riding one (z 29.5; the floor and towers show through
        // it), its soft shadow on the playfield under the toys (z −18.65). The drawn tube goes; the ride is unchanged.
        if UIImage(named: "kc_ramp_subway") != nil {
            for (r, name, rect) in [(leftRamp, "subway", CGRect(x: 34, y: 457, width: 199, height: 616)),
                                    (rightRamp, "mecha", CGRect(x: 351, y: 457, width: 199, height: 616))] {
                r?.removeAllChildren()
                for (suffix, z) in [("", CGFloat(29.5)), ("_lo", CGFloat(-18.65))] {
                    let art = SKSpriteNode(texture: SKTexture(imageNamed: "kc_ramp_" + name + suffix))
                    art.size = rect.size
                    art.position = CGPoint(x: rect.midX, y: rect.midY)
                    art.zPosition = z
                    scene.addChild(art)
                }
            }
        } else {
            label("SUBWAY RAMP", at: CGPoint(x: 172, y: 880), size: 8, in: scene, z: 45)
            label("MECHA RAMP", at: CGPoint(x: 396, y: 880), size: 8, in: scene, z: 45)
        }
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
            let n = wall(seg, in: scene, category: KcPhysicsCategory.target,
                         color: SKColor(red: 1, green: 0.70, blue: 0.28, alpha: 1), width: 6, name: "kcMecha\(i)")
            // T13 T1 v3: each Mecha target is a solid block 10 pt deep, the island's solid right behind it
            let path = CGMutablePath()
            path.addLines(between: Self.mechaQuads[i])
            path.closeSubpath()
            let body = SKPhysicsBody(polygonFrom: path)
            body.isDynamic = false
            body.friction = KcTableLayout.wallFriction
            body.restitution = KcTableLayout.wallRestitution
            body.categoryBitMask = KcPhysicsCategory.target
            body.collisionBitMask = KcPhysicsCategory.ball
            n.physicsBody = body
            mechaNodes.append(n)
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
        if Self.hasToyArt { addToyArt(in: scene) }
        refreshLamps()
    }

    private func addToyArt(in scene: SKScene) {
        func clear(_ n: SKShapeNode?) { n?.fillColor = .clear; n?.strokeColor = .clear }
        // the railgun: its base on the floor, the barrel riding the turning node (pivot at the node's origin)
        let p = L.railgunPivot
        _ = toyArt("kc_rail_base", rect: CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 46), z: -18.55, in: scene)
        clear(barrel)
        barrelArt = toyArt("kc_rail_barrel", rect: CGRect(x: -12, y: -11, width: 64, height: 22), z: 0.01, in: barrel)
        // the scoop
        for n in scene.children where (n as? SKShapeNode)?.position == L.scoopCentre && n.zPosition == -19.3 {
            clear(n as? SKShapeNode)
        }
        let sc = L.scoopCentre
        _ = toyArt("kc_scoop", rect: CGRect(x: sc.x - 24, y: sc.y - 24, width: 48, height: 50), z: -19.25, in: scene)
        // the standups
        func segRect(_ seg: [CGPoint]) -> CGRect {
            let xs = seg.map(\.x), ys = seg.map(\.y)
            return CGRect(x: xs.min()! - 14, y: ys.min()! - 14, width: xs.max()! - xs.min()! + 28,
                          height: ys.max()! - ys.min()! + 34)
        }
        gridArt = L.gridTargets.enumerated().map { toyArt("kc_target_grid\($0.offset)", rect: segRect($0.element), z: -18.7, in: scene) }
        mechaArt = L.mechaTargets.enumerated().map { toyArt("kc_target_mecha\($0.offset)", rect: segRect($0.element), z: -18.7, in: scene) }
        // the pops: the art rides each post (so the hit fade still applies)
        for n in scene.children where n.name?.hasPrefix("kcBumper") == true {
            clear(n as? SKShapeNode)
            let a = toyArt("kc_pop", rect: CGRect(x: -30, y: -30, width: 60, height: 64), z: 0.01, in: n)
            a.name = "popArt"
        }
        // the spinner's frames
        clear(spinnerNode)
        spinnerNode?.setScale(1)
        let a = L.spinner[0], b = L.spinner[1]
        spinnerFrames = (0..<6).map { Self.towerTexture("kc_spinner_\($0)") }
        spinnerArt = toyArt("kc_spinner_0", rect: CGRect(x: a.x - 8, y: a.y - 16, width: b.x - a.x + 16, height: 38),
                            z: -18.7, in: scene)
        // the D-E-F rollovers and their lamps (the round insert)
        for (i, r) in L.topLaneRollovers.enumerated() {
            _ = toyArt("kc_rollover", rect: CGRect(x: r.x - 10, y: r.y - 14, width: 20, height: 30), z: -18.85, in: scene)
            let lamp = SKSpriteNode(texture: Self.towerTexture("kc_insert_round_off"))
            lamp.size = CGSize(width: 16, height: 16)
            lamp.position = .zero
            laneNodes[i].addChild(lamp)
            laneArt.append(lamp)
        }
        // the Hex-Shield post rides its node (shown and hidden with it)
        clear(hexNode)
        _ = toyArt("kc_hex", rect: CGRect(x: -16, y: -16, width: 32, height: 38), z: 0.01, in: hexNode)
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
        if Self.hasToyArt {
            for (i, a) in gridArt.enumerated() {
                gridNodes[i].strokeColor = .clear
                setTex(a, "kc_target_grid\(i)" + (gridLit[i] ? "_lit" : ""))
            }
            for (i, a) in mechaArt.enumerated() {
                mechaNodes[i].strokeColor = .clear
                setTex(a, "kc_target_mecha\(i)" + (mechaLit[i] ? "_lit" : ""))
            }
            for (i, a) in laneArt.enumerated() {
                laneNodes[i].fillColor = .clear; laneNodes[i].strokeColor = .clear
                a.texture = Self.towerTexture(lanesLit[i] ? "kc_insert_round_on" : "kc_insert_round_off")
            }
        }
    }
    private func setTex(_ s: SKSpriteNode, _ name: String) {
        s.texture = Self.towerTexture(name)
        if s.normalTexture != nil { s.normalTexture = Self.towerTexture(name + "_n") }
    }

    // MARK: - Game

    func reset() {
        for (_, ride) in rides { ride.ball.isHidden = false }
        rides.removeAll()
        captures.removeAll()
        railgunBall = nil
        railgunFromPortal = false
        railgunShotFromPortal = false
        portalRiders.removeAll()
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
        raiseOneWanted = false
        skillLane = nil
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
        portalRiders.remove(ObjectIdentifier(ball))
        if railgunBall === ball { railgunBall = nil; railgunFromPortal = false }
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
        if let art = node.childNode(withName: "popArt") as? SKSpriteNode {          // T13 G1 v5: the cap flashes
            art.removeAction(forKey: "flash")
            art.run(.sequence([.run { self.setTex(art, "kc_pop_lit") }, .wait(forDuration: 0.12),
                               .run { self.setTex(art, "kc_pop") }]), withKey: "flash")
            return
        }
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
        kaijuHitUntil = kaijuClock + 0.35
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
        // T13 T1 v11: the Evac scoop's front line (see scoopFunnel)
        if (scoopQuiet[ObjectIdentifier(ball)] ?? 0) < clock, scoopFunnel(p0, p1, ball.previousVelocity) {        // the speed before this step: a lip may have bounced it
            captures.append((ball, "kcScoop"))
            return
        }
        // T13 T1 v5: the mouth's front line, below the nose post's lip (see mouthEntry)
        if up, body.velocity.dy > L.rampMinUpSpeed, let left = mouthEntry(p0, p1, body.velocity) {
            startRamp(ball, left: left)
            return
        }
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
            if let art = spinnerArt, !spinnerFrames.isEmpty {
                art.removeAllActions()
                art.run(.sequence([.repeat(.animate(with: spinnerFrames, timePerFrame: 0.025), count: spins),
                                   .setTexture(spinnerFrames[0])]))
            } else {
                spinnerNode?.removeAllActions()
                spinnerNode?.run(.repeat(.sequence([.scaleY(to: 0.15, duration: 0.03), .scaleY(to: 1, duration: 0.03)]),
                                         count: spins))
            }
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
            let toRailgun = (leftRampsMade % KcTuning.railgunEvery == 0 || subwayRampToRailgun) && !railgunBusy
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
        } else if mechaRampToRailgun, !railgunBusy,
                  let cut = pts.indices.last(where: { dist[$0] <= Self.rampApex }) {
            // T13 M5 v1: up to the apex, then across the crossover wire over the skyline to the railgun
            pts = Array(pts[...cut])
            dist = Array(dist[...cut])
            let last = pts[pts.count - 1]
            dist.append(dist[dist.count - 1] + hypot(L.railgunPivot.x - last.x, L.railgunPivot.y - last.y))
            pts.append(L.railgunPivot)
            end = .railgunLoad
            onEvent(.ramp(left: false, toRailgun: true))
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
    /// The ramps' top (distance along the centre line), where the mecha diverter sits.
    /// T13 T1 v5: each ramp's mouth gets a front line at y 772, below its nose post (the lab: 109 of the expert aims
    /// that were heading at the subway ramp's mouth turned back off its right lip, the post at (234, 795), and the
    /// x 153 wall turned back the ones heading up-left). A ball crossing it going up, whose line would reach y 800
    /// between the mouth's two lips (x 160–226 on the left, mirrored on the right), starts the ride there: a ball
    /// grazing either lip is taken in, not bounced out. A ball heading for the skyline (past x 226 at y 800) isn't.
    /// The old entry line at y 860 stays for balls that come in slowly. Kc.mouthY moves the line; 0 turns it off.
    static var mouthY: CGFloat { KcTuning.mouthY }

    /// T13 T1 v11: the Evac scoop's funnel (the lab: an 8 ms window from a trapped ball; the mouth is 40 pt between its
    /// lips, so a ball's centre had ~10 pt to go in clean). A line `Kc.scoopFunnel` pt (20) in front of the mouth,
    /// parallel to it: a ball crossing it going in (> 60 pt/s into the pocket, by its speed before the step, since a
    /// lip may already have bounced it) whose line meets the mouth between its two lip corners, or up to
    /// `Kc.scoopLip` pt (10) past either (the ball still over the opening), is taken into the scoop there, so a ball
    /// that would clip a lip goes in instead of bouncing out.
    /// The pocket, its walls and the art are as they were. 0 turns it off.
    private func scoopFunnel(_ p0: CGPoint, _ p1: CGPoint, _ v: CGVector) -> Bool {
        let off = KcTuning.scoopFunnel
        guard off > 0 else { return false }
        let a = L.scoopMouth[0], b = L.scoopMouth[1]
        let ex = b.x - a.x, ey = b.y - a.y
        let len = hypot(ex, ey)
        let n = CGVector(dx: ey / len, dy: -ex / len)                    // out of the pocket, toward the playfield
        let fa = CGPoint(x: a.x + n.dx * off, y: a.y + n.dy * off)
        let d0 = (p0.x - fa.x) * n.dx + (p0.y - fa.y) * n.dy, d1 = (p1.x - fa.x) * n.dx + (p1.y - fa.y) * n.dy
        guard d0 > 0, d1 <= 0 else { return false }                      // crossed the front line, going in
        let vin = -(v.dx * n.dx + v.dy * n.dy)
        guard vin > 60 else { return false }
        let t = d0 / (d0 - d1)
        let c = CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
        let k = off / vin                                                 // time on to the mouth line
        let m = CGPoint(x: c.x + v.dx * k, y: c.y + v.dy * k)
        let s = ((m.x - a.x) * ex + (m.y - a.y) * ey) / (len * len)
        let s0 = ((c.x - fa.x) * ex + (c.y - fa.y) * ey) / (len * len)
        let lip = KcTuning.scoopLip / len
        return s >= -lip && s <= 1 + lip && s0 > -0.6 && s0 < 1.6
    }
    static let mouthSpanL: ClosedRange<CGFloat> = 160...226
    private func mouthEntry(_ p0: CGPoint, _ p1: CGPoint, _ v: CGVector) -> Bool? {
        let y = Self.mouthY
        guard y > 0, p0.y < y, p1.y >= y, v.dy > 0 else { return nil }
        let t = (y - p0.y) / (p1.y - p0.y)
        let x = p0.x + (p1.x - p0.x) * t
        let x800 = x + v.dx / v.dy * (800 - y)
        let span = Self.mouthSpanL
        if span.contains(x), span.contains(x800) { return true }
        let m = 2 * KcLayout.centerX
        if span.contains(m - x), span.contains(m - x800) { return false }
        return nil
    }

    static let rampApex: CGFloat = 262

    private static func exitVelocity(_ path: KcRampPath) -> CGVector {
        let h = path.headings.last ?? -.pi / 2
        return CGVector(dx: cos(h) * 320, dy: sin(h) * 320)
    }

    /// T13 M4 v2: where a railgun shot at the jaw falls back to (the plaza, in front of tower C, clear of the foot).
    static let railgunFallBack = CGPoint(x: 284, y: 895)
    private var railgunShotBall: ObjectIdentifier?
    private var railgunQuietUntil: TimeInterval = 0
    private var clock: TimeInterval = 0

    // MARK: - T13 T1 v2: solid islands, grid strip and towers

    /// The islands were closed outlines of thin edges (the Mecha bank and the Evac scoop's back are their faces), and
    /// the lab traced how balls got in: fast shots (1,500–2,800 pt/s, 12–24 pt a physics step, 3+ balls in play) went
    /// straight through the Mecha face. Now each island is filled with solid convex polygons behind its edges, so a
    /// ball that slips past an edge meets a body it can't cross. The Mecha face's solid sits 2 pt behind the targets,
    /// so their thin edges still take the hit first (the contacts score). The towers are solid blocks too. (The Power
    /// Grid's strip to the side wall is 2.5–9.7 pt wide, too narrow for a ball, and the plunger lane is behind it.)
    /// T13 T1 v3: the Mecha targets as blocks (each 10 pt deep, counter-clockwise) and the island's solid behind them.
    static let mechaQuads: [[CGPoint]] = L.mechaTargets.map { seg in
        [seg[1], seg[0], CGPoint(x: seg[0].x, y: seg[0].y + 10), CGPoint(x: seg[1].x, y: seg[1].y + 10)]
    }
    static let islandRBody: [CGPoint] = [CGPoint(x: 415, y: 800), CGPoint(x: 496, y: 780), CGPoint(x: 496, y: 860),
                                         CGPoint(x: 415, y: 910.62)]
    /// Every solid piece on the right (for the backstop and the tests): the target blocks and the island.
    static let solidIslandR: [[CGPoint]] = mechaQuads + [islandRBody]
    static let solidIslandL: [[CGPoint]] = [
        [CGPoint(x: 72, y: 770), CGPoint(x: 93.08, y: 775.21), CGPoint(x: 85.41, y: 806.27), CGPoint(x: 72, y: 860)],
        [CGPoint(x: 72, y: 860), CGPoint(x: 85.41, y: 806.27), CGPoint(x: 124.25, y: 815.86), CGPoint(x: 153, y: 910.62)],
        [CGPoint(x: 124.25, y: 815.86), CGPoint(x: 131.92, y: 784.79), CGPoint(x: 153, y: 790), CGPoint(x: 153, y: 910.62)],
    ]

    /// A point inside the islands' solid pieces (not the Evac scoop's pocket, which is open).
    /// T13 T1 v7: a floor ball whose centre is inside a solid (an island piece, a Mecha target block, a standing
    /// tower) is put straight back out (fastShots seed 44 held one still at (439, 791), inside a Mecha target's block,
    /// until the rest-time rescue). It leaves by the face nearest where it was the step before (the side it came in),
    /// onto open floor, 0.5 pt clear, and loses its speed into that face (bounced at 0.3). True when it moved.
    var solidPushOuts = 0
    func pushOutOfSolids(_ ball: KcBall, from prev: CGPoint, ballRadius R: CGFloat) -> Bool {
        guard ball.isOnFloor, railgunBall !== ball, rides[ObjectIdentifier(ball)] == nil, let body = ball.physicsBody else { return false }
        let p = ball.position
        let standing = towers.filter { !$0.fallen && !$0.fallPending }.map { t -> [CGPoint] in
            let r = t.rect
            return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        }
        // T13 T1 v9: the railgun base is a closed edge loop: a ball whose centre got inside it is held there too
        let solids = Self.solidIslandL + Self.solidIslandR + standing + [Array(L.railgun.dropLast())]
        guard let poly = solids.first(where: { Self.inside(p, $0) }) else { return false }
        var best: (c: CGPoint, n: CGVector, score: CGFloat)?
        for i in 0..<poly.count {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let ex = b.x - a.x, ey = b.y - a.y
            let len2 = ex * ex + ey * ey
            guard len2 > 0.01 else { continue }
            let t = min(max(((p.x - a.x) * ex + (p.y - a.y) * ey) / len2, 0), 1)
            let q = CGPoint(x: a.x + ex * t, y: a.y + ey * t)
            let d = hypot(q.x - p.x, q.y - p.y)
            guard d > 0.001 else { continue }
            let n = CGVector(dx: (q.x - p.x) / d, dy: (q.y - p.y) / d)
            let c = CGPoint(x: q.x + n.dx * (R + 0.5), y: q.y + n.dy * (R + 0.5))
            guard !solids.contains(where: { Self.inside(c, $0) }) else { continue }
            let score = hypot(c.x - prev.x, c.y - prev.y)
            if best == nil || score < best!.score { best = (c, n, score) }
        }
        guard let out = best else { return false }
        ball.position = out.c
        let v = body.velocity
        let vn = v.dx * out.n.dx + v.dy * out.n.dy
        if vn < 0 { body.velocity = CGVector(dx: v.dx - 1.3 * vn * out.n.dx, dy: v.dy - 1.3 * vn * out.n.dy) }
        solidPushOuts += 1
        #if DEBUG
        print("KC solid push-out from (\(Int(p.x)), \(Int(p.y))) to (\(Int(out.c.x)), \(Int(out.c.y)))")
        #endif
        return true
    }

    static func inSolidIsland(_ p: CGPoint) -> Bool {
        (solidIslandR + solidIslandL).contains { inside(p, $0) }
    }

    private func buildSolids(in scene: SKScene) {
        for polys in [[Self.islandRBody], Self.solidIslandL] {
            let bodies = polys.map { pts -> SKPhysicsBody in
                let path = CGMutablePath()
                path.addLines(between: pts)
                path.closeSubpath()
                return SKPhysicsBody(polygonFrom: path)
            }
            let body = bodies.count == 1 ? bodies[0] : SKPhysicsBody(bodies: bodies)
            body.isDynamic = false
            body.friction = KcTableLayout.wallFriction
            body.restitution = KcTableLayout.wallRestitution
            body.categoryBitMask = KcPhysicsCategory.wall
            body.collisionBitMask = KcPhysicsCategory.ball
            let node = SKNode()
            node.physicsBody = body
            scene.addChild(node)
        }
    }

    // MARK: - T13 T1 v1: trapped balls (the backstop)

    /// T1 v1 found balls inside the islands, resting beside the Mecha targets at (480, 791) and over the scoop at
    /// (88, 824) / (137, 826). The cause was fast shots through the thin faces (fixed at the source in T1 v2, above).
    /// Kept as a backstop: a ball that lies still inside one for 0.6 s is put back in front of that island, rolling
    /// away (as Grey Invasion's fighter bank).
    /// The islands' whole outlines (the lab's KcLab reads these; the Evac one includes the scoop's pocket).
    static let islandL: [CGPoint] = [CGPoint(x: 72, y: 770), CGPoint(x: 72, y: 860), CGPoint(x: 153, y: 910.6),
                                     CGPoint(x: 153, y: 790)]
    static let islandR: [CGPoint] = [CGPoint(x: 415, y: 790), CGPoint(x: 496, y: 770), CGPoint(x: 496, y: 860),
                                     CGPoint(x: 415, y: 910.6)]
    static let islandFrontL = CGPoint(x: 142, y: 748)
    static let islandFrontR = CGPoint(x: 456, y: 744)
    /// Behind a standing tower, the channel's floor is the tower's flat top, boxed in by the side wall and the channel
    /// divider: a ball that drops there from the chamber stops (238, 986). After 0.8 s still it's kicked up over the
    /// divider toward a fallen tower's channel (towers only rise when the chamber is empty, so there is one).
    static let trappedRestSeconds: TimeInterval = 0.6
    private var restingSince: [ObjectIdentifier: TimeInterval] = [:]
    /// T13 T1 v4: roof kicks per ball (the lab: a ball on tower L's top at (200, 986) was pushed 21 times in 35 s).
    /// The first is a hard kick up and over toward a fallen tower's channel; a ball back on a roof within 5 s of a
    /// kick is set down in the plaza in front of that tower, rolling away.
    private var roofKicks: [ObjectIdentifier: (count: Int, at: TimeInterval)] = [:]

    static func inside(_ p: CGPoint, _ poly: [CGPoint]) -> Bool {
        var c = false
        var j = poly.count - 1
        for i in poly.indices {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { c.toggle() }
            j = i
        }
        return c
    }

    /// Any floor ball in the skyline's chamber (behind the towers, below the roof), or within 60 pt in front of the
    /// towers: towers wait for it to leave. T1 v2: the 60 pt, because a ball at 2,500 pt/s moves ~20 pt a physics
    /// step and could be outside the zone one step and inside a tower that had just risen the next.
    private func chamberBusy(_ balls: [KcBall]) -> Bool {
        let r = KcTableLayout.ballRadius + 2
        return balls.contains { b in
            b.isOnFloor && b.position.x > L.towers[0].minX - r && b.position.x < L.towers[2].maxX + r
                && b.position.y > L.towers[0].minY - r - 60 && b.position.y < L.chamberTopY
        }
    }

    private func freeTrappedBalls(_ balls: [KcBall], now: TimeInterval) {
        var resting: [ObjectIdentifier: TimeInterval] = [:]
        for ball in balls {
            guard ball.isOnFloor, !ball.isHidden, rides[ObjectIdentifier(ball)] == nil, ball !== railgunBall,
                  let body = ball.physicsBody, hypot(body.velocity.dx, body.velocity.dy) < 25 else { continue }
            let p = ball.position
            // T1 v2: inside the solid pieces (the scoop's pocket is open and belongs to the scoop)
            let inL = Self.solidIslandL.contains { Self.inside(p, $0) }, inR = Self.solidIslandR.contains { Self.inside(p, $0) }
            let behind = towers.firstIndex { t in
                !t.fallen && !t.fallPending && p.x > t.rect.minX - 6 && p.x < t.rect.maxX + 6
                    && p.y > t.rect.maxY && p.y < t.rect.maxY + 40
            }
            guard inL || inR || behind != nil else { continue }
            let id = ObjectIdentifier(ball)
            let since = restingSince[id] ?? now
            let wait = behind != nil ? Self.trappedRestSeconds + 0.2 : Self.trappedRestSeconds
            if now - since < wait { resting[id] = since; continue }
            if inL || inR {
                ball.position = inL ? Self.islandFrontL : Self.islandFrontR
                body.velocity = CGVector(dx: inL ? 60 : -60, dy: -160)
            } else if let i = behind {
                let last = roofKicks[id]
                let count = (last.map { now - $0.at < 5 } ?? false) ? last!.count + 1 : 1
                roofKicks[id] = (count, now)
                if count == 1 {
                    // toward the nearest fallen tower (or the middle, if somehow none has fallen)
                    let fallen = towers.indices.filter { towers[$0].fallen }
                    let goal = fallen.min { abs($0 - i) < abs($1 - i) } ?? 1
                    let dir: CGFloat = goal == i ? (i == 0 ? 1 : -1) : (goal > i ? 1 : -1)
                    body.velocity = CGVector(dx: dir * KcTuning.roofKickX, dy: KcTuning.roofKickY)
                } else {
                    let r = towers[i].rect
                    ball.position = CGPoint(x: r.midX + (i == 0 ? 10 : i == 2 ? -10 : 0), y: r.minY - 35)
                    body.velocity = CGVector(dx: 0, dy: -250)
                    roofKicks[id] = nil
                }
            }
            #if DEBUG
            print("KC trapped ball freed from (\(Int(p.x)), \(Int(p.y))) at \(String(format: "%.1f", now))")
            #endif
        }
        restingSince = resting
    }

    private func capture(_ ball: KcBall, _ name: String) {
        guard ball.isOnFloor, rides[ObjectIdentifier(ball)] == nil else { return }
        if name == "kcScoop" {
            guard (scoopQuiet[ObjectIdentifier(ball)] ?? 0) < clock else { return }
            shotsMade += 1
            onEvent(.scoop)
            onSound(.scoopIn)
            let out = L.scoopOut
            // T13 M5 v1: one ball ejects at a time; a ball that drops in while another is held waits (hidden) its turn
            let queued = rides.values.filter { $0.points.count == 1 && $0.points[0] == L.scoopCentre }
            let after = queued.map(\.hold).max().map { $0 + 0.7 } ?? 0
            var hold: TimeInterval = 1.2
            #if DEBUG
            if let h = debugScoopHold { hold = h }
            #endif
            scoopQuiet = scoopQuiet.filter { $0.value > clock }
            scoopQuiet[ObjectIdentifier(ball)] = clock + max(hold, after) + 0.3
            begin(Ride(ball: ball, points: [L.scoopCentre], speed: 0, hold: max(hold, after),
                       hidden: !queued.isEmpty, end: .floor(CGVector(dx: out.x * 520, dy: out.y * 520))))
        } else if name == "kcPortal" {
            // T13 H1 v2 (the lab's robots: a ball stuck for good at the railgun): busy, not just loaded, so a ball on
            // its way in from a ramp counts too; two balls never load at once
            guard !railgunBusy else { return }
            if railgunShotBall == ObjectIdentifier(ball), clock < railgunQuietUntil { return }   // its own shot
            onSound(.scoopIn)
            portalRiders.insert(ObjectIdentifier(ball))
            begin(Ride(ball: ball, points: L.subway, speed: 700, hold: 0.25, hidden: true, end: .railgunLoad))
        }
    }

    private func loadRailgun(_ ball: KcBall) {
        let fromPortal = portalRiders.remove(ObjectIdentifier(ball)) != nil
        guard railgunBall == nil else {
            ball.setLayer(.floor)
            ball.isHidden = false
            ball.physicsBody?.velocity = CGVector(dx: 120, dy: -60)
            return
        }
        railgunBall = ball
        railgunFromPortal = fromPortal
        onSound(.kickback)
        onEvent(.railgunLoaded)
        railgunTimer = 0
        railgunAimFrom = barrel.zRotation
        railgunAimTo = aimAngle(for: railgunTarget())
        var hold = Self.railgunSweep + 0.2
        #if DEBUG
        hold += debugRailgunExtra
        #endif
        begin(Ride(ball: ball, points: [L.railgunPivot], speed: 0, hold: hold, end: .railgunHit(nil)))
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
        railgunShotFromPortal = railgunFromPortal
        railgunFromPortal = false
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
        if barrelArt != nil {
            let f = SKSpriteNode(texture: Self.towerTexture("kc_rail_flash"))
            f.size = CGSize(width: 32, height: 32)
            f.position = CGPoint(x: 52, y: 0)
            f.zPosition = 0.02
            f.blendMode = .add
            barrel.addChild(f)
            f.run(.sequence([.group([.scale(to: 1.5, duration: 0.15), .fadeOut(withDuration: 0.2)]), .removeFromParent()]))
        }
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
                land(CGVector(dx: CGFloat.random(in: -60...60, using: &labRandom), dy: -260))
            } else {
                kaijuHit(railgun: true)
                let back = Self.railgunFallBack
                begin(Ride(ball: ball, points: [ball.position, back], speed: 900, lift: 28,
                           end: .floor(CGVector(dx: CGFloat.random(in: -40...40, using: &labRandom), dy: -260))))
                railgunQuietUntil = now + 2 + Double(hypot(back.x - ball.position.x, back.y - ball.position.y) / 900)
            }
        }
    }

    // MARK: - Each frame, before physics (structural changes, rides, timers)

    func step(dt: CGFloat, now: TimeInterval, balls: [KcBall]) {
        clock = now
        for (ball, name) in captures { capture(ball, name) }
        captures.removeAll()
        freeTrappedBalls(balls, now: now)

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
        // T13 T1 v1: a tower rises only while the whole chamber is empty, not just its own channel: a ball in the
        // chamber could otherwise drop onto a risen tower's roof and stop there
        let chamberFull = chamberBusy(balls)
        if raiseOneWanted, !raiseWanted {
            if !chamberFull, let t = towers.first(where: { $0.fallen }) {
                raiseOneWanted = false
                t.fallen = false
                t.hp = Self.towerHP
                t.body.physicsBody?.categoryBitMask = KcPhysicsCategory.target
                t.body.physicsBody?.collisionBitMask = KcPhysicsCategory.ball
                drawTower(t)
                onSound(.gate)
            } else if towersDown == 0 {
                raiseOneWanted = false
            }
        }
        if raiseWanted {
            raiseOneWanted = false
            var still = false
            for t in towers where t.fallen {
                if chamberFull { still = true; continue }
                t.fallen = false
                t.hp = Self.towerHP
                t.body.physicsBody?.categoryBitMask = KcPhysicsCategory.target
                t.body.physicsBody?.collisionBitMask = KcPhysicsCategory.ball
                drawTower(t)
                onSound(.gate)
            }
            raiseWanted = still
        }

        // the skill shot's lane pulses
        if let k = skillLane, k < laneNodes.count {
            let on = SKColor(red: 1, green: 0.83, blue: 0.3, alpha: 1), off = SKColor(red: 0.25, green: 0.2, blue: 0.06, alpha: 1)
            laneNodes[k].fillColor = Int(now * LessFlashing.blink(6)) % 2 == 0 ? on : off
        }

        kaijuClock = now
        if let art = barrelArt, (railgunBall != nil) != barrelCharged {
            barrelCharged = railgunBall != nil
            setTex(art, barrelCharged ? "kc_rail_barrel_charged" : "kc_rail_barrel")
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
    /// T13 H1 v1: How to Play poses light a D-E-F lane as if rolled over.
    func debugLane(_ i: Int) { laneHit(i) }
    /// Rules Lab: a tower falls at once (as if hit out), and the left ramps made so far.
    func debugTopple(_ i: Int) {
        let t = towers[i]
        guard !t.fallen, !t.fallPending else { return }
        t.hp = 0
        t.fallPending = true
        drawTower(t)
        debugToppling = true
        onEvent(.towerFall(i, railgun: false))
        debugToppling = false
    }
    func debugSetLeftRamps(_ n: Int) { leftRampsMade = n }
    /// Rules Lab: a tower hit from a ball at this speed (the real hit rule: faster than 140 pt/s, 0.3 s apart).
    func debugHitTower(_ i: Int, speed: CGFloat, at now: TimeInterval) {
        let b = KcBall(at: CGPoint(x: towers[i].rect.midX, y: towers[i].rect.minY - 20))
        b.physicsBody?.velocity = CGVector(dx: 0, dy: speed)
        hitTower(i, by: b, at: now)
    }
    var debugRidingCount: Int { rides.count }
    /// Rules Lab: a longer scoop hold / railgun hold, so a second ball arrives while the first is held.
    var debugScoopHold: TimeInterval?
    var debugRailgunExtra: TimeInterval = 0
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
