import SpriteKit
import CoreGraphics
import Foundation
import QuartzCore

#if DEBUG
/// Shot Lab (debug builds): a robot player that measures how hard each shot is, using the table's
/// real physics. Table-agnostic — any table's scene adopts ShotLabHost and reports shot events by name.
///
/// Each trial copies how a player aims: hold the flipper up with the ball cradled, drop the flipper,
/// wait a set delay while the ball rolls down it, flip, and record the first thing the ball hits.
/// Sweeping the delay maps flip timing → shot. The window of delays that makes a shot, compared
/// with how precisely a human can time a flip, gives the chance of hitting it (analysed off-device).
@MainActor
protocol ShotLabHost: AnyObject {
    /// The flippers the robot aims from.
    var shotLabFlippers: [ShotLab.FlipperSpec] { get }
    /// A name for the results file ("Grey Invasion").
    var shotLabTableName: String { get }
    func shotLabSetFlipper(_ index: Int, pressed: Bool)
    func shotLabPlaceBall(at point: CGPoint)
    /// Round 15: a moving ball (the inlane and drop starts).
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector)
    /// Remove every ball and put the table back to a neutral state (targets up, no saves lit, scoops empty).
    func shotLabResetTable()
    /// The ball in play, if any.
    var shotLabBall: (position: CGPoint, velocity: CGVector)? { get }
    /// Optional probe lines (v4): where each flip's ball crosses them, to see near misses.
    var shotLabProbes: [ShotLab.Probe] { get }
    /// The shot events that end a trial (Pinball Lab: each table has its own shots).
    var shotLabMajorEvents: Set<String> { get }
    /// T7 (CHOMP! M2 v15): the cradle sweep's flip delays, for a table whose ball rolls slower (its own gravity).
    /// Default: ShotLab.minDelay…maxDelay, as before.
    var shotLabCradleDelays: ClosedRange<Double> { get }
    /// T10 M3 v2 (the kit's angled feeds, 2026-11-24): the inlane / hold sweep, when a host's feed is slower than the
    /// default's. nil = the start's own range (every other table).
    var shotLabInlaneDelays: ClosedRange<Double>? { get }
    /// Optional number recorded at each flip (Table 03: where Cthulhu is in his sway, 0–1), or nil.
    var shotLabContext: Double? { get }
    /// Scatter stuck-ball probe: return false to skip out-of-play drop spots (plunger lane, closed solid plastics).
    func shotLabValidScatterDrop(_ point: CGPoint) -> Bool
}

extension ShotLabHost {
    var shotLabProbes: [ShotLab.Probe] { [] }
    var shotLabMajorEvents: Set<String> { ShotLab.majorEvents }
    var shotLabCradleDelays: ClosedRange<Double> { ShotLab.minDelay...ShotLab.maxDelay }
    var shotLabInlaneDelays: ClosedRange<Double>? { nil }
    var shotLabContext: Double? { nil }
    func shotLabValidScatterDrop(_ point: CGPoint) -> Bool { true }
}

@MainActor
final class ShotLab {
    struct FlipperSpec {
        let name: String
        /// The flipper's pivot (for the ball's distance along the flipper at the flip).
        let pivot: CGPoint
        /// Where to drop the ball with the flipper held up, so it settles in the cradle.
        let cradle: CGPoint
        /// Round 15: the moving starts (nil for a flipper with no inlane: the upper and loft flippers).
        var starts: Starts? = nil
    }

    /// Round 15: a ball released at a point with a velocity, the flipper at rest, the delay counted from the release.
    struct Start {
        let point: CGPoint
        let velocity: CGVector
    }

    struct Starts {
        /// A wire return's drop: released at the top of the inlane rolling down at 300 pt/s.
        let inlane: Start
        /// A sling's exit: arriving on the resting flipper from across the table at ~460 pt/s.
        let drop: Start
    }

    /// The lower flippers' starts from a table's lower layout: `inlaneX` is the inlane's centre on that flipper's
    /// side (laneGuideX + 17 on the 600-wide tables, mirrored for the right), `inlaneTopY` where the wire returns
    /// drop (laneGuideTop + 10). `pointsLeft` is true for the right flipper.
    static func lowerStarts(pivot: CGPoint, pointsLeft: Bool, inlaneX: CGFloat, inlaneTopY: CGFloat) -> Starts {
        let s: CGFloat = pointsLeft ? -1 : 1           // the flipper's direction from its pivot
        return Starts(inlane: Start(point: CGPoint(x: inlaneX, y: inlaneTopY), velocity: CGVector(dx: 0, dy: -300)),
                      drop: Start(point: CGPoint(x: pivot.x + s * 60, y: pivot.y + 160),
                                  velocity: CGVector(dx: -s * 300, dy: -350)))
    }

    /// Round 15: how a trial starts. `cradle` is the original sweep.
    enum StartKind: String, CaseIterable {
        case cradle, inlane, drop
        /// Round 15c: the inlane release, but the flipper is raised AND HELD at the delay (a catch attempt, not a
        /// flip). Outcomes: cradled / launched / drain / none, or a shot event.
        case hold
        /// The hold test with a hot feed: released at 1000 pt/s, like a fast ramp/wire return.
        case holdfast
        /// The stuck-ball finder: balls dropped at random points all over the table with random velocities, the
        /// flippers at rest. A ball that sits still 4 s gets one flip of every flipper; still there 2 s later = stuck.
        /// Outcomes: drain, stuck, moving (still going at 20 s), gone (taken by a scoop or lock). `flipFreed` marks a
        /// ball that rested until the flip moved it. tools/shotlab_stuck.py groups and maps the spots.
        case scatter
        /// Dedicated post-pass sweep: cradle start on one lower flipper, flip late, raise the other lower flipper to
        /// catch it. Outcome is "pass" when settled in the receiving cradle.
        case pass
        /// The wall-leak test: fast balls fired at every wall. `-shotlab-shots <file>` lists them ("x,y,vx,vy" a line,
        /// planned from the table's own walls by tools/shotlab_leaks.py, which also reads the paths back).
        /// Outcomes: flying (still going after 0.75 s, fine), drain, gone (a hole, or put back by the table), stuck.
        case leak
        var delayRange: ClosedRange<Double> {
            switch self {
            case .scatter, .leak: return 0...0
            case .cradle: return ShotLab.minDelay...ShotLab.maxDelay
            case .inlane, .hold: return 0.30...0.90   // release at the inlane top → the ball reaches the flipper ~0.4–0.6 s later
            case .drop: return 0.10...0.50            // release 160 pt up → on the flipper after ~0.25 s
            case .holdfast: return 0.02...0.50        // a 1000 pt/s release reaches the flipper in ~0.2 s
            case .pass: return 0.40...0.75
            }
        }
        /// Raise and hold at the delay (a catch attempt) rather than flip.
        var isHold: Bool { self == .hold || self == .holdfast }
        /// The inlane release serves both the flip (`inlane`) and the raise-and-hold (`hold`).
        var usesInlaneRelease: Bool { self == .inlane || self == .hold || self == .holdfast }
    }

    /// A horizontal line across the table at height `y`. The first time a flip's ball crosses it going
    /// up, the lab records the x (and the ball's heading) — e.g. just below a scoop, to see by how much
    /// shots miss it.
    struct Probe {
        let name: String
        let y: CGFloat
    }

    struct Crossing: Codable {
        let x: Double
        let degrees: Double             // heading when it crossed (90 = straight up)
        let speed: Double
    }

    struct Trial: Codable {
        var flipper: String
        let plannedDelay: Double        // seconds from dropping the flipper to flipping
        var physicsStepMs: Double = 0   // table time per physics step (8.3 = a 120 Hz phone, 16.7 = 60 Hz)
        var actualDelay: Double = 0     // what the frame timing allowed
        var flipAlong: Double = 0       // ball's distance from the pivot when flipped (pt)
        var outcome: String = ""        // first shot event, "drain", "none" or "invalid"
        var events: [String] = []       // everything hit, in order (bumpers and slings included)
        var seconds: Double = 0         // flip → outcome
        var note: String = ""           // why a trial was invalid
        var crossings: [String: Crossing] = [:]   // probe name → where the ball crossed it
        var context: Double?             // the host's shotLabContext at the flip (Table 03: Cthulhu's sway phase)
        var start: String = "cradle"     // round 15: cradle | inlane | drop
        var flipPoint: [Double]?         // round 17: the ball at the flip [x, y]
        var launch: [Double]?            // round 17: first 60 pt off the flipper [x, y, degrees, speed]
        var drop: [Double]?              // scatter: where the ball was dropped [x, y, vx, vy]
        var rest: [Double]?              // scatter: where it sat still [x, y] (stuck, or the first rest a flip freed)
        var flipFreed: Bool?             // scatter: it sat still until the flip test moved it
        var trace: String?               // leak: the ball after every step, "x,y,1;…" (1 = floor walls stop it, 0 = up on a ramp)
    }

    struct Results: Codable {
        let table: String
        let date: String
        let fps: Double
        let delayStep: Double
        let passes: [Double]            // physics speeds run (0.5 at 60 fps = 120 Hz steps, 1.0 = 60 Hz)
        let majorEvents: [String]
        let trials: [Trial]
        var start: String = "cradle"     // round 15: every trial in a file shares one start
        var overrides: [String: Double]? = LabOverrides.recorded   // round 18: what-if overrides this run used
        var seed: UInt64? = nil
        var build: String? = UserDefaults.standard.string(forKey: "playlab-build")   // the commit that measured (tools/lab_build_id.sh)
        var layout: LabLayout? = nil      // 2026-12-24: the table as it was measured
    }

    // MARK: Settings
    /// Grey Invasion's events that end a trial: the shots a player aims for. Anything else (bumpers, slings)
    /// is noted only. Other tables supply their own through ShotLabHost.shotLabMajorEvents.
    static let majorEvents: Set<String> = ["rightRamp", "leftRamp", "orbit", "hangar", "abduction", "fighter", "lane"]
    /// Delays swept (v3). v1 (60 fps, 16.7 ms physics steps): shots came from 380–520 ms. v2 (¼ speed,
    /// ~4 ms steps): a wide early Hangar band appeared at 304–367 ms that v1 didn't have — the outcome
    /// depends on the physics step size. So v3 sweeps 200–580 ms…
    static let minDelay = 0.20
    static let maxDelay = 0.58
    static let delayStep = 0.004
    /// …once per pass, each at a physics speed. From the drop to the outcome the scene runs
    /// physicsWorld.speed, the flipper steps and the lab clock at this fraction of real time. In the
    /// 60 fps Simulator, 0.5 gives 8.3 ms steps (a 120 Hz iPhone, like Aaron's) and 1.0 gives 16.7 ms
    /// steps (a 60 Hz iPhone).
    /// 2026-11-21: 120 Hz only by default — since 2026-11-03 every device steps physics at 1/120 s or finer (two steps a
    /// frame on a 60 Hz screen), so the 60 Hz pass only models old devices. `-shotlab-hz 60|both` brings it back.
    nonisolated static let passes: [Double] = {
        // Lab fast-forward (-lab-fast N): the host steps at exactly 1/120 s, so the one pass runs at full speed.
        if LabFast.isOn { return [1.0] }
        switch UserDefaults.standard.string(forKey: "shotlab-hz") {
        case "60": return [1.0]
        case "both": return [0.5, 1.0]
        default: return [0.5]
        }
    }()
    static let raiseTime: TimeInterval = 0.3     // hold the flipper up this long before dropping the ball
    static let settleTime: TimeInterval = 1.2    // cradle the ball this long first
    static let flipHold: TimeInterval = 0.35     // hold the flip this long
    static let timeout: TimeInterval = 4.0       // after the flip
    static let drainY: CGFloat = -27
    /// A ball that went above `leftFlippersY` and comes back below `returnY` moving down missed everything.
    static let leftFlippersY: CGFloat = 420
    static let returnY: CGFloat = 300

    private enum Stage {
        case start
        case raising(until: TimeInterval)
        case settling(until: TimeInterval)
        case dropped(at: TimeInterval)
        case flipped(at: TimeInterval)
        case scattered(at: TimeInterval)
        case fired(at: TimeInterval)
    }

    /// Leak: how many steps each ball's path is written down for, and the speed under which it is then watched for a rest.
    static let leakSteps = 90
    static let leakSlow: CGFloat = 60

    /// Scatter: drops per pass (`-shotlab-drops N`, default 150), and its timings (table time).
    nonisolated static let launchDrops: Int = {
        guard let s = UserDefaults.standard.string(forKey: "shotlab-drops"), let n = Int(s) else { return 150 }
        return min(2000, max(1, n))
    }()
    static let scatterRest: TimeInterval = 4.0        // still (within 5 pt) this long → the flip test
    static let scatterFlipWatch: TimeInterval = 2.0   // after the flip test: still within 6 pt → stuck
    static let scatterTimeout: TimeInterval = 20.0    // still moving → "moving"

    /// Round 4b (Play Lab): launched with `-shotlab <table>` (lowercase letters: "lamplight"), the table's view starts
    /// the Shot Lab at once and the app quits when the results are saved. `-shotlab-scenario <name>` picks the
    /// host's set-up ("booksdown" on The Lamplight); `-shotlab-flippers left,right` sweeps only those flippers.
    nonisolated static let launchTable: String? = {
        guard let t = UserDefaults.standard.string(forKey: "shotlab") else { return nil }
        let slug = String(t.lowercased().filter { $0.isLetter })
        return slug.isEmpty ? nil : slug
    }()
    nonisolated static let launchScenario: String? = {
        UserDefaults.standard.string(forKey: "shotlab-scenario").map { String($0.lowercased().filter { $0.isLetter }) }
    }()
    /// Round 15: `-shotlab-start inlane|drop` (default: cradle).
    nonisolated static let launchStart: String? = {
        UserDefaults.standard.string(forKey: "shotlab-start").map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
    }()
    nonisolated static let launchFlippers: [String]? = {
        guard let s = UserDefaults.standard.string(forKey: "shotlab-flippers") else { return nil }
        let names = s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return names.isEmpty ? nil : names
    }()

    /// Launched with `-shotlab`: quit once the results are saved, so a script running the Simulator can move on.
    static func quitIfLaunchedForLab() {
        guard launchTable != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
    }

    private unowned let host: ShotLabHost
    private let layout: LabLayout?
    private let flippers: [FlipperSpec]
    private let majorEvents: Set<String>
    private var plan: [(flipper: Int, delay: Double, speed: Double)] = []
    private var index = 0
    private var stage: Stage = .start
    private var current: Trial?
    private var leftFlippers = false
    private var lastBall: CGPoint?
    private var holdSettledSince: TimeInterval?       // round 15c: the held ball has been still at the cradle since
    private var passSettledSince: TimeInterval?       // post-pass: the ball has been still in the receiving cradle since
    private let probes: [Probe]
    let startKind: StartKind
    let seed: UInt64
    private var rng: LabRNG
    private(set) var trials: [Trial] = []
    private var frames = 0
    private var startedAt: CFTimeInterval?          // real time (the lab clock runs slow at times)
    private var scatterDrops: [(point: CGPoint, velocity: CGVector)] = []   // scatter: one per plan entry
    private var leakBall: SKNode?                    // leak: the ball that was fired
    private var leakTrace: [String] = []
    private var leakSlowAt: CGPoint?
    private var restSince: TimeInterval?
    private var restPoint: CGPoint = .zero
    private var flipTestAt: TimeInterval?
    private var flipTestReleased = false
    private var consecutiveLateDrains = 0
    private var lastSweepKey: (flipper: Int, speed: Double)?

    /// `only`: flipper names to sweep (nil = all; the launch argument `-shotlab-flippers` when there is one).
    init(host: ShotLabHost, only: [String]? = ShotLab.launchFlippers,
         start: StartKind = ShotLab.launchStart.flatMap { StartKind(rawValue: $0) } ?? .cradle,
         seed: UInt64? = nil) {
        self.host = host
        layout = LabLayout.measure(host)
        if LabLayout.isWanted { LabLayout.printAndQuit(layout) }
        if LabLayout.wallsWanted { LabLayout.saveWallsAndQuit(host, layout: layout) }
        let s = seed ?? LabRNG.launchSeed ?? UInt64.random(in: 1...UInt64.max)
        self.seed = s
        var rng = LabRNG(seed: s)
        let specs = host.shotLabFlippers
        flippers = specs
        probes = host.shotLabProbes
        majorEvents = host.shotLabMajorEvents
        startKind = start
        if start == .leak {
            let file = UserDefaults.standard.string(forKey: "shotlab-shots") ?? ""
            for line in ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n") {
                let p = line.split(separator: ",").compactMap { Double($0) }
                guard p.count == 4 else { continue }
                plan.append((0, 0, Self.passes[0]))
                scatterDrops.append((CGPoint(x: p[0], y: p[1]), CGVector(dx: p[2], dy: p[3])))
            }
            self.rng = rng
            return
        }
        if start == .scatter {
            // Random drops over the whole 600 × 1300 world (every table's), any direction, 0–600 pt/s. A point inside a
            // wall or outside the table just drains or rests out of reach; the tool checks rests against the Play Lab's
            // replays to tell real traps from those.
            // 2026-12-23, `-shotlab-paths "x,y,vx,vy[,spread];…"` (PATHS=… tools/shotlab_run.sh): drops along these paths instead, each
            // a little off (± 5 pt, ± 3°, ± 10 % speed; times `spread`) — to fire at a spot where a game's ball got stuck.
            let paths = (UserDefaults.standard.string(forKey: "shotlab-paths") ?? "").split(separator: ";")
                .map { $0.split(separator: ",").compactMap { Double($0) } }.filter { $0.count >= 4 }
            for speed in Self.passes {
                for i in 0..<Self.launchDrops {
                    plan.append((0, 0, speed))
                    if !paths.isEmpty {
                        let p = paths[i % paths.count]
                        let w = p.count > 4 ? p[4] : 1
                        let turn = Double.random(in: -0.052...0.052, using: &rng) * w, k = 1 + Double.random(in: -0.1...0.1, using: &rng) * w
                        scatterDrops.append((CGPoint(x: p[0] + Double.random(in: -5...5, using: &rng) * w,
                                                     y: p[1] + Double.random(in: -5...5, using: &rng) * w),
                                             CGVector(dx: (p[2] * cos(turn) - p[3] * sin(turn)) * k,
                                                      dy: (p[2] * sin(turn) + p[3] * cos(turn)) * k)))
                        continue
                    }
                    let a = CGFloat.random(in: 0..<(2 * .pi), using: &rng), v = CGFloat.random(in: 0...600, using: &rng)
                    var pt = CGPoint(x: CGFloat.random(in: 15...585, using: &rng), y: CGFloat.random(in: 60...1285, using: &rng))
                    for _ in 0..<200 {
                        if host.shotLabValidScatterDrop(pt) { break }
                        pt = CGPoint(x: CGFloat.random(in: 15...585, using: &rng), y: CGFloat.random(in: 60...1285, using: &rng))
                    }
                    scatterDrops.append((pt, CGVector(dx: cos(a) * v, dy: sin(a) * v)))
                }
            }
            self.rng = rng
            return
        }
        let range = start == .cradle ? host.shotLabCradleDelays
            : start == .pass ? 0.40...max(0.75, host.shotLabCradleDelays.upperBound)
            : (start == .inlane || start == .hold) ? (host.shotLabInlaneDelays ?? start.delayRange) : start.delayRange
        let steps = Int(((range.upperBound - range.lowerBound) / Self.delayStep).rounded())
        var chosen = specs.indices.filter { i in only.map { $0.contains(specs[i].name.lowercased()) } ?? true }
        if chosen.isEmpty { chosen = Array(specs.indices) }
        // Round 15: the moving starts only exist for flippers with an inlane (the lower pair).
        if start != .cradle { chosen = chosen.filter { specs[$0].starts != nil } }
        for speed in Self.passes {
            for f in chosen {
                for i in 0...steps {
                    // A little jitter (± half a step) so frame timing samples every phase.
                    let jitter = Double.random(in: -0.5...0.5, using: &rng) * Self.delayStep
                    plan.append((f, range.lowerBound + Double(i) * Self.delayStep + jitter, speed))
                }
            }
        }
        self.rng = rng
    }

    /// The physics speed the scene should run this frame: the pass's speed from the flipper drop to
    /// the outcome, full speed while setting up.
    var physicsSpeed: Double {
        guard index < plan.count else { return 1 }
        switch stage {
        case .dropped, .flipped, .scattered, .fired: return plan[index].speed
        default: return 1
        }
    }

    var progressText: String {
        let pass = index < plan.count ? (plan[index].speed == 1 && !LabFast.isOn ? " · 60 Hz PASS" : " · 120 Hz PASS") : ""
        let kind = startKind == .cradle ? "" : " · \(startKind.rawValue.uppercased())"
        return "SHOT LAB \(min(index + 1, plan.count))/\(plan.count)\(pass)\(kind)"
    }

    /// A shot event from the scene (rightRamp, hangar, fighter, bumper…).
    func event(_ name: String, at now: TimeInterval) {
        if case .fired = stage { current?.events.append(name); return }
        if case .scattered = stage {                     // scatter: what the ball hit last (the newest 12)
            current?.events.append(name)
            if let n = current?.events.count, n > 12 { current?.events.removeFirst(n - 12) }
            return
        }
        guard case .flipped(let at) = stage, var trial = current else { return }
        trial.events.append(name)
        if trial.outcome.isEmpty, majorEvents.contains(name) {
            trial.outcome = name
            trial.seconds = now - at
        }
        current = trial
    }

    /// Runs the robot. Returns false when every trial is done.
    func update(now: TimeInterval) -> Bool {
        frames += 1
        if startedAt == nil { startedAt = CACurrentMediaTime() }
        guard index < plan.count else { return false }
        let step = plan[index]
        if lastSweepKey?.flipper != step.flipper || lastSweepKey?.speed != step.speed {
            consecutiveLateDrains = 0
            lastSweepKey = (step.flipper, step.speed)
        }
        let spec = flippers[step.flipper]

        switch stage {
        case .start:
            host.shotLabResetTable()
            current = Trial(flipper: spec.name, plannedDelay: step.delay)
            current?.start = startKind.rawValue
            leftFlippers = false
            passSettledSince = nil
            if startKind == .leak {
                let d = scatterDrops[index]
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                host.shotLabPlaceBall(at: d.point, velocity: d.velocity)
                current?.flipper = "leak"
                current?.drop = [d.point.x, d.point.y, d.velocity.dx, d.velocity.dy].map(Double.init)
                leakBall = Self.ball(at: d.point, in: host as? SKScene)
                leakTrace.removeAll(keepingCapacity: true)
                leakSlowAt = nil
                restSince = nil
                flipTestAt = nil
                flipTestReleased = false
                stage = .fired(at: now)
                noteStep(step.speed)
                break
            }
            if startKind == .scatter, index < scatterDrops.count {
                let d = scatterDrops[index]
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                host.shotLabPlaceBall(at: d.point, velocity: d.velocity)
                current?.flipper = "scatter"
                current?.drop = [Double(d.point.x).rounded(), Double(d.point.y).rounded(),
                                 Double(d.velocity.dx).rounded(), Double(d.velocity.dy).rounded()]
                restSince = nil
                flipTestAt = nil
                flipTestReleased = false
                stage = .scattered(at: now)
                noteStep(step.speed)
                break
            }
            if startKind != .cradle, startKind != .pass, let starts = spec.starts {
                // Round 15: a moving start — flippers at rest, the ball released now, the delay counted from here.
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                let s = startKind.usesInlaneRelease ? starts.inlane : starts.drop
                let v = startKind == .holdfast
                    ? CGVector(dx: s.velocity.dx * 1000 / 300, dy: s.velocity.dy * 1000 / 300) : s.velocity
                host.shotLabPlaceBall(at: s.point, velocity: v)
                holdSettledSince = nil
                stage = .dropped(at: now)
                noteStep(step.speed)
                break
            }
            for f in flippers.indices { host.shotLabSetFlipper(f, pressed: f == step.flipper) }
            stage = .raising(until: now + Self.raiseTime)     // v2: let the flipper get all the way up first

        case .raising(let until):
            guard now >= until else { break }
            host.shotLabPlaceBall(at: spec.cradle)
            stage = .settling(until: now + Self.settleTime)

        case .settling(let until):
            guard now >= until else { break }
            guard let ball = host.shotLabBall else {
                current?.note = "no ball"
                finishTrial("invalid", now: now)
                break
            }
            let speed = hypot(ball.velocity.dx, ball.velocity.dy)
            let away = hypot(ball.position.x - spec.cradle.x, ball.position.y - spec.cradle.y)
            guard speed < 40, away < 60 else {
                current?.note = String(format: "not settled: speed %.0f, %.0f pt from the cradle at (%.0f, %.0f)",
                                       speed, away, ball.position.x, ball.position.y)
                finishTrial("invalid", now: now)
                break
            }
            host.shotLabSetFlipper(step.flipper, pressed: false)      // drop the flipper: the ball rolls
            stage = .dropped(at: now)
            noteStep(step.speed)

        case .dropped(let at):
            guard now - at >= step.delay else { break }
            host.shotLabSetFlipper(step.flipper, pressed: true)       // flip
            if var trial = current {
                trial.actualDelay = now - at
                trial.context = host.shotLabContext
                if let ball = host.shotLabBall {
                    trial.flipAlong = Double(hypot(ball.position.x - spec.pivot.x, ball.position.y - spec.pivot.y))
                    trial.flipPoint = [(Double(ball.position.x) * 10).rounded() / 10, (Double(ball.position.y) * 10).rounded() / 10]
                }
                current = trial
            }
            stage = .flipped(at: now)
            lastBall = host.shotLabBall?.position

        case .flipped(let at):
            recordCrossings()
            recordLaunch()
            if !startKind.isHold, now - at >= Self.flipHold { host.shotLabSetFlipper(step.flipper, pressed: false) }
            if let outcome = current?.outcome, !outcome.isEmpty {
                finishTrial(outcome, now: now)
                break
            }
            guard let ball = host.shotLabBall else {                   // e.g. locked away by a scoop
                finishTrial("none", now: now)
                break
            }
            if startKind.isHold {
                // Round 15c: the flipper stays up. Cradled = still at the cradle point for 0.5 s; launched = the
                // ball climbed above the flippers (the crook-press pinch); else drain / none as for a flip.
                let still = hypot(ball.velocity.dx, ball.velocity.dy) < 40
                    && hypot(ball.position.x - spec.cradle.x, ball.position.y - spec.cradle.y) < 26
                if still { holdSettledSince = holdSettledSince ?? now } else { holdSettledSince = nil }
                if let s = holdSettledSince, now - s >= 0.5 {
                    finishTrial("cradled", now: now, seconds: now - at)
                } else if ball.position.y > Self.leftFlippersY {
                    finishTrial("launched", now: now, seconds: now - at)
                } else if now - at > Self.timeout {
                    finishTrial("none", now: now, seconds: now - at)
                } else if ball.position.y < Self.drainY {
                    finishTrial("drain", now: now, seconds: now - at)
                }
                break
            }
            if startKind == .pass, now - at >= 0.15,
               let other = flippers.indices.first(where: { $0 != step.flipper && flippers[$0].starts != nil }) {
                host.shotLabSetFlipper(other, pressed: true)
                let otherSpec = flippers[other]
                let still = hypot(ball.velocity.dx, ball.velocity.dy) < 70
                    && hypot(ball.position.x - otherSpec.cradle.x, ball.position.y - otherSpec.cradle.y) < 28
                if still { passSettledSince = passSettledSince ?? now } else { passSettledSince = nil }
                if let s = passSettledSince, now - s >= 0.25 {
                    finishTrial("pass", now: now, seconds: now - at)
                    break
                }
            }
            // T5 M5 v2: the timeout is checked first. It used to come last in this chain, after "still above
            // leftFlippersY", so a ball that never came back down (Table 05's loft flipper, up at y 985) never
            // timed out and the lab stalled on its first loft trial.
            if now - at > Self.timeout {
                finishTrial("none", now: now, seconds: now - at)
            } else if ball.position.y < Self.drainY {
                finishTrial("drain", now: now, seconds: now - at)
            } else if startKind != .pass, ball.position.y > Self.leftFlippersY {
                leftFlippers = true
            } else if startKind != .pass, leftFlippers, ball.position.y < Self.returnY, ball.velocity.dy < 0 {
                finishTrial("none", now: now, seconds: now - at)       // came back without hitting a shot
            }

        case .scattered(let at):
            updateScatter(at: at, now: now)

        case .fired(let at):
            updateLeak(at: at, now: now)
        }
        return index < plan.count
    }

    /// The loose ball just put down at `point`, for the physics layer it is on (the host only tells where it is).
    private static func ball(at point: CGPoint, in scene: SKScene?) -> SKNode? {
        scene?.children.last { node in
            guard let body = node.physicsBody, body.isDynamic, !body.pinned else { return false }
            return hypot(node.position.x - point.x, node.position.y - point.y) < 0.5
        }
    }

    /// Whether a table's hole is holding this ball (every table's ball has `heldIn`, each with its own scoop class).
    private static func isHeld(_ ball: SKNode?) -> Bool {
        guard let ball, let hole = Mirror(reflecting: ball).descendant("heldIn") else { return false }
        return Mirror(reflecting: hole).children.first != nil
    }

    /// Leak: write the ball's path down for 0.75 s. One that is slow by then is watched as the stuck-ball finder does.
    private func updateLeak(at: TimeInterval, now: TimeInterval) {
        guard let ball = host.shotLabBall else { finishLeak("gone", now: now, at: at); return }
        let p = ball.position
        if leakTrace.count < Self.leakSteps {
            let onFloor = (leakBall?.physicsBody?.collisionBitMask ?? 2) & 2 != 0
            leakTrace.append(String(format: "%.1f,%.1f,%d", Double(p.x), Double(p.y), onFloor ? 1 : 0))
            if p.y < Self.drainY { finishLeak("drain", now: now, at: at) }
            return
        }
        if let slow = leakSlowAt {
            if hypot(p.x - slow.x, p.y - slow.y) > 40 { finishLeak("flying", now: now, at: at) } else { updateScatter(at: at, now: now) }
        } else if Self.isHeld(leakBall) {
            finishLeak("held", now: now, at: at)               // in a hole, which lets it go in its own time
        } else if hypot(ball.velocity.dx, ball.velocity.dy) < Self.leakSlow {
            current?.trace = leakTrace.joined(separator: ";")
            leakSlowAt = p
        } else {
            finishLeak("flying", now: now, at: at)
        }
    }

    private func finishLeak(_ outcome: String, now: TimeInterval, at: TimeInterval) {
        current?.trace = leakTrace.joined(separator: ";")
        leakBall = nil
        finishTrial(outcome, now: now, seconds: now - at)
    }

    /// Scatter: drain / gone / moving, or a rest → one flip of every flipper → stuck if it still hasn't moved.
    private func updateScatter(at: TimeInterval, now: TimeInterval) {
        guard let ball = host.shotLabBall else { finishTrial("gone", now: now, seconds: now - at); return }
        let p = ball.position
        let here = [(Double(p.x) * 10).rounded() / 10, (Double(p.y) * 10).rounded() / 10]
        if p.y < Self.drainY { finishTrial("drain", now: now, seconds: now - at); return }
        if now - at > Self.scatterTimeout {
            current?.rest = here
            finishTrial("moving", now: now, seconds: now - at)
            return
        }
        if let t = flipTestAt {
            if !flipTestReleased, now - t >= Self.flipHold {
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                flipTestReleased = true
            }
            guard now - t >= Self.scatterFlipWatch else { return }
            flipTestAt = nil
            if hypot(p.x - restPoint.x, p.y - restPoint.y) < 6 {
                current?.rest = here
                current?.flipFreed = false
                finishTrial("stuck", now: now, seconds: now - at)
            } else {
                current?.flipFreed = true                      // the flip moved it; keep watching
                restSince = nil
            }
            return
        }
        if let since = restSince, hypot(p.x - restPoint.x, p.y - restPoint.y) < 5 {
            guard now - since >= Self.scatterRest else { return }
            if current?.flipFreed == true {                     // freed once, still again: stuck here
                current?.rest = here
                finishTrial("stuck", now: now, seconds: now - at)
                return
            }
            if current?.rest == nil { current?.rest = here }
            flipTestAt = now
            flipTestReleased = false
            for f in flippers.indices { host.shotLabSetFlipper(f, pressed: true) }
        } else {
            restSince = now
            restPoint = p
        }
    }

    /// Table time per physics step on this pass: a real frame × the pass speed.
    private func noteStep(_ speed: Double) {
        if LabFast.isOn { current?.physicsStepMs = 8.3; return }      // fixed 1/120 s steps
        let frame = startedAt.map { frames > 1 ? (CACurrentMediaTime() - $0) / Double(frames) : 1.0 / 60 } ?? 1.0 / 60
        current?.physicsStepMs = (frame * speed * 10_000).rounded() / 10
    }

    /// Round 17: the ball's first straight line off the flipper, for the window map: where it is (and its heading and
    /// speed) the first frame it's 60 pt from where it was at the flip.
    private func recordLaunch() {
        guard var trial = current, trial.launch == nil, let from = trial.flipPoint, from.count == 2,
              let ball = host.shotLabBall else { return }
        let x = Double(ball.position.x), y = Double(ball.position.y)
        guard hypot(x - from[0], y - from[1]) >= 60 else { return }
        let v = ball.velocity
        trial.launch = [(x * 10).rounded() / 10, (y * 10).rounded() / 10,
                        (Double(atan2(v.dy, v.dx)) * 180 / .pi * 10).rounded() / 10, Double(hypot(v.dx, v.dy)).rounded()]
        current = trial
    }

    /// Probe lines: the first upward crossing of each, interpolated between this frame and the last.
    private func recordCrossings() {
        guard let ball = host.shotLabBall else { lastBall = nil; return }
        defer { lastBall = ball.position }
        guard let p0 = lastBall, var trial = current, !probes.isEmpty else { return }
        let p1 = ball.position
        for probe in probes where trial.crossings[probe.name] == nil {
            guard p0.y < probe.y, p1.y >= probe.y, p1.y > p0.y else { continue }
            let t = (probe.y - p0.y) / (p1.y - p0.y)
            let x = p0.x + t * (p1.x - p0.x)
            let v = ball.velocity
            trial.crossings[probe.name] = Crossing(
                x: (Double(x) * 10).rounded() / 10,
                degrees: (Double(atan2(v.dy, v.dx)) * 180 / .pi * 10).rounded() / 10,
                speed: Double(hypot(v.dx, v.dy)).rounded())
        }
        current = trial
    }

    private func finishTrial(_ outcome: String, now: TimeInterval, seconds: Double? = nil) {
        var lateDrain = false
        if var trial = current {
            trial.outcome = outcome
            if let seconds { trial.seconds = seconds }
            lateDrain = (startKind == .cradle || startKind == .pass)
                && trial.plannedDelay >= 0.55 && outcome == "drain"
                && trial.crossings.isEmpty && trial.events.isEmpty
            trials.append(trial)
        }
        current = nil
        for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
        let finishedStep = index < plan.count ? plan[index] : nil
        index += 1
        if lateDrain {
            consecutiveLateDrains += 1
            if consecutiveLateDrains >= 10, let prev = finishedStep {
                while index < plan.count && plan[index].flipper == prev.flipper && plan[index].speed == prev.speed {
                    index += 1
                }
                consecutiveLateDrains = 0
            }
        } else {
            consecutiveLateDrains = 0
        }
        stage = .start
    }

    /// Writes the results. On the Simulator they go straight to ~/Documents/GreyInvasionPinball/ShotLab on
    /// the Mac (SIMULATOR_HOST_HOME); on a phone, to the app's Documents. Returns where, or an error.
    func save(now: TimeInterval) -> String {
        let real = CACurrentMediaTime()
        let fps = startedAt.map { real > $0 ? Double(frames) / (real - $0) : 0 } ?? 0
        let stamp = ISO8601DateFormatter().string(from: Date())
        let results = Results(table: host.shotLabTableName, date: stamp, fps: (fps * 10).rounded() / 10,
                              delayStep: Self.delayStep, passes: Self.passes,
                              majorEvents: majorEvents.sorted(), trials: trials, start: startKind.rawValue, seed: seed, layout: layout)
        let encoder = JSONEncoder()
        encoder.outputFormatting = startKind == .leak ? [.sortedKeys] : [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(results) else { return "couldn't encode results" }

        var folder: URL
        if let hostHome = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            folder = URL(fileURLWithPath: hostHome).appendingPathComponent("Documents/GreyInvasionPinball/ShotLab")
        } else {
            folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ShotLab")
        }
        // Pinball Lab: the table's name in the file name (e.g. shotlab-cthulhu-rising-…).
        let slug = host.shotLabTableName.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let kind = startKind == .cradle ? "" : startKind.rawValue + "-"     // round 15: shotlab-<table>-inlane-<stamp>
        let pid = ProcessInfo.processInfo.processIdentifier
        let name = "shotlab-" + String(slug) + "-" + kind + stamp.replacingOccurrences(of: ":", with: "-") + "-p\(pid).json"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url)
            print("SHOT LAB: saved \(trials.count) trials to \(url.path)")
            return name
        } catch {
            print("SHOT LAB: save failed: \(error)")
            return "save failed"
        }
    }
}
#endif
