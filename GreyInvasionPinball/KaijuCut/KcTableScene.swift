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
    #if DEBUG
    private static let autoLaunch = ProcessInfo.processInfo.arguments.contains("-kcAutoLaunch")
    private var autoLaunchAt: TimeInterval?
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
    static let buildTagText = "T13 M2 v3"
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
        for pts in [F.laneGuideLeft, F.laneGuideRight, F.outlanePostRailLeft, F.outlanePostRailRight] {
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
        addUpperTableNote()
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

    /// M1 only: a dim note where the upper table will go (its layout is M3).
    private func addUpperTableNote() {
        let label = SKLabelNode(text: "UPPER TABLE · M3")
        label.fontName = "Menlo-Bold"
        label.fontSize = 14
        label.fontColor = Self.labelColor
        label.position = CGPoint(x: KcLayout.centerX, y: 900)
        label.zPosition = -18
        addChild(label)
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
        let text = "\(fps)\(Self.buildTagText) · \(speed) · sling \(slingHits)"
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

    private func removeBall(_ ball: KcBall) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
    }

    private func removeAllBalls() {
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
        updateStatus()
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        plungerPull = 0
        plunger.position = KcTableLayout.plungerRestPosition
        placeBallOnPlunger()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        game.banner = text
        bannerClearAt = gameTime + KcTableLayout.bannerSeconds
    }

    private func updateStatus() {
        game.status = "KAIJU PROTOCOL · CLAUDE CUT · BALL \(game.ball) OF \(KcTableLayout.ballsPerGame)"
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

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        governInlanes()
        let onPlunger = isBallOnPlunger
        if game.ballOnPlunger != onPlunger { game.ballOnPlunger = onPlunger }
        #if DEBUG
        // T13 M2 v3: -kcAutoLaunch plunges each ball 1.5 s after it lands on the plunger (Simulator look checks).
        if Self.autoLaunch {
            if !onPlunger { autoLaunchAt = nil }
            else if let due = autoLaunchAt { if now >= due { autoLaunchAt = nil; plungerPull = KcTableLayout.plungerMaxPull * .random(in: 0.6...1); releasePlunger() } }
            else { autoLaunchAt = now + 1.5 }
        }
        #endif

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        // A drain: the last ball in play costs a ball; the next comes on the plunger.
        let drained = balls.filter { $0.isOnFloor && $0.position.y < KcLayout.drainLineY }
        if !drained.isEmpty {
            drained.forEach { removeBall($0) }
            cameraRig.shake(strength: 3, duration: 0.25)
            sfx(.drain)
            if balls.isEmpty, nextBallAt == nil, !game.isGameOver {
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
                game.add(KcPoints.slingshot)
                slingHits += 1
                lightRig?.flash(ballNode.position.x < KcLayout.centerX ? .slingLeft : .slingRight)
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        default:
            break
        }
    }
}

extension KcTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}
