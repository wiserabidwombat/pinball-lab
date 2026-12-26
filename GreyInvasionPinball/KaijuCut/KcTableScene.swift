// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut). T13 M1 v1: the grey box's floor, playable.
// A fresh build from Table 12's design brief (docs/kaiju-protocol-design.md); plan + handoff in
// docs/TABLE13-KAIJU-CLAUDE-CUT.md. This round: the Naturalist's scene (Table 11) stripped to the cabinet:
//   - the lower table (Neon Labyrinth's cell kit with the angled inlane feeds, both knees) centred on x 284 in Table 12's
//     600 x 1300 world, the shooter lane with CHOMP!'s plunger and a one-way launch gate, the arch;
//   - flippers, slings, nudge / tilt, gamepad, three balls, the build tag with the frame rate.
// The upper table is empty until its layout is approved (M3).
// Geometry: KcLayout.swift (generated from tools/kc_layout.py, checked by tools/kc_checks.py).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class KcTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    let game: KcGameState
    private let settings: GameSettings
    private let cameraRig = KcCameraRig()
    private let sound = MonSoundPlayer()
    /// The touch surface when the SKRenderer host draws the scene (devices); `view` is nil then.
    weak var hostView: UIView?
    private var buildTag: SKLabelNode?
    private var buildTagBack: SKShapeNode?
    private var buildTagAt: TimeInterval = 0
    private var fpsWindowStart: CFTimeInterval = 0
    private var fpsLastFrame: CFTimeInterval = 0
    private var fpsFrames = 0
    private var fpsWorstGap: CFTimeInterval = 0
    private var fpsShown = 0
    private var fpsWorstShown = 0
    private var fpsLow = 0
    private var lastStep: CGFloat = 0
    /// T13 M2 v3: the live lights (the slings' kick, the launch) on the normal-mapped parts and the ball's rim.
    private var lightRig: KcLightRig?
    /// T13 M3 v1: the upper table (grey box): skyline towers, the Kaiju, ramps, orbits, scoop, banks, pops, railgun.
    var upper: KcUpperTable!
    /// T13 M3 v4: the flasher domes, their light pools and the lighting moods.
    private var flashers: KcFlashers!
    /// T13 M4 v1: the rules (bosses, the shield, scoring, ball save, lamps; docs/rules/kaiju-claude-cut.md).
    var rules: KcRules!
    #if DEBUG
    /// The Shot Lab and Play Lab (KcLab.swift).
    var lab: KcLab?
    fileprivate var rulesLab: RulesLab?
    /// T13 H1 v2 Rules Lab: drop a ball on the subway portal the moment a ramp ball is on its way to the railgun.
    fileprivate var labPortalPending = false
    // T13 T1 v2: the fast-shot test (Rules Lab act "fastShots"): balls fired straight at the island faces
    fileprivate var fastShotsLeft = 0
    fileprivate var fastShotsFired = 0
    fileprivate var fastThrough = 0
    fileprivate var fastNext: TimeInterval = 0
    fileprivate var fastLive: [(ball: KcBall, at: TimeInterval, through: Bool)] = []
    fileprivate var fastSeed: UInt64 = 0x5EED_7131
    /// Rules Lab: balls set aside between shots (frozen off the table), and whether the next drain costs a ball.
    fileprivate var labParked: Set<ObjectIdentifier> = []
    fileprivate var labDrainCosts = false
    #endif
    #if DEBUG
    fileprivate var rulesHold = false
    /// `-kcMood alert|blackout` holds that mood; `-kcFlashTest` fires each flasher in turn every 0.7 s (look checks).
    private static let forcedMood: KcFlashers.Mood? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-kcMood"), i + 1 < a.count else { return nil }
        return a[i + 1] == "alert" ? .alert : a[i + 1] == "blackout" ? .blackout : .normal
    }()
    private static let flashTest = ProcessInfo.processInfo.arguments.contains("-kcFlashTest")
    /// T13 M5 v1: `-kcMultiball evac|mecha` starts that multiball whenever none runs and a ball is in play (robot runs).
    private static let forcedMultiball: KcRules.Multiball? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-kcMultiball"), i + 1 < a.count else { return nil }
        return a[i + 1] == "mecha" ? .mecha : a[i + 1] == "omega" ? .omega : .evac
    }()
    private var multiballStarts = 0
    private var flashTestAt: TimeInterval = 2
    private var flashTestIndex = 0
    #endif
    #if DEBUG
    private static let autoLaunch = ProcessInfo.processInfo.arguments.contains("-kcAutoLaunch")
    private var autoLaunchAt: TimeInterval?
    /// T13 M3 v1: `-kcShotTest` fires a test ball at each upper-table shot in turn (KcUpperTable.testShots), and
    /// drains don't cost balls (Simulator checks).
    private static let shotTest = ProcessInfo.processInfo.arguments.contains("-kcShotTest")
    private var shotTestIndex = 0
    private var shotTestAt: TimeInterval = 1.5
    /// T13 M3 v2: `-kcShotTest -kcStuckRun` fires random shots instead (either sweet spot, 45–135°, 900–2100 pt/s) as
    /// soon as the table is empty, for a long stuck-ball run: a ball that stays inside a 60 pt box for 8 s (on the floor
    /// or a ride) is reported (KCSTUCK) and removed; KCRUN prints the totals every minute.
    private static let stuckRun = ProcessInfo.processInfo.arguments.contains("-kcStuckRun")
    private var ballWatch: [ObjectIdentifier: (since: TimeInterval, box: CGRect)] = [:]
    private var runShots = 0, runDrains = 0, runStuck = 0
    private var runReportAt: TimeInterval = 60
    /// T13 M3 v3: `-kcShotTest -kcNotchTest` sets balls down at rest round each inlane guide's end and the resting
    /// flipper's pivot (and drops a few slowly from the inlanes), one every 3 s, and logs where each one is 3 s later
    /// (KCNOTCH … HELD when it's still above the flippers and slower than 10 pt/s).
    private static let notchTest = ProcessInfo.processInfo.arguments.contains("-kcNotchTest")
    private static let notchStarts: [(CGPoint, CGVector)] = {
        var out: [(CGPoint, CGVector)] = []
        for right in [true, false] {
            func m(_ p: CGPoint) -> CGPoint { right ? p : CGPoint(x: 568 - p.x, y: p.y) }
            func mv(_ v: CGVector) -> CGVector { right ? v : CGVector(dx: -v.dx, dy: v.dy) }
            let a = CGPoint(x: 493, y: 251.37), b = CGPoint(x: 386.36, y: 212.56)      // the right guide's last leg
            let len = hypot(b.x - a.x, b.y - a.y)
            let u = CGVector(dx: (b.x - a.x) / len, dy: (b.y - a.y) / len)
            let n = CGVector(dx: -u.dy, dy: u.dx)                                      // up, off the guide
            for s in stride(from: 0, through: 48, by: 3) {
                let q = CGPoint(x: b.x - u.dx * CGFloat(s), y: b.y - u.dy * CGFloat(s))
                out.append((m(CGPoint(x: q.x + n.dx * 15.3, y: q.y + n.dy * 15.3)), .zero))
            }
            for deg in stride(from: 40, through: 140, by: 5) {                          // round the pivot cap
                let t = CGFloat(deg) * .pi / 180
                out.append((m(CGPoint(x: 383 + cos(t) * 27.3, y: 200 + sin(t) * 27.3)), .zero))
            }
            for vy in [-20, -60, -120, -250] as [CGFloat] {                              // slow drops from the inlane
                out.append((m(CGPoint(x: 464.5, y: 440)), mv(CGVector(dx: 0, dy: vy))))
            }
            // the whole box the stuck-run ball wandered in (x 356–378, y 215–257), at rest and with a small nudge
            for y in stride(from: 215, through: 257, by: 3) {
                for x in stride(from: 356, through: 380, by: 3) {
                    out.append((m(CGPoint(x: x, y: y)), mv(CGVector(dx: CGFloat.random(in: -40...40), dy: -30))))
                }
            }
        }
        return out
    }()
    private var notchIndex = 0
    private var notchBall: (ball: KcBall, start: CGPoint, at: TimeInterval)?
    #endif

    var balls: [KcBall] = []
    private var slingshots: [KcSlingshot] = []
    var leftFlipper: KcFlipper!
    var rightFlipper: KcFlipper!
    private var plunger: SKShapeNode!
    private var isBuilt = false
    /// Sling kicks this game (the build tag's only count until the rules).
    private var slingHits = 0
    private let hitHaptic = Haptic(style: .medium)

    // Plunger and input
    private var plungerStartY: CGFloat = 0
    var plungerPull: CGFloat = 0
    private var activeTouches: [UITouch: Control] = [:]
    let nudge = Nudge()
    private var padLeft = false
    private var padRight = false
    private var padAArmed = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    var gameTime: TimeInterval = 0
    var nextBallAt: TimeInterval?
    var bannerClearAt: TimeInterval?
    /// The menu: physics stopped, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls() }
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() }
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colours (the skill's): green walls on near-black, orange for anything that kicks or is one-way,
    // silver for wires.
    static let wallColor = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)
    static let floorColor = SKColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1)
    static let kickColor = SKColor(red: 1.0, green: 0.60, blue: 0.24, alpha: 1)
    static let wireColor = SKColor(white: 0.78, alpha: 0.75)
    static let labelColor = SKColor(white: 1, alpha: 0.35)
    static let buildTagText = "T13 T1 v2"
    init(game: KcGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: KcTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.01, green: 0.01, blue: 0.03, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: KcTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        lightRig = KcLightRig(in: self)
        addBuildTag()
        refreshCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    /// The table menu is shown Top-Down; play uses the saved camera (Flying, Wide or Top-Down).
    private var effectiveCameraMode: CameraMode { isAttractMode ? .topDown : settings.cameraMode }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        typealias F = KcLayout
        addFloor()
        addWall(points: F.outerWall, friction: KcTableLayout.railFriction, restitution: KcTableLayout.railRestitution)
        addWall(points: F.rightWall)
        addWall(points: F.shooterLaneWall)
        for pts in [F.laneGuideLeft, F.laneGuideRight, F.outlanePostRailLeft, F.outlanePostRailRight,
                    KcTableLayout.guideBridgeLeft, KcTableLayout.guideBridgeRight] {
            addWall(points: pts)
        }
        for p in [F.laneGuidePostLeft, F.laneGuidePostRight, F.outlanePostLeft, F.outlanePostRight] {
            addPost(at: p, radius: F.laneGuidePostRadius)
        }

        for s in [F.slingLeft, F.slingRight] {
            let sling = KcSlingshot(top: s[0], corner: s[1], tip: s[2], artBaked: hasLowerArt,
                                    kickFrom: KcTableLayout.slingKickFrom, kickTo: KcTableLayout.slingKickTo)
            addChild(sling)
            slingshots.append(sling)
        }
        hitHaptic.prepare()

        leftFlipper = KcFlipper(side: .left, pivot: F.pivotLeft)
        rightFlipper = KcFlipper(side: .right, pivot: F.pivotRight)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        addPlunger()
        addLaunchGate()
        upper = KcUpperTable(in: self)
        upper.onSound = { [weak self] in self?.sfx($0) }
        upper.onShake = { [weak self] in self?.cameraRig.shake(strength: $0, duration: 0.25) }
        flashers = KcFlashers(in: self)
        rules = KcRules(game: game, upper: upper)
        upper.onEvent = { [weak self] in self?.rules.handle($0) }
        rules.onBanner = { [weak self] in self?.showBanner($0) }
        rules.onSound = { [weak self] in self?.sfx($0) }
        rules.onShake = { [weak self] in self?.cameraRig.shake(strength: $0, duration: 0.25) }
        rules.onFlash = { [weak self] f, color, strength in self?.flash(f, color: color, strength: strength) }
        rules.onServeBalls = { [weak self] n in self?.serveBalls(n) }
        #if DEBUG
        rules.onEventLog = { [weak self] in self?.rulesLab?.log($0); self?.lab?.event($0) }
        #endif
    }

    private func addFloor() {
        let path = CGMutablePath()
        path.addLines(between: KcLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = Self.floorColor
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)
        addLowerArt()
        addUpperArt()
    }

    /// T13 M2 v1 (look development): the lower table's Blender bake (tools/kc_floor_lower.py → tools/kc_bake_lower.py):
    /// the harbour-city floor painting under its clear coat, the cabinet, gunmetal side walls and knees, chrome wire lane
    /// guides, rubber-ringed posts, sling bands under smoked plastics, the aprons. It covers world (−40, −75)–(640, 800)
    /// at 3 px/pt, at z −19.4: over the grey wall lines (−19.5) it replaces, under the balls, flippers and plunger. Its top
    /// 40 pt fade into the grey upper table (M3). The posts and slings then draw only what moves (the slings' kick flash).
    private func addLowerArt() {
        guard UIImage(named: "kc_lower") != nil else { return }
        let texture = SKTexture(imageNamed: "kc_lower")
        texture.preload { }                       // to the GPU now, not on first sight mid-play (Grand Tour M6 v2)
        let art = SKSpriteNode(texture: texture)
        let rect = Self.lowerArtRect
        art.size = rect.size
        art.position = CGPoint(x: rect.midX, y: rect.midY)
        art.zPosition = -19.4
        addChild(art)
    }
    static let lowerArtRect = CGRect(x: -40, y: -75, width: 680, height: 875)

    /// T13 G1 v1: the upper table's Blender bake (tools/kc_floor_upper.py → tools/kc_bake_upper.py): the harbour city
    /// carried on, the plaza under the skyline, the lair and its channels to the jaw, the orbit highways, the D-E-F lanes
    /// and the pops' reactor rings, the upper walls, arch, nose and lane posts, insert holes under the tower HP lamps.
    /// World (−40, 740)–(640, 1340) at 3 px/pt, at z −19.45: under the lower bake (whose top 40 pt fade into it), over
    /// the grey wall lines (−19.5) it replaces, under every toy, ramp, lamp and ball.
    private func addUpperArt() {
        guard UIImage(named: "kc_upper") != nil else { return }
        let texture = SKTexture(imageNamed: "kc_upper")
        texture.preload { }
        let art = SKSpriteNode(texture: texture)
        let rect = Self.upperArtRect
        art.size = rect.size
        art.position = CGPoint(x: rect.midX, y: rect.midY)
        art.zPosition = -19.45
        addChild(art)
    }
    static let upperArtRect = CGRect(x: -40, y: 740, width: 680, height: 600)
    /// The upper walls and posts are in the bake.
    static var hasUpperArt: Bool { UIImage(named: "kc_upper") != nil }
    /// The lower hardware is in the bake (checked before the table is built).
    private lazy var hasLowerArt = UIImage(named: "kc_lower") != nil

    private func addWall(points: [CGPoint],
                         friction: CGFloat = KcTableLayout.wallFriction,
                         restitution: CGFloat = KcTableLayout.wallRestitution,
                         fill: SKColor? = nil,
                         z: CGFloat = -19.5) {
        // A closed outline (last point = first) is an edge LOOP (CHOMP! M3 v13b: an edge chain lost its closing edge).
        let closed = points.count > 2 && points.first == points.last
        let path = CGMutablePath()
        if closed {
            path.addLines(between: Array(points.dropLast()))
            path.closeSubpath()
        } else {
            path.addLines(between: points)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor
        node.fillColor = fill ?? .clear
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z
        let body = closed ? SKPhysicsBody(edgeLoopFrom: path) : SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = KcPhysicsCategory.wall
        body.collisionBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
    }

    private func addPost(at p: CGPoint, radius r: CGFloat) {
        let post = SKShapeNode(circleOfRadius: r)
        post.position = p
        // Posts under the baked art (y < 760) are drawn in the bake; only their physics is built here.
        let baked = hasLowerArt && p.y < Self.lowerArtRect.maxY - 40
        post.fillColor = baked ? .clear : SKColor(white: 0.85, alpha: 1)
        post.strokeColor = baked ? .clear : Self.wallColor
        post.lineWidth = 1.5
        post.zPosition = -19
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = KcTableLayout.postRestitution
        body.friction = 0.2
        body.categoryBitMask = KcPhysicsCategory.wall
        body.collisionBitMask = KcPhysicsCategory.ball
        post.physicsBody = body
        addChild(post)
    }

    private func addPlunger() {
        let size = KcTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = KcTableLayout.plungerRestPosition
        addPlungerArt(on: node)
        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = KcPhysicsCategory.wall
        body.collisionBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        plunger = node
    }

    /// T13 M2 v2: the Blender plunger (tools/kc_render_parts.py). The black rubber tip and the chrome rod ride on the
    /// physics block (now drawn clear); the shooter housing and the spring stay put at the rest position, and the
    /// spring's frame follows the pull (updatePlungerSpring). Rod under spring under tip under housing.
    private func addPlungerArt(on node: SKShapeNode) {
        let L = KcTableLayout.self
        guard let tip = L.artSprite("kc_plunger_tip", box: L.plungerTipArtBox),
              let rod = L.artSprite("kc_plunger_rod", box: L.plungerRodArtBox),
              let housing = L.artSprite("kc_plunger_housing", box: L.plungerHousingArtBox),
              let spring = L.artSprite("kc_plunger_spring_0", box: L.plungerSpringArtBox) else { return }
        node.fillColor = .clear
        // T13 M2 v3: the live lights (KcLightRig) reach every plunger part through its normal map.
        for (sprite, name) in [(tip, "kc_plunger_tip"), (rod, "kc_plunger_rod"), (housing, "kc_plunger_housing"),
                               (spring, "kc_plunger_spring_0")] {
            KcLightRig.light(sprite, normal: name + "_n")
        }
        rod.zPosition = 0.1
        tip.zPosition = 0.3
        node.addChild(rod)
        node.addChild(tip)
        plungerSpringFrames = (0..<L.plungerSpringFrames).map { SKTexture(imageNamed: "kc_plunger_spring_\($0)") }
        if spring.normalTexture != nil {
            plungerSpringNormals = (0..<L.plungerSpringFrames).map { SKTexture(imageNamed: "kc_plunger_spring_\($0)_n") }
        }
        SKTexture.preload(plungerSpringFrames + plungerSpringNormals) { }
        for (sprite, z) in [(spring, CGFloat(0.2)), (housing, CGFloat(0.4))] {
            sprite.position = L.plungerRestPosition
            sprite.zPosition = z
            addChild(sprite)
        }
        plungerSpring = spring
    }

    private var plungerSpring: SKSpriteNode?
    private var plungerSpringFrames: [SKTexture] = []
    private var plungerSpringNormals: [SKTexture] = []
    private var plungerSpringFrame = 0

    /// The spring frame nearest the plunger's pull (from where the block is, so the release's snap-back shows too).
    private func updatePlungerSpring() {
        guard let spring = plungerSpring, let node = plunger, !plungerSpringFrames.isEmpty else { return }
        let pull = KcTableLayout.plungerRestPosition.y - node.position.y
        let last = plungerSpringFrames.count - 1
        let frame = min(max(Int((pull / 10).rounded()), 0), last)
        guard frame != plungerSpringFrame else { return }
        plungerSpringFrame = frame
        spring.texture = plungerSpringFrames[frame]
        if frame < plungerSpringNormals.count { spring.normalTexture = plungerSpringNormals[frame] }
    }

    /// The one-way flap at the top of the shooter lane: solid only for a ball above it (KcBall.launchGateSolid).
    private func addLaunchGate() {
        let (a, b) = KcLayout.launchGate
        let path = CGMutablePath()
        path.addLines(between: [a, b])
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.kickColor
        node.lineWidth = 4
        node.lineCap = .round
        node.zPosition = -18.5
        let body = SKPhysicsBody(edgeFrom: a, to: b)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = KcPhysicsCategory.launchGate
        body.collisionBitMask = KcPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        // T13 G1 v6: the rendered gate (tools/kc_render_toys.py gate): a steel flap on a chrome hinge rod
        if UIImage(named: "kc_launch_gate") != nil {
            node.strokeColor = .clear
            let art = SKSpriteNode(texture: SKTexture(imageNamed: "kc_launch_gate"))
            art.size = CGSize(width: b.x - a.x + 20, height: b.y - a.y + 28)
            art.position = CGPoint(x: (a.x - 10 + b.x + 10) / 2, y: (a.y - 10 + b.y + 18) / 2)
            art.zPosition = -18.5
            KcLightRig.light(art, normal: "kc_launch_gate_n")
            addChild(art)
        }
    }

    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        if KcTableView.cleanShot { return }               // T13 H1 v1: How to Play poses have no build tag
        let label = SKLabelNode(text: Self.buildTagText)
        label.fontName = "Menlo-Bold"
        label.fontSize = 12
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .bottom
        label.numberOfLines = 0
        label.zPosition = 50
        cameraRig.node.addChild(label)
        let back = SKShapeNode()
        back.fillColor = SKColor(white: 0, alpha: 0.6)
        back.strokeColor = .clear
        back.zPosition = 49
        cameraRig.node.addChild(back)
        buildTagBack = back
        buildTag = label
        #endif
    }

    /// Camera children use screen points, centred on the screen. Text changes at most 4 times a second.
    private func placeBuildTag() {
        guard let buildTag else { return }
        buildTag.position = CGPoint(x: -size.width / 2 + 10, y: -size.height / 2 + 10)
        let t = CACurrentMediaTime()
        let gap = t - fpsLastFrame
        fpsLastFrame = t
        if gap > 0.5 {
            fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
        } else {
            fpsFrames += 1
            fpsWorstGap = max(fpsWorstGap, gap)
            let window = t - fpsWindowStart
            if window >= 0.5 {
                fpsShown = Int((Double(fpsFrames) / window).rounded())
                fpsWorstShown = Int((fpsWorstGap * 1000).rounded())
                if fpsLow == 0 || fpsShown < fpsLow { fpsLow = fpsShown }
                fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
            }
        }
        guard gameTime - buildTagAt >= 0.25 else { return }
        buildTagAt = gameTime
        var speed = 0
        if let v = focusBall?.physicsBody?.velocity {
            speed = Int(hypot(v.dx, v.dy) / 10) * 10
        }
        let fps = fpsShown > 0 ? "\(fpsShown) fps · low \(fpsLow) · worst \(fpsWorstShown) ms\n" : ""
        let text = "\(fps)\(Self.buildTagText) · \(speed) · \(upper?.tagInfo ?? "")"
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls

    /// The ball the camera follows: the lowest one in play.
    private var focusBall: KcBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    /// T13 M3 v4: a flasher's dome and pool, and the live light at the same spot (flippers, plunger, the ball's rim).
    private func flash(_ f: KcFlashers.Flasher, color: SKColor, strength: CGFloat) {
        flashers.flash(f, color: color, strength: strength)
        let source: KcLightRig.Source
        switch f {
        case .skyline: source = .skyline
        case .railgun: source = .railgun
        case .leftRamp: source = .leftRamp
        case .rightRamp: source = .rightRamp
        }
        lightRig?.flash(source, color: color, strength: Float(strength))
    }

    #if DEBUG
    /// T13 T1 v2: the fast-shot test. Every 0.05 s a ball starts 90 pt in front of a face (the Mecha bank, the Evac
    /// island's faces and scoop walls, a standing tower's front) and flies straight at a random point on it at
    /// 1,500–3,000 pt/s, up to 45° off square; each lives 0.4 s, so 6 or more are in play at once. A ball seen inside
    /// an island's outline or a standing tower counts as through. Prints "KCFAST fired N through M".
    fileprivate func stepFastShots(now: TimeInterval) {
        for (i, f) in fastLive.enumerated().reversed() {
            let p = f.ball.position
            var inside = f.ball.isOnFloor && !upper.isRiding(f.ball)
                && KcUpperTable.inSolidIsland(p)
            if f.ball.isOnFloor, !upper.isRiding(f.ball) {
                for (t, r) in KcUpperLayout.towers.enumerated() where upper.debugTowerHP(t) > 0 && r.insetBy(dx: 2, dy: 2).contains(p) {
                    inside = true
                }
            }
            if inside, !f.through {
                fastLive[i].through = true
                fastThrough += 1
                let v = f.ball.physicsBody?.velocity ?? .zero
                print("KCFAST through at (\(Int(p.x)), \(Int(p.y))) v (\(Int(v.dx)), \(Int(v.dy))) age \(String(format: "%.2f", now - f.at)) balls \(balls.count)")
            }
            if now - f.at > 0.4 {
                removeBall(f.ball)
                fastLive.remove(at: i)
            }
        }
        guard fastShotsLeft > 0, now >= fastNext else {
            if fastShotsLeft == 0, fastShotsFired > 0, fastLive.isEmpty {
                print("KCFAST fired \(fastShotsFired) through \(fastThrough)")
                fastShotsFired = -fastShotsFired     // printed once; the value hook reads it back positive
            }
            return
        }
        func rnd() -> CGFloat {
            fastSeed = fastSeed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(fastSeed >> 11) / CGFloat(1 << 53)
        }
        fastNext = now + 0.05
        // faces as (a, b): the open side is to the left of a→b. The scoop's pocket (the last three) is shot from
        // below its mouth, the way a ball gets in.
        var faces: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 496, y: 770), CGPoint(x: 415, y: 790)),            // the Mecha bank
            (CGPoint(x: 93.08, y: 775.21), CGPoint(x: 72, y: 770)),        // Evac island, left of the scoop
            (CGPoint(x: 153, y: 790), CGPoint(x: 131.92, y: 784.79)),      // Evac island, right of the scoop
            (CGPoint(x: 93.08, y: 775.21), CGPoint(x: 85.41, y: 806.27)),  // the scoop's walls and back
            (CGPoint(x: 124.25, y: 815.86), CGPoint(x: 131.92, y: 784.79)),
            (CGPoint(x: 124.25, y: 815.86), CGPoint(x: 85.41, y: 806.27)),
        ]
        for (t, r) in KcUpperLayout.towers.enumerated() where upper.debugTowerHP(t) > 0 {
            faces.append((CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.minY)))
        }
        let f = Int(rnd() * CGFloat(faces.count)) % faces.count
        let (a, b) = faces[f]
        let u = rnd() * 0.8 + 0.1
        let target = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        var dir: CGVector
        if (3...5).contains(f) {
            let from = CGPoint(x: 112 + (rnd() - 0.5) * 30, y: 690)
            let l = hypot(target.x - from.x, target.y - from.y)
            dir = CGVector(dx: (target.x - from.x) / l, dy: (target.y - from.y) / l)
        } else {
            let len = hypot(b.x - a.x, b.y - a.y)
            let n = CGVector(dx: -(b.y - a.y) / len, dy: (b.x - a.x) / len)    // the open side's normal
            let ang = (rnd() - 0.5) * (.pi / 2)
            dir = CGVector(dx: -(n.dx * cos(ang) - n.dy * sin(ang)), dy: -(n.dx * sin(ang) + n.dy * cos(ang)))
        }
        let start = (3...5).contains(f) ? CGPoint(x: target.x - dir.dx * 110, y: target.y - dir.dy * 110)
            : CGPoint(x: target.x - dir.dx * 90, y: target.y - dir.dy * 90)
        guard start.x > 70, start.x < 500, start.y > 660 || start.x > 100 else { return }   // clear of the railgun
        let speed = 1500 + rnd() * 1500
        let ball = KcBall(at: start)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = CGVector(dx: dir.dx * speed, dy: dir.dy * speed)
        fastLive.append((ball, now, false))
        fastShotsLeft -= 1
        fastShotsFired += 1
    }
    #endif

    func removeBall(_ ball: KcBall) {
        #if DEBUG
        ballWatch[ObjectIdentifier(ball)] = nil
        #endif
        upper?.forget(ball)
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
    }

    func removeAllBalls() {
        upper?.reset()
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
    }

    /// T13 M5 v1: multiball: more balls up the shooter lane, auto-launched, a third of a second apart (above any ball
    /// resting on the plunger).
    private func serveBalls(_ n: Int) {
        for k in 0..<n {
            run(.sequence([.wait(forDuration: 0.35 * Double(k)), .run { [weak self] in
                guard let self else { return }
                let ball = KcBall(at: CGPoint(x: KcTableLayout.laneCenterX, y: KcTableLayout.plungerRestTop + 90))
                self.addChild(ball)
                self.balls.append(ball)
                ball.physicsBody?.velocity = CGVector(dx: 0, dy: 1900)
                self.sfx(.launch)
                #if DEBUG
                if self.rulesLab != nil {           // Rules Lab: the extra balls wait parked, so shots stay one at a time
                    self.labParked.insert(ObjectIdentifier(ball))
                    ball.physicsBody?.isDynamic = false
                    ball.physicsBody?.velocity = .zero
                    ball.position = CGPoint(x: 720, y: 400 + CGFloat(self.labParked.count) * 40)
                    ball.isHidden = true
                }
                #endif
            }]))
        }
    }

    private func placeBallOnPlunger() {
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        let r = KcTableLayout.ballRadius
        let ball = KcBall(at: CGPoint(x: KcTableLayout.laneCenterX, y: KcTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
    }

    func isOnPlunger(_ ball: KcBall) -> Bool {
        ball.isOnFloor && ball.position.x > KcLayout.laneWallX
            && ball.position.y < KcTableLayout.plungerRestTop + KcTableLayout.ballRadius * 3
    }

    private var plungerBall: KcBall? { balls.first(where: { isOnPlunger($0) }) }
    var isBallOnPlunger: Bool { plungerBall != nil }

    /// Snaps the plunger back without a launch; a ball resting on the pulled plunger goes back on top of it (review:
    /// it would otherwise end up inside the plunger's body and be pushed through the lane floor).
    private func resetPlungerKeepingBall() {
        if plungerPull > 0, let b = plungerBall {
            b.position.y = KcTableLayout.plungerRestTop + KcTableLayout.ballRadius + 2
            b.physicsBody?.velocity = .zero
        }
        plungerPull = 0
        plunger?.position = KcTableLayout.plungerRestPosition
    }

    func releasePlunger() {
        let power = plungerPull < 4 ? KcTableLayout.tapLaunchPower : plungerPull / KcTableLayout.plungerMaxPull
        if let body = plungerBall?.physicsBody {
            let speed = KcTableLayout.minLaunchSpeed
                + pow(power, KcTableLayout.plungePowerExponent) * (KcTableLayout.maxLaunchSpeed - KcTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
            sfx(.launch)
            lightRig?.flash(.launch, strength: Float(0.5 + 0.5 * power))
        }
        plunger.run(.move(to: KcTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    /// T13 T1 v1 (the lab: two balls at (450, 285) and (461, 257) in a multiball): in an inlane, two balls can lock at
    /// the guide's bend, the lower on the guide and the upper wedged between it and the sling's corner post. Two or more
    /// still there for a second: all but the lowest are pushed back up the lane (Grey Invasion's Lab v10 fix).
    static let inlaneJamZone = CGRect(x: 428, y: 232, width: 70, height: 72)    // the right inlane's bend; the left mirrors
    private var inlaneStillSince: [Bool: TimeInterval] = [:]

    private func freeInlaneJams() {
        for right in [false, true] {
            let still = balls.filter { b in
                guard b.isOnFloor, let v = b.physicsBody?.velocity, hypot(v.dx, v.dy) < 20 else { return false }
                let p = right ? b.position : CGPoint(x: KcTableLayout.mirrorSum - b.position.x, y: b.position.y)
                return Self.inlaneJamZone.contains(p)
            }
            guard still.count > 1 else { inlaneStillSince[right] = nil; continue }
            guard let since = inlaneStillSince[right] else { inlaneStillSince[right] = gameTime; continue }
            guard gameTime - since >= 1 else { continue }
            inlaneStillSince[right] = nil
            for b in still.sorted(by: { $0.position.y < $1.position.y }).dropFirst() {
                b.physicsBody?.velocity = CGVector(dx: 0, dy: 350)
            }
            #if DEBUG
            print("KC inlane jam freed: \(right ? "right" : "left"), \(still.count) balls")
            #endif
        }
    }

    func newGame() {
        fpsLow = 0
        isAttractMode = false
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        slingHits = 0
        game.reset()
        rules?.reset()
        rules?.newBall()
        #if DEBUG
        labParked.removeAll()
        #endif
        updateStatus()
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        plungerPull = 0
        plunger.position = KcTableLayout.plungerRestPosition
        placeBallOnPlunger()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        #if DEBUG
        if Self.shotTest { print("KCBANNER \(text) score \(game.score)") }
        #endif
        #if DEBUG
        rulesLab?.log(text)
        lab?.banner(text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + KcTableLayout.bannerSeconds
    }

    private func updateStatus() {
        game.status = rules?.statusLine ?? "KAIJU PROTOCOL · CLAUDE CUT"
    }

    private func sfx(_ s: MonSound) {
        #if DEBUG
        if lab != nil { return }
        #endif
        sound.play(s, volume: Float(settings.soundVolume))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        for touch in touches {
            let p = touch.location(in: view)   // screen points: the camera moves the table
            if isBallOnPlunger, !activeTouches.values.contains(.plunger), isInPlungerZone(p, of: view) {
                activeTouches[touch] = .plunger
                plungerStartY = p.y
                plungerPull = 0
            } else {
                activeTouches[touch] = p.x < view.bounds.midX ? .left : .right
                nudge.swipeBegan(touch, at: p)
            }
        }
        updateFlippers()
    }

    private func isInPlungerZone(_ p: CGPoint, of view: UIView) -> Bool {
        let b = view.bounds
        return p.x > b.width * KcTableLayout.plungerZoneMinX && p.y > b.height * KcTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), KcTableLayout.plungerMaxPull)
                plunger.position.y = KcTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                if let direction = nudge.swipeMoved(touch, to: p) { applyNudge(direction) }
            case nil:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            nudge.swipeEnded(touch)
            if activeTouches.removeValue(forKey: touch) == .plunger {
                releasePlunger()
            }
        }
        updateFlippers()
    }

    private func updateFlippers() {
        var left = activeTouches.values.contains(.left) || padLeft
        var right = activeTouches.values.contains(.right) || padRight
        #if DEBUG
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // tilted: dead flippers until the next ball
        if left && !leftFlipper.isPressed { sfx(.flipper) }
        if right && !rightFlipper.isPressed { sfx(.flipper) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
    }

    func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { $0.isOnFloor && !isOnPlunger($0) }
        let outcome = nudge.nudge(direction, at: gameTime, balls: free.compactMap { $0.physicsBody })
        Nudge.haptic(for: outcome)
        switch outcome {
        case .ignored:
            return
        case .nudged:
            cameraRig.jolt(direction.unit, strength: Nudge.joltNudge)
        case .warning:
            cameraRig.jolt(direction.unit, strength: Nudge.joltWarning)
            cameraRig.shake(strength: 4, duration: 0.3)
            showBanner("TILT WARNING")
        case .tilt:
            cameraRig.jolt(direction.unit, strength: Nudge.joltTilt, duration: 0.35)
            cameraRig.shake(strength: 8, duration: 0.7)
            showBanner("TILT")
            rules.tilted()                                         // T13 M7 v1: the hex shield and the railgun go too
            updateFlippers()
        }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        resetPlungerKeepingBall()
        if leftFlipper != nil { updateFlippers() }
    }

    /// Pausing (Table 06's fix): a flipper finger still down stays held, so a cradled ball is still cradled after
    /// resume. The plunger pull and the gamepad let go.
    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        resetPlungerKeepingBall()
        if leftFlipper != nil { updateFlippers() }
    }

    /// Game controller (CHOMP!'s): shoulders/triggers flip, A held or the right stick pulled down works the plunger.
    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if !pad.aDown { padAArmed = true }
        if let direction = pad.nudge { applyNudge(direction) }
        if pad.left != padLeft || pad.right != padRight {
            padLeft = pad.left
            padRight = pad.right
            updateFlippers()
        }
        let pull = padAArmed ? pad.pull : 0
        let touchPlunger = activeTouches.values.contains(.plunger)
        if isBallOnPlunger, !touchPlunger, pull > 0 || (padAArmed && pad.aDown) {
            padPulling = true
            if pad.aDown { padPullByA = true }
            padPeakPull = max(padPeakPull, pull)
            plungerPull = pull * KcTableLayout.plungerMaxPull
            plunger.position.y = KcTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * KcTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = KcTableLayout.plungerRestPosition
                }
            }
        }
    }

    // MARK: - Game loop

    override func update(_ realTime: TimeInterval) {
        var step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        lastRealTime = realTime
        #if DEBUG
        if let lab { step *= lab.speed }
        #endif
        gameTime += step
        let now = gameTime
        if isAttractMode { return }
        #if DEBUG
        rulesLab?.update(now: now)
        #endif

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        governInlanes()
        freeInlaneJams()
        upper.step(dt: dt, now: now, balls: balls)
        // T13 M7 v1: the left outlane's kickback, while lit
        if rules.kickbackLit, !nudge.tilted,
           let b = balls.first(where: { $0.isOnFloor && hypot($0.position.x - KcLayout.kickback.x, $0.position.y - KcLayout.kickback.y) < 26
               && ($0.physicsBody?.velocity.dy ?? 0) < 0 }) {
            b.physicsBody?.velocity = CGVector(dx: 0, dy: 1450)
            sfx(.kickback)
            cameraRig.shake(strength: 3, duration: 0.2)
            rules.kickbackFired()
        }
        rules.update(now: now, balls: balls)
        var mood = rules.mood
        #if DEBUG
        if let forced = Self.forcedMood { mood = forced }
        if Self.flashTest, now >= flashTestAt {
            flashTestAt = now + 0.7
            let f = KcFlashers.Flasher.allCases[flashTestIndex % 4]
            let colors = [SKColor.red, KcInserts.Hue.railgun, KcInserts.Hue.subway, KcInserts.Hue.mecha]
            flash(f, color: colors[flashTestIndex % 4], strength: 1)
            flashTestIndex += 1
        }
        #endif
        #if DEBUG
        if let m = Self.forcedMultiball, rules.multiball == nil,
           balls.contains(where: { $0.isOnFloor && !isOnPlunger($0) }) {
            multiballStarts += 1
            rules.debugStartMultiball(m)
        }
        #endif
        flashers.setMood(mood)
        flashers.update(dt: dt)
        upper.setBrightness(flashers.brightness)
        upper.setKaiju(fighting: rules.boss?.rawValue, defeated: rules.defeated)
        let onPlunger = isBallOnPlunger
        if game.ballOnPlunger != onPlunger {
            if game.ballOnPlunger { rules.ballLaunched(at: now) }      // the ball left the plunger: the save's clock starts
            game.ballOnPlunger = onPlunger
        }
        #if DEBUG
        // T13 M2 v3: -kcAutoLaunch plunges each ball 1.5 s after it lands on the plunger (Simulator look checks).
        if Self.autoLaunch {
            if !onPlunger { autoLaunchAt = nil }
            else if let due = autoLaunchAt { if now >= due { autoLaunchAt = nil; plungerPull = KcTableLayout.plungerMaxPull * .random(in: 0.6...1); releasePlunger() } }
            else { autoLaunchAt = now + 1.5 }
        }
        if Self.notchTest {
            if let nb = notchBall, now - nb.at >= 2.5 {
                let p = nb.ball.position, v = nb.ball.physicsBody?.velocity ?? .zero
                let held = nb.ball.parent != nil && p.y > 190 && hypot(v.dx, v.dy) < 10
                print("KCNOTCH \(notchIndex - 1) from \(Int(nb.start.x)),\(Int(nb.start.y)) -> \(String(format: "%.1f,%.1f", p.x, p.y)) v \(Int(hypot(v.dx, v.dy)))\(held ? " HELD" : "")")
                if nb.ball.parent != nil { removeBall(nb.ball) }
                notchBall = nil
            }
            if notchBall == nil, notchIndex < Self.notchStarts.count, now > 2 {
                let (p, v) = Self.notchStarts[notchIndex]
                notchIndex += 1
                let ball = KcBall(at: p)
                addChild(ball)
                balls.append(ball)
                ball.physicsBody?.velocity = v
                notchBall = (ball, p, now)
                if notchIndex == Self.notchStarts.count { print("KCNOTCH last") }
            }
        }
        if Self.shotTest, !Self.notchTest, now >= shotTestAt, !game.isGameOver,
           !balls.contains(where: { !isOnPlunger($0) }) {
            var shot = KcUpperTable.testShots[shotTestIndex % KcUpperTable.testShots.count]
            shotTestIndex += 1
            shotTestAt = now + 9
            var speed: CGFloat = 1900
            if Self.stuckRun {
                let from = Bool.random() ? KcLayout.sweetLeft : KcLayout.sweetRight
                let a = CGFloat.random(in: 0.25...0.75) * .pi
                speed = .random(in: 900...2100)
                shot = (name: "random \(Int(a * 180 / .pi))° \(Int(speed))", from: from,
                        to: CGPoint(x: from.x + cos(a) * 100, y: from.y + sin(a) * 100))
                shotTestAt = now + 0.4
                runShots += 1
            }
            let ball = KcBall(at: shot.from)
            addChild(ball)
            balls.append(ball)
            let d = CGVector(dx: shot.to.x - shot.from.x, dy: shot.to.y - shot.from.y)
            let len = hypot(d.dx, d.dy)
            ball.physicsBody?.velocity = CGVector(dx: d.dx / len * speed, dy: d.dy / len * speed)
            if !Self.stuckRun { print("KCSHOT \(shot.name)") }
        }
        // the first 1.6 s of each test shot's path, every 0.08 s
        if Self.shotTest, !Self.stuckRun, now < shotTestAt - 9 + 1.6, let b = balls.last,
           Int(now / 0.08) != Int((now - Double(dt)) / 0.08) || (b.position.y > 690 && b.position.y < 830) {
            let v = b.physicsBody?.velocity ?? .zero
            print("KCPATH \(Int(b.position.x)),\(Int(b.position.y)) v \(Int(v.dx)),\(Int(v.dy)) \(b.isOnFloor ? "" : "ride")")
        }
        // stuck-ball check: a ball that stays inside a 60 pt box for 8 s (floor or ride; the plunger excepted)
        if Self.shotTest {
            for ball in balls {
                let id = ObjectIdentifier(ball)
                let p = ball.position
                if isOnPlunger(ball) { ballWatch[id] = nil; continue }
                guard let w = ballWatch[id] else { ballWatch[id] = (now, CGRect(origin: p, size: .zero)); continue }
                let box = w.box.union(CGRect(origin: p, size: .zero))
                if box.width > 60 || box.height > 60 {
                    ballWatch[id] = (now, CGRect(origin: p, size: .zero))
                } else if now - w.since > 8 {
                    let v = ball.physicsBody?.velocity ?? .zero
                    print("KCSTUCK \(Int(box.midX)),\(Int(box.midY)) box \(Int(box.width))x\(Int(box.height)) v \(Int(v.dx)),\(Int(v.dy)) \(ball.isOnFloor ? "floor" : "ride") t \(Int(now))")
                    runStuck += 1
                    ballWatch[id] = nil
                    if Self.stuckRun { removeBall(ball) } else { ballWatch[id] = (now, CGRect(origin: p, size: .zero)) }
                } else {
                    ballWatch[id] = (w.since, box)
                }
            }
            if Self.stuckRun, now >= runReportAt {
                runReportAt = now + 60
                print("KCRUN t \(Int(now)) shots \(runShots) drains \(runDrains) stuck \(runStuck) score \(game.score) \(upper.tagInfo) mb \(multiballStarts) balls \(balls.count) fps \(fpsLow)")
            }
        }
        #endif

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        #if DEBUG
        if let lab, !lab.update(now: now) { return }
        stepFastShots(now: now)
        if labPortalPending, upper.railgunBusy, !upper.railgunLoaded {
            labPortalPending = false
            let ball = KcBall(at: KcUpperLayout.portal)
            addChild(ball)
            balls.append(ball)
            ball.physicsBody?.velocity = CGVector(dx: 0, dy: -20)
        }
        #endif

        // A drain: the last ball in play costs a ball; the next comes on the plunger.
        var drained = balls.filter { $0.isOnFloor && $0.position.y < KcLayout.drainLineY }
        #if DEBUG
        drained.removeAll { labParked.contains(ObjectIdentifier($0)) }
        #endif
        if !drained.isEmpty {
            drained.forEach { removeBall($0) }
            #if DEBUG
            runDrains += drained.count
            #endif
            cameraRig.shake(strength: 3, duration: 0.25)
            sfx(.drain)
            #if DEBUG
            let costsBall = rulesLab != nil ? labDrainCosts : !Self.shotTest
            labDrainCosts = false
            #else
            let costsBall = true
            #endif
            // T13 M5 v1: multiball: the save serves drained balls again; at one ball left the multiball ends
            if rules.multiball != nil {
                let back = rules.multiballDrained(drained.count)
                if back > 0 { serveBalls(back) }
                if back == 0, balls.count <= 1 { rules.endMultiball() }   // (a ball parked by the Rules Lab still counts)
            }
            if rules.multiball != nil {
                // still in multiball: nothing costs a ball
            } else if costsBall, balls.isEmpty, nextBallAt == nil, !game.isGameOver, rules.saveDrain(at: now) {
                nextBallAt = now + 0.8                                  // the ball save: the same ball again
            } else if costsBall, balls.isEmpty, nextBallAt == nil, !game.isGameOver {
                rules.endOfBall(tilted: nudge.tilted)             // T13 M7 v1: the City Defense bonus
                rules.newBall()
                game.ballDrained()
                showBanner(game.isGameOver ? "GAME OVER" : "BALL \(game.ball)")
                updateStatus()
                if !game.isGameOver { nextBallAt = now + 0.8 }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
        }
    }

    /// A floor ball within reach of a flipper swinging up this frame belongs to the flipper model for the physics step.
    private func handBallsToSwingingFlippers() {
        guard KcTableLayout.flipperModel else { return }
        let r = KcTableLayout.ballRadius
        for ball in balls where ball.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(ball.position, ballRadius: r) {
                ball.flipperGhostSteps = max(ball.flipperGhostSteps, 1)
            }
        }
    }

    /// Hot inlane feeds: a ball rolling down an inlane is held to InlaneGovernor.maxSpeed so a held flipper can trap it.
    private func governInlanes() {
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: KcTableLayout.governorGuide,
                                                 mirrorSum: KcTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    // MARK: - Physics frame

    /// Which side of the launch gate's line a point is on (> 0 = above it, the playfield side).
    private static func aboveLaunchGate(_ p: CGPoint) -> Bool {
        let (a, b) = KcLayout.launchGate
        return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) > 0
    }

    override func didSimulatePhysics() {
        typealias F = KcLayout
        let r = KcTableLayout.ballRadius
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if ball.flipperGhostSteps > 0 { ball.flipperGhostSteps -= 1 }
            if ball.isOnFloor {
                leftFlipper.solveSwing(ball, ballRadius: r)
                rightFlipper.solveSwing(ball, ballRadius: r)
                let v = body.velocity
                let speed = hypot(v.dx, v.dy)
                if speed > KcTableLayout.maxBallSpeed {
                    let scale = KcTableLayout.maxBallSpeed / speed
                    body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
                }
                let p = ball.position
                // The launch gate is solid only for a ball on its playfield side (a plunge passes up through it).
                ball.setLaunchGateSolid(p.x > F.laneWallX - 40 && Self.aboveLaunchGate(p))
                upper.afterPhysics(ball, from: ball.previousPosition, now: gameTime)
            }
            ball.previousPosition = ball.position
            ball.previousVelocity = body.velocity
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        updatePlungerSpring()
        if let lightRig {
            lightRig.step(dt: lastStep)
            for ball in balls {
                let rim = lightRig.rim(at: ball.position)
                ball.setGlow(rim.color, from: rim.from)
            }
        }
        placeBuildTag()
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        let ballish = KcPhysicsCategory.ball | KcPhysicsCategory.ghostBall
        if a.categoryBitMask & ballish != 0 {
            ballBody = a; other = b
        } else if b.categoryBitMask & ballish != 0 {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? KcBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case KcPhysicsCategory.slingshot:
            if let sling = node.parent as? KcSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                rules?.handle(.sling)
                slingHits += 1
                lightRig?.flash(ballNode.position.x < KcLayout.centerX ? .slingLeft : .slingRight)
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        default:
            upper?.contact(ball: ballNode, node: node, at: gameTime)
        }
    }
}

extension KcTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

// MARK: - Rules Lab host (T13 M4 v1; docs/rules/kaiju-claude-cut.md). Launch: -playlab kaijucut -kcRules all

#if DEBUG
extension KcTableScene: RulesLabHost {
    /// T13 M4 v1 (checks tightened in M4 v1 r2, from docs/rules/RULES-AUDIT.md's Table 13 list): one script per rule
    /// where it can be, exact points (.assertScoreRange n...n) wherever a check counts score.
    static let rulesScripts: [String: [RulesStep]] = {   // a closure, as tools/rules_doc.py reads it
        return [
        "calibrate": [
            .shot("towerC"), .expect("event:towerC"),
            .shot("subwayRamp"), .expect("event:subwayRamp"),
            .shot("mechaRamp"), .expect("event:mechaRamp"),
            .shot("harborOrbit"), .expect("event:harborOrbit"),
            .shot("airstrikeOrbit"), .expect("event:spinner"),
            .shot("evacScoop"), .expect("event:evacScoop"),
            .shot("mecha0"), .expect("event:mecha0"),
            .shot("grid1"), .expect("event:grid1"),
        ],
        // KC-PRG-01: the skyline shields the Kaiju
        "shield": [
            .assertFlag("bossActive", false),
            .shot("jawL"), .expect("event:towerL"), .forbid("event:jaw", 2),    // tower L takes the hit (2 HP left)
            .assertValue("towerL", 2...2),
            .shot("towerL"), .shot("towerL"), .expect("TIDEBREAKER SURFACES"),
            .assertFlag("bossActive", true), .assertFlag("exposed", true), .assertValue("bossHP", 3...3),
            .markScore,
            .shot("jawL"), .expect("TIDEBREAKER HIT"), .assertValue("bossHP", 2...2), .assertScoreRange(50_000...50_000),
            .wait(1.5), .assertValue("towersDown", 0...0),          // the tide: the tower rises again
            .shot("jawL"), .expect("event:towerL"), .forbid("event:jaw", 2),
        ],
        "skylineChannels": [
            .act("hitR"), .act("hitR"), .assertValue("towerR", 2...2),     // 2 hits at once: the 0.3 s rule counts 1
            .act("slowHitR"), .assertValue("towerR", 2...2),               // slower than 140 pt/s: no hit
            .wait(0.5),                                                    // past the 0.3 s after the acts' hit
            .shot("jawR"), .expect("event:towerR"), .forbid("event:jaw", 2),
            .shot("towerR"), .expect("event:towerFallR"), .expect("TIDEBREAKER SURFACES"),   // its 3rd hit
            .shot("jawR"), .expect("TIDEBREAKER HIT"),                     // through tower R's channel
            .wait(1.5),
            .shot("towerC"), .shot("towerC"), .shot("towerC"), .expect("event:towerFallC"),
            .shot("towerC"), .expect("RAILGUN ARMED · FINISHER"),     // tower C's channel: the subway portal
        ],
        // KC-PRG-02: the railgun
        "railgun": [
            .act("toppleC"), .expect("TIDEBREAKER SURFACES"),
            .act("ramps2"),
            .markScore,
            .shot("subwayRamp"), .expect("SUBWAY RAMP → RAILGUN"),
            .expect("RAILGUN LOCKED ON TIDEBREAKER"), .assertFlag("railgunLoaded", true),
            .expect("RAILGUN HIT"), .assertValue("bossHP", 2...2),          // T13 T1 v1: 1 HP (was the 2 HP Railgun Crit)
            .assertScoreRange(70_000...70_000),                            // ramp 15,000 + shot 5,000 + 1 HP 50,000
        ],
        "railgunLoad": [
            .shot("subwayRamp"), .expect("SUBWAY RAMP 1/3"),               // T13 T1 v1: every 4th loads (3 to count)
            .shot("subwayRamp"), .expect("SUBWAY RAMP 2/3"),
            .shot("subwayRamp"), .expect("SUBWAY RAMP 3/3"), .forbid("RAILGUN", 2), .assertFlag("railgunLoaded", false),
            .act("hitR"),                                                  // tower R is the weakest (2 HP)
            .shot("subwayRamp"), .expect("SUBWAY RAMP → RAILGUN"), .expect("RAILGUN CHARGING"),
            .expect("event:towerFallR"), .assertValue("towerR", 0...0), .assertValue("towerL", 3...3),
            .assertFlag("bossActive", true),                               // the falling tower drew Tidebreaker out
        ],
        // T13 M4 v2 (Aaron's railgun loop): after each railgun shot the ball is free, the railgun idle, the blackout
        // over, and nothing reloads it, in each state: no fight, a fight with a channel open, a fight with every tower
        // standing, and all towers down with no Kaiju (Omega lit)
        "railgunStates": [
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN CHARGING"), .expect("event:railgunFired"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3), .assertFlag("bossActive", true),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .expect("RAILGUN HIT · 2 TO GO"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3), .assertValue("towersDown", 0...0),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .expect("RAILGUN HIT · 1 TO GO"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3),
            // T13 T1 v2: the first Kaiju's last HP may come from any railgun (Kc.firstKaijuEasyFinish)
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .expect("TIDEBREAKER DEFEATED"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3),
            .act("defeat3"), .act("toppleL"), .act("toppleC"), .act("toppleR"), .assertValue("towersDown", 3...3),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN CHARGING"), .expect("OMEGA PROTOCOL!"),   // M6 v1: Omega lit: the railgun at the jaw starts it
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3),
        ],
        // T13 M5 v1 — KC-MB-01: Evacuation multiball (3 virtual locks at the scoop, each lit by a subway ramp)
        "evacMultiball": [
            .act("ramps0"), .shot("subwayRamp"), .expect("EVAC LOCK LIT"), .assertFlag("lockLit", true),
            .shot("evacScoop"), .expect("BALL 1 LOCKED"), .assertFlag("lockLit", false),
            .act("ramps0"), .shot("subwayRamp"), .expect("EVAC LOCK LIT"), .shot("evacScoop"), .expect("BALL 2 LOCKED"),
            .act("ramps0"), .shot("subwayRamp"), .expect("EVAC LOCK LIT"),
            .shot("evacScoop"), .expect("EVACUATION MULTIBALL"), .assertFlag("evac", true), .assertBalls(2...3),
            .assertValue("locks", 0...0),
            .act("ramps0"), .shot("subwayRamp"), .expect("JACKPOT 50,000"), .assertValue("jackpot", 75_000...75_000),
            .shot("mechaRamp"), .expect("JACKPOT 75,000"),
            .act("ramps0"), .shot("subwayRamp"), .expect("JACKPOT 100,000"), .expect("SUPER JACKPOT LIT"),
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"),
            .shot("jawL"), .expect("SUPER JACKPOT 250,000"), .expect("TIDEBREAKER HIT"),   // a fight goes on in multiball
            .act("expireMBSave"), .wait(2), .drain, .expect("EVACUATION OVER"), .assertFlag("evac", false),
        ],
        "evacSave": [
            .act("startEvac"), .assertBalls(2...2), .wait(2.5),
            .drain, .expect("BALL SAVED"), .wait(1), .assertBalls(2...2), .assertFlag("evac", true),
        ],
        // KC-MB-02: Mecha Deployment
        "mechaMultiball": [
            .shot("mecha0"), .shot("mecha1"), .expect("MECHA BANK"), .assertFlag("mechaLit", false),
            .shot("mecha0"), .shot("mecha1"), .expect("MECHA BANK"), .assertFlag("mechaLit", false),   // M7: the bank no longer lights it
            .act("rebuilds1"), .act("toppleL"), .expect("TIDEBREAKER SURFACES"),
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("CITY REBUILD 2"), .expect("MECHA DEPLOYMENT LIT"),
            .assertFlag("mechaLit", true),
            .shot("mechaRamp"), .expect("MECHA DEPLOYMENT!"), .assertBalls(3...4), .assertFlag("mecha", true),
            .shot("mechaRamp"), .expect("MECHA RAMP → RAILGUN"), .expect("DOUBLE JACKPOT"),
            .shot("harborOrbit"), .expect("MECHA JACKPOT"),
            .shot("airstrikeOrbit"), .expect("MECHA JACKPOT"),
            .act("ramps0"), .shot("subwayRamp"), .expect("MECHA JACKPOT"), .expect("SUPER JACKPOT LIT"),
            .act("expireMBSave"), .wait(4), .drain, .expect("MECHA DEPLOYMENT OVER"), .assertFlag("mecha", false),
        ],
        "mechaFromKaiju": [
            .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"), .act("bossHP1"),
            .shot("jawL"), .expect("VOLTJAW DEFEATED"), .expect("MECHA DEPLOYMENT LIT"), .assertFlag("mechaLit", true),
        ],
        "oneMultiball": [
            .act("startEvac"), .act("qualifyMecha"), .assertFlag("mechaLit", true),
            .shot("mechaRamp"), .expect("JACKPOT"), .act("mark"), .forbid("MECHA DEPLOYMENT", 2),
            .assertFlag("mecha", false), .assertFlag("evac", true),
        ],
        // KC-MOD-05: the Evac hurry-up
        "hurryUp": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"),
            .act("ramps0"), .shot("subwayRamp"), .expect("EVAC LOCK LIT"),
            .shot("evacScoop"), .expect("EVAC HURRY-UP"), .assertFlag("hurry", true),
            .shot("mechaRamp"), .expect("EVACUATED!"), .assertFlag("hurry", false),
            .act("ramps0"), .shot("subwayRamp"), .expect("EVAC LOCK LIT"),
            .shot("evacScoop"), .expect("EVAC HURRY-UP"), .act("mark"),
            .forbid("EVAC HURRY-UP OVER", 13.5), .expect("EVAC HURRY-UP OVER"), .assertFlag("hurry", false),
        ],
        // ball handling: two balls in the scoop, a ball at the portal while the railgun is loaded
        "scoopQueue": [
            .act("scoopHold4"), .shot("evacScoop"), .expect("event:evacScoop"),
            .shot("evacScoop"), .expect("event:evacScoop"), .assertValue("scoopBalls", 2...2),
            .wait(6), .assertValue("scoopBalls", 0...0), .assertValue("riding", 0...0), .assertValue("stillBalls", 0...0),
        ],
        // T13 H1 v2 (the lab's robots: a ball stuck for good at the railgun, two loaded at once): a ball reaches the
        // subway portal while a ramp ball is already on its way to the railgun. Only the ramp ball loads; the portal
        // ball rolls on, and nothing is left still.
        "railgunRace": [
            .act("toppleC"), .expect("TIDEBREAKER SURFACES"), .act("ramps2"), .act("railgunHold4"),
            .act("portalBall"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"),
            .assertValue("riding", 1...1),                                  // the ramp ball only: the portal ball rolled on
            .act("mark"), .forbid("RAILGUN LOCKED", 3),
            .wait(6), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false),
            .assertValue("stillBalls", 0...0),
        ],
        "portalBusy": [
            .act("toppleC"), .expect("TIDEBREAKER SURFACES"), .act("railgunHold4"),
            .shot("towerC"), .expect("RAILGUN ARMED · FINISHER"),
            .shot("towerC"), .wait(2), .assertValue("riding", 1...1),      // only the railgun's ball: the lid is shut
            .wait(5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false),
            .assertValue("stillBalls", 0...0),
        ],
        // T13 M6 v1 — KC-WIZ-01: Omega Protocol, start to City Saved
        "omegaProtocol": [
            .act("defeat3"), .assertFlag("omegaLit", true), .act("toppleL"),
            .shot("jawL"), .expect("OMEGA PROTOCOL!"), .assertFlag("omega", true), .assertBalls(4...5),
            .assertValue("towersDown", 3...3), .assertValue("omegaShots", 4...4),
            .markScore,
            .shot("harborOrbit"), .expect("OMEGA JACKPOT 250,000 · 3 TO GO"), .assertScoreRange(260_000...260_000),   // orbit 10,000 + 250,000
            .shot("airstrikeOrbit"), .expect("OMEGA JACKPOT 250,000 · 2 TO GO"),
            .act("ramps0"), .shot("subwayRamp"), .expect("OMEGA JACKPOT 250,000 · 1 TO GO"),
            .shot("mechaRamp"), .expect("OMEGA CORE READY"), .assertFlag("omegaCore", true),
            .shot("jawL"), .expect("OMEGA CORE SHIELDED"),                 // only the railgun finishes it
            .shot("mechaRamp"), .expect("OMEGA CORE → RAILGUN"), .expect("CITY SAVED! +2,500,000"),
            .expect("OMEGA PROTOCOL TOTAL"), .expect("PROTOCOL 2"),
            .assertFlag("omega", false), .assertValue("protocol", 2...2), .assertValue("defeated", 0...0),
            .wait(3), .assertValue("riding", 0...0),
        ],
        "omegaFail": [
            .act("defeat3"), .act("toppleL"), .shot("jawL"), .expect("OMEGA PROTOCOL!"),
            .act("expireMBSave"), .wait(2), .drain, .expect("OMEGA PROTOCOL FAILED"),
            .assertFlag("omega", false), .assertFlag("omegaLit", true), .wait(2), .assertValue("towersDown", 0...0),
        ],
        "omegaNotEarly": [
            .act("defeat2"), .assertFlag("omegaLit", false), .act("toppleL"), .expect("APEX REX SURFACES"),
            .act("mark"), .forbid("OMEGA", 2),
        ],
        // KC-WIZ-02: Protocol 2: the Kaiju return harder, ×2 scoring
        "protocol2": [
            .act("protocol2"), .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .assertValue("bossHP", 5...5),
            .markScore,
            .shot("jawL"), .expect("TIDEBREAKER HIT"), .assertScoreRange(100_000...100_000),   // 50,000 × 2
            .act("toppleC"), .act("mark"), .forbid("THE TIDE RISES", 18.5), .expect("THE TIDE RISES"),
        ],
        "protocol2Stomp": [
            .act("protocol2"), .act("defeat2"), .act("toppleL"), .expect("APEX REX SURFACES"),
            .assertValue("bossHP", 7...7), .act("mark"), .forbid("STOMP", 3.4), .expect("STOMP"),
        ],
        // T13 M7 v1 — KC-SKL-01: the skill shot
        "skillShot": [
            .act("skill1"), .markScore, .shot("lane1"), .expect("SKILL SHOT 25,000 · RAILGUN CHARGED"),
            .assertValue("railgunCharge", 3...3),                           // T13 T1 v1: every 4th (was 2 of 3)
            .shot("subwayRamp"), .expect("RAILGUN CHARGING"),
        ],
        "skillMiss": [
            .act("skill1"), .shot("lane0"), .expect("event:lane0"), .forbid("SKILL SHOT", 1),
            .act("skill1"), .wait(5.5), .shot("lane1"), .expect("event:lane1"), .forbid("SKILL SHOT", 1),
        ],
        // KC-BON-01: the D-E-F playfield multiplier
        "multiplier": [
            .shot("lane0"), .expect("event:lane0"), .shot("lane1"), .expect("event:lane1"),
            .shot("lane2"), .expect("2X PLAYFIELD"), .assertValue("playfieldX", 2...2),
            .markScore, .shot("harborOrbit"), .expect("HARBOR ORBIT"), .assertScoreRange(20_000...20_000),   // 10,000 × 2
            .drain, .expect("CITY DEFENSE BONUS 90,000"), .wait(1), .assertValue("playfieldX", 1...1),        // 45,000 × 2
        ],
        // KC-BON-02: the City Defense bonus
        "bonus": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .shot("jawL"), .expect("TIDEBREAKER HIT"),
            .wait(2.5), .assertValue("towersDown", 0...0),                           // the tide raised tower L
            .markScore, .drain, .expect("CITY DEFENSE BONUS 55,000"), .assertScoreRange(55_000...55_000),
            .assertValue("lastBonus", 55_000...55_000),                                // 3 towers 45,000 + 1 HP 10,000
        ],
        // KC-SAV-03: the extra ball
        "extraBall": [
            .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"), .act("bossHP1"),
            .shot("jawL"), .expect("VOLTJAW DEFEATED"), .expect("EXTRA BALL LIT"), .assertFlag("extraBallLit", true),
            .assertValue("ballsLeft", 3...3),
            .shot("evacScoop"), .expect("EXTRA BALL!"), .assertValue("ballsLeft", 4...4), .assertFlag("extraBallLit", false),
            .wait(2), .shot("evacScoop"), .expect("event:evacScoop"), .forbid("EXTRA BALL", 1),
        ],
        // KC-SAV-02: City Rebuild and the kickback
        "cityRebuild": [
            .act("toppleL"), .act("toppleC"), .assertValue("towersDown", 2...2),
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("CITY REBUILD 1"),
            .wait(1.5), .assertValue("towersDown", 1...1), .assertFlag("mechaLit", false),
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("CITY REBUILD 2"), .expect("MECHA DEPLOYMENT LIT"),
            .wait(1.5), .assertValue("towersDown", 0...0),
        ],
        "kickback": [
            .assertFlag("kickbackLit", true), .shot("leftOutlane"), .expect("KICKBACK!"), .assertFlag("kickbackLit", false),
            .wait(2), .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("KICKBACK 1/2"), .assertFlag("kickbackLit", false),
            .wait(1.5), .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("KICKBACK LIT"), .assertFlag("kickbackLit", true),   // T13 T1 v1: two Power Grids
        ],
        // KC-MB-01: Evacuation's second start, two towers in one ball
        "evacTwoTowers": [
            .shot("towerR"), .shot("towerR"), .shot("towerR"), .expect("event:towerFallR"), .assertFlag("evac", false),
            .wait(1.5), .shot("towerC"), .shot("towerC"), .shot("towerC"), .expect("TWO TOWERS DOWN · EVACUATE!"),
            .assertFlag("evac", true),
        ],
        // KC-NEG-01: the tilt's other losses
        "tiltLosses": [
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("HEX SHIELD UP"), .wait(0.5), .assertFlag("hexUp", true),
            .act("railgunHold4"), .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN CHARGING"),
            .nudge(.left), .wait(0.5), .nudge(.right), .expect("TILT WARNING"), .wait(0.5), .nudge(.up), .expect("TILT"),
            .wait(1), .assertFlag("hexUp", false), .assertFlag("railgunLoaded", false), .act("mark"), .forbid("RAILGUN", 5),
            .drain, .expect("BONUS FORFEITED · TILT"), .assertValue("lastBonus", 0...0),
        ],
        // KC-WIZ-02: Voltjaw's longer surge in Protocol 2
        "protocol2Surge": [
            .act("protocol2"), .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"), .assertValue("bossHP", 6...6),
            .act("surge19"), .assertFlag("surgeReady", false), .act("surge24"), .assertFlag("surgeReady", false),
            .shot("airstrikeOrbit"), .expect("POWER SURGE READY"),
            .markScore, .shot("jawL"), .expect("SURGE VOLTJAW HIT"), .assertScoreRange(200_000...200_000),   // 2 HP × 50,000 × 2
        ],
        // KC-MOD-01: Kaiju fights
        "fights": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"),
            .act("toppleR"), .expect("TOWER R DOWN · CHANNEL OPEN"), .forbid("SURFACES", 1),
            .assertValue("bossHP", 3...3),
            .drain, .expect("BALL 2"), .wait(1.2),
            .assertFlag("bossActive", true), .assertValue("bossHP", 3...3), .assertValue("defeated", 0...0),
        ],
        // KC-MOD-02: Tidebreaker
        "tidebreaker": [
            .markScore,
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .assertValue("bossHP", 3...3), .act("bossHP1"),
            .shot("jawL"), .expect("TIDEBREAKER DEFEATED"),
            .assertValue("defeated", 1...1), .assertFlag("bossActive", false),
            .assertScoreRange(215_000...215_000),                          // fall 15,000 + 1 HP 50,000 + 150,000
            .wait(1.5), .assertValue("towersDown", 0...0),
        ],
        // T13 T1 v2: past the first Kaiju a ramp-loaded railgun can't land the last hit; the channel finishes it
        "railgunNoKill": [
            .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"), .act("bossHP1"),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON VOLTJAW"),
            .expect("FINISH IT THROUGH A CHANNEL"), .forbid("DEFEATED", 1), .assertValue("bossHP", 1...1),
            .wait(2.5), .shot("jawL"), .expect("VOLTJAW DEFEATED"),
        ],
        // T13 T1 v2: a railgun the subway portal loaded (the centre channel) is a finisher, and says so
        "railgunFinisher": [
            .act("defeat1"), .act("toppleC"), .expect("VOLTJAW SURFACES"), .act("bossHP1"),
            .shot("towerC"), .expect("RAILGUN ARMED · FINISHER"), .expect("VOLTJAW DEFEATED"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false),
        ],
        // T13 T1 v2: on the first Kaiju any railgun shot may finish (Kc.firstKaijuEasyFinish); no FINISHER banner
        "firstKaijuFinish": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .act("bossHP1"),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .forbid("FINISHER", 1),
            .expect("TIDEBREAKER DEFEATED"),
        ],
        // T13 T1 v2: 600 balls at 1,500–3,000 pt/s straight at the island faces and tower fronts: none get in
        "fastShots": [
            .act("fastShots"), .wait(55), .assertValue("fastFired", 600...600), .assertValue("fastThrough", 0...0),
        ],
        // T13 T1 v1: the subway ramps toward the railgun count from zero when a Kaiju surfaces
        "railgunReset": [
            .shot("subwayRamp"), .expect("SUBWAY RAMP 1/3"), .shot("subwayRamp"), .expect("SUBWAY RAMP 2/3"),
            .assertValue("railgunCharge", 2...2),
            .act("toppleC"), .expect("TIDEBREAKER SURFACES"), .assertValue("railgunCharge", 0...0),
            .shot("subwayRamp"), .expect("SUBWAY RAMP 1/3"), .assertFlag("railgunLoaded", false),
        ],
        "tideAfterRailgun": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .act("toppleR"), .act("ramps2"),
            .shot("subwayRamp"), .expect("RAILGUN HIT"), .wait(1.5), .assertValue("towersDown", 0...0),
        ],
        // KC-MOD-03: Voltjaw
        "voltjaw": [
            .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"), .assertValue("bossHP", 4...4),
            .shot("airstrikeOrbit"), .expect("event:spinner"), .assertValue("spinRate", 1_000...1_000),
            .act("surge19"), .assertFlag("surgeReady", false),
            .shot("jawL"), .expect("VOLTJAW HIT"), .forbid("SURGE", 1), .assertValue("bossHP", 3...3),
            .act("surge19"), .shot("airstrikeOrbit"), .expect("POWER SURGE READY"), .assertFlag("surgeReady", true),
            .shot("jawL"), .expect("SURGE VOLTJAW HIT"), .assertValue("bossHP", 1...1), .assertFlag("surgeReady", false),
            .markScore,
            .shot("jawL"), .expect("VOLTJAW DEFEATED"), .assertScoreRange(300_000...300_000),
        ],
        "surgeRailgun": [
            .act("defeat1"), .act("toppleL"), .expect("VOLTJAW SURFACES"),
            .act("surge19"), .shot("airstrikeOrbit"), .expect("POWER SURGE READY"),
            .act("ramps2"), .shot("subwayRamp"), .expect("SURGE RAILGUN HIT"), .assertValue("bossHP", 2...2),   // T13 T1 v1: 1 + surge 1
        ],
        // KC-MOD-04: Apex Rex, on his real clocks
        "apexRex": [
            .act("defeat2"), .act("toppleL"), .expect("APEX REX SURFACES"), .assertValue("bossHP", 5...5),
            .forbid("STOMP", 5.4), .expect("STOMP"), .assertFlag("footUp", true),      // 6 s after he surfaces
            .shot("mecha0"), .expect("event:mecha0"),
            .markScore,
            .shot("mecha1"), .expect("FOOT KNOCKED DOWN"), .assertFlag("footUp", false),
            .assertScoreRange(37_500...37_500),                            // target 2,500 + bank 10,000 + 25,000
            .forbid("STOMP", 16.5), .expect("STOMP"),                      // 18 s after the foot came down
            .act("bossHP1"), .markScore,
            .shot("jawL"), .expect("APEX REX DEFEATED"), .assertScoreRange(450_000...450_000),
            .expect("OMEGA PROTOCOL LIT"), .assertFlag("omegaLit", true), .assertFlag("footUp", false),
        ],
        // KC-SAV-01: the ball save
        "ballSave": [
            .assertValue("ballsLeft", 3...3),
            .plunge(0.75), .wait(2.5), .drain, .expect("BALL SAVED"), .wait(1.2), .assertValue("ballsLeft", 3...3),
            .plunge(0.75), .wait(2.5), .drain, .expect("BALL 2"), .assertValue("ballsLeft", 2...2),
        ],
        "ballSaveTimeout": [
            .plunge(0.75), .wait(15), .drain, .expect("BALL 2"), .forbid("BALL SAVED", 1),
            .assertValue("ballsLeft", 2...2),
        ],
        // KC-SAV-02: the hex shield (the toy part)
        "hexShield": [
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("HEX SHIELD UP"), .wait(0.3),
            .assertFlag("hexUp", true),
            .shot("hexDrain"), .expect("ZAP! HEX SHIELD SAVE"), .assertFlag("hexUp", false),
            .shot("grid0"), .shot("grid1"), .shot("grid2"), .expect("HEX SHIELD UP"), .wait(0.3),
            .assertFlag("hexUp", true), .wait(19), .assertFlag("hexUp", false),
        ],
        // KC-NEG-01: the tilt (dead flippers until the next ball)
        "tilt": [
            .nudge(.left), .wait(0.5), .nudge(.right), .expect("TILT WARNING"), .wait(0.5), .nudge(.up),
            .expect("TILT"), .assertFlag("tilted", true),
            .drain, .expect("BALL 2"), .wait(1.2), .assertFlag("tilted", false),
        ],
        ]
    }()

    func debugStartRulesLab(_ script: String) {
        isAttractMode = false
        guard let lab = RulesLab.make(host: self, scripts: Self.rulesScripts, requested: script) else { exit(1) }
        rulesLab = lab
    }

    var rulesLabTableName: String { "kaijucut" }
    var rulesLabBallRadius: CGFloat { KcTableLayout.ballRadius }
    var rulesLabBallCount: Int { balls.count }
    var rulesLabScore: Int { game.score }
    var rulesLabFlags: Set<String> {
        var f: Set<String> = []
        if rules.boss != nil { f.insert("bossActive") }
        if rules.exposed { f.insert("exposed") }
        if upper.footUp { f.insert("footUp") }
        if rules.surgeReady { f.insert("surgeReady") }
        if rules.ballSaveOn { f.insert("ballSave") }
        if rules.omegaLit { f.insert("omegaLit") }
        if upper.railgunLoaded { f.insert("railgunLoaded") }
        if upper.hexUp { f.insert("hexUp") }
        if nudge.tilted { f.insert("tilted") }
        if rules.mood == .blackout { f.insert("blackout") }
        if rules.multiball == .evac { f.insert("evac") }
        if rules.multiball == .mecha { f.insert("mecha") }
        if rules.multiball == .omega { f.insert("omega") }
        if rules.omegaCoreReady { f.insert("omegaCore") }
        if rules.extraBallLit { f.insert("extraBallLit") }
        if rules.kickbackLit { f.insert("kickbackLit") }
        if rules.lockLit { f.insert("lockLit") }
        if rules.mechaLit { f.insert("mechaLit") }
        if rules.superLit { f.insert("superLit") }
        if rules.hurryUntil != nil { f.insert("hurry") }
        return f
    }
    func rulesLabValue(_ key: String) -> Int? {
        switch key {
        case "bossHP": return rules.bossHP
        case "defeated": return rules.defeated
        case "towersDown": return upper.towersDown
        case "surge": return rules.surge
        case "ballsLeft": return game.ballsLeft
        case "riding": return upper.debugRidingCount
        case "locks": return rules.locks
        case "protocol": return rules.protocolLevel
        case "playfieldX": return rules.playfieldX
        case "lastBonus": return rules.lastBonus
        case "railgunCharge": return upper.subwayRampsTowardRailgun
        case "rebuilds": return rules.cityRebuilds
        case "omegaShots": return rules.omegaShotsLit.count
        case "jackpot": return rules.jackpot
        case "scoopBalls": return upper.scoopCount
        case "fastFired": return abs(fastShotsFired)
        case "fastThrough": return fastThrough
        case "stillBalls":
            return balls.filter {
                $0.isOnFloor && !isOnPlunger($0) && !upper.isRiding($0) && !labParked.contains(ObjectIdentifier($0))
                    && hypot($0.physicsBody?.velocity.dx ?? 0, $0.physicsBody?.velocity.dy ?? 0) < 3
            }.count
        case "towerL": return upper.debugTowerHP(0)
        case "towerC": return upper.debugTowerHP(1)
        case "towerR": return upper.debugTowerHP(2)
        case "spinRate": return rules.labSpins > 0 ? rules.labSpinPoints / rules.labSpins : nil
        default: return nil
        }
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero, isUpper: false,
                               isHeld: !$0.isOnFloor, onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }

    /// Each shot: where the ball starts and how fast it goes. The flipper shots are -kcShotTest's gravity-solved aims
    /// at 1900 pt/s from the sweet spots; the rest fire straight at their part.
    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        func aimed(_ test: String) -> (CGPoint, CGVector)? {
            guard let t = KcUpperTable.testShots.first(where: { $0.name == test }) else { return nil }
            let d = CGVector(dx: t.to.x - t.from.x, dy: t.to.y - t.from.y)
            let len = hypot(d.dx, d.dy)
            return (t.from, CGVector(dx: d.dx / len * 1900, dy: d.dy / len * 1900))
        }
        func at(_ seg: [CGPoint]) -> (CGPoint, CGVector) {
            // a standup face: start 50 pt out from its middle on the table's side, fire straight at it
            let a = seg[0], b = seg[1]
            let m = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            var n = CGVector(dx: -(b.y - a.y), dy: b.x - a.x)
            let len = hypot(n.dx, n.dy)
            n = CGVector(dx: n.dx / len, dy: n.dy / len)
            if (284 - m.x) * n.dx + (500 - m.y) * n.dy < 0 { n = CGVector(dx: -n.dx, dy: -n.dy) }
            return (CGPoint(x: m.x + n.dx * 50, y: m.y + n.dy * 50), CGVector(dx: -n.dx * 1100, dy: -n.dy * 1100))
        }
        switch name {
        case "subwayRamp": return aimed("left ramp")
        case "mechaRamp": return aimed("right ramp")
        case "skyline": return aimed("skyline (tower C)")
        case "evacScoop": return aimed("evac scoop")
        case "harborOrbit": return aimed("left orbit")
        case "airstrikeOrbit": return aimed("right orbit")
        case "towerL": return (CGPoint(x: 222, y: 900), CGVector(dx: 0, dy: 1100))
        case "towerC": return (CGPoint(x: 284, y: 885), CGVector(dx: 0, dy: 1100))
        case "towerR": return (CGPoint(x: 346, y: 900), CGVector(dx: 0, dy: 1100))
        case "jawL":
            // up tower L's channel, past the divider, onto the jaw (blocked by tower L while it stands)
            let from = CGPoint(x: 209, y: 912), to = CGPoint(x: 255, y: 1036)
            let d = CGVector(dx: to.x - from.x, dy: to.y - from.y), len = hypot(d.dx, d.dy)
            return (from, CGVector(dx: d.dx / len * 1100, dy: d.dy / len * 1100))
        case "jawR":
            let from = CGPoint(x: 359, y: 912), to = CGPoint(x: 313, y: 1036)
            let d = CGVector(dx: to.x - from.x, dy: to.y - from.y), len = hypot(d.dx, d.dy)
            return (from, CGVector(dx: d.dx / len * 1100, dy: d.dy / len * 1100))
        case "hexDrain": return (CGPoint(x: 284, y: 240), CGVector(dx: 0, dy: -500))
        case "lane0", "lane1", "lane2":                 // down through a D-E-F rollover from the arch
            let r = KcUpperLayout.topLaneRollovers[Int(String(name.last!))!]
            return (CGPoint(x: r.x, y: r.y + 40), CGVector(dx: 0, dy: -300))
        case "leftOutlane": return (CGPoint(x: KcLayout.kickback.x, y: KcLayout.kickback.y + 110), CGVector(dx: 0, dy: -500))
        case "mecha0", "mecha1": return at(KcUpperLayout.mechaTargets[name == "mecha0" ? 0 : 1])
        case "grid0", "grid1", "grid2": return at(KcUpperLayout.gridTargets[Int(String(name.last!))!])
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let parked = balls.first { labParked.contains(ObjectIdentifier($0)) }
        if let old = parked ?? balls.first(where: { $0.isOnFloor && !isOnPlunger($0) && !upper.isRiding($0) }) {
            labParked.remove(ObjectIdentifier(old))
            removeBall(old)
        }
        let ball = KcBall(at: point)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = velocity
        return true
    }

    /// Sets free balls aside: frozen, hidden, off the table (right of the cabinet), until a drain or the next shot.
    func rulesLabParkBalls() {
        for b in balls where b.isOnFloor && !isOnPlunger(b) && !upper.isRiding(b) {
            labParked.insert(ObjectIdentifier(b))
            b.physicsBody?.isDynamic = false
            b.physicsBody?.velocity = .zero
            b.position = CGPoint(x: 720, y: 400 + CGFloat(labParked.count) * 40)
            b.isHidden = true
        }
    }

    func rulesLabSetHold(_ hold: Bool) {}
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }

    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = KcTableLayout.plungerMaxPull * power
        releasePlunger()
        return true
    }

    func rulesLabDrain() {
        labDrainCosts = true
        game.ballOnPlunger = false        // a ball taken off the plunger here wasn't launched: no ball save
        for b in balls where b.isOnFloor {
            labParked.remove(ObjectIdentifier(b))
            b.isHidden = false
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 284, y: KcLayout.drainLineY - 30)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }

    func rulesLabResetForNextScript() {
        upper.debugScoopHold = nil
        upper.debugRailgunExtra = 0
        newGame()
    }

    /// T13 H1 v1: DEBUG `-kcPose <goal>` sets the table up for one How to Play picture with the real rules (topples,
    /// Rules Lab shots, the rules' own debug setters), lets it settle, then freezes it and prints the camera
    /// (KCPOSE cam: centre, world pt per screen pt, view size) for tools/kc_howto_goals.py.
    func debugPose(_ name: String) {
        enum Step { case act(String), shot(String), wait(Double), run(() -> Void), until(String, Double) }
        let topple: [Step] = [.act("toppleL"), .wait(3)]
        let steps: [Step]
        switch name {
        case "map", "towers": steps = [.wait(2)]
        case "skill": steps = [.act("skill1"), .wait(1)]
        case "jaw": steps = topple
        case "railgun": steps = topple + [.act("ramps2"), .shot("subwayRamp"), .until("railgunLoaded", 8), .wait(0.6)]
        case "voltjaw": steps = [.act("defeat1")] + topple + [.act("surge19"), .wait(0.6)]
        case "apex": steps = [.act("defeat2")] + topple + [.act("stompNow"), .wait(2)]
        case "second": steps = [.act("defeat1")] + topple + [.act("bossHP1"), .shot("jawL"), .wait(4)]
        case "evac": steps = [.run { self.rules.debugSetLocks(2) }, .wait(1)]
        case "mecha": steps = [.act("qualifyMecha"), .wait(1)]
        case "omega": steps = [.act("defeat3"), .wait(0.5), .act("startEvacOmega"), .wait(1.6)]
        case "protocol2": steps = [.act("protocol2")] + topple
        case "lanes": steps = [.run { self.upper.debugLane(0); self.upper.debugLane(2) }, .wait(1)]
        case "hex": steps = [.act("kickbackOff")] + topple + [.shot("grid0"), .wait(1), .shot("grid1"), .wait(1),
                                                          .shot("grid2"), .wait(1.5)]
        default: steps = [.wait(1)]
        }
        isAttractMode = false
        Task { @MainActor in
            for s in steps {
                switch s {
                case .act("startEvacOmega"): self.rules.debugStartMultiball(.omega)
                case .act(let a): self.rulesLabAct(a)
                case .shot(let c):
                    if let (p, v) = self.rulesLabCannon(c) { _ = self.rulesLabFireShot(at: p, velocity: v) }
                case .wait(let t): try? await Task.sleep(for: .milliseconds(Int(t * 1000)))
                case .run(let f): f()
                case .until(let flag, let limit):
                    var t = 0.0
                    while !self.rulesLabFlags.contains(flag) && t < limit {
                        try? await Task.sleep(for: .milliseconds(50)); t += 0.05
                    }
                }
            }
            self.game.banner = nil
            self.isGamePaused = true
            if let cam = self.camera {
                print("KCPOSE cam \(cam.position.x) \(cam.position.y) \(cam.xScale) \(self.size.width) \(self.size.height) \(name)")
            }
        }
    }

    func rulesLabAct(_ action: String) {
        switch action {
        case "toppleL": upper.debugTopple(0)
        case "toppleC": upper.debugTopple(1)
        case "toppleR": upper.debugTopple(2)
        case "bossHP1": rules.debugSetHP(1)
        case "defeat1": rules.debugDefeat(1)
        case "defeat2": rules.debugDefeat(2)
        case "defeat3": rules.debugDefeat(3)
        case "ramps0": upper.debugSetLeftRamps(0)
        case "startEvac": rules.debugStartMultiball(.evac)
        case "protocol2": rules.debugSetProtocol(2)
        case "skill1": rules.debugSkill(1)
        case "rebuilds1": rules.debugSetRebuilds(1)
        case "kickbackOff": rules.debugSetKickback(false)
        case "surge24": rules.debugSetSurge(24)
        case "expireMBSave": rules.debugExpireMultiballSave()
        case "qualifyMecha": rules.debugQualifyMecha()
        case "scoopHold4": upper.debugScoopHold = 4
        case "railgunHold4": upper.debugRailgunExtra = 4
        case "mark": break                       // starts a fresh log window (for a .forbid after a shot's banners)
        case "surge19": rules.debugSetSurge(19)
        case "stompNow": rules.debugStompNow()
        case "ramps2": upper.debugSetLeftRamps(KcTuning.railgunEvery - 1)   // T13 T1 v1: the next subway ramp loads
        case "expireBallSave": rules.debugExpireBallSave()
        case "hitR": upper.debugHitTower(2, speed: 600, at: gameTime)
        case "slowHitR": upper.debugHitTower(2, speed: 100, at: gameTime + 1)
        case "portalBall": labPortalPending = true   // a second ball onto the portal while a ramp ball rides in
        case "fastShots":   // T13 T1 v2 (`-override Kc.fastSeed=n` for another set of shots)
            fastShotsLeft = 600; fastShotsFired = 0; fastThrough = 0
            fastSeed = UInt64(LabOverrides.cg("Kc.fastSeed", 1_592_620_337))
        default: print("RULES unknown act \(action)")
        }
    }
}
#endif
