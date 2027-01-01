// Window Seat: the table. Physics, input, the ball's switches and the feedback. The rules are WsGame's, the lamps are
// WsLights', the picture is WsRenderer's: this scene is never drawn, only stepped. Geometry: WsLayout.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

enum WsSfx: String, CaseIterable { case clue, dark, blind, seen, shush, phone, busy, wrong, solved, jackpot, superb, visitor, step, relight, safe, caught, thunder, lanes, target, extra, combo, skill, save, bonus }

final class WsScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }
    /// ready: a ball is on the plunger. live: playing. bonus: counting up after a drain. over: the end.
    enum Mode { case ready, live, bonus, over }

    let game: WsGame
    private let settings: GameSettings
    let lights = WsLights()
    let music: WsMusic
    private lazy var kit: KitSoundPlayer = { let k = KitSoundPlayer(); k.preload(WsSfx.allCases.map { "ws_sfx_\($0.rawValue)" }); return k }()
    weak var hostView: UIView?
    /// Robots and headless runs: no sound engine.
    let silent: Bool
    /// The shot sweep: no drains, no rules.
    var labMode = false
    /// While `labMode` is on: whether an outlane throws the ball back up (the Shot Lab switches it off).
    var labKicks = true
    #if DEBUG
    /// The Shot Lab (WsLab.swift): called every frame while it runs, and how fast its table time goes.
    var labStep: ((TimeInterval) -> Void)?
    var labSpeed: (() -> Double)?
    #endif
    var robotLog: ((String) -> Void)?

    private(set) var balls: [WsBall] = []
    private var slingshots: [WsSlingshot] = []
    private(set) var leftFlipper: WsFlipper!
    private(set) var rightFlipper: WsFlipper!
    private var ramps: [WsRamp] = []
    private var plunger: SKNode!
    private var floorEdges: [(CGPoint, CGPoint)] = [], rampEdges: [[(CGPoint, CGPoint)]] = []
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

    private var lastRealTime: TimeInterval?
    private(set) var gameTime: TimeInterval = 0
    private(set) var flips = 0
    private(set) var mode: Mode = .ready
    // Balls to come and balls to save
    private var toServe = 0, serveAt: TimeInterval = 0
    private var saveUntil: TimeInterval = -1
    private var savedOnce = false
    private var bonusUntil: TimeInterval = 0
    private var skillLane: Int?
    private var kickHeld: [ObjectIdentifier: (side: Int, until: TimeInterval)] = [:]
    /// Balls on the telephone.
    private var onPhone: [ObjectIdentifier: TimeInterval] = [:]
    private var phoneShut: TimeInterval = 0

    // Switch state
    private var lastHit: [String: TimeInterval] = [:]
    private var spin: CGFloat = 0, spinTurned: CGFloat = 0
    private var ringDown: [CGFloat] = [0, 0, 0], slung: [CGFloat] = [0, 0]
    private var shake: CGFloat = 0
    private var jolt = CGVector.zero
    /// DEBUG probes.
    var onShot: ((WsShot) -> Void)?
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
            guard isGamePaused != oldValue else { return }
            if isGamePaused { releaseNonTouchControls() }
            isPaused = isGamePaused
            lastRealTime = nil
            music.hold(isGamePaused)
            if isGamePaused { kit.stopRoll() }
        }
    }
    override var isPaused: Bool { didSet { if isGamePaused && !isPaused { isPaused = true } } }

    init(game: WsGame, settings: GameSettings, silent: Bool) {
        self.game = game
        self.settings = settings
        self.silent = silent
        music = WsMusic(silent: silent)
        super.init(size: WsTableLayout.worldSize)
        scaleMode = .aspectFit
        backgroundColor = .black
        game.say = { [weak self] a, b, s in self?.lights.say(a, b, s) }
        game.cue = { [weak self] c, i in self?.cue(c, i) }
        game.addBalls = { [weak self] n, save in self?.addBalls(n, save: save) }
        game.log = { [weak self] t in self?.robotLog?(t) }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: WsTableLayout.gravity)
        physicsWorld.contactDelegate = self
        buildTable()
    }

    // MARK: - Building

    private func buildTable() {
        typealias L = WsLayout
        wall(L.outerWall, friction: WsTableLayout.railFriction, restitution: WsTableLayout.railRestitution)
        for w in [L.rightWall, L.shooterLaneWall, L.laneGuideLeft, L.laneGuideRight, L.outlanePostRailLeft, L.outlanePostRailRight,
                  L.leftOrbitInner, L.rightOrbitInner, L.blockL, L.blockR, L.alleyL, L.alleyR, L.phone] { wall(w) }
        for p in [L.laneGuidePostLeft, L.laneGuidePostRight, L.outlanePostLeft, L.outlanePostRight] { post(p, 5) }
        for p in L.lanePosts { post(p, 4.5) }
        for p in [L.leftOrbitInner[0], L.rightOrbitInner[0], L.leftOrbitInner.last!, L.rightOrbitInner.last!, L.alleyL[0], L.alleyR[0]] { post(p, 4) }
        for x in [CGFloat(252), 316] { post(CGPoint(x: x, y: 802), 3) }

        for s in [L.slingLeft, L.slingRight] {
            let sling = WsSlingshot(top: s[0], corner: s[1], tip: s[2], artBaked: true)
            addChild(sling)
            slingshots.append(sling)
        }
        leftFlipper = WsFlipper(side: .left, pivot: L.pivotLeft)
        rightFlipper = WsFlipper(side: .right, pivot: L.pivotRight)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        for (i, p) in L.bumpers.enumerated() {
            let n = SKNode()
            n.position = p
            n.name = "bumper\(i)"
            let b = SKPhysicsBody(circleOfRadius: L.bumperRadius)
            b.isDynamic = false; b.restitution = 0; b.friction = 0
            b.categoryBitMask = WsPhysicsCategory.bumper
            b.collisionBitMask = WsPhysicsCategory.ball
            b.contactTestBitMask = WsPhysicsCategory.ball
            n.physicsBody = b
            addChild(n)
        }
        for (i, t) in L.targets.enumerated() {
            let n = SKNode()
            n.name = "target\(i)"
            let b = SKPhysicsBody(edgeFrom: t.0, to: t.1)
            b.restitution = 0.35; b.friction = 0.2
            b.categoryBitMask = WsPhysicsCategory.target
            b.collisionBitMask = WsPhysicsCategory.ball
            b.contactTestBitMask = WsPhysicsCategory.ball
            n.physicsBody = b
            addChild(n)
        }
        // up the ramp, over to the outside, and back down the wall to the inlane on the same side
        for right in [false, true] {
            let k: CGFloat = right ? -1 : 1
            var path = WsRampPath(start: right ? CGPoint(x: L.centerX * 2 - L.rampMouth.x, y: L.rampMouth.y) : L.rampMouth, heading: right ? .pi - L.rampHeading : L.rampHeading)
            path.line(L.rampRise)
            let turn = 1.5 * .pi - L.rampHeading
            path.arc(radius: L.rampCurl, turn: k * turn)
            let apex = L.rampRise + turn * L.rampCurl * 0.55
            path.line(L.rampDown)
            path.arc(radius: L.rampSRadius, turn: k * L.rampSTurn)
            path.arc(radius: L.rampSRadius, turn: -k * L.rampSTurn)
            path.line(L.rampTail)
            let r = WsRamp(path: path, apexDistance: apex, mouthHalfWidth: 31, halfWidth: 20, flareLength: 70, postLength: 12,
                           lowLength: 72, artBaked: true, topHeight: L.rampTop, riseLength: L.rampRiseLength)
            addChild(r)
            ramps.append(r)
            rampEdges.append([r.leftRail, r.rightRail].flatMap { rail in zip(rail, rail.dropFirst()).map { ($0, $1) } })
            floorEdges += r.lowEdges
        }

        plunger = SKNode()
        plunger.position = WsTableLayout.plungerRestPosition
        let pb = SKPhysicsBody(rectangleOf: WsTableLayout.plungerSize)
        pb.isDynamic = false; pb.friction = 0.2; pb.restitution = 0
        pb.categoryBitMask = WsPhysicsCategory.wall
        pb.collisionBitMask = WsPhysicsCategory.ball
        plunger.physicsBody = pb
        addChild(plunger)

        let gate = SKNode()
        let gate0 = SKPhysicsBody(edgeFrom: L.launchGate.0, to: L.launchGate.1)
        gate0.friction = 0.05; gate0.restitution = 0.2
        gate0.categoryBitMask = WsPhysicsCategory.launchGate
        gate0.collisionBitMask = WsPhysicsCategory.ball
        gate.physicsBody = gate0
        addChild(gate)
        hitHaptic.prepare(); softHaptic.prepare()
    }

    private func wall(_ pts: [CGPoint], friction: CGFloat = WsTableLayout.wallFriction, restitution: CGFloat = WsTableLayout.wallRestitution) {
        let path = CGMutablePath()
        path.addLines(between: pts)
        let n = SKNode()
        let b = SKPhysicsBody(edgeChainFrom: path)
        b.friction = friction; b.restitution = restitution
        b.categoryBitMask = WsPhysicsCategory.wall
        b.collisionBitMask = WsPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
        for (p, q) in zip(pts, pts.dropFirst()) { floorEdges.append((p, q)) }
    }
    private func post(_ p: CGPoint, _ r: CGFloat) {
        let n = SKNode()
        n.position = p
        let b = SKPhysicsBody(circleOfRadius: r)
        b.isDynamic = false; b.restitution = WsTableLayout.postRestitution; b.friction = 0.2
        b.categoryBitMask = WsPhysicsCategory.wall
        b.collisionBitMask = WsPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
    }

    // MARK: - Balls

    private func removeBall(_ b: WsBall) {
        b.removeFromParent()
        balls.removeAll(where: { $0 === b })
        let id = ObjectIdentifier(b)
        kickHeld[id] = nil; onPhone[id] = nil; orbitArm[id] = nil
    }
    private func removeAllBalls() { balls.forEach { $0.removeFromParent() }; balls.removeAll(); kickHeld = [:]; onPhone = [:]; orbitArm = [:]; inGarden = [:]; cameUp = [:] }

    @discardableResult
    private func placeBallOnPlunger() -> WsBall {
        let ball = WsBall(at: CGPoint(x: WsTableLayout.laneCenterX, y: WsTableLayout.plungerRestTop + WsTableLayout.ballRadius + 2))
        addChild(ball)
        balls.append(ball)
        return ball
    }
    private func isOnPlunger(_ b: WsBall) -> Bool {
        b.isOnFloor && b.position.x > WsLayout.laneWallX && b.position.y < WsTableLayout.plungerRestTop + WsTableLayout.ballRadius * 3
    }
    private var plungerBall: WsBall? { balls.first(where: { isOnPlunger($0) }) }

    private func launch(power: CGFloat) {
        guard mode == .ready || mode == .live, let body = plungerBall?.physicsBody else { return }
        let v = WsTableLayout.minLaunchSpeed + pow(power, WsTableLayout.plungePowerExponent) * (WsTableLayout.maxLaunchSpeed - WsTableLayout.minLaunchSpeed)
        body.velocity = CGVector(dx: 0, dy: v)
        mech(.plungerRelease, 0.8)
        hitHaptic.impactOccurred()
        if mode == .ready {
            mode = .live
            if !savedOnce { saveUntil = gameTime + 12 }
            music.play(true)
        }
    }
    private func releasePlunger() {
        launch(power: plungerPull < 4 ? WsTableLayout.tapLaunchPower : plungerPull / WsTableLayout.plungerMaxPull)
        plunger.run(.move(to: WsTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    // MARK: - The game

    func newGame() {
        isAttractMode = false
        removeAllBalls()
        toServe = 0; flips = 0; lastHit = [:]; spin = 0
        if !silent { stuckLog = [] }                              // the robots count them over a whole run
        lights.reset()
        game.isRobot = silent
        game.reset()
        music.setVolume(settings.soundVolume)
        music.wake()
        padAArmed = false
        plungerPull = 0
        plunger.position = WsTableLayout.plungerRestPosition
        nextBall()
    }
    private func nextBall() {
        mode = .ready
        savedOnce = false; saveUntil = -1; toServe = 0
        nudge.newBall()
        removeAllBalls()
        skillLane = Int.random(in: 0..<3, using: &labRandom)
        placeBallOnPlunger()
        updateFlippers()
    }
    func toMenu() {
        removeAllBalls()
        mode = .ready
        isGamePaused = false
        isAttractMode = true
        lights.reset()
        music.sleep()
    }
    func applyVolume() { music.setVolume(settings.soundVolume) }

    private func addBalls(_ n: Int, save: Double) {
        guard !labMode else { return }
        toServe += n
        serveAt = gameTime + 1.4
        saveUntil = max(saveUntil, gameTime + save)
    }
    /// The trough feeds the plunger and the plunger fires itself.
    private func serve(_ now: TimeInterval) {
        guard toServe > 0, now >= serveAt else { return }
        if plungerBall == nil {
            placeBallOnPlunger()
            serveAt = now + 0.35
        } else {
            toServe -= 1
            launch(power: 0.62 + .random(in: 0...0.3, using: &labRandom))
            serveAt = now + 0.9
        }
    }
    private func drain(_ now: TimeInterval) {
        for b in balls where b.isOnFloor && b.position.y < WsLayout.drainLineY {
            onDrain?(b.position)
            removeBall(b)
            if labMode { continue }
            mech(.drop, 0.5, rate: 0.7)
            shake = max(shake, 2)
            if now < saveUntil + 1.5, !nudge.tilted {
                toServe += 1; serveAt = max(serveAt, now + 0.5)
                if !game.isMultiball { savedOnce = true; saveUntil = -1; lights.say("SAME BALL AGAIN", "THAT ONE DIDN'T COUNT", 2.4); sfx(.save) }
            }
        }
        guard !labMode, mode == .live else { return }
        let left = balls.count + toServe
        if left == 1, game.isMultiball, now > saveUntil { game.multiballOver() }
        guard left == 0 else { return }
        mode = .bonus
        saveUntil = -1
        kit.stopRoll()
        music.play(false)
        bonusUntil = now + (silent ? 0.2 : nudge.tilted ? 1.6 : 3.4)
        bonusLine = nudge.tilted ? ("NO BONUS", "YOU TILTED") : ("BONUS  \(game.bonus.formatted())", "\(game.multiplier)X")
        if !nudge.tilted { sfx(.bonus) }
        robotLog?("drained")
        updateFlippers()
    }
    private var bonusLine: (String, String) = ("", "")
    private func endBonus() {
        if game.ballOver(tilted: nudge.tilted) { nextBall() } else {
            mode = .over
            robotLog?("over")
            sfx(.dark, 0.6)
        }
    }

    // MARK: - Sound

    private func mech(_ s: KitSound, _ v: Float = 1, rate: Float = 1) {
        guard !silent else { return }
        kit.play(s, volume: Float(settings.soundVolume) * v * 0.55, rate: rate)
    }
    private func sfx(_ s: WsSfx, _ v: Float = 0.7, rate: Float = 1) {
        guard !silent else { return }
        kit.play(clip: "ws_sfx_\(s.rawValue)", volume: Float(settings.soundVolume) * v, rate: rate)
    }
    private func cue(_ c: WsGame.Cue, _ i: Int) {
        func window(_ i: Int, _ k: Float) { lights.flash("w\(i)", WsLights.hue[i] * k) }
        switch c {
        case .clue: sfx(.clue, 0.8, rate: 1 + 0.03 * Float(i)); window(i, 2.2); hitHaptic.impactOccurred(intensity: 0.7)
        case .dark: sfx(.dark, 0.5, rate: 0.9 + 0.05 * Float(i)); lights.goodnight(i)
        case .blind: sfx(.blind, 0.5)
        case .seen: sfx(.seen, 0.35 + 0.15 * Float(i)); softHaptic.impactOccurred()
        case .shush: sfx(.shush, 0.8); for k in 0..<3 { lights.flash("shh\(k)", WsLights.mint * 3) }
        case .phone: sfx(i == 0 ? .phone : .busy, 0.7)
        case .wrong: sfx(.wrong, 0.8); shake = max(shake, 3)
        case .solved: sfx(.solved, 1); shake = 5; hitHaptic.impactOccurred(); lights.flashAll(WsLights.warm * 4)
        case .jackpot: sfx(.jackpot, 0.95, rate: 1 + 0.04 * Float(i)); shake = max(shake, 3); hitHaptic.impactOccurred(); window(i, 3); lights.flashAll(WsLights.hue[i] * 3)
        case .superJackpot: sfx(.superb, 1); shake = 6; hitHaptic.impactOccurred(); lights.flashAll(WsLights.white * 6); for k in 0..<6 { window(k, 3) }
        case .visitor: sfx(.visitor, 1); for k in 0..<6 { window(k, 2) }; hitHaptic.impactOccurred()
        case .step: sfx(.step, 0.75, rate: 0.95 + .random(in: 0...0.1)); softHaptic.impactOccurred(intensity: 0.8)
        case .relight: sfx(.relight, 0.8, rate: 0.9 + 0.1 * Float(i)); lights.flash("gi2", WsLights.warm * 3)
        case .safe: sfx(.safe, 0.9); lights.flashAll(WsLights.warm * 4)
        case .caught: sfx(.caught, 1); shake = 6; hitHaptic.impactOccurred()
        case .storm, .thunder: sfx(.thunder, 1); lights.thunder(); shake = 4; hitHaptic.impactOccurred()
        case .lanes: sfx(.lanes, 0.7); for k in 0..<3 { lights.flash("eye\(k)", WsLights.amber * 3) }
        case .target: sfx(.target, i == 0 ? 0.35 : 0.7)
        case .block: sfx(i == 0 ? .solved : .superb, 1); shake = 6; lights.flashAll(WsLights.white * 6)
        case .extra: sfx(.extra, 1); mech(.knocker, 1)
        case .combo: sfx(.combo, 0.5, rate: 0.9 + 0.12 * Float(min(i, 6)))
        case .skill: sfx(.skill, 0.8); lights.flash("eye\(i)", WsLights.amber * 4)
        case .save: sfx(.save)
        }
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        if mode == .bonus { bonusUntil = min(bonusUntil, gameTime + 0.25) }
        for t in touches {
            let p = t.location(in: view)
            let b = view.bounds
            if ballWaiting, !activeTouches.values.contains(.plunger),
               p.x > b.width * WsTableLayout.plungerZoneMinX, p.y > b.height * WsTableLayout.plungerZoneMinY {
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
                plungerPull = min(max((p.y - plungerStartY) * 0.75, 0), WsTableLayout.plungerMaxPull)
                plunger.position.y = WsTableLayout.plungerRestPosition.y - plungerPull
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
        if nudge.tilted || game.isGameOver || mode == .bonus { l = false; r = false }
        if l && !leftFlipper.isPressed { flipped(right: false) }
        if r && !rightFlipper.isPressed { flipped(right: true) }
        leftFlipper.isPressed = l
        rightFlipper.isPressed = r
    }

    private func flipped(right: Bool) {
        mech(.flipper, 0.8)
        flips += 1
        if mode == .live { game.turnEyes(right: right) }
    }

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
            lights.say("CAREFUL", "THEY HEARD THAT", 1.6)
            sfx(.wrong, 0.4)
        case .tilt:
            jolt = CGVector(dx: d.unit.dx * 30, dy: d.unit.dy * 30)
            sfx(.wrong)
            lights.say("TILT", "YOU WOKE THE WHOLE BLOCK", 3)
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
            b.position.y = WsTableLayout.plungerRestTop + WsTableLayout.ballRadius + 2
            b.physicsBody?.velocity = .zero
        }
        plungerPull = 0
        plunger?.position = WsTableLayout.plungerRestPosition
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
            plungerPull = pull * WsTableLayout.plungerMaxPull
            plunger.position.y = WsTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * WsTableLayout.plungerMaxPull, byA = padPullByA
            padPeakPull = 0; padPullByA = false
            if ballWaiting, !touching, byA || peak >= 4 { plungerPull = peak; releasePlunger() } else { resetPlunger() }
        }
    }


    // MARK: - The frame

    override func update(_ realTime: TimeInterval) {
        let frame = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        #if DEBUG
        let step = frame * (labSpeed?() ?? 1)
        #else
        let step = frame
        #endif
        lastRealTime = realTime
        gameTime += step
        let now = gameTime, dt = CGFloat(step)
        shake = max(0, shake - dt * 16)
        jolt.dx *= max(0, 1 - dt * 14); jolt.dy *= max(0, 1 - dt * 14)
        for i in 0..<3 { ringDown[i] = max(0, ringDown[i] - dt / 0.09) }
        for i in 0..<2 { slung[i] = max(0, slung[i] - dt / 0.08) }
        guard !isAttractMode, !frozen else { return }

        updateGamepad()
        onStep?(now)
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        let r = WsTableLayout.ballRadius
        for b in balls where b.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(b.position, ballRadius: r) {
                b.flipperGhostSteps = max(b.flipperGhostSteps, 1)
            }
            if let body = b.physicsBody, let v = InlaneGovernor.limited(body.velocity, at: b.position, leftGuide: WsTableLayout.governorGuide, mirrorSum: WsTableLayout.mirrorSum) {
                body.velocity = v
            }
        }
        slingshots.forEach { $0.settle() }
        stepSpinner(dt)
        #if DEBUG
        if let labStep { stepPhone(now); labStep(now); return }   // the lab's ball is its own: no push, no drain, no new ball
        #endif
        if labMode { stepKicks(now); stepPhone(now); rescueStuck(now); drain(now); return }
        switch mode {
        case .ready: rescueStuck(now)
        case .live:
            game.step(step, ballInPlay: onPhone.count < balls.count)
            game.stormCheck()
            stepKicks(now); stepPhone(now); rescueStuck(now); serve(now); drain(now)
        case .bonus: if now >= bonusUntil { endBonus() }
        case .over: break
        }
        if !silent {
            if mode == .live { rollSound(Float(dt)) }
            music.step(dt: Float(step), mode: game.mode, live: mode == .live)
        }
    }
    private func rollSound(_ dt: Float) {
        var v: CGFloat = 0
        for b in balls where b.layer != .held { if let u = b.physicsBody?.velocity { v = max(v, hypot(u.dx, u.dy)) } }
        let vol = v < 60 ? 0 : Float(min(1, v / 1500)) * 0.2 * Float(settings.soundVolume)
        kit.setRoll(volume: vol, rate: 0.8 + Float(min(1, v / 2000)) * 0.6, dt: dt)
    }

    /// What the renderer needs, once per drawn frame.
    func picture(dt: Double) -> WsPicture {
        let seen = balls.filter { $0.layer != .held }
        let lead = seen.filter { !isOnPlunger($0) }.min { $0.position.y < $1.position.y } ?? seen.first
        let table = WsLights.Table(game: game, attract: isAttractMode, ballSave: gameTime < saveUntil || (mode == .ready && !savedOnce), waiting: mode == .ready, skillLane: mode == .ready || skillLane != nil && mode == .live ? skillLane : nil,
                                   ballAt: lead.map { SIMD2(Float($0.position.x), Float($0.position.y)) }, phoneBusy: !onPhone.isEmpty, bonus: mode == .bonus ? bonusLine : nil)
        if labSettle { labSettle = false; lights.jumpScore(isAttractMode ? game.high : game.score); lights.settle(table) } else if !isPaused || isAttractMode { lights.step(dt, table) }
        var p = lights.picture
        let r = WsTableLayout.ballRadius
        p.balls = seen.map { b in
            let q = b.position, v = frozen ? .zero : b.physicsBody?.velocity ?? .zero, z = Float(b.height + r)
            return WsPicture.Ball(at: SIMD3(Float(q.x), Float(q.y), z), was: SIMD3(Float(q.x - v.dx / 120), Float(q.y - v.dy / 120), z), onRamp: b.height > 4)
        }
        func arm(_ f: WsFlipper) -> SIMD4<Float> {
            let a = f.zRotation + (f.side == .right ? .pi : 0)
            return SIMD4(Float(f.position.x), Float(f.position.y), Float(cos(a)), Float(sin(a)))
        }
        p.flipL = arm(leftFlipper); p.flipR = arm(rightFlipper)
        p.parts = ["flipL": Float(leftFlipper.raisedPart), "flipR": Float(rightFlipper.raisedPart),
                   "plunger": Float((WsTableLayout.plungerRestPosition.y - plunger.position.y) / WsTableLayout.plungerMaxPull),
                   "spin": Float((spinAt * 2).truncatingRemainder(dividingBy: 1)),
                   "ring0": Float(ringDown[0]), "ring1": Float(ringDown[1]), "ring2": Float(ringDown[2]), "slingL": Float(slung[0]), "slingR": Float(slung[1])]
        if !UIAccessibility.isReduceMotionEnabled, !frozen, !isPaused {
            let a = LessFlashing.on ? 0 : shake * 0.0007
            p.shake = SIMD2(Float(.random(in: -1...1) * a + jolt.dx * 0.0009), Float(.random(in: -1...1) * a + jolt.dy * 0.0009))
        }
        return p
    }
    private var labSettle = false
    private var frozen = false

    // MARK: - Things that move by themselves

    /// Turns so far, in whole turns.
    private var spinAt: CGFloat = 0
    private func stepSpinner(_ dt: CGFloat) {
        guard spin > 0 else {
            let rest = (spinAt * 2).rounded() / 2                       // the sign swings back to hang straight
            spinAt += (rest - spinAt) * min(1, dt * 8)
            return
        }
        spinTurned += spin * dt
        spinAt += spin * dt * 0.5
        spin = max(0, spin - (1.4 * spin + 2.2) * dt)
        if spin < 0.4 { spin = 0 }
        while spinTurned >= 1 {
            spinTurned -= 1
            if !labMode, mode == .live { game.spin(); mech(.spinner, 0.35) }
        }
    }
    /// An outlane with its lamp lit throws the ball back up.
    private func stepKicks(_ now: TimeInterval) {
        for b in balls {
            guard let k = kickHeld[ObjectIdentifier(b)] else { continue }
            b.position = k.side == 0 ? WsLayout.kickback : WsLayout.kickbackRight
            b.physicsBody?.velocity = .zero
            if now >= k.until {
                kickHeld[ObjectIdentifier(b)] = nil
                b.physicsBody?.velocity = CGVector(dx: 0, dy: 1350)
                mech(.kickout, 1)
                hitHaptic.impactOccurred()
                lights.flash(k.side == 0 ? "kick" : "kickR", WsLights.green * 4)
            }
        }
    }
    /// The telephone holds the ball for a call, then drops it back toward a flipper.
    private func stepPhone(_ now: TimeInterval) {
        for b in balls {
            guard let until = onPhone[ObjectIdentifier(b)] else { continue }
            b.position = WsLayout.phoneAt
            b.physicsBody?.velocity = .zero
            guard now >= until, now > phoneShut else { continue }
            onPhone[ObjectIdentifier(b)] = nil
            phoneShut = now + 0.45
            slowSince[ObjectIdentifier(b)] = nil
            b.setLayer(.floor)
            b.position = CGPoint(x: 284, y: 784)
            b.previousPosition = b.position
            b.physicsBody?.velocity = CGVector(dx: Self.phoneKick.dx + .random(in: -6...6, using: &labRandom), dy: Self.phoneKick.dy)
            mech(.kickout, 0.7)
        }
    }
    private static var phoneKick: CGVector { CGVector(dx: LabOverrides.cg("Ws.kickX", 74), dy: LabOverrides.cg("Ws.kickY", -430)) }

    private var slowSince: [ObjectIdentifier: (CGPoint, TimeInterval, Int)] = [:]
    private(set) var stuckLog: [CGPoint] = []
    private func rescueStuck(_ now: TimeInterval) {
        for b in balls where !isOnPlunger(b) && b.layer != .held {
            let id = ObjectIdentifier(b)
            let p = b.position
            if p.x < -20 || p.x > 620 || p.y > 1190 || p.y < -60 {
                stuckLog.append(p)
                b.setLayer(.floor); b.position = CGPoint(x: 284, y: 640); b.previousPosition = b.position; b.physicsBody?.velocity = .zero
            }
            guard let s = slowSince[id], hypot(p.x - s.0.x, p.y - s.0.y) < (s.2 > 0 ? 45 : 6) else { slowSince[id] = (p, now, 0); continue }
            if p.y < 300 && (leftFlipper.isPressed || rightFlipper.isPressed) { slowSince[id] = (p, now, 0); continue }
            if now - s.1 > 1.6 + Double(s.2) * 0.8 {
                stuckLog.append(p)
                if silent { print("WSREST \(Int(p.x)),\(Int(p.y)) \(b.layer) v \(b.physicsBody!.velocity) asleep \(b.physicsBody!.isResting) near \(b.physicsBody!.allContactedBodies().map { "\($0.categoryBitMask) \($0.node?.name ?? "-")" }) \(mode) \(game.mode) balls \(balls.map { "\(Int($0.position.x)),\(Int($0.position.y)) \($0.layer)" })") }
                b.physicsBody?.velocity = CGVector(dx: .random(in: -260...260, using: &labRandom), dy: s.2 == 0 ? 120 : 420)
                slowSince[id] = (s.0, s.1, s.2 + 1)
                if s.2 > 4 { b.setLayer(.floor); b.position = CGPoint(x: 284, y: 640); b.previousPosition = b.position; slowSince[id] = nil }
            }
        }
        if slowSince.count > 12 { slowSince.removeAll() }
    }

    // MARK: - Shots and hits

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

    private var cameUp: [ObjectIdentifier: TimeInterval] = [:]

    private func made(_ s: WsShot) {
        onShot?(s)
        guard !labMode, mode == .live else { return }
        skillLane = nil
        let arrow = "arrow\(s.rawValue)"
        lights.flash(arrow, (s.window.map { WsLights.hue[$0] } ?? WsLights.white) * 3)
        game.shot(s)
    }
    private func switches(_ b: WsBall, _ p0: CGPoint, _ p1: CGPoint) {
        typealias L = WsLayout
        let id = ObjectIdentifier(b)
        var arm = orbitArm[id] ?? (-9, -9)
        // the loops: armed low going up, made high in the lane
        if Self.crossed(p0, p1, CGPoint(x: 15, y: 780), CGPoint(x: L.orbitLeftX, y: 780)) == 1 { arm.left = gameTime }
        let sp = Self.crossed(p0, p1, CGPoint(x: L.orbitRightX, y: 800), CGPoint(x: 548, y: 800))
        if sp != 0 {
            if sp == 1 { arm.right = gameTime }
            let v = b.physicsBody?.velocity ?? .zero
            spin = min(22, max(spin, abs(v.dy) / 75))
            b.physicsBody?.velocity = CGVector(dx: v.dx, dy: v.dy * 0.93)
        }
        if Self.crossed(p0, p1, CGPoint(x: 120, y: 1036), CGPoint(x: 62, y: 1084)) != 0, p1.x > p0.x, gameTime - arm.left < 2.5 { arm.left = -9; made(.loopL) }
        if Self.crossed(p0, p1, CGPoint(x: 448, y: 1036), CGPoint(x: 552, y: 1084)) != 0, p1.x < p0.x, gameTime - arm.right < 2.5 { arm.right = -9; made(.loopR) }
        orbitArm[id] = arm
        // the alleys either side of the telephone
        if p0.y < 660, p1.y >= 660 { cameUp[id] = gameTime }
        for (s, a) in [(WsShot.alleyL, L.alleyLeft), (.alleyR, L.alleyRight)] {
            // a ball that only bobs about in the bumpers hasn't looked in on anyone: it has to have come up the table
            if Self.crossed(p0, p1, CGPoint(x: a.0, y: 850), CGPoint(x: a.1, y: 850)) == 1, gameTime - (cameUp[id] ?? -9) < 1.3, once("a\(s.rawValue)", 1) { cameUp[id] = nil; made(s) }
        }
        // the three lanes over the bumpers
        if p0.y >= L.laneY, p1.y < L.laneY, p1.x > 200, p1.x < 368 {
            let i = p1.x < 257 ? 0 : p1.x < 311 ? 1 : 2
            if once("lane\(i)", 0.4), !labMode, mode == .live { mech(.rollover, 0.6); game.lane(i, skill: skillLane == i); skillLane = nil }
        }
        if skillLane != nil, p1.y < 700, p1.x < 540 { skillLane = nil }
        // outlanes
        if p1.y < 330, p0.y >= 330, kickHeld[id] == nil {
            let side = p1.x < 74 ? 0 : p1.x > 494 && p1.x < 548 ? 1 : -1
            if side >= 0, labMode ? labKicks : game.useKick(side) { kickHeld[id] = (side, gameTime + 0.35) }
        }
        if p0.y >= 420, p1.y < 420, (p1.x > 75 && p1.x < 132) || (p1.x > 436 && p1.x < 493), once("inlane", 0.3) { mech(.rollover, 0.4) }
        // into the telephone
        if p1.x > 254, p1.x < 314, p1.y > 806, p1.y < 830, gameTime > phoneShut {
            made(.phone)
            guard b.parent != nil else { return }
            mech(.holeIn, 0.8)
            b.setLayer(.held)
            b.position = L.phoneAt
            b.physicsBody?.velocity = .zero
            onPhone[id] = gameTime + (labMode ? 0.3 : game.phoneHold)
        }
    }

    override func didSimulatePhysics() {
        guard isBuilt, !isAttractMode, !frozen else { return }
        let r = WsTableLayout.ballRadius
        for b in balls {
            guard let body = b.physicsBody else { continue }
            if b.flipperGhostSteps > 0 { b.flipperGhostSteps -= 1 }
            let p0 = b.previousPosition
            switch b.layer {
            case .floor:
                keepOut(b, floorEdges, bounce: 0.3)
                freeFromGarden(b)
                // where the inlane's guide meets the flipper there's a notch a hair deep, enough to hold a ball that has stopped
                if b.position.y < 235, b.position.y > 218, !leftFlipper.isPressed, !rightFlipper.isPressed, hypot(body.velocity.dx, body.velocity.dy) < 15 {
                    let right = b.position.x > 284
                    if abs((right ? 568 - b.position.x : b.position.x) - 188) < 9 { body.velocity = CGVector(dx: right ? -45 : 45, dy: 25) }
                }
                for (i, t) in WsLayout.targets.enumerated() where Self.crossed(p0, b.position, t.0, t.1) != 0 && p0.x > b.position.x {
                    b.position = p0                                    // too fast for the target to feel it
                    body.velocity = CGVector(dx: abs(body.velocity.dx) * 0.4, dy: body.velocity.dy * 0.8)
                    hitTarget(i)
                }
                leftFlipper.solveSwing(b, ballRadius: r)
                rightFlipper.solveSwing(b, ballRadius: r)
                let v = body.velocity, s = hypot(v.dx, v.dy)
                if s > WsTableLayout.maxBallSpeed { let k = WsTableLayout.maxBallSpeed / s; body.velocity = CGVector(dx: v.dx * k, dy: v.dy * k) }
                let p = b.position
                let (ga, gb) = WsLayout.launchGate
                b.setLaunchGateSolid(p.x > WsLayout.laneWallX - 40 && (gb.x - ga.x) * (p.y - ga.y) - (gb.y - ga.y) * (p.x - ga.x) > 0)
                if mode == .live { switches(b, p0, p) }
                guard b.isOnFloor else { break }                       // it's on the telephone
                for ramp in ramps where ramp.entrySwitch.crossing(from: p0, to: p) == .forward && body.velocity.dy > 0 {
                    b.setLayer(.rampUp); b.activeRamp = ramp
                }
            case .rampUp, .rampDown:
                guard let ramp = b.activeRamp else { b.setLayer(.floor); break }
                let left = ramp === ramps[0]
                if b.layer == .rampUp {
                    keepOut(b, rampEdges[left ? 0 : 1], bounce: 0.05)
                    if ramp.madeSwitch.crossing(from: p0, to: b.position) == .forward {
                        b.setLayer(.rampDown)
                        if mode == .live { made(left ? .rampL : .rampR) }
                    } else if ramp.entrySwitch.crossing(from: p0, to: b.position) == .backward, body.velocity.dy < 0 { b.setLayer(.floor) }
                } else {
                    let v = body.velocity, s = hypot(v.dx, v.dy)
                    if s > 620 { body.velocity = CGVector(dx: v.dx * 620 / s, dy: v.dy * 620 / s) }
                    else if s < 90 {
                        let q = ramp.path
                        if let i = q.points.indices.min(by: { hypot(q.points[$0].x - b.position.x, q.points[$0].y - b.position.y) < hypot(q.points[$1].x - b.position.x, q.points[$1].y - b.position.y) }) {
                            body.velocity = CGVector(dx: cos(q.headings[i]) * 170, dy: sin(q.headings[i]) * 170)
                        }
                    }
                    if ramp.exitSwitch.crossing(from: p0, to: b.position) == .forward { b.setLayer(.floor); body.velocity = CGVector(dx: 0, dy: -260); mech(.ballBounce, 0.4) }
                }
                if b.layer == .rampUp || b.layer == .rampDown, ramp.distanceToCenterline(b.position) > ramp.maxHalfWidth + 14 { stuckLog.append(b.position); b.setLayer(.floor) }
            case .held: break
            }
            b.settleHeight(dt: 1.0 / 120)
            b.previousPosition = b.position
            b.previousVelocity = body.velocity
        }
    }
    /// Under each ramp is a garden with walls all round, open only at the ramp's mouth. A ball that leaves the ramp sideways,
    /// or is knocked in by another, can come to rest in there for good (robots: 2 games in 360). Roll it out at the mouth.
    private var inGarden: [ObjectIdentifier: Int] = [:]
    private func freeFromGarden(_ b: WsBall) {
        let id = ObjectIdentifier(b), right = b.position.x > 284, x = right ? 568 - b.position.x : b.position.x, y = b.position.y
        // past the mouth by a ball and more, and between the garden's walls
        let deep = y > 700 + (x - 115) * 0.18, inside = deep && x > 73 && x < min(194, 174 + (y - 685) * 0.327) && y < 850 && (x - 73) * 60.4 + (y - 735) * 42.5 > 0
        guard inside else { inGarden[id] = nil; return }
        inGarden[id, default: 0] += 1
        guard inGarden[id]! > 30 else { return }
        inGarden[id] = nil
        gardens += 1
        if silent, gardens <= 12 { print("WSGARDEN \(Int(b.position.x)),\(Int(b.position.y)) v \(Int(b.physicsBody?.velocity.dx ?? 0)),\(Int(b.physicsBody?.velocity.dy ?? 0))") }
        b.position = CGPoint(x: right ? 568 - 150 : 150, y: 652); b.previousPosition = b.position
        b.physicsBody?.velocity = CGVector(dx: right ? 30 : -30, dy: -160)
    }
    private(set) var gardens = 0

    /// A hard shot moves further than its own radius in a step, so an edge can miss it. If the centre went through a wall,
    /// put the ball back on the side it came from and turn it.
    private func keepOut(_ b: WsBall, _ edges: [(CGPoint, CGPoint)], bounce: CGFloat) {
        guard let body = b.physicsBody else { return }
        let r = WsTableLayout.ballRadius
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
            robotLog?("tunnel \(Int(p1.x)),\(Int(p1.y))")
        }
    }

    private(set) var tunnels = 0

    // MARK: - Contacts

    private func hitTarget(_ i: Int) {
        guard once("target\(i)", 0.25) else { return }
        mech(.standup, 0.8)
        hitHaptic.impactOccurred(intensity: 0.7)
        lights.flash("shh\(i)", WsLights.mint * 3)
        if !labMode, mode == .live { game.target(i) }
    }
    fileprivate func handleContact(_ c: SKPhysicsContact) {
        let ballish = WsPhysicsCategory.ball | WsPhysicsCategory.ghostBall
        let (bb, other) = c.bodyA.categoryBitMask & ballish != 0 ? (c.bodyA, c.bodyB) : (c.bodyB, c.bodyA)
        guard bb.categoryBitMask & ballish != 0, let ball = bb.node as? WsBall, let node = other.node else { return }
        switch other.categoryBitMask {
        case WsPhysicsCategory.slingshot:
            if let s = node.parent as? WsSlingshot, s.hit(ball: bb, at: gameTime) {
                let side = ball.position.x < 284 ? 0 : 1
                slung[side] = 1
                hitHaptic.impactOccurred(intensity: 0.6)
                mech(.sling, 0.7)
                if !labMode, mode == .live { game.sling() }
            }
        case WsPhysicsCategory.bumper:
            guard let name = node.name, let i = Int(name.suffix(1)), once(name, 0.07) else { return }
            var d = CGVector(dx: ball.position.x - node.position.x, dy: ball.position.y - node.position.y)
            let l = max(hypot(d.dx, d.dy), 0.01)
            d = CGVector(dx: d.dx / l, dy: d.dy / l)
            bb.velocity = CGVector(dx: d.dx * 640, dy: d.dy * 640)
            ringDown[i] = 1.4
            hitHaptic.impactOccurred(intensity: 0.8)
            mech(.bumper, 0.6)
            lights.flash(name.replacingOccurrences(of: "umper", with: ""), SIMD3(1.0, 0.45, 0.15) * 4)
            if !labMode, mode == .live { game.bumper() }
        case WsPhysicsCategory.target:
            if let i = node.name.flatMap({ Int($0.suffix(1)) }) { hitTarget(i) }
        default: break
        }
    }

    /// Robots.
    func robotLaunch(_ power: CGFloat) { launch(power: power) }
    var ballWaiting: Bool { mode == .ready && plungerBall != nil }

    #if DEBUG
    /// Lab: an empty table with one ball put somewhere.
    @discardableResult
    func labBall(at p: CGPoint, v: CGVector = .zero) -> WsBall {
        removeAllBalls()
        let b = WsBall(at: p); addChild(b); balls.append(b); b.physicsBody?.velocity = v
        return b
    }
    func labClear() { removeAllBalls() }
    /// One more ball, beside those already there.
    func labAdd(at p: CGPoint, v: CGVector = .zero) {
        let b = WsBall(at: p); addChild(b); balls.append(b); b.physicsBody?.velocity = v
    }
    /// The Shot Lab's table: no ball, no kickbacks, nothing left over from the last try.
    func labBare() {
        removeAllBalls()
        labKicks = false
        lastHit = [:]; slowSince = [:]
        spin = 0; spinTurned = 0; phoneShut = 0
    }
    func labStart() { labMode = true; mode = .live; removeAllBalls() }

    /// Pictures: the table in some state, with everything hanging still. `-tableWs pose -wsPose <name>`
    func labPose(_ name: String) {
        if name == "attract" { labSettle = true; return }
        newGame()
        mode = .live
        lights.hush()
        frozen = true
        skillLane = nil
        saveUntil = -1
        var at = [CGPoint(x: 330, y: 470)], high: CGFloat = 0
        switch name {
        case "watch": game.labState(suspects: [0, 1, 3, 4, 5], culprit: 4, suspicion: 2, score: 184_350, heat: 9)
        case "blind": game.labState(suspects: [0, 1, 3, 4], culprit: 4, blind: 1, suspicion: 4, score: 412_800, heat: 16); at = [CGPoint(x: 205, y: 420)]
        case "call": game.labState(suspects: [1, 4], culprit: 4, blind: 1, suspicion: 5, score: 687_110, heat: 19); at = [CGPoint(x: 292, y: 520)]
        case "name": game.labState(suspects: [1, 4], culprit: 4, suspicion: 5, mode: .naming, score: 702_110, heat: 19, time: 21); at = [CGPoint(x: 318, y: 560)]
        case "hide": game.labState(suspects: [1, 3, 4], culprit: 4, suspicion: 6, score: 598_400, heat: 14, shushed: [true, true, false]); at = [CGPoint(x: 180, y: 560)]
        case "visitor": game.labState(suspects: [1, 3, 4], culprit: 4, suspicion: 8, mode: .visitor, score: 640_900, heat: 14, lit: [0, 2, 3, 4, 5], time: 19); at = [CGPoint(x: 330, y: 480)]
        case "arrest": game.labState(suspects: [4], culprit: 4, mode: .arrest, score: 1_930_440, heat: 14, lit: [0, 1, 3, 5], solved: 1); at = [CGPoint(x: 330, y: 470), CGPoint(x: 160, y: 860), CGPoint(x: 232, y: 1040)]
        case "storm": game.labState(suspects: [0, 1, 4], culprit: 4, mode: .storm, score: 2_208_900, solved: 1); at = [CGPoint(x: 262, y: 610), CGPoint(x: 340, y: 1040)]
        case "lanes": game.labState(suspects: [0, 1, 2, 4, 5], culprit: 4, suspicion: 1, score: 96_200, heat: 23, eyes: [true, false, true], multiplier: 3); at = [CGPoint(x: 284, y: 1110)]
        case "block": game.labState(suspects: Set(0..<6), culprit: 4, mode: .block, score: 7_406_300, lit: [1, 2, 4, 5], multiplier: 3); at = [CGPoint(x: 330, y: 470), CGPoint(x: 100, y: 850), CGPoint(x: 240, y: 660), CGPoint(x: 350, y: 1050)]
        default: break
        }
        if name == "arrest" { high = 60 }
        removeAllBalls()
        for (i, p) in at.enumerated() {
            let b = WsBall(at: p); addChild(b); balls.append(b)
            if high > 0, i == 1 { b.setLayer(.rampDown); b.activeRamp = ramps[0]; b.position = ramps[0].path.sample(at: 300).0; for _ in 0..<30 { b.settleHeight(dt: 0.01) } }
        }
        physicsWorld.speed = 0
        labSettle = true
    }
    #endif
}

extension WsScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) { MainActor.assumeIsolated { handleContact(contact) } }
}
