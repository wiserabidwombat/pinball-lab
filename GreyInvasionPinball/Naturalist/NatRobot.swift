// Pinball Lab Table 11 (The Naturalist): a robot for testing (DEBUG only). It runs on the Mac with no Simulator
// (tools/nat_mac/nat_mac.sh):
//   -tableNat sweep [-natDeck 1]                      every shot off a cradle, by where the ball is when it's flipped
//   -tableNat play -natGames 60 -natSkill 1 [-natFull 0.5]   whole games (0 beginner, 1 average, 2 good, 3 expert)
#if DEBUG
import SpriteKit
import Foundation

@MainActor
final class NatRobot {
    static var mode: String? { UserDefaults.standard.string(forKey: "tableNat") }
    static var isRequested: Bool { mode == "sweep" || mode == "play" }
    private static var current: NatRobot?
    static func startIfRequested(scene: NatTableScene, game: NatGame) {
        guard isRequested, current == nil else { return }
        current = NatRobot(scene, game)
    }

    private let scene: NatTableScene, game: NatGame
    private var now: TimeInterval = 0
    private let d = UserDefaults.standard

    // Sweep
    private var trial = 0, phase = 0, phaseAt: TimeInterval = 0, sideRight = false, result = "none", peak: CGFloat = 0
    private let deck: Bool
    private let xs: [CGFloat]
    private var flipX: CGFloat = 0, headed = 0.0, rows: [String] = []

    // Play
    private var games = 4, played = 0, skill = 1
    private var state = 0                      // 0 free, 1 catching, 2 let go and waiting to flip, 3 flipped
    private var stateAt: TimeInterval = 0, flipAt: TimeInterval = 0, caughtAt: TimeInterval = 0, useRight = false
    private var aim: CGFloat = 0, aimError: CGFloat = 0, onDeck = false, catches = false, decided: ObjectIdentifier?
    private var gameStart: TimeInterval = 0, ballStart: TimeInterval = 0, launchAt: TimeInterval = 0
    private var tries: [String: Int] = [:], made: [String: Int] = [:], any: [String: Int] = [:], target: String?
    private var drains: [String: Int] = [:], ballTimes: [TimeInterval] = [], trail: [CGPoint] = [], sampleAt: TimeInterval = 0
    private var news: [String] = [], pondTime = 0.0, last: TimeInterval = 0, firsts: [String: [Int]] = [:]

    init(_ s: NatTableScene, _ g: NatGame) {
        scene = s; game = g
        deck = UserDefaults.standard.bool(forKey: "natDeck")
        xs = Array(stride(from: 16, through: 92, by: 0.5))
        if Self.mode == "sweep" {
            scene.labStart()
            scene.onShot = { [weak self] in
                guard let self, phase == 4 else { return }
                if result == "none" || (result == "bumper" && $0 != "bumper") { result = $0 }
            }
            scene.onDrain = { [weak self] _ in if self?.result == "none" { self?.result = "drain" } }
            scene.onStep = { [weak self] in self?.sweepStep($0) }
        } else {
            games = max(1, d.integer(forKey: "natGames"))
            skill = d.object(forKey: "natSkill") == nil ? 1 : d.integer(forKey: "natSkill")
            scene.onShot = { [weak self] in
                guard let self else { return }
                any[$0, default: 0] += 1
                if $0 == target || ($0 == "creature" && target == "pondCreature"), now - flipAt < 3 { made[target!, default: 0] += 1; target = nil }
            }
            scene.onDrain = { [weak self] _ in self?.drained() }
            scene.onNews = { [weak self] in guard let self else { return }; news.append("\(Int(now - gameStart)) \($0)") }
            scene.onStep = { [weak self] in self?.playStep($0) }
            scene.newGame()
        }
    }

    // MARK: Sweep

    private var pivots: (CGPoint, CGPoint) { pivots(deck) }
    private func pivots(_ onDeck: Bool) -> (CGPoint, CGPoint) {
        onDeck ? (NatStationLayout.deckPivotLeft, NatStationLayout.deckPivotRight) : (NatStationLayout.pivotLeft, NatStationLayout.pivotRight)
    }
    private func hold(_ right: Bool, _ on: Bool) {
        if right { scene.robotRight = on } else { scene.robotLeft = on }
        scene.updateFlippers()
    }
    /// How far out along the flipper the ball is.
    private func out(_ p: CGPoint, _ right: Bool, _ onDeck: Bool) -> CGFloat { let q = pivots(onDeck); return right ? q.1.x - p.x : p.x - q.0.x }

    private func sweepStep(_ t: TimeInterval) {
        now = t
        let total = xs.count * 2
        guard trial < total else {
            rows.forEach { print($0) }
            print("STUCK \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
            print("DONE"); exit(0)
        }
        let el = t - phaseAt
        switch phase {
        case 0:
            sideRight = trial >= xs.count
            result = "none"; peak = 0; headed = 0
            scene.robotLeft = false; scene.robotRight = false
            hold(sideRight, true)
            phase = 1; phaseAt = t
        case 1 where el > 0.3:
            let q = sideRight ? pivots.1 : pivots.0
            scene.labBall(at: CGPoint(x: q.x + (sideRight ? -25 : 25), y: q.y + 50), onDeck: deck)
            phase = 2; phaseAt = t
        case 2 where el > 3:
            hold(sideRight, false)
            phase = 3; phaseAt = t
        case 3:
            guard let b = scene.balls.first else { phase = 5; return }
            if out(b.position, sideRight, deck) >= xs[trial % xs.count] || el > 3 {
                flipX = out(b.position, sideRight, deck)
                hold(sideRight, true)
                phase = 4; phaseAt = t
            }
        case 4:
            if let b = scene.balls.first {
                peak = max(peak, b.position.y)
                if headed == 0, b.position.y > pivots.0.y + 110, let v = b.physicsBody?.velocity { headed = atan2(v.dy, v.dx) * 180 / .pi }
            }
            if el > 0.3 { hold(sideRight, false) }
            let done = result != "none" && result != "bumper"
            if done || scene.balls.isEmpty || el > (deck ? 2 : 4) { phase = 5 }
        case 5:
            rows.append("SWEEP \(sideRight ? "R" : "L") \(String(format: "%.1f", flipX)) \(result) \(Int(peak)) \(String(format: "%.1f", headed))")
            hold(sideRight, false)
            scene.labClear()
            trial += 1; phase = 0
        default: break
        }
    }

    // MARK: Play

    private static func gauss() -> Double { sqrt(-2 * log(.random(in: 0.0001...1))) * cos(2 * .pi * .random(in: 0...1)) }
    private var sigma: Double { [0.030, 0.017, 0.010, 0.006][skill] }
    private var catchChance: Double { [0.15, 0.45, 0.75, 0.95][skill] }

    private func drained() {
        let far = trail.suffix(40).first { $0.y < 330 } ?? .zero
        drains[far.x < 78 ? "left" : far.x > 522 ? "right" : "middle", default: 0] += 1
    }
    private func release() { hold(false, false); hold(true, false); state = 0 }

    private func playStep(_ t: TimeInterval) {
        let dt = t - last
        last = t; now = t
        if gameStart == 0 { gameStart = t; ballStart = t }
        if game.isGameOver || t - gameStart > 3600 { return endGame() }
        if scene.ballWaiting {
            if state != 0 { release() }
            if launchAt == 0 { launchAt = t + 0.6; if ballStart < t - 1, trail.count > 5 { ballTimes.append(t - ballStart) } ; ballStart = t }
            if t >= launchAt { launchAt = 0; ballStart = t; trail = []; scene.robotLaunch(.random(in: 0.45...1)) }
            return
        }
        launchAt = 0
        if t - sampleAt > 0.05, let b = scene.balls.min(by: { $0.position.y < $1.position.y }) { sampleAt = t; trail.append(b.position); if trail.count > 200 { trail.removeFirst(100) } }
        // the lowest ball that matters: near the flippers, else on the pond
        let low = scene.balls.filter { $0.isOnFloor && $0.position.y < 420 && $0.position.x < 560 }.min { $0.position.y < $1.position.y }
        let up = scene.balls.filter { $0.isOnDeck }.min { $0.position.y < $1.position.y }
        if up != nil { pondTime += dt }
        guard let b = low ?? up, let v = b.physicsBody?.velocity else { if state != 0 { release() }; return }
        if state != 0, b.isOnDeck != onDeck { release() }
        onDeck = b.isOnDeck
        let p = b.position, q = pivots(onDeck), mid = (q.0.x + q.1.x) / 2, right = p.x > mid, a = out(p, right, onDeck)
        let speed = hypot(v.dx, v.dy), level = p.y - q.0.y
        if level > 200 { if state == 3 ? t - flipAt > 0.25 : state != 0 { release() }; decided = nil; return }
        switch state {
        case 0:
            guard level < 100, v.dy < 60, a > -40 else { return }
            if decided != ObjectIdentifier(b) {
                decided = ObjectIdentifier(b)
                catches = Double.random(in: 0...1) < catchChance * (scene.balls.count > 1 ? 0.5 : 1) && speed < 1050
            }
            if catches, a > 0, a < 88 { useRight = right; hold(right, true); state = 1; stateAt = t; caughtAt = t; return }
            let arm = -tan(30 * CGFloat.pi / 180) * a
            if a > 4, a < 96, level - arm < 34 + max(0, -v.dy) * 0.02 { useRight = right; hold(right, true); state = 3; flipAt = t; target = nil }
        case 1:
            if right != useRight { hold(useRight, false); state = 0; return }
            if t - caughtAt > 9 { release(); caughtAt = t; return }
            if speed > 60 { stateAt = max(stateAt, t - 0.6) }
            if a < 36, speed < 25, t - stateAt > 0.9 {
                guard let pick = choose(useRight) else { hold(useRight, false); state = 2; aim = 50; aimError = 0; flipAt = t + 1.6; target = nil; return }
                target = pick.shot; tries[pick.shot, default: 0] += 1
                hold(useRight, false); state = 2
                aim = pick.x; aimError = CGFloat(Self.gauss() * sigma)
                flipAt = t + 1.6
            }
        case 2:
            if out(p, useRight, onDeck) + abs(v.dx) * aimError >= aim || t >= flipAt { hold(useRight, true); state = 3; flipAt = t }
        case 3: if t - flipAt > 0.3 { release() }
        default: break
        }
    }

    private func choose(_ right: Bool) -> (right: Bool, deck: Bool, shot: String, x: CGFloat)? {
        let mine = NatAims.table.filter { $0.right == right && $0.deck == onDeck }
        func worth(_ s: String) -> Int {
            if s == "reed" { return game.quarry?.isStunned == true ? 5 : game.isLit(.pond) ? 2 : 0 }
            if s == "heron" { return 1 }
            if s == "pondCreature" { return game.quarry.map { $0.creature.habitat == .pond && !$0.isStunned } == true ? 5 : 0 }
            guard let shot = NatShot(rawValue: s) else { return 0 }
            if shot == .station { return game.isStationLit ? 6 : 1 }
            if let q = game.quarry, !q.isStunned { if shot.habitat == q.creature.habitat { return 5 }; if q.creature.habitat == .sky, shot != .station { return 4 } }
            return game.isLit(shot) ? 2 + (game.bait[shot.habitat!] ?? 0) : game.isMultiball ? 2 : 0
        }
        let best = mine.map { worth($0.shot) }.max() ?? 0
        return mine.filter { worth($0.shot) == best }.randomElement()
    }

    private func endGame() {
        if !game.isGameOver { print("HANG " + scene.balls.map { "\(Int($0.position.x)),\(Int($0.position.y)) \($0.layer)" }.joined(separator: " | ")) }
        ballTimes.append(now - ballStart)
        let s = game.stats.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";")
        print("GAME skill \(skill) score \(game.score) time \(Int(now - gameStart)) recorded \(game.journal.recorded) pond \(Int(pondTime)) \(s)")
        if d.bool(forKey: "natLog") { print("NEWS " + news.joined(separator: " | ")) }
        played += 1
        if played >= games {
            for k in Set(tries.keys).union(any.keys).sorted() { print("AIM \(k) tried \(tries[k] ?? 0) made \(made[k] ?? 0) any \(any[k] ?? 0)") }
            print("DRAINS \(drains) BALLS \(ballTimes.map { Int($0) })")
            print("STUCK \(scene.stuckLog.count) \(scene.stuckLog.map { "\(Int($0.x)),\(Int($0.y))" })")
            print("DONE"); exit(0)
        }
        gameStart = 0; news = []; launchAt = 0; pondTime = 0; trail = []
        release()
        scene.newGame()
    }
}

/// Where along the flipper the ball is for each shot (points from the pivot), from the sweep.
enum NatAims {
    static let table: [(right: Bool, deck: Bool, shot: String, x: CGFloat)] = [
        (false, false, "station", 28), (false, false, "pond", 53.8), (false, false, "grove", 65), (true, false, "station", 28), (true, false, "cave", 52.5), (true, false, "sky", 65.8),
        (false, true, "heron", 70), (false, true, "pondCreature", 38), (true, true, "reed", 75.5), (true, true, "pondCreature", 38)
    ]
}
#endif
