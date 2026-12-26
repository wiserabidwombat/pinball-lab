// Table Y: a robot for testing (DEBUG only). Run in the Simulator with the shared headless host:
//   -lab-headless 1 -tableY sweep              every shot off a cradle, by flip delay
//   -lab-headless 1 -tableY notch              slow balls set down round both inlane guide ends: does any stay?
//   -lab-headless 1 -tableY play -tyGames 6 -tySkill 1      whole games (skill 0 beginner, 1 average, 2 good, 3 expert)
//   -tableY play -tyShow 1                     the same, at real speed, with the show on
#if DEBUG
import SpriteKit
import Foundation

@MainActor
final class TyRobot {
    static var mode: String? { UserDefaults.standard.string(forKey: "tableY") }
    static var isRequested: Bool { mode == "sweep" || mode == "play" || mode == "notch" }
    private static var current: TyRobot?
    static func startIfRequested(scene: TyScene, game: TyGame, begin: () -> Void) {
        guard isRequested, current == nil else { return }
        begin()
        current = TyRobot(scene, game)
    }

    private let scene: TyScene, game: TyGame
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
    private var target: TyShot?
    private var tries = [Int](repeating: 0, count: 7), made = [Int](repeating: 0, count: 7), madeAny = [Int](repeating: 0, count: 7)
    private var gameStart: TimeInterval = 0, drains: [String: Int] = [:], ballTimes: [TimeInterval] = [], ballStart: TimeInterval = 0
    private var events: [String] = [], lastFree: [CGPoint] = [], rows: [String] = [], drainPaths: [String] = []
    private var aimX: CGFloat = 0, aimError: CGFloat = 0
    private var catchable: [ObjectIdentifier: Bool] = [:]
    private var launchAt: TimeInterval = 0
    /// Where the ball is on the falling flipper for each shot, from the sweep.
    static let aims: [(right: Bool, shot: TyShot, x: Double)] = TyAims.table

    init(_ s: TyScene, _ g: TyGame) {
        scene = s; game = g
        let d = UserDefaults.standard
        games = max(1, d.integer(forKey: "tyGames")); skill = d.object(forKey: "tySkill") == nil ? 1 : d.integer(forKey: "tySkill")
        scene.newGame()
        if Self.mode == "sweep" {
            scene.labStart()
            scene.onShot = { [weak self] in self?.sweepShot($0) }
            scene.onDrain = { [weak self] _ in if self?.result == "none" { self?.result = "drain" } }
            scene.onStep = { [weak self] in self?.sweepStep($0) }
        } else if Self.mode == "notch" {
            scene.labStart(); scene.labNoRescue = !UserDefaults.standard.bool(forKey: "tyPocket")
            scene.onStep = { [weak self] in self?.notchStep($0) }
        } else {
            scene.onShot = { [weak self] in self?.playShot($0) }
            scene.onDrain = { [weak self] p in self?.drained(p) }
            scene.onStep = { [weak self] in self?.playStep($0) }
            scene.robotLog = { [weak self] t in
                guard let self else { return }
                events.append("m\(game.minutesPlayed + 1) \(Int(scene.clock))s \(t)")
            }
        }
        print("TYROBOT start \(Self.mode ?? "")")
    }

    // MARK: Sweep

    private func sweepShot(_ s: TyShot) { if phase == 3, result == "none" || result == "bumper" { result = "\(s)" } }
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
            if trial % 88 == 0, let b = scene.balls.first { print("TYCRADLE \(sideRight ? "R" : "L") \(String(format: "%.2f,%.2f", b.position.x, b.position.y))") }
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
        for r in sweep { print("TYS \(r.0 ? "R" : "L") \(r.1) \(r.2) \(Int(r.3)) \(String(format: "%.1f", Double(r.4))) \(Int(r.5)) x \(String(format: "%.1f", Double(r.6)))") }
        print("TYSTUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
        print("TYROBOT done")
        sweep = []
        exit(0)
    }

    // MARK: Notch

    /// Round each inlane guide's end and the resting flipper's pivot: along the guide, round the cap, slow drops down the
    /// inlane, and the whole box above the cap (at rest, and with a small nudge). The left side; the right mirrors it.
    private static let notchStarts: [(CGPoint, CGVector)] = {
        var left: [(CGPoint, CGVector)] = []
        let a = TyLayout.guideBendLeft, b = TyLayout.laneGuideLeft.last!, c = TyLayout.pivotLeft
        let len = hypot(b.x - a.x, b.y - a.y), u = CGVector(dx: (b.x - a.x) / len, dy: (b.y - a.y) / len)
        for s in stride(from: CGFloat(0), through: 48, by: 3) {
            left.append((CGPoint(x: b.x - u.dx * s - u.dy * 15.3, y: b.y - u.dy * s + u.dx * 15.3), .zero))
        }
        for deg in stride(from: CGFloat(40), through: 140, by: 5) {
            let t = deg * .pi / 180
            left.append((CGPoint(x: c.x + cos(t) * 27.3, y: c.y + sin(t) * 27.3), .zero))
        }
        for vy in [-20, -60, -120, -250] as [CGFloat] { left.append((CGPoint(x: 103.5, y: 440), CGVector(dx: 0, dy: vy))) }
        for y in stride(from: CGFloat(215), through: 257, by: 3) {
            for (i, x) in stride(from: CGFloat(188), through: 212, by: 3).enumerated() {
                left.append((CGPoint(x: x, y: y), CGVector(dx: CGFloat((i * 37 + Int(y) * 13) % 81 - 40), dy: -30)))
            }
        }
        return left + left.map { (CGPoint(x: TyLayout.centerX * 2 - $0.0.x, y: $0.0.y), CGVector(dx: -$0.1.dx, dy: $0.1.dy)) }
    }()
    /// The walled-in space round each ramp (-tyPocket 1): the watchdog has to bring the ball back out.
    private static let pocketStarts: [(CGPoint, CGVector)] = [98.5, 152, 177].flatMap { x in [727, 760, 850].flatMap { y in
        [(CGPoint(x: x, y: y), .zero), (CGPoint(x: TyLayout.centerX * 2 - x, y: y), .zero)] } }
    private var starts: [(CGPoint, CGVector)] { UserDefaults.standard.bool(forKey: "tyPocket") ? Self.pocketStarts : Self.notchStarts }
    private var held = 0
    private func notchStep(_ t: TimeInterval) {
        if phase == 1, t - phaseAt >= (UserDefaults.standard.bool(forKey: "tyPocket") ? 4.5 : 3) {
            for b in scene.balls { guard let v = b.physicsBody?.velocity else { continue }
                let s = starts[trial - 1].0, still = hypot(v.dx, v.dy) < 10
                if still { held += 1 }
                print("TYN \(trial - 1) from \(Int(s.x)),\(Int(s.y)) at \(String(format: "%.1f,%.1f", b.position.x, b.position.y)) v \(Int(hypot(v.dx, v.dy)))\(still ? " HELD" : "")")
            }
            scene.labClear(); phase = 0; phaseAt = t
        }
        guard phase == 0, t - phaseAt > 0.1 else { return }
        guard trial < starts.count else { print("TYN balls \(trial) held \(held)"); print("TYROBOT done"); exit(0) }
        let (p, v) = starts[trial]
        scene.labBall(at: p, v: v)
        if UserDefaults.standard.bool(forKey: "tyPairs") {           // a second ball leaning on it from up the guide
            let k: CGFloat = p.x > TyLayout.centerX ? 1 : -1
            scene.labSecondBall(at: CGPoint(x: p.x + k * 29.5, y: p.y + 10.7), v: v)
        }
        trial += 1; phase = 1; phaseAt = t
    }

    // MARK: Play

    private func playShot(_ s: TyShot) {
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
    private var ballNumber = 0

    private func press(_ right: Bool, _ on: Bool) {
        if right { scene.robotRight = on } else { scene.robotLeft = on }
        scene.updateFlippers()
    }
    private func playStep(_ t: TimeInterval) {
        now = t
        if gameStart == 0 { gameStart = t; ballStart = t }
        if game.isGameOver || t - gameStart > 3600 { return endGame() }
        if scene.ballWaiting {
            if ballNumber != game.minutesPlayed { ballNumber = game.minutesPlayed; ballTimes.append(t - ballStart) }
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
            if catchable[id]!, onArm { useRight = right; press(right, true); state = 1; stateAt = t; return }
            // live flip when the ball is about to touch the resting flipper
            let armY = 200 - tan(30 * CGFloat.pi / 180) * (right ? 383 - p.x : p.x - 185)
            if onArm || (p.x >= 272 && p.x <= 296), p.y - armY < 34 + max(0, -v.dy) * 0.02 {
                useRight = right; press(right, true); state = 3; flipAt = t; target = nil
            }
        case 1:
            if right != useRight { press(useRight, false); state = 0; return }
            if speed > 60 { stateAt = max(stateAt, t - 0.6); if t - flipAt > 5, t - stateAt > 3 { release() } }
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
    private func chooseAim(_ right: Bool) -> (right: Bool, shot: TyShot, x: Double)? {
        let mine = Self.aims.filter { $0.right == right }
        for want in [[TyGame.Lamp.vault, .urgent], [.soon], [.lit]] {
            let c = mine.filter { want.contains(game.lamp($0.shot, soon: scene.soonNow)) }
            if let a = c.randomElement() { return a }
        }
        return mine.randomElement()
    }
    private func endGame() {
        ballTimes.append(now - ballStart)
        rows.append("TYG skill \(skill) score \(game.score) time \(Int(now - gameStart)) nights \(game.nightsDone) minutes \(game.minutesPlayed) || " + events.joined(separator: " | "))
        print(rows.last!)
        played += 1
        if played >= games {
            for s in TyShot.allCases { print("TYA \(s) aimed \(tries[s.rawValue]) made \(made[s.rawValue]) any \(madeAny[s.rawValue])") }
            print("TYD \(drains) balls \(ballTimes.map { Int($0) })")
            for d in drainPaths { print("TYP \(d)") }
            print("TYSTUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
            print("TYTUNNEL \(scene.tunnels)")
            print("TYROBOT done")
            exit(0)
        }
        gameStart = 0; ballNumber = 0; events = []; state = 0; launchAt = 0
        scene.newGame()
    }
}

enum TyAims {
    static let table: [(right: Bool, shot: TyShot, x: Double)] = [
        (false, .vault, 225), (false, .alleyR, 235.4), (false, .rampR, 244.4), (false, .loopR, 251),
        (true, .vault, 343), (true, .alleyL, 332.6), (true, .rampL, 323.6), (true, .loopL, 316.6)
    ]
}
#endif
