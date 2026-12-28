// Table X: the table. Physics, input, the ball's switches, and the feedback. The rules are TxGame's, the music is
// TxBand's, everything drawn that isn't a machine part is TxLook's. Geometry: TxLayout (tools/tx_layout.py).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class TxScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    let game: TxGame
    private let settings: GameSettings
    let band: TxBand
    let look = TxLook()
    private let cam = SKCameraNode()
    private lazy var kit = KitSoundPlayer()
    weak var hostView: UIView?
    /// Robots and headless runs: no sound engine, the scene moves the music's clock itself.
    let silent: Bool
    /// The shot sweep: no drains, no rules' balls.
    var labMode = false
    var robotLog: ((String) -> Void)?

    private(set) var balls: [TxBall] = []
    private var slingshots: [TxSlingshot] = []
    private(set) var leftFlipper: TxFlipper!
    private(set) var rightFlipper: TxFlipper!
    private var ramp: TxRamp!
    private var plunger: SKNode!
    private var cans: [TxCan] = []
    private var floorEdges: [(CGPoint, CGPoint)] = [], rampEdges: [(CGPoint, CGPoint)] = []
    private var isBuilt = false
    private let hitHaptic = Haptic(style: .medium)
    private let softHaptic = Haptic(style: .soft)

    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    private var activeTouches: [UITouch: Control] = [:]
    private let nudge = Nudge()
    private var padLeft = false, padRight = false, padAArmed = false, padPulling = false, padPullByA = false
    private var padPeakPull: CGFloat = 0
    /// Robot control (DEBUG).
    var robotLeft = false, robotRight = false

    // The game clock moves by the clamped frame time only.
    private var lastRealTime: TimeInterval?
    private(set) var gameTime: TimeInterval = 0
    private var bannerClearAt: TimeInterval?
    private var lastBanner: String?

    // Balls waiting to be served by the auto-plunger, and saves
    private var toServe = 0
    private var serveAt: TimeInterval = 0
    private var saveUntil: TimeInterval = 0
    private var saveArmed = false
    private var newBallAt: TimeInterval?
    private var nightOverAt: TimeInterval?
    private var bonusAt: TimeInterval?
    private(set) var kickbackLit = true
    private var kickHeld: (ball: TxBall, until: TimeInterval)?

    // Switch state
    private var lastHit: [String: TimeInterval] = [:]
    private var cansResetAt: TimeInterval?
    private var spin: CGFloat = 0, spinTurned: CGFloat = 0
    private var pocketUntil: TimeInterval = -1
    private(set) var pocketFlips = 0, flips = 0
    private var hold: (ball: TxBall, since: TimeInterval, counted: Bool, playing: Bool)?
    private var shake: CGFloat = 0
    private var jolt = CGVector.zero
    var onSongFinished: ((TxSong) -> Void)?
    /// DEBUG probes: called on every counted shot.
    var onShot: ((TxShot) -> Void)?
    var onDrain: ((CGPoint) -> Void)?
    var onStep: ((TimeInterval) -> Void)?

    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls() }
        }
    }
    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() }
            isPaused = isGamePaused
            lastRealTime = nil
            band.seq.set(running: !isGamePaused)
            band.seq.set(open: isGamePaused ? 0.16 : 1)
            if isGamePaused { kit.stopRoll() }
        }
    }
    override var isPaused: Bool { didSet { if isGamePaused && !isPaused { isPaused = true } } }

    init(game: TxGame, settings: GameSettings, silent: Bool) {
        self.game = game
        self.settings = settings
        self.silent = silent
        band = TxBand(silent: silent)
        super.init(size: TxTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.02, green: 0.025, blue: 0.06, alpha: 1)
        game.stage = self
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: TxTableLayout.gravity)
        physicsWorld.contactDelegate = self
        addChild(cam)
        camera = cam
        look.build(in: self, camera: cam)
        buildTable()
        ArtDimming.install(in: self, z: -28.5)   // Settings: dim the table art
        refreshCamera()
    }
    override func didChangeSize(_ oldSize: CGSize) { super.didChangeSize(oldSize); refreshCamera() }

    /// The whole building is always on screen. On a tall phone the table fills the width; the sky runs up behind the score.
    private static let viewBottom: CGFloat = 46
    func refreshCamera() {
        guard isBuilt, size.width > 1, size.height > 1 else { return }
        let bottom = Self.viewBottom, top: CGFloat = 1312, left: CGFloat = 6, right: CGFloat = 599
        let s = max((right - left) / size.width, (top - bottom) / size.height)
        cam.setScale(s)
        // on a taller screen than ours the spare height goes to the sky
        cam.position = CGPoint(x: (left + right) / 2, y: bottom + size.height * s / 2)
        look.fit(viewSize: size)
    }

    // MARK: - Building

    private func buildTable() {
        typealias L = TxLayout
        wall(L.outerWall, friction: TxTableLayout.railFriction, restitution: TxTableLayout.railRestitution)
        for w in [L.rightWall, L.shooterLaneWall, L.laneGuideLeft, L.laneGuideRight, L.outlanePostRailLeft, L.outlanePostRailRight,
                  L.leftOrbitInner, L.rightOrbitInner, L.blockL, L.bankWall, L.bankBack, L.gale, L.galeSide, L.roofL, L.scoopBox, L.roofR] {
            wall(w)
        }
        for p in [L.laneGuidePostLeft, L.laneGuidePostRight, L.outlanePostLeft, L.outlanePostRight] { post(p, 5) }
        for p in L.lanePosts { post(p, 4.5) }
        for p in [L.leftOrbitInner[0], L.rightOrbitInner[0], L.leftOrbitInner.last!, L.rightOrbitInner.last!, L.scoopBox[1]] { post(p, 4) }
        // the two roof edges: rounded, but flush with the roofs, so a ball rolls off instead of resting against a bump
        for p in [CGPoint(x: 330, y: 849), CGPoint(x: 408, y: 865.8)] { post(p, 4) }

        for s in [L.slingLeft, L.slingRight] {
            let sling = TxSlingshot(top: s[0], corner: s[1], tip: s[2], artBaked: look.hasArt)
            sling.zPosition = -10
            addChild(sling)
            slingshots.append(sling)
        }
        leftFlipper = TxFlipper(side: .left, pivot: L.pivotLeft)
        rightFlipper = TxFlipper(side: .right, pivot: L.pivotRight)
        leftFlipper.zPosition = 6; rightFlipper.zPosition = 6
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        // the chimneys
        for (i, p) in L.bumpers.enumerated() {
            let n = SKNode()
            n.position = p
            n.name = "bumper\(i)"
            let b = SKPhysicsBody(circleOfRadius: L.bumperRadius)
            b.isDynamic = false; b.restitution = 0; b.friction = 0
            b.categoryBitMask = TxPhysicsCategory.bumper
            b.collisionBitMask = TxPhysicsCategory.ball
            b.contactTestBitMask = TxPhysicsCategory.ball
            n.physicsBody = b
            addChild(n)
        }
        // the trash cans
        let (a, b) = L.bankFace
        for i in 0..<3 {
            let f0 = CGFloat(i) / 3 + 0.008, f1 = CGFloat(i + 1) / 3 - 0.008
            let can = TxCan(from: CGPoint(x: a.x + (b.x - a.x) * f0, y: a.y + (b.y - a.y) * f0),
                            to: CGPoint(x: a.x + (b.x - a.x) * f1, y: a.y + (b.y - a.y) * f1), index: i)
            addChild(can)
            cans.append(can)
        }
        // Mr. Gale's shutter
        let g = SKNode()
        g.name = "gale"
        let gb = SKPhysicsBody(edgeFrom: L.galeFace.0, to: L.galeFace.1)
        gb.restitution = 0.35; gb.friction = 0.2
        gb.categoryBitMask = TxPhysicsCategory.target
        gb.collisionBitMask = TxPhysicsCategory.ball
        gb.contactTestBitMask = TxPhysicsCategory.ball
        g.physicsBody = gb
        addChild(g)

        var path = TxRampPath(start: L.rampMouth, heading: L.rampHeading)
        path.line(150)
        path.arc(radius: 52, turn: -(L.rampHeading + 20 * .pi / 180))
        let apex = path.length - 20
        path.line(L.rampLine)
        path.arc(radius: 50, turn: -70 * .pi / 180)
        path.line(L.rampTail)
        path.arc(radius: 120, turn: -18 * .pi / 180)
        path.arc(radius: 120, turn: 18 * .pi / 180)
        path.line(12)
        ramp = TxRamp(path: path, apexDistance: apex, mouthHalfWidth: 31, halfWidth: 20, flareLength: 70, postLength: 12,
                      lowLength: 72, artBaked: look.hasArt, topHeight: 40, riseLength: 130)
        addChild(ramp)
        for rail in [ramp.leftRail, ramp.rightRail] { rampEdges += zip(rail, rail.dropFirst()).map { ($0, $1) } }
        floorEdges += ramp.lowEdges
        look.addClothesline(path: path, from: apex, height: { [ramp] s in ramp!.heightAlong(s) })

        plunger = look.plunger
        plunger.position = TxTableLayout.plungerRestPosition
        let pb = SKPhysicsBody(rectangleOf: TxTableLayout.plungerSize)
        pb.isDynamic = false; pb.friction = 0.2; pb.restitution = 0
        pb.categoryBitMask = TxPhysicsCategory.wall
        pb.collisionBitMask = TxPhysicsCategory.ball
        plunger.physicsBody = pb
        if plunger.parent == nil { addChild(plunger) }

        let gate = SKNode()
        let gate0 = SKPhysicsBody(edgeFrom: L.launchGate.0, to: L.launchGate.1)
        gate0.friction = 0.05; gate0.restitution = 0.2
        gate0.categoryBitMask = TxPhysicsCategory.launchGate
        gate0.collisionBitMask = TxPhysicsCategory.ball
        gate.physicsBody = gate0
        addChild(gate)
        hitHaptic.prepare(); softHaptic.prepare()
    }

    private func wall(_ pts: [CGPoint], friction: CGFloat = TxTableLayout.wallFriction, restitution: CGFloat = TxTableLayout.wallRestitution) {
        let path = CGMutablePath()
        path.addLines(between: pts)
        let n = SKNode()
        let b = SKPhysicsBody(edgeChainFrom: path)
        b.friction = friction; b.restitution = restitution
        b.categoryBitMask = TxPhysicsCategory.wall
        b.collisionBitMask = TxPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
        for (p, q) in zip(pts, pts.dropFirst()) { floorEdges.append((p, q)) }
        if !look.hasArt { look.greyWall(path, in: self) }
    }
    private func post(_ p: CGPoint, _ r: CGFloat) {
        let n = SKNode()
        n.position = p
        let b = SKPhysicsBody(circleOfRadius: r)
        b.isDynamic = false; b.restitution = TxTableLayout.postRestitution; b.friction = 0.2
        b.categoryBitMask = TxPhysicsCategory.wall
        b.collisionBitMask = TxPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
    }

    // MARK: - Balls

    private func removeBall(_ b: TxBall) {
        b.removeFromParent()
        balls.removeAll(where: { $0 === b })
        if hold?.ball === b { hold = nil }
        if kickHeld?.ball === b { kickHeld = nil }
    }
    private func removeAllBalls() { balls.forEach { $0.removeFromParent() }; balls.removeAll(); hold = nil; kickHeld = nil }

    @discardableResult
    private func placeBallOnPlunger() -> TxBall {
        let r = TxTableLayout.ballRadius
        let ball = TxBall(at: CGPoint(x: TxTableLayout.laneCenterX, y: TxTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        return ball
    }
    private func isOnPlunger(_ b: TxBall) -> Bool {
        b.isOnFloor && b.position.x > TxLayout.laneWallX && b.position.y < TxTableLayout.plungerRestTop + TxTableLayout.ballRadius * 3
    }
    private var plungerBall: TxBall? { balls.first(where: { isOnPlunger($0) }) }

    private func launch(power: CGFloat) {
        guard let body = plungerBall?.physicsBody else { return }
        let v = TxTableLayout.minLaunchSpeed + pow(power, TxTableLayout.plungePowerExponent) * (TxTableLayout.maxLaunchSpeed - TxTableLayout.minLaunchSpeed)
        body.velocity = CGVector(dx: 0, dy: v)
        mech(.plungerRelease, 0.8)
        hitHaptic.impactOccurred()
        if saveArmed { saveArmed = false; saveUntil = gameTime + 18 }
    }
    private func releasePlunger() {
        launch(power: plungerPull < 4 ? TxTableLayout.tapLaunchPower : plungerPull / TxTableLayout.plungerMaxPull)
        plunger.run(.move(to: TxTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }
    #if DEBUG
    /// Lab: an empty table with one ball put somewhere.
    @discardableResult
    func labBall(at p: CGPoint, v: CGVector = .zero) -> TxBall {
        removeAllBalls(); toServe = 0; newBallAt = nil; bonusAt = nil; saveArmed = false; saveUntil = 0
        cans.forEach { $0.raise(animated: false) }; cansResetAt = nil
        let b = TxBall(at: p); addChild(b); balls.append(b); b.physicsBody?.velocity = v
        return b
    }
    func labClear() { removeAllBalls() }

    /// Pictures: the table in a state, with a ball or two hanging still. `-tableX pose -txPose <name>`
    func labPose(_ name: String) {
        newGame()
        removeAllBalls()
        saveArmed = false
        let six: [TxPart] = [.drums, .bass, .piano, .cello, .horn, .bottles]
        var at = [CGPoint(x: 300, y: 575)]
        func light(_ parts: [TxPart]) { for p in parts { band.join(p); look.join(p) } }
        switch name {
        case "take": light([.bass]); look.wake(.drums); game.labPose(joined: [.bass], recording: .drums, count: 7, score: 212_300); at = [CGPoint(x: 240, y: 720)]
        case "cello": light([.bass, .drums]); look.wake(.cello); game.labPose(joined: [.bass, .drums], recording: .cello, count: 1, score: 412_300); at = [CGPoint(x: 190, y: 232)]; robotLeft = true; updateFlippers()
        case "horn": light([.bass, .drums]); look.wake(.horn); game.labPose(joined: [.bass, .drums], recording: .horn, count: 1, score: 512_300)
        case "jamlit": light([.bass, .drums]); game.labPose(joined: [.bass, .drums], jamReady: true, score: 498_100)
        case "jam": light([.bass, .drums, .piano, .cello]); look.party(true); game.labPose(joined: [.bass, .drums, .piano, .cello], jam: true, score: 1_204_750); at = [CGPoint(x: 330, y: 640), CGPoint(x: 150, y: 470)]
        case "blackout": look.blackout(true); game.labPose(joined: six, phase: .blackout, done: 1, score: 2_310_000); at = [CGPoint(x: 360, y: 600)]
        case "knock": light(six); look.galeOpens(1); game.labPose(joined: six, phase: .knocking, done: 1, score: 2_910_000)
        case "sunrise": light(six + [.violin]); look.galeOpens(3); look.party(true); look.sunrise(0.6); game.labPose(joined: six + [.violin], phase: .sunrise, done: 6, score: 4_410_000); at = [CGPoint(x: 330, y: 640), CGPoint(x: 150, y: 470), CGPoint(x: 230, y: 1040)]
        case "morning": light(six + [.violin]); look.galeOpens(3); look.sunrise(1); game.labPose(joined: six + [.violin], phase: .sunrise, done: 9, score: 9_410_000)
        case "roof": game.labPose(joined: [], score: 9_100); at = [CGPoint(x: 230, y: 1130)]
        default: break
        }
        for p in at { let b = TxBall(at: p); addChild(b); balls.append(b) }
        physicsWorld.speed = 0
    }
    #endif
    /// Robots.
    func robotLaunch(_ power: CGFloat) { launch(power: power) }
    var ballWaiting: Bool { plungerBall != nil && toServe == 0 }

    func newGame() {
        isAttractMode = false
        removeAllBalls()
        toServe = 0; newBallAt = nil; nightOverAt = nil; bonusAt = nil; bannerClearAt = nil
        kickbackLit = true; pocketUntil = -1; spin = 0; flips = 0; pocketFlips = 0
        cans.forEach { $0.raise(animated: false) }
        cansResetAt = nil
        game.reset()
        game.isRobot = silent
        band.start()
        band.reset(night: 1)
        band.seq.set(master: Float(settings.soundVolume))
        band.seq.set(bed: 0.4)
        look.newNight(1, animated: false)
        padAArmed = false
        plungerPull = 0
        plunger.position = TxTableLayout.plungerRestPosition
        saveArmed = true; saveUntil = 0
        nudge.newBall()
        placeBallOnPlunger()
    }

    func applyVolume() { band.seq.set(master: Float(settings.soundVolume)) }

    private func mech(_ s: KitSound, _ v: Float = 1, rate: Float = 1) {
        guard !silent else { return }
        kit.play(s, volume: Float(settings.soundVolume) * v * 0.55, rate: rate)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        for t in touches {
            let p = t.location(in: view)
            let b = view.bounds
            if ballWaiting, !activeTouches.values.contains(.plunger),
               p.x > b.width * TxTableLayout.plungerZoneMinX, p.y > b.height * TxTableLayout.plungerZoneMinY {
                activeTouches[t] = .plunger
                plungerStartY = p.y
                plungerPull = 0
                mech(.plungerPull, 0.5)
            } else {
                activeTouches[t] = p.x < b.midX ? .left : .right
                nudge.swipeBegan(t, at: p)
            }
        }
        updateFlippers()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for t in touches {
            let p = t.location(in: view)
            switch activeTouches[t] {
            case .plunger:
                plungerPull = min(max((p.y - plungerStartY) * cam.yScale, 0), TxTableLayout.plungerMaxPull)
                plunger.position.y = TxTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                if let d = nudge.swipeMoved(t, to: p) { applyNudge(d) }
            case nil: break
            }
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { endTouches(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { endTouches(touches) }
    private func endTouches(_ touches: Set<UITouch>) {
        for t in touches {
            nudge.swipeEnded(t)
            if activeTouches.removeValue(forKey: t) == .plunger { releasePlunger() }
        }
        updateFlippers()
    }

    func updateFlippers() {
        guard leftFlipper != nil else { return }
        var l = activeTouches.values.contains(.left) || padLeft || robotLeft
        var r = activeTouches.values.contains(.right) || padRight || robotRight
        if nudge.tilted || game.isGameOver { l = false; r = false }
        if l && !leftFlipper.isPressed { flipped(right: false) }
        if r && !rightFlipper.isPressed { flipped(right: true) }
        leftFlipper.isPressed = l
        rightFlipper.isPressed = r
    }

    /// A flip within a tenth of a second of the beat puts the next shots in the pocket: double points.
    private func flipped(right: Bool) {
        mech(.flipper, 0.8)
        flips += 1
        game.rotateLanes(right: right)
        guard !balls.isEmpty, !ballWaiting else { return }
        let beat = band.seq.beat
        let off = abs(beat - beat.rounded()) * 60 / band.seq.tempo
        if off < 0.1 {
            pocketFlips += 1
            pocketUntil = gameTime + 2.4
            look.pocketFlash(right: right)
        }
    }
    private var inPocket: Bool { gameTime < pocketUntil }

    private func applyNudge(_ d: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { $0.isOnFloor && !isOnPlunger($0) }
        let out = nudge.nudge(d, at: gameTime, balls: free.compactMap { $0.physicsBody })
        Nudge.haptic(for: out)
        switch out {
        case .ignored: return
        case .nudged: jolt = CGVector(dx: d.unit.dx * 14, dy: d.unit.dy * 14)
        case .warning:
            jolt = CGVector(dx: d.unit.dx * 20, dy: d.unit.dy * 20)
            band.seq.fire(.broom, gain: 0.8)
            look.galeThump()
            banner("KEEP IT DOWN!")
        case .tilt:
            jolt = CGVector(dx: d.unit.dx * 30, dy: d.unit.dy * 30)
            band.seq.fire(.broom, gain: 1)
            band.seq.set(open: 0.12)
            look.galeThump()
            banner("TILT. THE BUILDING IS ASLEEP")
            updateFlippers()
        }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false; padRight = false; padPulling = false; padPeakPull = 0
        resetPlunger()
        updateFlippers()
    }
    private func releaseNonTouchControls() {
        for (t, k) in activeTouches where k == .plunger { activeTouches.removeValue(forKey: t) }
        padLeft = false; padRight = false; padPulling = false; padPeakPull = 0
        resetPlunger()
        updateFlippers()
    }
    private func resetPlunger() {
        if plungerPull > 0, let b = plungerBall {
            b.position.y = TxTableLayout.plungerRestTop + TxTableLayout.ballRadius + 2
            b.physicsBody?.velocity = .zero
        }
        plungerPull = 0
        plunger?.position = TxTableLayout.plungerRestPosition
    }

    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if !pad.aDown { padAArmed = true }
        if let d = pad.nudge { applyNudge(d) }
        if pad.left != padLeft || pad.right != padRight { padLeft = pad.left; padRight = pad.right; updateFlippers() }
        let pull = padAArmed ? pad.pull : 0
        let touching = activeTouches.values.contains(.plunger)
        if ballWaiting, !touching, pull > 0 || (padAArmed && pad.aDown) {
            padPulling = true
            if pad.aDown { padPullByA = true }
            padPeakPull = max(padPeakPull, pull)
            plungerPull = pull * TxTableLayout.plungerMaxPull
            plunger.position.y = TxTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * TxTableLayout.plungerMaxPull, byA = padPullByA
            padPeakPull = 0; padPullByA = false
            if ballWaiting, !touching, byA || peak >= 4 { plungerPull = peak; releasePlunger() } else { resetPlunger() }
        }
    }

    // MARK: - The frame

    override func update(_ realTime: TimeInterval) {
        let step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        lastRealTime = realTime
        gameTime += step
        let now = gameTime, dt = CGFloat(step)
        if !band.clockIsAudio { band.seq.advanceSilently(seconds: step) }
        for p in band.seq.takePlayed() { look.played(part: p.part, velocity: CGFloat(p.velocity), contour: CGFloat(p.contour)) }
        for f in [leftFlipper, rightFlipper] { f?.zPosition = look.isDark ? 34 : 6 }     // you can still find the flippers in the dark
        look.step(dt: dt, beat: band.seq.beat, game: game, balls: balls, kickback: kickbackLit)
        moveCamera(dt)
        guard !isAttractMode else { return }

        updateGamepad()
        onStep?(now)
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        let r = TxTableLayout.ballRadius
        for b in balls where b.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(b.position, ballRadius: r) {
                b.flipperGhostSteps = max(b.flipperGhostSteps, 1)
            }
            if let body = b.physicsBody, let v = InlaneGovernor.limited(body.velocity, at: b.position, leftGuide: TxTableLayout.governorGuide, mirrorSum: TxTableLayout.mirrorSum) {
                body.velocity = v
            }
        }
        slingshots.forEach { $0.settle() }
        stepSpinner(dt)
        stepHold(now)
        stepRides(now, dt)
        rescueStuck(now)

        if let b = game.banner, b != lastBanner { lastBanner = b; bannerClearAt = now + 1.9 }
        if let due = bannerClearAt, now >= due { bannerClearAt = nil; lastBanner = nil; game.banner = nil }
        if let due = cansResetAt, now >= due { cansResetAt = nil; cans.forEach { $0.raise(animated: true) }; mech(.bankReset, 0.7) }

        serve(now)
        drain(now)

        let waiting = ballWaiting
        if game.ballOnPlunger != waiting { game.ballOnPlunger = waiting }
        if game.pocket != inPocket { game.pocket = inPocket }
        let saving = saveArmed || now < saveUntil
        if game.ballSaveOn != saving { game.ballSaveOn = saving }
        game.tick(step, ballsInPlay: balls.count + toServe, live: !waiting && !balls.isEmpty && newBallAt == nil && nightOverAt == nil)

        if let due = nightOverAt, now >= due { nightOverAt = nil; beginNextNight() }
        if !silent { rollSound(Float(dt)) }
    }

    private func moveCamera(_ dt: CGFloat) {
        shake = LessFlashing.on ? 0 : max(0, shake - dt * 24)
        jolt.dx *= max(0, 1 - dt * 14); jolt.dy *= max(0, 1 - dt * 14)
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let s = cam.xScale
        let base = CGPoint(x: 302.5, y: Self.viewBottom + size.height * s / 2)
        cam.position = CGPoint(x: base.x + (CGFloat.random(in: -1...1) * shake - jolt.dx) * s, y: base.y + (CGFloat.random(in: -1...1) * shake - jolt.dy) * s)
    }

    private func rollSound(_ dt: Float) {
        var v: CGFloat = 0
        for b in balls where b.layer != .ride { if let u = b.physicsBody?.velocity { v = max(v, hypot(u.dx, u.dy)) } }
        let vol = v < 60 ? 0 : Float(min(1, v / 1500)) * 0.22 * Float(settings.soundVolume)
        kit.setRoll(volume: vol, rate: 0.8 + Float(min(1, v / 2000)) * 0.6, dt: dt)
    }

    private func serve(_ now: TimeInterval) {
        guard toServe > 0, now >= serveAt, newBallAt == nil else { return }
        if plungerBall == nil {
            placeBallOnPlunger()
            serveAt = now + 0.35
        } else {
            toServe -= 1
            launch(power: 0.62 + .random(in: 0...0.3, using: &labRandom))
            serveAt = now + 0.9
        }
    }
    private func addBalls(_ n: Int, save: TimeInterval) {
        toServe += n
        serveAt = gameTime + 0.8
        saveUntil = max(saveUntil, gameTime + save)
    }

    private func drain(_ now: TimeInterval) {
        for b in balls where b.isOnFloor && b.position.y < TxLayout.drainLineY {
            onDrain?(b.position)
            removeBall(b)
            if labMode { continue }
            mech(.drop, 0.5, rate: 0.7)
            shake = max(shake, 3)
            if now < saveUntil, !nudge.tilted {                  // the street sweeper brings it back
                toServe += 1
                serveAt = max(serveAt, now + 0.5)
                banner("ONE MORE")
                band.seq.fire(.ding, gain: 0.4)
            }
        }
        if labMode { return }
        if balls.isEmpty, toServe == 0, newBallAt == nil, bonusAt == nil, nightOverAt == nil, !game.isGameOver {
            // the last ball: the music goes behind a closed window while the bonus counts
            let bonus = game.noteBonus()
            if bonus > 0 { game.add(bonus / game.multiplier * game.multiplier); game.bonusLine = "\(game.notes) NOTES  \(bonus.formatted())" }
            band.seq.set(open: 0.17)
            look.dim(true)
            bonusAt = now + (silent ? 0.2 : 2.2)
        }
        if let due = bonusAt, now >= due {
            bonusAt = nil
            game.bonusLine = nil
            let over = game.ballsLeft <= 1
            game.ballLost()
            if over { finishGame() } else { newBallAt = now + 0.3 }
        }
        if let due = newBallAt, now >= due {
            newBallAt = nil
            nudge.newBall()
            band.seq.set(open: 1)
            look.dim(false)
            kickbackLit = true
            saveArmed = true
            placeBallOnPlunger()
            banner("BALL \(game.ball)")
        }
    }

    private func finishGame() {
        kit.stopRoll()
        if game.anyone { onSongFinished?(currentSong()) }
        band.seq.set(open: 1)
        band.seq.set(drip: false)
        look.dim(false)
    }
    func currentSong() -> TxSong {
        band.song(title: TxGame.title(parts: game.joinedParts, seed: game.score / 10 + game.nightNotes), night: game.night, score: game.score, joined: game.joinedParts)
    }

    private func beginNextNight() {
        game.nextNight()
        band.reset(night: game.night)
        look.newNight(game.night, animated: true)
        banner("NIGHT \(game.night)")
    }

    // MARK: - Things that move by themselves

    private func stepSpinner(_ dt: CGFloat) {
        guard spin > 0 else { return }
        spinTurned += spin * dt
        spin = max(0, spin - (1.4 * spin + 2.2) * dt)
        if spin < 0.4 { spin = 0 }
        while spinTurned >= 1 {
            spinTurned -= 1
            game.add(TxPoints.spin, inPocket: inPocket)
            mech(.spinner, 0.35)
            // a run: up while it's fast, down as it slows
            let h = 0.15 + 0.8 * min(1, spin / 17)
            if let (part, rec) = game.hit(roof: false, spin: true) { band.hit(part, height: h, strength: 0.5, record: rec) }
        }
        look.spin(spin, dt: dt)
    }

    /// A ball lying still on a raised flipper is a long note: Vera plays for as long as you hold it.
    private func stepHold(_ now: TimeInterval) {
        guard game.phase == .evening else { if hold != nil { hold = nil; look.holding(nil, 0) }; return }
        let held = balls.first { b in
            guard b.isOnFloor, let v = b.physicsBody?.velocity, hypot(v.dx, v.dy) < 45, b.position.y > 170, b.position.y < 300 else { return false }
            return b.position.x < TxLayout.centerX ? leftFlipper.isPressed : rightFlipper.isPressed
        }
        guard let held else {
            if let h = hold, now - h.since > 0.15 { hold = nil; look.holding(nil, 0) }
            return
        }
        if hold == nil || hold!.ball !== held { hold = (held, now, false, false) }
        guard var h = hold, game.recording == .cello else { return }
        let need = 3.0 * 60 / band.seq.tempo
        let t = now - h.since
        if t > 0.2, !h.playing, !h.counted {
            h.playing = true
            let c = [0.35, 0.6, 0.8, 0.5][game.count % 4]
            band.seq.fire(.cello, contour: Float(c), velocity: 0.8, length: 13)
            band.record(.cello, TxNote(step: game.count * 16 % 64, contour: Float(c), velocity: 0.7, length: 15))
            look.neighbourPlays(.cello)
        }
        look.holding(held, h.counted ? 0 : CGFloat(min(1, t / need)))
        if t >= need, !h.counted {
            h.counted = true
            game.heldNote()
            banner("THAT'S IT")
            softHaptic.impactOccurred()
        }
        hold = h
    }

    private struct Ride { var t: CGFloat = 0; var kind = 0 }
    private var rides: [ObjectIdentifier: Ride] = [:]

    /// The dumbwaiter: a second in the hatch, then up behind the wall to the roof.
    private func enterScoop(_ b: TxBall) {
        b.setLayer(.ride)
        b.physicsBody?.velocity = .zero
        b.position = TxLayout.scoop
        rides[ObjectIdentifier(b)] = Ride()
        mech(.holeIn, 0.8)
        hitHaptic.impactOccurred()
        shotMade(.scoop)
        band.seq.fire(.creak, gain: 0.5)
    }
    private func stepRides(_ now: TimeInterval, _ dt: CGFloat) {
        for b in balls where b.layer == .ride {
            let id = ObjectIdentifier(b)
            guard var r = rides[id] else { continue }
            r.t += dt
            let up = (r.t - 0.7) / 1.1
            b.alpha = r.t < 0.7 ? max(0, 1 - r.t * 3) : 0
            look.dumbwaiter(up < 0 ? 0 : min(1, up))
            b.physicsBody?.velocity = .zero
            if up >= 1 {
                rides[id] = nil
                b.alpha = 1
                b.position = CGPoint(x: 446, y: 925)
                b.previousPosition = b.position
                b.setLayer(.floor)
                b.physicsBody?.velocity = CGVector(dx: -150 + .random(in: -50...50, using: &labRandom), dy: 470)
                look.dumbwaiter(0)
                mech(.kickout, 0.8)
                band.seq.fire(.ding, gain: 0.5)
                Effects.burst(in: self, at: b.position, color: TxLook.lampGold, count: 10, speed: 150)
            } else { b.position = TxLayout.scoop; rides[id] = r }
        }
        if let k = kickHeld {                                    // the doorman: a push back up the left side
            k.ball.position = TxLayout.kickback
            k.ball.physicsBody?.velocity = .zero
            if now >= k.until {
                kickHeld = nil
                k.ball.physicsBody?.velocity = CGVector(dx: 0, dy: 1350)
                mech(.kickout, 1)
                band.seq.fire(.kickback, gain: 0.6)
                hitHaptic.impactOccurred()
                look.doorman()
            }
        }
    }

    private var slowSince: [ObjectIdentifier: (CGPoint, TimeInterval, Int)] = [:]
    private(set) var stuckLog: [CGPoint] = []
    private func rescueStuck(_ now: TimeInterval) {
        for b in balls where b.layer != .ride && !isOnPlunger(b) {
            let id = ObjectIdentifier(b)
            let p = b.position
            // out of the building altogether
            if p.x < -20 || p.x > 620 || p.y > 1190 {
                stuckLog.append(p)
                b.setLayer(.floor); b.position = CGPoint(x: 284, y: 640); b.previousPosition = b.position; b.physicsBody?.velocity = .zero
            }
            guard let s = slowSince[id], hypot(p.x - s.0.x, p.y - s.0.y) < (s.2 > 0 ? 45 : 6) else { slowSince[id] = (p, now, 0); continue }
            let cradled = p.y < 300 && (leftFlipper.isPressed || rightFlipper.isPressed)
            if cradled { slowSince[id] = (p, now, 0); continue }
            if now - s.1 > 2.5 + Double(s.2) * 1.0 {
                stuckLog.append(p)
                b.physicsBody?.velocity = CGVector(dx: .random(in: -260...260, using: &labRandom), dy: s.2 == 0 ? 120 : 420)
                slowSince[id] = (s.0, s.1, s.2 + 1)
                if s.2 > 4 { b.setLayer(.floor); b.position = CGPoint(x: 284, y: 640); b.previousPosition = b.position; slowSince[id] = nil }
            }
        }
        if slowSince.count > 12 { slowSince.removeAll() }
    }

    // MARK: - Shots and hits

    private func banner(_ t: String) { game.banner = t }
    func height(_ y: CGFloat) -> CGFloat { min(1, max(0, (y - 280) / 860)) }

    private func sound(at p: CGPoint, roof: Bool, strength: CGFloat = 0.7) {
        if let (part, rec) = game.hit(roof: roof) { band.hit(part, height: height(p.y), strength: strength, record: rec) }
        else { band.seq.fire(.tap, gain: 0.35, pan: Float((p.x - 284) / 300), rate: 0.8 + Double(height(p.y)) * 0.6) }
        look.ripple(at: p)
    }

    private func shotMade(_ s: TxShot) {
        onShot?(s)
        if inPocket { banner("IN THE POCKET  X2") }
        look.shot(s)
        if !labMode { game.shot(s, inPocket: inPocket) }
    }

    private func once(_ key: String, _ gap: TimeInterval) -> Bool {
        if let t = lastHit[key], gameTime - t < gap { return false }
        lastHit[key] = gameTime
        return true
    }

    /// Did the ball's path since the last step cross the segment a–b? +1 from its right side to its left, −1 back, 0 no.
    private static func crossed(_ p0: CGPoint, _ p1: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Int {
        let ab = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let s0 = ab.dx * (p0.y - a.y) - ab.dy * (p0.x - a.x), s1 = ab.dx * (p1.y - a.y) - ab.dy * (p1.x - a.x)
        guard (s0 > 0) != (s1 > 0) else { return 0 }
        let t = s0 / (s0 - s1)
        let q = CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
        let u = ((q.x - a.x) * ab.dx + (q.y - a.y) * ab.dy) / max(0.001, ab.dx * ab.dx + ab.dy * ab.dy)
        guard u >= 0, u <= 1 else { return 0 }
        return s1 > 0 ? 1 : -1
    }

    private var orbitArm: [ObjectIdentifier: (left: TimeInterval, right: TimeInterval)] = [:]

    private func switches(_ b: TxBall, _ p0: CGPoint, _ p1: CGPoint) {
        typealias L = TxLayout
        let id = ObjectIdentifier(b)
        var arm = orbitArm[id] ?? (-9, -9)
        // the loops: armed low going up, made round the shoulder of the arch
        if Self.crossed(p0, p1, CGPoint(x: 15, y: 800), CGPoint(x: L.orbitLeftX, y: 800)) == 1 { arm.left = gameTime }
        let spinner = Self.crossed(p0, p1, CGPoint(x: L.orbitRightX, y: 800), CGPoint(x: 548, y: 800))
        if spinner != 0 {
            if spinner == 1 { arm.right = gameTime }
            let v = b.physicsBody?.velocity ?? .zero
            spin = min(22, max(spin, abs(v.dy) / 75))
            b.physicsBody?.velocity = CGVector(dx: v.dx, dy: v.dy * 0.93)
        }
        if Self.crossed(p0, p1, CGPoint(x: 120, y: 1036), CGPoint(x: 62, y: 1084)) != 0, p1.x > p0.x, gameTime - arm.left < 2.5 {
            arm.left = -9
            sound(at: p1, roof: true); shotMade(.leftOrbit)
        }
        if Self.crossed(p0, p1, CGPoint(x: 448, y: 1036), CGPoint(x: 552, y: 1084)) != 0, p1.x < p0.x, gameTime - arm.right < 2.5 {
            arm.right = -9
            sound(at: p1, roof: true); shotMade(.rightOrbit)
        }
        orbitArm[id] = arm
        // the alley
        if Self.crossed(p0, p1, CGPoint(x: L.alleyMin, y: 862), CGPoint(x: L.alleyMax, y: 862)) == 1, once("alley", 1) {
            sound(at: p1, roof: true); shotMade(.alley)
        }
        // the three lanes over the roof
        if p0.y >= L.laneY, p1.y < L.laneY, p1.x > 200, p1.x < 368 {
            let i = p1.x < 257 ? 0 : p1.x < 311 ? 1 : 2
            if once("lane\(i)", 0.4) {
                game.add(TxPoints.lane, inPocket: inPocket)
                mech(.rollover, 0.6)
                sound(at: p1, roof: true)
                look.lane(i)
                if game.lane(i) { look.lanesDone() }
            }
        }
        // the doorman's outlane
        if p1.x < 74, p1.y < 330, p0.y >= 330, kickbackLit, kickHeld == nil {
            kickbackLit = false
            kickHeld = (b, gameTime + 0.45)
        }
        // inlanes tick
        if p0.y >= 420, p1.y < 420 {
            let inlane = (p1.x > 75 && p1.x < 132) || (p1.x > 436 && p1.x < 493)
            if inlane, once("inlane", 0.3) { mech(.rollover, 0.4); sound(at: p1, roof: false, strength: 0.4) }
        }
    }

    override func didSimulatePhysics() {
        guard isBuilt, !isAttractMode else { return }
        let r = TxTableLayout.ballRadius
        for b in balls {
            guard let body = b.physicsBody else { continue }
            if b.flipperGhostSteps > 0 { b.flipperGhostSteps -= 1 }
            let p0 = b.previousPosition
            switch b.layer {
            case .floor:
                keepOut(b, floorEdges, bounce: 0.3)
                leftFlipper.solveSwing(b, ballRadius: r)
                rightFlipper.solveSwing(b, ballRadius: r)
                let v = body.velocity, s = hypot(v.dx, v.dy)
                if s > TxTableLayout.maxBallSpeed { let k = TxTableLayout.maxBallSpeed / s; body.velocity = CGVector(dx: v.dx * k, dy: v.dy * k) }
                let p = b.position
                let (ga, gb) = TxLayout.launchGate
                b.setLaunchGateSolid(p.x > TxLayout.laneWallX - 40 && (gb.x - ga.x) * (p.y - ga.y) - (gb.y - ga.y) * (p.x - ga.x) > 0)
                switches(b, p0, p)
                if ramp.entrySwitch.crossing(from: p0, to: p) == .forward, body.velocity.dy > 0 {
                    b.setLayer(.rampUp); b.activeRamp = ramp
                } else if abs(p.x - TxLayout.scoop.x) < 26, p.y > TxLayout.scoop.y - 10, p.y < TxLayout.scoop.y + 26 {
                    enterScoop(b)
                }
            case .rampUp:
                keepOut(b, rampEdges, bounce: 0.05)
                let v = body.velocity
                if ramp.madeSwitch.crossing(from: p0, to: b.position) == .forward {
                    b.setLayer(.rampDown)
                    sound(at: b.position, roof: false); shotMade(.ramp)
                } else if ramp.entrySwitch.crossing(from: p0, to: b.position) == .backward, v.dy < 0 {
                    b.setLayer(.floor)
                }
                offRamp(b)
            case .rampDown:
                let v = body.velocity, s = hypot(v.dx, v.dy)
                if s > 620 { body.velocity = CGVector(dx: v.dx * 620 / s, dy: v.dy * 620 / s) }
                else if s < 90 {                                 // never stalls on the washing line
                    let q = ramp.path
                    if let i = q.points.indices.min(by: { hypot(q.points[$0].x - b.position.x, q.points[$0].y - b.position.y) < hypot(q.points[$1].x - b.position.x, q.points[$1].y - b.position.y) }) {
                        body.velocity = CGVector(dx: cos(q.headings[i]) * 170, dy: sin(q.headings[i]) * 170)
                    }
                }
                look.washing(ballAt: b.position)
                if ramp.exitSwitch.crossing(from: p0, to: b.position) == .forward {
                    b.setLayer(.floor)
                    body.velocity = CGVector(dx: 0, dy: -260)
                } else { offRamp(b) }
            case .ride: break
            }
            b.rampHeight = b.layer == .rampUp || b.layer == .rampDown ? ramp.height(at: b.position) : 0
            b.previousPosition = b.position
            b.previousVelocity = body.velocity
            b.updateLook()
        }
    }
    /// A hard shot moves further than its own radius in a step, so an edge can miss it. If the centre went through a wall,
    /// put the ball back on the side it came from and turn it.
    private func keepOut(_ b: TxBall, _ edges: [(CGPoint, CGPoint)], bounce: CGFloat) {
        guard let body = b.physicsBody else { return }
        let r = TxTableLayout.ballRadius
        for _ in 0..<3 {
            let p0 = b.previousPosition, p1 = b.position
            let d = CGVector(dx: p1.x - p0.x, dy: p1.y - p0.y)
            guard abs(d.dx) + abs(d.dy) > 3 else { return }
            var first: (t: CGFloat, n: CGVector)?
            for (a, q) in edges {
                let e = CGVector(dx: q.x - a.x, dy: q.y - a.y)
                let den = d.dx * e.dy - d.dy * e.dx
                guard abs(den) > 0.0001 else { continue }
                let t = ((a.x - p0.x) * e.dy - (a.y - p0.y) * e.dx) / den
                let u = ((a.x - p0.x) * d.dy - (a.y - p0.y) * d.dx) / den
                guard t >= 0, t <= 1, u >= 0, u <= 1, t < first?.t ?? 2 else { continue }
                let l = max(hypot(e.dx, e.dy), 0.001)
                var n = CGVector(dx: -e.dy / l, dy: e.dx / l)
                if n.dx * d.dx + n.dy * d.dy > 0 { n = CGVector(dx: -n.dx, dy: -n.dy) }
                first = (t, n)
            }
            guard let f = first else { return }
            b.position = CGPoint(x: p0.x + d.dx * f.t + f.n.dx * (r + 0.5), y: p0.y + d.dy * f.t + f.n.dy * (r + 0.5))
            let v = body.velocity, into = v.dx * f.n.dx + v.dy * f.n.dy
            if into < 0 { body.velocity = CGVector(dx: v.dx - (1 + bounce) * into * f.n.dx, dy: v.dy - (1 + bounce) * into * f.n.dy) }
            tunnels += 1
        }
    }
    private(set) var tunnels = 0
    private func offRamp(_ b: TxBall) {
        if b.layer != .floor, ramp.distanceToCenterline(b.position) > ramp.maxHalfWidth + 14 { stuckLog.append(b.position); b.setLayer(.floor) }
    }

    // MARK: - Contacts

    fileprivate func handleContact(_ c: SKPhysicsContact) {
        let ballish = TxPhysicsCategory.ball | TxPhysicsCategory.ghostBall
        let (bb, other) = c.bodyA.categoryBitMask & ballish != 0 ? (c.bodyA, c.bodyB) : (c.bodyB, c.bodyA)
        guard bb.categoryBitMask & ballish != 0, let ball = bb.node as? TxBall, let node = other.node else { return }
        switch other.categoryBitMask {
        case TxPhysicsCategory.slingshot:
            if let s = node.parent as? TxSlingshot, s.hit(ball: bb, at: gameTime) {
                game.add(TxPoints.sling)
                hitHaptic.impactOccurred(intensity: 0.6)
                mech(.sling, 0.7)
                sound(at: ball.position, roof: false, strength: 0.6)
                look.awning(left: ball.position.x < 284)
            }
        case TxPhysicsCategory.bumper:
            guard let name = node.name, once(name, 0.07) else { return }
            var d = CGVector(dx: ball.position.x - node.position.x, dy: ball.position.y - node.position.y)
            let l = max(hypot(d.dx, d.dy), 0.01)
            d = CGVector(dx: d.dx / l, dy: d.dy / l)
            bb.velocity = CGVector(dx: d.dx * 640, dy: d.dy * 640)
            game.add(TxPoints.bumper, inPocket: inPocket)
            hitHaptic.impactOccurred(intensity: 0.8)
            mech(.bumper, 0.6)
            sound(at: node.position, roof: true, strength: 0.8)
            look.chimney(Int(name.suffix(1)) ?? 0)
        case TxPhysicsCategory.target:
            if let can = node as? TxCan, can.hit() {
                mech(.drop, 0.9)
                hitHaptic.impactOccurred(intensity: 0.7)
                sound(at: ball.position, roof: false, strength: 1)
                pendingCans = true
            } else if node.name == "gale", once("gale", 0.25) {
                mech(.standup, 0.8)
                band.seq.fire(.knock, gain: 0.7)
                hitHaptic.impactOccurred(intensity: 0.7)
                sound(at: ball.position, roof: false)
                look.galeThump()
                shotMade(.gale)
            }
        default: break
        }
    }
    private var pendingCans = false

    override func didFinishUpdate() {
        guard pendingCans else { return }                         // structural changes wait for the end of the step
        pendingCans = false
        for can in cans where can.isDown && !can.gone { can.drop(); shotMade(.cans) }
        if cans.allSatisfy({ $0.isDown }), cansResetAt == nil {
            cansResetAt = gameTime + 1.6
            game.add(TxPoints.bank, inPocket: inPocket)
            if !kickbackLit { kickbackLit = true; banner("THE DOORMAN IS BACK") }
        }
    }
}

extension TxScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) { MainActor.assumeIsolated { handleContact(contact) } }
}

// MARK: - What the rules ask for

extension TxScene: TxStage {
    func play(_ part: TxPart, solo: Bool) {
        look.neighbourPlays(part)
        if solo {                                                // a fill: a quick run on their instrument
            for h in [0.35, 0.55, 0.7, 0.9, 0.75] { band.hit(part, height: CGFloat(h) + .random(in: -0.06...0.06), strength: 0.9, record: false) }
        } else {
            let base = CGFloat(game.count) / 4
            for h in [0.3, 0.55, 0.45, 0.7] { band.hit(part, height: min(1, h + base * 0.4), strength: 0.8, record: true) }
        }
    }
    func neighbourWoke(_ part: TxPart) {
        band.seq.fire(.window, gain: 0.7)
        look.wake(part)
    }
    func neighbourJoined(_ part: TxPart) {
        band.join(part)
        look.join(part)
        band.seq.fire(.chime, gain: 0.35)
        shake = max(shake, 2)
        hitHaptic.impactOccurred()
    }
    func neighbourPaused(_ part: TxPart) {}
    func startJam() { addBalls(1, save: 14); look.party(true) }
    func jamEnded() { look.party(false) }
    func lightsOut() {
        band.seq.fire(.powerDown, gain: 0.9)
        for p in TxPart.allCases { band.seq.set(p, gain: p == .bass ? 0.35 : 0) }
        look.blackout(true)
        shake = 6
        saveUntil = max(saveUntil, gameTime + 10)
    }
    func fuseFound(_ n: Int, at shot: TxShot) {
        band.seq.fire(.spark, gain: 0.9)
        band.seq.set(n == 1 ? .cello : .piano, gain: 0.6)        // the music comes back a room at a time
        look.fuse(n, at: shot)
        shake = 4
        hitHaptic.impactOccurred()
    }
    func lightsOn() {
        band.seq.fire(.powerUp, gain: 0.9)
        for p in TxPart.allCases { band.seq.set(p, gain: 1) }
        look.blackout(false)
        shake = 6
    }
    func knocked(_ n: Int) {
        band.seq.fire(.knock, gain: 1)
        look.galeOpens(n)
    }
    func startSunrise() {
        addBalls(2, save: 25)
        band.seq.set(bpm: band.seq.nightBPM + 8)
        band.seq.set(drip: false)
        band.seq.fire(.cheer, gain: 0.6)
        look.party(true)
    }
    func sunMoved(_ progress: Double, shot: TxShot) { look.sunrise(CGFloat(progress)); shake = max(shake, 3) }
    func sunrisePaused() { band.drop(.violin); look.party(false); look.galeOpens(1); band.seq.set(bpm: band.seq.nightBPM) }
    func morning() {
        look.party(false)
        look.sunrise(1)
        band.seq.fire(.cheer, gain: 0.9)
        band.seq.fire(.chime, gain: 0.6)
        onSongFinished?(currentSong())
        saveUntil = gameTime + 20                                // nobody loses a ball to a sunrise
        nightOverAt = gameTime + (silent ? 0.5 : 11)
    }
    func big(_ text: String, _ sub: String?) { look.big(text, sub); robotLog?(text) }
}

/// One of the three trash cans: a drop target.
final class TxCan: SKNode {
    private(set) var isDown = false
    private(set) var gone = false
    let look: SKSpriteNode
    init(from a: CGPoint, to b: CGPoint, index: Int) {
        let len = hypot(b.x - a.x, b.y - a.y), ang = atan2(b.y - a.y, b.x - a.x)
        look = SKSpriteNode(imageNamed: "tx_can")
        look.size = CGSize(width: 30, height: 36)
        super.init()
        position = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        look.zPosition = 4
        look.position = CGPoint(x: 0, y: 14)
        addChild(look)
        zPosition = 1
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -len / 2 * cos(ang), y: -len / 2 * sin(ang)))
        path.addLine(to: CGPoint(x: len / 2 * cos(ang), y: len / 2 * sin(ang)))
        path.addLine(to: CGPoint(x: len / 2 * cos(ang), y: len / 2 * sin(ang) + 7))
        path.addLine(to: CGPoint(x: -len / 2 * cos(ang), y: -len / 2 * sin(ang) + 7))
        path.closeSubpath()
        let body = SKPhysicsBody(polygonFrom: path)
        body.isDynamic = false; body.restitution = 0.3; body.friction = 0.2
        body.categoryBitMask = TxPhysicsCategory.target
        body.collisionBitMask = TxPhysicsCategory.ball
        body.contactTestBitMask = TxPhysicsCategory.ball
        physicsBody = body
    }
    required init?(coder: NSCoder) { fatalError() }
    func hit() -> Bool { guard !isDown else { return false }; isDown = true; return true }
    func drop() {
        gone = true
        physicsBody?.categoryBitMask = 0
        look.run(.group([.scale(to: 0.5, duration: 0.12), .fadeAlpha(to: 0.0, duration: 0.14)]))
    }
    func raise(animated: Bool) {
        isDown = false; gone = false
        physicsBody?.categoryBitMask = TxPhysicsCategory.target
        look.removeAllActions()
        look.run(.group([.scale(to: 1, duration: animated ? 0.15 : 0), .fadeAlpha(to: 1, duration: animated ? 0.1 : 0)]))
    }
}
