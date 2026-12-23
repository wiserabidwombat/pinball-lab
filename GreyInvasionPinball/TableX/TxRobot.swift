// Table X: a robot for testing (DEBUG only). Run in the Simulator with the shared headless host:
//   -lab-headless 1 -tableX sweep              every shot off a cradle, by flip delay
//   -lab-headless 1 -tableX play -txGames 6 -txSkill 1      whole games (skill 0 beginner, 1 average, 2 good, 3 expert)
#if DEBUG
import SpriteKit
import Foundation
import AVFoundation

@MainActor
final class TxRobot {
    static var mode: String? { UserDefaults.standard.string(forKey: "tableX") }
    static var isRequested: Bool { mode == "sweep" || mode == "play" }
    private static var current: TxRobot?
    /// `-tableX sound`: plays a full night's song through the sampler as fast as it will go, into a wav to look at.
    static func soundCheck() {
        let band = TxBand(silent: false)
        band.reset(night: 1)
        band.seq.set(bed: 0.4)
        for p in TxPart.allCases {
            for k in 0..<12 { band.record(p, TxNote(step: (k * 5 + p.rawValue * 3) % 64, contour: Float((k * 37 + p.rawValue * 11) % 100) / 100, velocity: 0.8, length: [1, 3.4, 3, 14, 2.6, 6, 3.4][p.rawValue])) }
        }
        let rate = 44_100, n = 512, bars = Int(Double(rate) * 4 * 60 / band.seq.tempo)
        var l = [Float](repeating: 0, count: n), r = l, out = [Float]()
        let t0 = CACurrentMediaTime()
        var done = 0
        let order: [TxPart] = [.bass, .piano, .cello, .drums, .bottles, .horn, .violin]
        var joined = 0
        while done < bars * 20 {
            if joined < order.count, done >= bars * 2 * joined { band.join(order[joined]); joined += 1 }
            band.seq.render(frames: n, left: &l, right: &r)
            for i in 0..<n { out.append(l[i]); out.append(r[i]) }
            done += n
        }
        let took = CACurrentMediaTime() - t0
        let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate), channels: 2, interleaved: true)!
        let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(done))!
        b.frameLength = AVAudioFrameCount(done)
        out.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: out.count) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tx_song.wav")
        do {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16], commonFormat: .pcmFormatFloat32, interleaved: true)
            try file.write(from: b)
        } catch { print("TXSOUND error \(error)") }
        print("TXSOUND \(url.path) seconds \(done / rate) rendered in \(took)")
        exit(0)
    }
    static func startIfRequested(scene: TxScene, game: TxGame, begin: () -> Void) {
        guard isRequested, current == nil else { return }
        begin()
        current = TxRobot(scene, game)
    }

    private let scene: TxScene, game: TxGame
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
    private var target: TxShot?
    private var tries = [Int](repeating: 0, count: 7), made = [Int](repeating: 0, count: 7), madeAny = [Int](repeating: 0, count: 7)
    private var gameStart: TimeInterval = 0, drains: [String: Int] = [:], ballTimes: [TimeInterval] = [], ballStart: TimeInterval = 0
    private var events: [String] = [], lastFree: [CGPoint] = [], rows: [String] = [], drainPaths: [String] = []
    private var aimX: CGFloat = 0, aimError: CGFloat = 0
    private var catchable: [ObjectIdentifier: Bool] = [:]
    private var launchAt: TimeInterval = 0
    /// Where the ball is on the falling flipper for each shot, from the sweep.
    static let aims: [(right: Bool, shot: TxShot, x: Double)] = TxAims.table

    init(_ s: TxScene, _ g: TxGame) {
        scene = s; game = g
        let d = UserDefaults.standard
        games = max(1, d.integer(forKey: "txGames")); skill = d.object(forKey: "txSkill") == nil ? 1 : d.integer(forKey: "txSkill")
        scene.newGame()
        if Self.mode == "sweep" {
            scene.labMode = true
            scene.labClear()
            scene.onShot = { [weak self] in self?.sweepShot($0) }
            scene.onDrain = { [weak self] _ in if self?.result == "none" { self?.result = "drain" } }
            scene.onStep = { [weak self] in self?.sweepStep($0) }
        } else {
            scene.onShot = { [weak self] in self?.playShot($0) }
            scene.onDrain = { [weak self] p in self?.drained(p) }
            scene.onStep = { [weak self] in self?.playStep($0) }
            scene.robotLog = { [weak self] t in
                guard let self else { return }
                events.append("\(Int(now - gameStart))s \(t)")
            }
        }
        print("TXROBOT start \(Self.mode ?? "")")
    }

    // MARK: Sweep

    private func sweepShot(_ s: TxShot) { if phase == 3, result == "none" || result == "bumper" { result = "\(s)" } }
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
        for r in sweep { print("TXS \(r.0 ? "R" : "L") \(r.1) \(r.2) \(Int(r.3)) \(String(format: "%.1f", Double(r.4))) \(Int(r.5)) x \(String(format: "%.1f", Double(r.6)))") }
        print("TXSTUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
        print("TXROBOT done")
        sweep = []
        exit(0)
    }

    // MARK: Play

    private func playShot(_ s: TxShot) {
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
            if game.ball != ballNumber { if ballNumber > 0 { ballTimes.append(t - ballStart) }; ballNumber = game.ball }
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
            let wait = game.recording == .cello ? 2.6 : [0.3, 0.45, 0.5, 0.55][skill]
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
    private func chooseAim(_ right: Bool) -> (right: Bool, shot: TxShot, x: Double)? {
        let mine = Self.aims.filter { $0.right == right }
        for want in [2, 1] {
            let c = mine.filter { game.lamp($0.shot) == want }
            if let a = c.randomElement() { return a }
        }
        return mine.randomElement()
    }
    private func endGame() {
        ballTimes.append(now - ballStart)
        rows.append("TXG skill \(skill) score \(game.score) time \(Int(now - gameStart)) night \(game.night) joined \(game.joinedCount) mornings \(game.mornings) pocket \(scene.pocketFlips)/\(scene.flips) phase \(game.phase) || " + events.joined(separator: " | "))
        print(rows.last!)
        played += 1
        if played >= games {
            for s in TxShot.allCases { print("TXA \(s) aimed \(tries[s.rawValue]) made \(made[s.rawValue]) any \(madeAny[s.rawValue])") }
            print("TXD \(drains) balls \(ballTimes.map { Int($0) })")
            for d in drainPaths { print("TXP \(d)") }
            print("TXSTUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
            print("TXTUNNEL \(scene.tunnels)")
            print("TXROBOT done")
            exit(0)
        }
        gameStart = 0; ballNumber = 0; events = []; state = 0; launchAt = 0
        scene.newGame()
    }
}

enum TxAims {
    static let table: [(right: Bool, shot: TxShot, x: Double)] = [
        (false, .cans, 214.6), (false, .gale, 224), (false, .alley, 238.2), (false, .scoop, 245.8), (false, .rightOrbit, 251.8),
        (true, .gale, 346), (true, .cans, 331), (true, .ramp, 323.6), (true, .leftOrbit, 316.2)
    ]
}
#endif
