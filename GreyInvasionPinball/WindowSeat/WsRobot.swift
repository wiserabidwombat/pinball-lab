// Window Seat: a robot for testing (DEBUG only). Run in the Simulator with the shared headless host:
//   -lab-headless 1 -tableWs sweep              every shot off a cradle, by flip delay
//   -lab-headless 1 -tableWs play -wsGames 6 -wsSkill 1      whole games (skill 0 beginner, 1 average, 2 good, 3 expert)
//   -tableWs play -wsShow 1                     the same, at real speed, with the show on
#if DEBUG
import SpriteKit
import Foundation

@MainActor
final class WsRobot {
    static var mode: String? { UserDefaults.standard.string(forKey: "tableWs") }
    static var isRequested: Bool { mode == "sweep" || mode == "play" || mode == "kick" || mode == "rest" }
    private static var current: WsRobot?
    static func startIfRequested(scene: WsScene, game: WsGame, begin: () -> Void) {
        guard isRequested, current == nil else { return }
        begin()
        current = WsRobot(scene, game)
    }

    private let scene: WsScene, game: WsGame
    private var now: TimeInterval = 0

    // Sweep
    private var trial = 0, phase = 0, phaseAt: TimeInterval = 0, sideRight = false, delay = 0.0
    private var result = "none", peak: CGFloat = 0, headed: CGFloat = 0, launchV: CGFloat = 0
    private var sweep: [(Bool, Int, String, CGFloat, CGFloat, CGFloat, CGFloat)] = []
    private var flipX: CGFloat = 0
    private let delays = Array(stride(from: 480, through: 1180, by: 4))
    private let repeats = 2

    // Play
    private var games = 4, played = 0, skill = 1
    private var state = 0                      // 0 free, 1 catching, 2 aiming (dropped, waiting to flip), 3 flipped
    private var stateAt: TimeInterval = 0, flipAt: TimeInterval = 0, useRight = false
    private var target: WsShot?
    private var tries = [Int](repeating: 0, count: 7), made = [Int](repeating: 0, count: 7), madeAny = [Int](repeating: 0, count: 7)
    private var gameStart: TimeInterval = 0, drains: [String: Int] = [:], ballTimes: [TimeInterval] = [], ballStart: TimeInterval = 0
    private var events: [String] = [], lastFree: [CGPoint] = [], rows: [String] = [], drainPaths: [String] = []
    private var caughtAt: TimeInterval = 0
    private var aimX: CGFloat = 0, aimError: CGFloat = 0
    private var catchable: [ObjectIdentifier: Bool] = [:]
    private var launchAt: TimeInterval = 0
    /// Where the ball is on the falling flipper for each shot, from the sweep.
    static let aims: [(right: Bool, shot: WsShot, x: Double)] = WsAims.table

    init(_ s: WsScene, _ g: WsGame) {
        scene = s; game = g
        let d = UserDefaults.standard
        games = max(1, d.integer(forKey: "wsGames")); skill = d.object(forKey: "wsSkill") == nil ? 1 : d.integer(forKey: "wsSkill")
        scene.newGame()
        if Self.mode == "rest" {                              // a ball set down on the hub of the resting flipper
            scene.labStart()
            scene.onStep = { [weak self] t in
                guard let self else { return }
                if phase == 0 { phase = 1; phaseAt = t; scene.robotLeft = true; scene.updateFlippers(); scene.labBall(at: CGPoint(x: 195, y: 250)) }
                if phase == 1, t - phaseAt > 3 { phase = 2; scene.robotLeft = false; scene.updateFlippers() }
                kicked += 1
                if let b = scene.balls.first, phase == 1 ? kicked % 30 == 0 : kicked % 4 == 0 { print("\(String(format: "%.2f", t - phaseAt)) \(b.position.x) \(b.position.y) v \(b.physicsBody!.velocity) rest \(b.physicsBody!.isResting) touching \(b.physicsBody!.allContactedBodies().map { $0.node?.name ?? "\(type(of: $0.node))" })") }
                if t - phaseAt > 4.5 { exit(0) }
            }
        } else if Self.mode == "kick" {
            scene.labStart()
            scene.onStep = { [weak self] in self?.kickStep($0) }
        } else if Self.mode == "sweep" {
            scene.labStart()
            scene.onShot = { [weak self] in self?.sweepShot($0) }
            scene.onDrain = { [weak self] _ in if self?.result == "none" { self?.result = "drain" } }
            scene.onStep = { [weak self] in self?.sweepStep($0) }
        } else {
            scene.onShot = { [weak self] in self?.playShot($0) }
            scene.onDrain = { [weak self] p in self?.drained(p) }
            scene.onStep = { [weak self] in self?.playStep($0) }
            scene.robotLog = { [weak self] t in
                guard let self else { return }
                events.append("b\(game.ball) \(Int(now - gameStart))s \(t)")
            }
        }
        print("WSROBOT start \(Self.mode ?? "")")
    }

    // MARK: Kick: where the telephone's balls come down, with the flippers at rest

    private var kicked = 0, landed: [String] = []
    private func kickStep(_ t: TimeInterval) {
        guard let b = scene.balls.first else {
            if kicked >= 60 { print("WSK " + landed.joined(separator: " ")); print("WSROBOT done"); exit(0) }
            kicked += 1; phaseAt = t; phase = 0
            scene.labBall(at: CGPoint(x: 284, y: 818)); return
        }
        if phase == 0, b.position.y < 260 { phase = 1; landed.append("\(Int(b.position.x))"); scene.labClear() }
        if t - phaseAt > 8 { landed.append("late"); scene.labClear() }
    }

    // MARK: Sweep

    private func sweepShot(_ s: WsShot) { if phase == 3, result == "none" || result == "bumper" { result = "\(s)" } }
    private func hold(_ on: Bool) { if sideRight { scene.robotRight = on } else { scene.robotLeft = on }; scene.updateFlippers() }
    private func sweepStep(_ t: TimeInterval) {
        now = t
        let total = delays.count * repeats * 2
        guard trial < total else { return finishSweep() }
        let el = t - phaseAt
        switch phase {
        case 0:
            sideRight = trial >= total / 2
            delay = Double(delays[(trial / repeats) % delays.count]) / 1000 + Double(trial % repeats) * 0.0017
            result = "none"; peak = 0; headed = 0; launchV = 0
            scene.robotLeft = false; scene.robotRight = false; hold(true)
            phase = 1; phaseAt = t
        case 1 where el > 0.3:
            scene.labBall(at: CGPoint(x: sideRight ? 378 : 190, y: 250))
            phase = 2; phaseAt = t
        case 2 where el > 5:
            hold(false)
            phase = 25; phaseAt = t
        case 25 where el >= delay:
            flipX = scene.balls.first?.position.x ?? 0
            hold(true)
            phase = 3; phaseAt = t
        case 3:
            if let b = scene.balls.first {
                peak = max(peak, b.position.y)
                if headed == 0, b.position.y > 330, let v = b.physicsBody?.velocity { headed = atan2(v.dy, v.dx) * 180 / .pi; launchV = hypot(v.dx, v.dy) }
            }
            let falling = (scene.balls.first?.physicsBody?.velocity.dy ?? 0) < -100
            if result != "none" || scene.balls.isEmpty || el > 4 || (el > 0.6 && falling && (scene.balls.first?.position.y ?? 0) < 560) {
                sweep.append((sideRight, Int(delay * 1000), result, peak, headed, launchV, flipX))
                hold(false)
                scene.labClear()
                trial += 1; phase = 0; phaseAt = t
            }
        default: break
        }
    }
    private func finishSweep() {
        guard !sweep.isEmpty else { return }
        for r in sweep { print("WSS \(r.0 ? "R" : "L") \(r.1) \(r.2) \(Int(r.3)) \(String(format: "%.1f", Double(r.4))) \(Int(r.5)) x \(String(format: "%.1f", Double(r.6)))") }
        print("WSSTUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
        print("WSROBOT done")
        sweep = []
        exit(0)
    }

    // MARK: Play

    private func playShot(_ s: WsShot) {
        madeAny[s.rawValue] += 1
        if let t = target, t == s, now - flipAt < 3 { made[s.rawValue] += 1; target = nil }
    }
    private func drained(_ p: CGPoint) {
        let path = lastFree.suffix(40)
        let far = path.first(where: { $0.y < 330 }) ?? p
        let k = far.x < 78 ? "leftOut" : far.x > 490 ? "rightOut" : "middle"
        drains[k, default: 0] += 1
        drainPaths.append(k + " " + path.enumerated().filter { $0.offset % 4 == 0 }.map { "\(Int($0.element.x)),\(Int($0.element.y))" }.joined(separator: " "))
    }
    private static func gauss() -> Double {
        let u = Double.random(in: 0.0001...1), v = Double.random(in: 0...1)
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
    private var sigma: Double { [0.028, 0.016, 0.009, 0.005][skill] }
    private var catchChance: Double { [0.15, 0.45, 0.75, 0.95][skill] }
    private var lastSample: TimeInterval = 0

    private func press(_ right: Bool, _ on: Bool) {
        if right { scene.robotRight = on } else { scene.robotLeft = on }
        scene.updateFlippers()
    }
    private func playStep(_ t: TimeInterval) {
        now = t
        if gameStart == 0 { gameStart = t; ballStart = t }
        if game.isGameOver || t - gameStart > 3600 { return endGame() }
        if scene.ballWaiting {
                        press(false, false); press(true, false); state = 0
            if launchAt == 0 { launchAt = t + 0.6 }
            if t >= launchAt { launchAt = 0; ballStart = t; scene.robotLaunch(.random(in: 0.35...1)) }
            return
        }
        launchAt = 0
        guard let b = scene.balls.filter({ $0.isOnFloor && $0.position.x < 548 }).min(by: { $0.position.y < $1.position.y }), let v = b.physicsBody?.velocity else {
            press(false, false); press(true, false); state = 0; return
        }
        let p = b.position
        if scene.mode != .live { return }
        if t - lastSample > 0.05 { lastSample = t; lastFree.append(p); if lastFree.count > 60 { lastFree.removeFirst(20) } }
        let speed = hypot(v.dx, v.dy)
        let id = ObjectIdentifier(b)
        if p.y > 420 { catchable[id] = nil; if state != 0, state != 3 || t - flipAt > 0.25 { release() }; if state == 3, t - flipAt > 0.25 { release() }; return }
        let right = p.x > 284
        let onArm = right ? (p.x < 398 && p.x > 296) : (p.x > 170 && p.x < 272)
        switch state {
        case 0:
            guard p.y < 300, v.dy < 60, p.x > 150, p.x < 418 else { return }
            if catchable[id] == nil { catchable[id] = Double.random(in: 0...1) < catchChance && speed < 1000 && scene.balls.count == 1 || Double.random(in: 0...1) < catchChance * 0.4 && speed < 700 }
            if catchable[id]!, onArm { useRight = right; press(right, true); state = 1; stateAt = t; caughtAt = t; return }
            // live flip when the ball is about to touch the resting flipper
            let armY = 200 - tan(30 * CGFloat.pi / 180) * (right ? 383 - p.x : p.x - 185)
            if onArm || (p.x >= 272 && p.x <= 296), p.y - armY < 34 + max(0, -v.dy) * 0.02 {
                useRight = right; press(right, true); state = 3; flipAt = t; target = nil
            }
        case 1:
            if right != useRight { press(useRight, false); state = 0; return }
            if speed > 60 { stateAt = max(stateAt, t - 0.6); if t - flipAt > 5, t - stateAt > 3 { release() } }
            // two balls on one flipper never settle where one would: let go, as a person does
            if t - caughtAt > 9 { release(); caughtAt = t; return }
            let wait = [0.3, 0.4, 0.35, 0.3][skill]
            let home = useRight ? p.x > 366 : p.x < 202
            if home, speed < 25, t - stateAt > 0.6 + wait {
                guard let a = chooseAim(useRight) else { press(useRight, false); state = 2; flipAt = t + 0.2; target = nil; aimX = 0; return }
                target = a.shot; tries[a.shot.rawValue] += 1
                press(useRight, false); state = 2
                aimX = CGFloat(a.x); aimError = CGFloat(Self.gauss() * sigma)
                flipAt = t + 1.6
            }
        case 2:
            // flips where the ball is, like a person: early or late by the skill's spread
            let gone = useRight ? p.x + v.dx * aimError <= aimX : p.x + v.dx * aimError >= aimX
            if (aimX > 0 && gone) || t >= flipAt { press(useRight, true); state = 3; flipAt = t }
        case 3: if t - flipAt > 0.3 { release() }
        default: break
        }
    }
    private func release() { press(false, false); press(true, false); state = 0 }
    private func chooseAim(_ right: Bool) -> (right: Bool, shot: WsShot, x: Double)? {
        let mine = Self.aims.filter { $0.right == right }
        func good(_ s: WsShot) -> Int {
            guard let w = s.window else { return game.superReady || game.canCall ? 3 : game.mode == .watching && game.operatorReady ? 1 : 0 }
            switch game.mode {
            case .watching, .storm: return game.suspects.contains(w) && game.blind != w ? 2 : 0
            case .naming: return w == game.culprit ? 3 : game.suspects.contains(w) ? 1 : 0
            case .visitor, .arrest, .block: return game.lit.contains(w) ? 2 : 0
            }
        }
        let best = mine.map { good($0.shot) }.max() ?? 0
        return mine.filter { good($0.shot) == best }.randomElement()
    }
    private func endGame() {
        if !game.isGameOver { print("WSHANG " + scene.balls.map { "\(Int($0.position.x)),\(Int($0.position.y)) \($0.layer)" }.joined(separator: " | ") + " path " + lastFree.suffix(40).map { "\(Int($0.x)),\(Int($0.y))" }.joined(separator: " ")) }
        ballTimes.append(now - ballStart)
        rows.append("WSG skill \(skill) score \(game.score) time \(Int(now - gameStart)) cases \(game.casesSolved) clues \(game.stats.clues) visitors \(game.stats.visitors) caught \(game.stats.caught) storms \(game.stats.storms) blocks \(game.stats.blocks) flips \(scene.flips) || " + events.joined(separator: " | "))
        print(rows.last!)
        played += 1
        if played >= games {
            for s in WsShot.allCases { print("WSA \(s) aimed \(tries[s.rawValue]) made \(made[s.rawValue]) any \(madeAny[s.rawValue])") }
            print("WSD \(drains) balls \(ballTimes.map { Int($0) })")
            for d in drainPaths { print("WSP \(d)") }
            print("WSSTUCK \(scene.stuckLog.count) \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
            print("WSTUNNEL \(scene.tunnels) gardens \(scene.gardens)")
            print("WSROBOT done")
            exit(0)
        }
        gameStart = 0; events = []; state = 0; launchAt = 0
        scene.newGame()
    }
}

enum WsAims {
    static let table: [(right: Bool, shot: WsShot, x: Double)] = [
        (false, .phone, 225), (false, .alleyR, 235.4), (false, .rampR, 244.4), (false, .loopR, 251),
        (true, .phone, 343), (true, .alleyL, 332.6), (true, .rampL, 323.6), (true, .loopL, 316.6)
    ]
}
#endif
