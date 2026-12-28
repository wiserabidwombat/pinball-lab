// Table Y: the table. Physics, input, the ball's switches, the tape of every minute, and the feedback. The rules are
// TyGame's, the crew is TyCrew's, everything drawn that isn't a machine part is TyLook's. Geometry: TyLayout.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

enum TySfx: String, CaseIterable { case key, click, job, open, steal, hush, wrong, shake, strike, late, extra, shot, midnight }

final class TyScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }
    /// waiting: the ball is on the plunger and the clock is stopped at nought. live: a minute (or the thirteenth hour).
    /// rewind: the watch is taking it back. escape: the whole crew's minute, played over. hourOver: a breath after the
    /// thirteenth hour. over: out of minutes.
    enum Mode { case waiting, live, rewind, escape, hourOver, over }

    let game: TyGame
    private let settings: GameSettings
    let tape: TyTape
    let look = TyLook()
    private let cam = SKCameraNode()
    private lazy var kit: KitSoundPlayer = { let k = KitSoundPlayer(); k.preload(TySfx.allCases.map { "ty_sfx_\($0.rawValue)" }); return k }()
    weak var hostView: UIView?
    /// Robots and headless runs: no sound engine, and the rewinds are short.
    let silent: Bool
    /// The shot sweep: no drains, no rules.
    var labMode = false
    var robotLog: ((String) -> Void)?

    private(set) var balls: [TyBall] = []
    private var slingshots: [TySlingshot] = []
    private(set) var leftFlipper: TyFlipper!
    private(set) var rightFlipper: TyFlipper!
    private var ramps: [TyRamp] = []
    private var plunger: SKNode!
    private var door: SKNode!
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
    private var bannerClearAt: TimeInterval?
    private var lastBanner: String?
    private(set) var flips = 0

    // The minute
    private(set) var mode: Mode = .waiting
    private(set) var clock = 0.0
    private var take: TyTake?
    private(set) var ghosts: [TyGhost] = []
    /// Every minute of every night so far, for the thirteenth hour.
    private var archive: [TyTake] = []
    private var takeBacks = 2
    private static let takeBackTime = 10.0
    private var modeT = 0.0, modeLength = 1.0, rewindFrom = 0.0, keepTake = false
    private var soon: Set<TyShot> = []
    private var kicks = [true, true]
    var soonNow: Set<TyShot> { soon }
    private var kickHeld: [ObjectIdentifier: (side: Int, until: TimeInterval)] = [:]
    private var recentShots: [(who: Int, at: Double)] = []
    private var lastTick = -1
    private var toServe = 0, serveAt: TimeInterval = 0
    private var told: Set<String> = []

    // Switch state
    private var lastHit: [String: TimeInterval] = [:]
    private var spin: CGFloat = 0, spinTurned: CGFloat = 0
    private var shake: CGFloat = 0
    private var jolt = CGVector.zero
    /// DEBUG probes.
    var onShot: ((TyShot) -> Void)?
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
            tape.hold(isGamePaused)
            if isGamePaused { kit.stopRoll() }
        }
    }
    override var isPaused: Bool { didSet { if isGamePaused && !isPaused { isPaused = true } } }

    init(game: TyGame, settings: GameSettings, silent: Bool) {
        self.game = game
        self.settings = settings
        self.silent = silent
        tape = TyTape(silent: silent)
        super.init(size: TyTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.01, green: 0.03, blue: 0.03, alpha: 1)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: TyTableLayout.gravity)
        physicsWorld.contactDelegate = self
        addChild(cam)
        camera = cam
        look.build(in: self)
        buildTable()
        ArtDimming.install(in: self, z: -28.5)   // Settings: dim the table art
        refreshCamera()
    }
    override func didChangeSize(_ oldSize: CGSize) { super.didChangeSize(oldSize); refreshCamera() }

    /// The whole museum is always on screen: you have to see everyone.
    private static let viewBottom: CGFloat = 46
    func refreshCamera() {
        guard isBuilt, size.width > 1, size.height > 1 else { return }
        let s = max(593 / size.width, 1276 / size.height)
        cam.setScale(s)
        cam.position = CGPoint(x: 302.5, y: Self.viewBottom + size.height * s / 2)
    }

    // MARK: - Building

    private func buildTable() {
        typealias L = TyLayout
        wall(L.outerWall, friction: TyTableLayout.railFriction, restitution: TyTableLayout.railRestitution)
        for w in [L.rightWall, L.shooterLaneWall, L.laneGuideLeft, L.laneGuideRight, L.outlanePostRailLeft, L.outlanePostRailRight,
                  L.leftOrbitInner, L.rightOrbitInner, L.blockL, L.blockR, L.alleyL, L.alleyR, L.vault] { wall(w) }
        for p in [L.laneGuidePostLeft, L.laneGuidePostRight, L.outlanePostLeft, L.outlanePostRight] { post(p, 5) }
        for p in L.lanePosts { post(p, 4.5) }
        for p in [L.leftOrbitInner[0], L.rightOrbitInner[0], L.leftOrbitInner.last!, L.rightOrbitInner.last!, L.alleyL[0], L.alleyR[0]] { post(p, 4) }
        for x in [CGFloat(252), 316] { post(CGPoint(x: x, y: 802), 3) }

        for s in [L.slingLeft, L.slingRight] {
            let sling = TySlingshot(top: s[0], corner: s[1], tip: s[2], artBaked: look.hasArt)
            sling.zPosition = -10
            addChild(sling)
            slingshots.append(sling)
        }
        leftFlipper = TyFlipper(side: .left, pivot: L.pivotLeft)
        rightFlipper = TyFlipper(side: .right, pivot: L.pivotRight)
        leftFlipper.zPosition = 6; rightFlipper.zPosition = 6
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        for (i, p) in L.bumpers.enumerated() {
            let n = SKNode()
            n.position = p
            n.name = "bumper\(i)"
            let b = SKPhysicsBody(circleOfRadius: L.bumperRadius)
            b.isDynamic = false; b.restitution = 0; b.friction = 0
            b.categoryBitMask = TyPhysicsCategory.bumper
            b.collisionBitMask = TyPhysicsCategory.ball
            b.contactTestBitMask = TyPhysicsCategory.ball
            n.physicsBody = b
            addChild(n)
        }
        door = SKNode()
        door.name = "door"
        let db = SKPhysicsBody(edgeFrom: L.door.0, to: L.door.1)
        db.restitution = 0.35; db.friction = 0.2
        db.categoryBitMask = TyPhysicsCategory.target
        db.collisionBitMask = TyPhysicsCategory.ball
        db.contactTestBitMask = TyPhysicsCategory.ball
        door.physicsBody = db
        addChild(door)

        // up the ramp, over to the outside, and back down the wall to the inlane on the same side
        for right in [false, true] {
            let k: CGFloat = right ? -1 : 1
            var path = TyRampPath(start: right ? CGPoint(x: L.centerX * 2 - L.rampMouth.x, y: L.rampMouth.y) : L.rampMouth, heading: right ? .pi - L.rampHeading : L.rampHeading)
            path.line(L.rampRise)
            let turn = 1.5 * .pi - L.rampHeading
            path.arc(radius: L.rampCurl, turn: k * turn)
            let apex = L.rampRise + turn * L.rampCurl * 0.55
            path.line(L.rampDown)
            path.arc(radius: L.rampSRadius, turn: k * L.rampSTurn)
            path.arc(radius: L.rampSRadius, turn: -k * L.rampSTurn)
            path.line(L.rampTail)
            let r = TyRamp(path: path, apexDistance: apex, mouthHalfWidth: 31, halfWidth: 20, flareLength: 70, postLength: 12,
                           lowLength: 72, artBaked: look.hasArt, topHeight: 40, riseLength: 120)
            addChild(r)
            ramps.append(r)
            rampEdges.append([r.leftRail, r.rightRail].flatMap { rail in zip(rail, rail.dropFirst()).map { ($0, $1) } })
            floorEdges += r.lowEdges
        }

        plunger = look.plunger
        plunger.position = TyTableLayout.plungerRestPosition
        let pb = SKPhysicsBody(rectangleOf: TyTableLayout.plungerSize)
        pb.isDynamic = false; pb.friction = 0.2; pb.restitution = 0
        pb.categoryBitMask = TyPhysicsCategory.wall
        pb.collisionBitMask = TyPhysicsCategory.ball
        plunger.physicsBody = pb
        if plunger.parent == nil { addChild(plunger) }

        let gate = SKNode()
        let gate0 = SKPhysicsBody(edgeFrom: L.launchGate.0, to: L.launchGate.1)
        gate0.friction = 0.05; gate0.restitution = 0.2
        gate0.categoryBitMask = TyPhysicsCategory.launchGate
        gate0.collisionBitMask = TyPhysicsCategory.ball
        gate.physicsBody = gate0
        addChild(gate)
        hitHaptic.prepare(); softHaptic.prepare()
    }

    private func wall(_ pts: [CGPoint], friction: CGFloat = TyTableLayout.wallFriction, restitution: CGFloat = TyTableLayout.wallRestitution) {
        let path = CGMutablePath()
        path.addLines(between: pts)
        let n = SKNode()
        let b = SKPhysicsBody(edgeChainFrom: path)
        b.friction = friction; b.restitution = restitution
        b.categoryBitMask = TyPhysicsCategory.wall
        b.collisionBitMask = TyPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
        for (p, q) in zip(pts, pts.dropFirst()) { floorEdges.append((p, q)) }
        if !look.hasArt { look.greyWall(path, in: self) }
    }
    private func post(_ p: CGPoint, _ r: CGFloat) {
        let n = SKNode()
        n.position = p
        let b = SKPhysicsBody(circleOfRadius: r)
        b.isDynamic = false; b.restitution = TyTableLayout.postRestitution; b.friction = 0.2
        b.categoryBitMask = TyPhysicsCategory.wall
        b.collisionBitMask = TyPhysicsCategory.ball
        n.physicsBody = b
        addChild(n)
    }


    // MARK: - Balls

    private func removeBall(_ b: TyBall) {
        b.removeFromParent()
        balls.removeAll(where: { $0 === b })
        kickHeld[ObjectIdentifier(b)] = nil
    }
    private func removeAllBalls() { balls.forEach { $0.removeFromParent() }; balls.removeAll(); kickHeld = [:] }

    @discardableResult
    private func placeBallOnPlunger() -> TyBall {
        let ball = TyBall(at: CGPoint(x: TyTableLayout.laneCenterX, y: TyTableLayout.plungerRestTop + TyTableLayout.ballRadius + 2))
        ball.glow.color = TyGhost.color(game.crew)
        ball.glow.alpha = 0.34
        ball.trail.particleColor = TyGhost.color(game.crew)
        addChild(ball)
        balls.append(ball)
        return ball
    }
    private func isOnPlunger(_ b: TyBall) -> Bool {
        b.isOnFloor && b.position.x > TyLayout.laneWallX && b.position.y < TyTableLayout.plungerRestTop + TyTableLayout.ballRadius * 3
    }
    private var plungerBall: TyBall? { balls.first(where: { isOnPlunger($0) }) }

    private func launch(power: CGFloat) {
        guard mode == .waiting || mode == .live, let body = plungerBall?.physicsBody else { return }
        let v = TyTableLayout.minLaunchSpeed + pow(power, TyTableLayout.plungePowerExponent) * (TyTableLayout.maxLaunchSpeed - TyTableLayout.minLaunchSpeed)
        body.velocity = CGVector(dx: 0, dy: v)
        mech(.plungerRelease, 0.8)
        hitHaptic.impactOccurred()
        if mode == .waiting { startClock() }
    }
    private func releasePlunger() {
        launch(power: plungerPull < 4 ? TyTableLayout.tapLaunchPower : plungerPull / TyTableLayout.plungerMaxPull)
        plunger.run(.move(to: TyTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    // MARK: - The minute

    /// Everything back where it was, the crew at the door, a ball on the plunger.
    private func getReady() {
        mode = .waiting
        clock = 0
        game.startMinute()
        kicks = [true, true]
        lastTick = -1; recentShots = []; soon = []; lastHit = [:]; spin = 0
        nudge.newBall()
        removeAllBalls()
        physicsWorld.speed = 1
        for g in ghosts { g.take.next = 0; g.greeted = false }
        look.setMarks(takes: ghosts.map(\.take), game: game)
        look.rewinding(false)
        look.lights(game.phase == .thirteenth ? 1 : 0)
        placeBallOnPlunger()
        updateFlippers()
        if game.phase == .thirteenth { toServe = 2; serveAt = .infinity }
    }
    private func startClock() {
        mode = .live
        clock = 0
        take = game.phase == .heist ? TyTake(who: game.crew) : nil
        tape.roll(crew: game.phase == .thirteenth ? TyTape.parts : game.crew)
        if game.phase == .thirteenth { serveAt = gameTime + 1.2 }
        if game.crew == 0, game.night == 1, game.phase == .heist { tell("start", "SIXTY SECONDS", "Hit the lit arrows. Then do it again, with help.") }
    }

    private func liveMinute(_ step: TimeInterval) {
        clock += step
        game.setClock(clock)
        // the crew does what it did
        for g in ghosts {
            let k = g.take
            while k.next < k.events.count, k.events[k.next].at <= clock {
                let e = k.events[k.next]
                k.next += 1
                g.glint()
                did(e.deed, who: k.who, live: false, at: e.place)
                if mode != .live { return }
            }
        }
        // two hands on one key: warn that the other one is about to turn
        soon = []
        for j in game.jobs where !j.isDone {
            guard case .locks(let a, let b, _) = j.task else { continue }
            for g in ghosts { if let (s, at) = g.take.nextShot([a, b], from: clock), at - clock < 3 { soon.insert(s == a ? b : a) } }
        }
        let left = 60 - Int(clock)
        if left != lastTick { lastTick = left; if left <= 5, left > 0 { softHaptic.impactOccurred() } }
        greet()
        if clock >= TyGame.minute { midnight() }
    }

    /// Touch one of the crew in passing and you both nod.
    private func greet() {
        guard clock > 3, game.phase == .heist, let b = balls.first, b.isOnFloor else { return }
        for g in ghosts where !g.greeted {
            guard let (p, h) = g.take.sample(at: clock), h < 3, hypot(p.x - b.position.x, p.y - b.position.y) < 27 else { continue }
            g.greeted = true
            game.shake()
            sfx(.shake, 0.6, rate: 1 + 0.06 * Float(game.handshakes))
            g.glint()
            look.burst(at: p, color: TyGhost.color(g.take.who), count: 14, speed: 200)
            banner("GOOD EVENING, NUMBER \(Self.number(g.take.who + 1))  +\((TyPoints.handshake * game.handshakes * game.multiplier).formatted())")
        }
    }
    static func number(_ n: Int) -> String {
        ["ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN", "ELEVEN", "TWELVE"].indices.contains(n)
            ? ["ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN", "ELEVEN", "TWELVE"][n] : "\(n)"
    }

    private func midnight() {
        sfx(.midnight, 0.9)
        shake = 4
        if game.phase == .thirteenth { endThirteenth() } else { robotLog?("midnight"); endMinute(keep: true, why: "Midnight") }
    }
    /// The watch takes the minute back. `keep`: the ball you played joins the crew.
    private func endMinute(keep: Bool, why: String) {
        guard mode == .live else { return }
        for b in balls { b.physicsBody?.velocity = .zero }
        removeAllBalls()
        physicsWorld.speed = 0
        kit.stopRoll()
        rewindFrom = clock
        keepTake = keep
        soon = []
        if let k = take {
            let g = TyGhost(take: k)
            addChild(g); g.alpha = 1
            ghosts.append(g)
        }
        take = nil
        updateFlippers()
        if keep {
            if game.minuteOver() == .over {
                mode = .over
                tape.cut()
                sfx(.late, 0.8)
                robotLog?("out of minutes")
                return
            }
            let n = game.crew
            if n == 1, game.night == 1, game.year == 1 { look.big("The watch runs back", "That was you. That's your partner now.") }
            else if game.tries == 1 { look.big("Last minute on the watch", "\(n) of you are going in ahead") }
            else { look.big(why, "\(n + 1) of you next time") }
        } else {
            takeBacks -= 1
            look.big("That never happened", "The first ten seconds are free")
        }
        game.startMinute()
        mode = .rewind
        modeT = 0
        modeLength = silent ? 0.15 : 1.3 + 1.5 * rewindFrom / 60
        look.rewinding(true)
        look.lights(0)
        tape.rewind()
    }
    private func stepRewind(_ dt: Double) {
        modeT += dt
        let f = min(1, modeT / modeLength), e = f * f * (3 - 2 * f)
        clock = rewindFrom * (1 - e)
        if f >= 1 {
            if !keepTake, let g = ghosts.popLast() { g.removeFromParent() }
            if keepTake { takeBacks = 2 }
            getReady()
        }
    }

    // MARK: Getting away

    private func steal() {
        guard mode == .live else { return }
        let t = clock
        robotLog?("stolen night \(game.night) at \(Int(t))s with \(game.crew + 1)")
        sfx(.steal, 1)
        hitHaptic.impactOccurred()
        shake = 6
        look.burst(at: TyLayout.vaultAt, color: TyLook.ice, count: 40, speed: 420)
        removeAllBalls()
        physicsWorld.speed = 0
        kit.stopRoll()
        if let k = take { let g = TyGhost(take: k); addChild(g); ghosts.append(g) }
        take = nil
        rewindFrom = t
        mode = .escape
        modeT = 0
        modeLength = silent ? 0.2 : 9
        soon = []
        for g in ghosts { g.take.next = 0 }
        look.lights(1)
        tape.cut()
        let s = max(0, 60 - Int(t))
        look.big(["The Midnight Star is yours", "Gone, and nobody saw", "Every clock in the house"][min(2, game.night - 1)], "\(s) \(s == 1 ? "second" : "seconds") to spare. Here's how you did it")
        updateFlippers()
    }
    /// The whole crew's minute over again, six times as fast, with the lights on.
    private func stepEscape(_ dt: Double) {
        modeT += dt
        let lead = silent ? 0 : 1.6
        clock = min(rewindFrom, max(0, modeT - lead) / max(0.1, modeLength - lead - 0.8) * rewindFrom)
        for g in ghosts {
            while g.take.next < g.take.events.count, g.take.events[g.take.next].at <= clock {
                let e = g.take.events[g.take.next]
                g.take.next += 1
                g.glint()
                if case .shot(let s) = e.deed {
                    look.flash(s, TyGhost.color(g.take.who))
                    look.ring(at: e.place, color: TyGhost.color(g.take.who), size: 90)
                    sfx(.click, 0.35, rate: 0.8 + 0.1 * Float(s.rawValue))
                }
            }
        }
        if modeT >= modeLength { leave() }
    }
    private func skipAhead() { if modeT > 1.2 { modeT = max(modeT, modeLength) } }
    private func leave() {
        archive += ghosts.map(\.take)
        if archive.count > 14 { archive.removeFirst(archive.count - 14) }
        clearCrew()
        takeBacks = 2
        let hour = game.nightOver()
        if hour {
            for k in archive { let g = TyGhost(take: k); addChild(g); ghosts.append(g) }
            look.big("The Thirteenth Hour", "No jobs, no rewinds. Everyone who ever helped. Strike it thirteen times.")
            sfx(.midnight, 0.9)
        } else {
            look.big("Night \(game.night): \(game.title)", game.rounds.isEmpty ? "New jobs, new crew" : "There's a watchman. He can't see what he isn't next to")
        }
        robotLog?(hour ? "thirteenth" : "night \(game.night) year \(game.year)")
        getReady()
    }
    private func clearCrew() { ghosts.forEach { $0.removeFromParent() }; ghosts = [] }

    private func endThirteenth() {
        guard mode == .live else { return }
        robotLog?("thirteenth over \(game.strikes) strikes")
        removeAllBalls()
        physicsWorld.speed = 0
        kit.stopRoll()
        tape.cut()
        look.big(game.strikes >= 13 ? "Thirteen o'clock" : "The hour is up", game.strikes >= 13 ? "They'll never know what time it was" : "\(game.strikes) of 13 strikes")
        mode = .hourOver
        modeT = 0; modeLength = silent ? 0.2 : 5
        toServe = 0
        updateFlippers()
    }
    private func afterHour() {
        clearCrew()
        archive = []
        game.thirteenthOver()
        look.big("Another year, another watch", "The same house, with better locks")
        getReady()
    }

    func newGame() {
        isAttractMode = false
        removeAllBalls()
        clearCrew()
        archive = []; told = []
        toServe = 0; bannerClearAt = nil; flips = 0; takeBacks = 2; take = nil
        game.isRobot = silent
        game.reset()
        tape.setVolume(settings.soundVolume)
        tape.wake()
        padAArmed = false
        plungerPull = 0
        plunger.position = TyTableLayout.plungerRestPosition
        getReady()
    }
    func toMenu() {
        removeAllBalls(); clearCrew()
        mode = .waiting; clock = 0
        isGamePaused = false
        isAttractMode = true
        tape.sleep()
        look.lights(0); look.rewinding(false)
        look.setMarks(takes: [], game: game)
    }
    func applyVolume() { tape.setVolume(settings.soundVolume) }

    private func mech(_ s: KitSound, _ v: Float = 1, rate: Float = 1) {
        guard !silent else { return }
        kit.play(s, volume: Float(settings.soundVolume) * v * 0.55, rate: rate)
    }
    private func sfx(_ s: TySfx, _ v: Float = 0.7, rate: Float = 1) {
        guard !silent else { return }
        kit.play(clip: "ty_sfx_\(s.rawValue)", volume: Float(settings.soundVolume) * v, rate: rate)
    }

    #if DEBUG
    /// Lab: an empty table with one ball put somewhere.
    @discardableResult
    func labBall(at p: CGPoint, v: CGVector = .zero) -> TyBall {
        removeAllBalls(); kicks = [true, true]
        let b = TyBall(at: p); addChild(b); balls.append(b); b.physicsBody?.velocity = v
        return b
    }
    func labSecondBall(at p: CGPoint, v: CGVector) { let b = TyBall(at: p); addChild(b); balls.append(b); b.physicsBody?.velocity = v }
    func labClear() { removeAllBalls() }
    /// Lab: leave a ball that has stopped where it is, so a test can see it.
    var labNoRescue = false
    func labStart() { labMode = true; mode = .live; removeAllBalls() }

    /// A made-up minute for pictures: a path through some shots.
    private func labTake(_ who: Int, _ shots: [(Double, TyShot)], at t0: Double, _ path: [CGPoint]) -> TyTake {
        let k = TyTake(who: who)
        k.write(CGPoint(x: 570, y: 137), height: 0, at: max(0, t0 - 0.5))
        for (i, p) in path.enumerated() {
            let a = i == 0 ? p : path[i - 1]
            for j in 1...12 { let f = CGFloat(j) / 12; k.write(CGPoint(x: a.x + (p.x - a.x) * f, y: a.y + (p.y - a.y) * f), height: 0, at: t0 - 0.24 + (Double(i) + Double(f)) * 0.10) }
        }
        k.write(path.last!, height: 0, at: 60)
        for (at, s) in shots { k.write(.shot(s), at: at, place: TyLook.lampAt[s.rawValue]) }
        return k
    }
    /// Pictures: the table in a state, with everything hanging still. `-tableY pose -tyPose <name>`
    func labPose(_ name: String) {
        newGame()
        mode = .live
        var at = CGPoint(x: 330, y: 590), t = 23.0, night = 1, crew = 0, done: [(TyShot, Int, Double)] = []
        var takes: [TyTake] = []
        let a = labTake(0, [(6, .rampL), (14, .loopL), (22, .loopL), (31, .rampR), (44, .rampL)], at: 23, [CGPoint(x: 330, y: 230), CGPoint(x: 230, y: 400), CGPoint(x: 120, y: 600), CGPoint(x: 62, y: 690)])
        let b = labTake(1, [(9, .rampR), (18, .rampR), (27, .loopR), (39, .loopR), (52, .vault)], at: 23, [CGPoint(x: 230, y: 230), CGPoint(x: 260, y: 520), CGPoint(x: 285, y: 740)])
        let c = labTake(2, [(5, .alleyL), (16, .loopL), (35, .alleyR), (48, .rampL)], at: 23, [CGPoint(x: 166, y: 960), CGPoint(x: 240, y: 930), CGPoint(x: 340, y: 1010), CGPoint(x: 420, y: 1040)])
        switch name {
        case "first": break
        case "crew": takes = [a, b]; crew = 2; done = [(.rampL, 0, 6), (.rampR, 1, 9), (.rampR, 1, 18)]
        case "lock": takes = [a]; crew = 1; done = [(.rampL, 0, 6), (.loopL, 0, 22)]; at = CGPoint(x: 400, y: 480)
        case "watchman": night = 2; takes = [a, b, c]; crew = 3; t = 11; done = [(.loopL, 0, 5)]
        case "window": night = 2; takes = [b, c]; crew = 2; t = 34; at = CGPoint(x: 320, y: 480)
        case "gears": night = 2; takes = [a]; crew = 1; t = 11; at = CGPoint(x: 340, y: 955)
        case "vault": takes = [a, b, c]; crew = 3; t = 44; done = [(.rampL, 0, 6), (.rampL, 0, 7), (.rampR, 1, 9), (.rampR, 1, 18), (.loopL, 0, 22), (.loopR, 1, 27)]; at = CGPoint(x: 268, y: 560)
        case "thirteen": takes = [a, b, c]; crew = 0; t = 24
        case "last": night = 3; takes = [a, b, c]; crew = 3; t = 53
        default: break
        }
        game.labState(night: night, crew: crew, score: 48_300 + crew * 211_900)
        for k in takes { let g = TyGhost(take: k); addChild(g); ghosts.append(g); g.alpha = 1 }
        if name == "thirteen" { game.labThirteenth(6); look.lights(1) }
        look.setMarks(takes: takes, game: game)
        for (s, w, u) in done { game.setClock(u); _ = game.shot(s, who: w, live: false, at: u, inStep: false) }
        if name == "gears" { for u in [9.5, 10, 10.5] { _ = game.noise(at: u) } }
        clock = t
        game.setClock(t)
        frozen = true
        removeAllBalls()
        for p in name == "thirteen" ? [at, CGPoint(x: 150, y: 470), CGPoint(x: 230, y: 1040)] : [at] { let b = TyBall(at: p); b.glow.color = TyGhost.color(crew); b.glow.alpha = 0.34; addChild(b); balls.append(b) }
        physicsWorld.speed = 0
        if name == "over" { mode = .over; game.isGameOver = true }
    }
    #endif
    private var frozen = false
    /// Robots.
    func robotLaunch(_ power: CGFloat) { launch(power: power) }
    var ballWaiting: Bool { plungerBall != nil && (mode == .waiting || mode == .live && toServe == 0) }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        if mode == .escape || mode == .hourOver { skipAhead() }
        for t in touches {
            let p = t.location(in: view)
            let b = view.bounds
            if ballWaiting, !activeTouches.values.contains(.plunger),
               p.x > b.width * TyTableLayout.plungerZoneMinX, p.y > b.height * TyTableLayout.plungerZoneMinY {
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
                plungerPull = min(max((p.y - plungerStartY) * cam.yScale, 0), TyTableLayout.plungerMaxPull)
                plunger.position.y = TyTableLayout.plungerRestPosition.y - plungerPull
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

    private func flipped(right: Bool) {
        mech(.flipper, 0.8)
        flips += 1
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
            banner("CAREFUL. THE FLOOR IS ALARMED")
        case .tilt:
            jolt = CGVector(dx: d.unit.dx * 30, dy: d.unit.dy * 30)
            sfx(.wrong)
            banner("TILT. THAT WOKE EVERYONE")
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
            b.position.y = TyTableLayout.plungerRestTop + TyTableLayout.ballRadius + 2
            b.physicsBody?.velocity = .zero
        }
        plungerPull = 0
        plunger?.position = TyTableLayout.plungerRestPosition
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
            plungerPull = pull * TyTableLayout.plungerMaxPull
            plunger.position.y = TyTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * TyTableLayout.plungerMaxPull, byA = padPullByA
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
        tape.step(dt: Float(step))
        for g in ghosts { g.show(at: clock, dt: dt, back: mode == .rewind, strong: mode == .escape || mode == .rewind) }
        look.step(dt: dt, shown: clock, game: game, soon: soon, kicks: kicks, live: mode == .live, back: mode == .rewind)
        moveCamera(dt)
        guard !isAttractMode, !frozen else { return }

        updateGamepad()
        onStep?(now)
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        let r = TyTableLayout.ballRadius
        for b in balls where b.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(b.position, ballRadius: r) {
                b.flipperGhostSteps = max(b.flipperGhostSteps, 1)
            }
            if let body = b.physicsBody, let v = InlaneGovernor.limited(body.velocity, at: b.position, leftGuide: TyTableLayout.governorGuide, mirrorSum: TyTableLayout.mirrorSum) {
                body.velocity = v
            }
        }
        slingshots.forEach { $0.settle() }
        stepSpinner(dt)

        if let b = game.banner, b != lastBanner { lastBanner = b; bannerClearAt = now + 1.9 }
        if let due = bannerClearAt, now >= due { bannerClearAt = nil; lastBanner = nil; game.banner = nil }

        if labMode { stepKicks(now); rescueStuck(now); drain(now); return }
        switch mode {
        case .waiting: rescueStuck(now)
        case .live:
            liveMinute(step)
            if mode == .live { stepKicks(now); rescueStuck(now); serve(now); drain(now) }
        case .rewind: stepRewind(step)
        case .escape: stepEscape(step)
        case .hourOver: modeT += step; if modeT >= modeLength { afterHour() }
        case .over: break
        }
        let open = game.vaultOpen
        door.physicsBody?.categoryBitMask = open ? 0 : TyPhysicsCategory.target
        let waiting = mode == .waiting && ballWaiting
        if game.ballOnPlunger != waiting { game.ballOnPlunger = waiting }
        let saving = game.phase == .thirteenth ? clock < 30 : takeBacks > 0 && clock < Self.takeBackTime && (mode == .live || mode == .waiting)
        if game.takeBackOn != saving { game.takeBackOn = saving }
        if !silent, mode == .live { rollSound(Float(dt)) }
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
        for b in balls { if let u = b.physicsBody?.velocity { v = max(v, hypot(u.dx, u.dy)) } }
        let vol = v < 60 ? 0 : Float(min(1, v / 1500)) * 0.2 * Float(settings.soundVolume)
        kit.setRoll(volume: vol, rate: 0.8 + Float(min(1, v / 2000)) * 0.6, dt: dt)
    }

    /// The thirteenth hour's extra balls.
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
        for b in balls where b.isOnFloor && b.position.y < TyLayout.drainLineY {
            onDrain?(b.position)
            removeBall(b)
            if labMode { continue }
            mech(.drop, 0.5, rate: 0.7)
            shake = max(shake, 3)
            if game.phase == .thirteenth, clock < 30 { toServe += 1; serveAt = max(serveAt == .infinity ? now : serveAt, now + 0.4) }
        }
        guard !labMode, balls.isEmpty, toServe == 0, mode == .live else { return }
        if game.phase == .thirteenth { endThirteenth(); return }
        if clock < Self.takeBackTime, takeBacks > 0, !nudge.tilted { endMinute(keep: false, why: "") }
        else { robotLog?("drained \(Int(clock))"); endMinute(keep: true, why: nudge.tilted ? "Tilt" : "Out the back door at \(Int(clock)) seconds") }
    }

    // MARK: - Things that move by themselves

    private func stepSpinner(_ dt: CGFloat) {
        look.spin(spin, dt: dt)
        guard spin > 0 else { return }
        spinTurned += spin * dt
        spin = max(0, spin - (1.4 * spin + 2.2) * dt)
        if spin < 0.4 { spin = 0 }
        while spinTurned >= 1 {
            spinTurned -= 1
            if !labMode { did(.spin, who: game.crew, live: true, at: CGPoint(x: 521, y: 800)) }
        }
    }
    /// The two outlanes each send the ball back up once a minute.
    private func stepKicks(_ now: TimeInterval) {
        for b in balls {
            guard let k = kickHeld[ObjectIdentifier(b)] else { continue }
            let p = k.side == 0 ? TyLayout.kickback : TyLayout.kickbackRight
            b.position = p
            b.physicsBody?.velocity = .zero
            if now >= k.until {
                kickHeld[ObjectIdentifier(b)] = nil
                b.physicsBody?.velocity = CGVector(dx: 0, dy: 1350)
                mech(.kickout, 1)
                hitHaptic.impactOccurred()
                look.ring(at: p, color: TyLook.brass, size: 110)
            }
        }
    }

    private var slowSince: [ObjectIdentifier: (CGPoint, TimeInterval, Int)] = [:]
    private(set) var stuckLog: [CGPoint] = []
    private var onCapSince: [ObjectIdentifier: TimeInterval] = [:]
    /// The inlane guide passes a hair under the crown of the flipper's pivot cap, so a slow ball could stop dead on top.
    /// Once it has stood there 0.15 s with that flipper down, it rolls on. (A piece of guide over the cap also cured it,
    /// but it moved a cradled ball 1 pt and every shot off a cradle 40 ms.)
    private func rollOffCap(_ now: TimeInterval) {
        for b in balls where b.isOnFloor {
            let id = ObjectIdentifier(b), p = b.position, right = p.x > TyLayout.centerX
            guard let body = b.physicsBody, !(right ? rightFlipper : leftFlipper).isPressed,
                  abs((right ? TyLayout.centerX * 2 - p.x : p.x) - 189.5) < 3, p.y > 224, p.y < 229,
                  hypot(body.velocity.dx, body.velocity.dy) < 4 else { onCapSince[id] = nil; continue }
            guard let since = onCapSince[id] else { onCapSince[id] = now; continue }
            if now - since > 0.15 {
                body.isResting = false
                body.velocity = CGVector(dx: right ? -40 : 40, dy: 15)
                onCapSince[id] = nil
            }
        }
        if onCapSince.count > 12 { onCapSince.removeAll() }
    }
    private func rescueStuck(_ now: TimeInterval) {
        rollOffCap(now)
        #if DEBUG
        if labNoRescue { return }
        #endif
        for b in balls where !isOnPlunger(b) {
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
                let right = p.x > TyLayout.centerX, side = right ? TyLayout.centerX * 2 - p.x : p.x
                if b.isOnFloor, side > TyLayout.orbitLeftX, side < 200, p.y > 690, p.y < 930 {
                    // it came off the ramp into the walled-in space round it, where no kick gets it out: roll it out at the ramp's mouth
                    b.position = CGPoint(x: right ? TyLayout.centerX * 2 - 146 : 146, y: 652); b.previousPosition = b.position
                    b.physicsBody?.velocity = CGVector(dx: right ? -30 : 30, dy: -160)
                    slowSince[id] = nil
                    continue
                }
                b.physicsBody?.velocity = CGVector(dx: .random(in: -260...260, using: &labRandom), dy: s.2 == 0 ? 120 : 420)
                slowSince[id] = (s.0, s.1, s.2 + 1)
                if s.2 > 4 { b.setLayer(.floor); b.position = CGPoint(x: 284, y: 640); b.previousPosition = b.position; slowSince[id] = nil }
            }
        }
        if slowSince.count > 12 { slowSince.removeAll() }
    }

    // MARK: - Shots and hits

    private func banner(_ t: String) { game.banner = t }
    /// Something worth explaining, once a game.
    private func tell(_ key: String, _ t: String, _ sub: String) { if told.insert(key).inserted { look.big(t, sub) } }

    /// Anything any of you does goes through here: written on the tape if it's you, then scored and shown.
    private func did(_ d: TyDeed, who: Int, live: Bool, at p: CGPoint) {
        if live { take?.write(d, at: clock, place: p) }
        let mine: Float = live ? 1 : 0.4
        let color = TyGhost.color(who)
        switch d {
        case .spin:
            game.add(TyPoints.spin)
            if live { mech(.spinner, 0.35) }
        case .sling(let left):
            game.add(TyPoints.sling)
            if !live { mech(.sling, 0.2); look.ring(at: CGPoint(x: left ? 160 : 408, y: 360), color: color, size: 60, alpha: 0.4) }
        case .gear(let i):
            game.add(TyPoints.bumper)
            mech(.bumper, 0.6 * mine)
            look.gear(i)
            if !live { look.ring(at: TyLayout.bumpers[i], color: color, size: 80, alpha: 0.6) }
            if game.noise(at: clock) {
                sfx(.hush, 0.6)
                banner("HE'S GONE UP TO LOOK AT THE GEARS")
                tell("noise", "The watchman heard that", "While he's at the gears nobody is watching the rooms")
            }
        case .lane(let i):
            game.add(TyPoints.lane)
            mech(.rollover, 0.6 * mine)
            if game.lane(i) {
                look.lanesDone()
                sfx(.extra, 0.8)
                look.big("Watch wound", "One more minute tonight")
                robotLog?("extra minute")
            }
        case .shot(let s): shotMade(s, who: who, live: live, at: p)
        }
    }

    private func shotMade(_ s: TyShot, who: Int, live: Bool, at p: CGPoint) {
        if live { onShot?(s) }
        guard !labMode else { return }
        recentShots = recentShots.filter { clock - $0.at < 1.5 }
        let step = live && recentShots.contains { $0.who != who }
        recentShots.append((who, clock))
        let color = TyGhost.color(who)
        look.ring(at: p, color: color, size: 100, alpha: live ? 0.9 : 0.6)
        look.flash(s, live ? TyLook.cream : color)
        let out = game.shot(s, who: who, live: live, at: clock, inStep: step)
        let v: Float = live ? 0.75 : 0.4
        switch out {
        case .stolen: steal(); return
        case .strike(let n):
            sfx(.strike, 0.9, rate: 0.8 + 0.03 * Float(n))
            shake = 4; hitHaptic.impactOccurred()
            banner(n >= 13 ? "THIRTEEN" : "\(Self.number(n))")
            if n >= 13 { look.big("Thirteen", "\((TyPoints.thirteen * game.year).formatted())") ; look.burst(at: TyLayout.dial, color: TyLook.ice, count: 50, speed: 500) }
        case .resting: sfx(.click, v * 0.6); if live { banner("TRY ANOTHER ROOM") }
        case .jobDone(let i):
            sfx(.job, v + 0.15); shake = max(shake, 3); hitHaptic.impactOccurred()
            for r in game.jobs[i].task.rooms { look.burst(at: TyLook.lampAt[r.rawValue], color: color, count: 22); look.flash(r, TyLook.green) }
            robotLog?("job \(i) at \(Int(clock)) \(live ? "me" : "crew")")
            if game.vaultOpen {
                sfx(.open, 0.9)
                look.lights(0.55)
                look.big("The vault is open", "The last job is yours")
                robotLog?("vault open \(Int(clock))")
            } else if live, case .locks = game.jobs[i].task { banner("BOTH KEYS. THAT'S \(game.jobs[i].task.rooms.map { $0.room.uppercased() }.joined(separator: " AND "))") }
            else if live { banner("\(game.jobs[i].task.rooms[0].room.uppercased()) DONE") }
        case .counted(let i):
            sfx(.shot, v)
            if live { let j = game.jobs[i]; banner("\(s.room.uppercased())  \(j.progress) OF \(j.task.need)") }
        case .halfLock(let other):
            sfx(.key, v + 0.1)
            if live {
                if game.crew == 0 { tell("lock", "One key turned", "The \(other.room) needs a second pair of hands. Play on: next time you'll be here to do both") }
                else { banner("KEY TURNED. NOW ONE OF THE OTHERS") }
            } else {
                banner("NOW: \(other.room.uppercased())")
                if told.insert("now").inserted { look.big("Now! The \(other.place)", "Turn the second key before the ring runs out") }
            }
        case .sameHands:
            sfx(.wrong, v * 0.6)
            if live { if case .some(let j) = game.jobs.first(where: { $0.task.rooms.contains(s) }), case .locks = j.task { banner("TWO KEYS, TWO PEOPLE") } else { banner("SOMEBODY ELSE HAS TO DO THE NEXT ONE") } }
        case .watched:
            sfx(.hush, v * 0.8)
            if live { banner("NOT WHILE HE'S STANDING THERE"); tell("watched", "The watchman is in the \(s.room) room", "Wait for him to move on, or make a noise up in the gears") }
        case .wrongTime:
            sfx(.wrong, v * 0.6)
            if live, let j = game.jobs.first(where: { !$0.isDone && $0.task.rooms.contains(s) }), case .timed(_, _, let a, let b) = j.task { banner(clock < a ? "TOO EARLY. ONLY IN THE LAST \(60 - Int(a)) SECONDS" : "TOO LATE. ONLY IN THE FIRST \(Int(b)) SECONDS") }
        case .locked:
            sfx(.click, v)
            if live { let n = game.jobs.filter { !$0.isDone }.count; banner("LOCKED. \(n) \(n == 1 ? "JOB" : "JOBS") TO GO") }
        case .nothing: sfx(.shot, v * 0.7)
        }
        if step, live { look.ring(at: p, color: TyLook.cream, size: 150); if game.banner == nil { banner("IN STEP  X2") } }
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

    private func made(_ s: TyShot, _ p: CGPoint) { did(.shot(s), who: game.crew, live: true, at: p) }
    private func switches(_ b: TyBall, _ p0: CGPoint, _ p1: CGPoint) {
        typealias L = TyLayout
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
        if Self.crossed(p0, p1, CGPoint(x: 120, y: 1036), CGPoint(x: 62, y: 1084)) != 0, p1.x > p0.x, gameTime - arm.left < 2.5 { arm.left = -9; made(.loopL, p1) }
        if Self.crossed(p0, p1, CGPoint(x: 448, y: 1036), CGPoint(x: 552, y: 1084)) != 0, p1.x < p0.x, gameTime - arm.right < 2.5 { arm.right = -9; made(.loopR, p1) }
        orbitArm[id] = arm
        // the alleys either side of the vault
        for (s, a) in [(TyShot.alleyL, L.alleyLeft), (.alleyR, L.alleyRight)] {
            if Self.crossed(p0, p1, CGPoint(x: a.0, y: 850), CGPoint(x: a.1, y: 850)) == 1, once("a\(s.rawValue)", 1) { made(s, p1) }
        }
        // the three lanes over the gears
        if p0.y >= L.laneY, p1.y < L.laneY, p1.x > 200, p1.x < 368 {
            let i = p1.x < 257 ? 0 : p1.x < 311 ? 1 : 2
            if once("lane\(i)", 0.4), !labMode { did(.lane(i), who: game.crew, live: true, at: p1) }
        }
        // outlanes
        if p1.y < 330, p0.y >= 330, kickHeld[id] == nil {
            let side = p1.x < 74 ? 0 : p1.x > 494 && p1.x < 548 ? 1 : -1
            if side >= 0, kicks[side] { kicks[side] = false; kickHeld[id] = (side, gameTime + 0.35) }
        }
        if p0.y >= 420, p1.y < 420, (p1.x > 75 && p1.x < 132) || (p1.x > 436 && p1.x < 493), once("inlane", 0.3) { mech(.rollover, 0.4) }
        // through the open door
        if game.vaultOpen, p1.x > 254, p1.x < 314, p1.y > 806, p1.y < 830 { made(.vault, p1) }
    }

    override func didSimulatePhysics() {
        guard isBuilt, !isAttractMode, !frozen else { return }
        let r = TyTableLayout.ballRadius
        for b in balls {
            guard let body = b.physicsBody else { continue }
            if b.flipperGhostSteps > 0 { b.flipperGhostSteps -= 1 }
            let p0 = b.previousPosition
            switch b.layer {
            case .floor:
                if !game.vaultOpen, Self.crossed(p0, b.position, TyLayout.door.0, TyLayout.door.1) == 1 {
                    b.position.y = TyLayout.door.0.y - r - 0.5               // too fast for the locked door to feel it
                    body.velocity.dy = -0.35 * abs(body.velocity.dy)
                    if once("door", 0.25) { mech(.standup, 0.8); doorHit = b.position }
                }
                keepOut(b, floorEdges, bounce: 0.3)
                leftFlipper.solveSwing(b, ballRadius: r)
                rightFlipper.solveSwing(b, ballRadius: r)
                let v = body.velocity, s = hypot(v.dx, v.dy)
                if s > TyTableLayout.maxBallSpeed { let k = TyTableLayout.maxBallSpeed / s; body.velocity = CGVector(dx: v.dx * k, dy: v.dy * k) }
                let p = b.position
                let (ga, gb) = TyLayout.launchGate
                b.setLaunchGateSolid(p.x > TyLayout.laneWallX - 40 && (gb.x - ga.x) * (p.y - ga.y) - (gb.y - ga.y) * (p.x - ga.x) > 0)
                if mode == .live { switches(b, p0, p) }
                guard b.parent != nil else { continue }          // it went into the vault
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
                        if mode == .live { made(left ? .rampL : .rampR, b.position) }
                        guard b.parent != nil else { continue }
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
                    if ramp.exitSwitch.crossing(from: p0, to: b.position) == .forward { b.setLayer(.floor); body.velocity = CGVector(dx: 0, dy: -260) }
                }
                if b.layer != .floor, ramp.distanceToCenterline(b.position) > ramp.maxHalfWidth + 14 { stuckLog.append(b.position); b.setLayer(.floor) }
            case .ride: break
            }
            b.rampHeight = b.layer == .rampUp || b.layer == .rampDown ? (b.activeRamp?.height(at: b.position) ?? 0) : 0
            b.previousPosition = b.position
            b.previousVelocity = body.velocity
            b.updateLook()
        }
        if mode == .live, let b = balls.first { take?.write(b.position, height: b.rampHeight, at: clock) }
    }
    /// A hard shot moves further than its own radius in a step, so an edge can miss it. If the centre went through a wall,
    /// put the ball back on the side it came from and turn it.
    private func keepOut(_ b: TyBall, _ edges: [(CGPoint, CGPoint)], bounce: CGFloat) {
        guard let body = b.physicsBody else { return }
        let r = TyTableLayout.ballRadius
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

    private var doorHit: CGPoint?
    fileprivate func handleContact(_ c: SKPhysicsContact) {
        let ballish = TyPhysicsCategory.ball | TyPhysicsCategory.ghostBall
        let (bb, other) = c.bodyA.categoryBitMask & ballish != 0 ? (c.bodyA, c.bodyB) : (c.bodyB, c.bodyA)
        guard bb.categoryBitMask & ballish != 0, let ball = bb.node as? TyBall, let node = other.node else { return }
        switch other.categoryBitMask {
        case TyPhysicsCategory.slingshot:
            if let s = node.parent as? TySlingshot, s.hit(ball: bb, at: gameTime) {
                hitHaptic.impactOccurred(intensity: 0.6)
                mech(.sling, 0.7)
                if !labMode, mode == .live { did(.sling(ball.position.x < 284), who: game.crew, live: true, at: ball.position) }
            }
        case TyPhysicsCategory.bumper:
            guard let name = node.name, once(name, 0.07) else { return }
            var d = CGVector(dx: ball.position.x - node.position.x, dy: ball.position.y - node.position.y)
            let l = max(hypot(d.dx, d.dy), 0.01)
            d = CGVector(dx: d.dx / l, dy: d.dy / l)
            bb.velocity = CGVector(dx: d.dx * 640, dy: d.dy * 640)
            hitHaptic.impactOccurred(intensity: 0.8)
            if !labMode, mode == .live { did(.gear(Int(name.suffix(1)) ?? 0), who: game.crew, live: true, at: node.position) }
        case TyPhysicsCategory.target:
            if node.name == "door", once("door", 0.25) {
                mech(.standup, 0.8)
                hitHaptic.impactOccurred(intensity: 0.7)
                doorHit = ball.position
            }
        default: break
        }
    }
    override func didFinishUpdate() {
        guard let p = doorHit else { return }
        doorHit = nil
        if mode == .live { made(.vault, p) }
    }
}

extension TyScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) { MainActor.assumeIsolated { handleContact(contact) } }
}
