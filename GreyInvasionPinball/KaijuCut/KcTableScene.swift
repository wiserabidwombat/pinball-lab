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

    private let game: KcGameState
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
    private var upper: KcUpperTable!
    /// T13 M3 v4: the flasher domes, their light pools and the lighting moods.
    private var flashers: KcFlashers!
    /// T13 M4 v1: the rules (bosses, the shield, scoring, ball save, lamps; docs/rules/kaiju-claude-cut.md).
    private var rules: KcRules!
    #if DEBUG
    fileprivate var rulesLab: RulesLab?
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

    private var balls: [KcBall] = []
    private var slingshots: [KcSlingshot] = []
    private var leftFlipper: KcFlipper!
    private var rightFlipper: KcFlipper!
    private var plunger: SKShapeNode!
    private var isBuilt = false
    /// Sling kicks this game (the build tag's only count until the rules).
    private var slingHits = 0
    private let hitHaptic = Haptic(style: .medium)

    // Plunger and input
    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    private var activeTouches: [UITouch: Control] = [:]
    private let nudge = Nudge()
    private var padLeft = false
    private var padRight = false
    private var padAArmed = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?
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
    static let buildTagText = "T13 M4 v2"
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
        #if DEBUG
        rules.onEventLog = { [weak self] in self?.rulesLab?.log($0) }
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
    }

    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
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

    private func removeBall(_ ball: KcBall) {
        #if DEBUG
        ballWatch[ObjectIdentifier(ball)] = nil
        #endif
        upper?.forget(ball)
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
    }

    private func removeAllBalls() {
        upper?.reset()
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
    }

    private func placeBallOnPlunger() {
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        let r = KcTableLayout.ballRadius
        let ball = KcBall(at: CGPoint(x: KcTableLayout.laneCenterX, y: KcTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
    }

    private func isOnPlunger(_ ball: KcBall) -> Bool {
        ball.isOnFloor && ball.position.x > KcLayout.laneWallX
            && ball.position.y < KcTableLayout.plungerRestTop + KcTableLayout.ballRadius * 3
    }

    private var plungerBall: KcBall? { balls.first(where: { isOnPlunger($0) }) }
    private var isBallOnPlunger: Bool { plungerBall != nil }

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

    private func releasePlunger() {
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
        #endif
        game.banner = text
        bannerClearAt = gameTime + KcTableLayout.bannerSeconds
    }

    private func updateStatus() {
        game.status = rules?.statusLine ?? "KAIJU PROTOCOL · CLAUDE CUT"
    }

    private func sfx(_ s: MonSound) {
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

    private func applyNudge(_ direction: Nudge.Direction) {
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
        let step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        lastRealTime = realTime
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
        upper.step(dt: dt, now: now, balls: balls)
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
        flashers.setMood(mood)
        flashers.update(dt: dt)
        upper.setBrightness(flashers.brightness)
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
                print("KCRUN t \(Int(now)) shots \(runShots) drains \(runDrains) stuck \(runStuck) score \(game.score) \(upper.tagInfo)")
            }
        }
        #endif

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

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
            if costsBall, balls.isEmpty, nextBallAt == nil, !game.isGameOver, rules.saveDrain(at: now) {
                nextBallAt = now + 0.8                                  // the ball save: the same ball again
            } else if costsBall, balls.isEmpty, nextBallAt == nil, !game.isGameOver {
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
            .shot("towerC"), .expect("RAILGUN LOCKED ON TIDEBREAKER"),     // tower C's channel: the subway portal
        ],
        // KC-PRG-02: the railgun
        "railgun": [
            .act("toppleC"), .expect("TIDEBREAKER SURFACES"),
            .act("ramps2"),
            .markScore,
            .shot("subwayRamp"), .expect("SUBWAY RAMP → RAILGUN"),
            .expect("RAILGUN LOCKED ON TIDEBREAKER"), .assertFlag("railgunLoaded", true),
            .expect("RAILGUN CRIT"), .assertValue("bossHP", 1...1),
            .assertScoreRange(120_000...120_000),                          // ramp 15,000 + shot 5,000 + 2 HP 100,000
        ],
        "railgunLoad": [
            .shot("subwayRamp"), .expect("SUBWAY RAMP 1/3"),
            .shot("subwayRamp"), .expect("SUBWAY RAMP 2/3"), .forbid("RAILGUN", 2), .assertFlag("railgunLoaded", false),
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
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .expect("RAILGUN CRIT"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3), .assertValue("towersDown", 0...0),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN LOCKED ON TIDEBREAKER"), .expect("TIDEBREAKER DEFEATED"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3),
            .act("defeat3"), .act("toppleL"), .act("toppleC"), .act("toppleR"), .assertValue("towersDown", 3...3),
            .act("ramps2"), .shot("subwayRamp"), .expect("RAILGUN CHARGING"), .expect("KAIJU CORE"),
            .wait(2.5), .assertValue("riding", 0...0), .assertFlag("railgunLoaded", false), .assertFlag("blackout", false),
            .act("mark"), .forbid("RAILGUN", 3),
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
        "tideAfterRailgun": [
            .act("toppleL"), .expect("TIDEBREAKER SURFACES"), .act("toppleR"), .act("ramps2"),
            .shot("subwayRamp"), .expect("RAILGUN CRIT"), .wait(1.5), .assertValue("towersDown", 0...0),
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
            .act("ramps2"), .shot("subwayRamp"), .expect("SURGE RAILGUN CRIT"), .assertValue("bossHP", 1...1),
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

    func rulesLabResetForNextScript() { newGame() }

    func rulesLabAct(_ action: String) {
        switch action {
        case "toppleL": upper.debugTopple(0)
        case "toppleC": upper.debugTopple(1)
        case "toppleR": upper.debugTopple(2)
        case "bossHP1": rules.debugSetHP(1)
        case "defeat1": rules.debugDefeat(1)
        case "defeat2": rules.debugDefeat(2)
        case "defeat3": rules.debugDefeat(3)
        case "mark": break                       // starts a fresh log window (for a .forbid after a shot's banners)
        case "surge19": rules.debugSetSurge(19)
        case "stompNow": rules.debugStompNow()
        case "ramps2": upper.debugSetLeftRamps(2)
        case "expireBallSave": rules.debugExpireBallSave()
        case "hitR": upper.debugHitTower(2, speed: 600, at: gameTime)
        case "slowHitR": upper.debugHitTower(2, speed: 100, at: gameTime + 1)
        default: print("RULES unknown act \(action)")
        }
    }
}
#endif
