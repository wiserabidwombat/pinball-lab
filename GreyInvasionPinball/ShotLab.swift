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

    // 2026-12-28: tables of any size. A table that says nothing is 600 x 1300 with the defaults it always had.
    /// The table's own area, for the drops all over it.
    var shotLabWorld: CGRect { get }
    /// The ball's radius, for tools/shotlab_leaks.py (nil: it takes 9, as before).
    var shotLabBallRadius: CGFloat? { get }
    /// Where a ball waits on the plunger (nil: the tools read it from the table's robot games).
    var shotLabPlungerRest: CGPoint? { get }
    /// Lines a ball is lost across: the drain, and a hole under a side pair of flippers. They close the table's outline for
    /// the wall-leak test. [] = the outer wall is one line that starts at the drain (every 600-wide table).
    var shotLabDrains: [ShotLab.Line] { get }
    /// Events that end a flip as a drain (a hole that takes a side pair's lost balls).
    var shotLabLossEvents: Set<String> { get }
    /// The ramps, loops and lifts the ride test fires balls into (`-shotlab-start rides`).
    var shotLabRides: [ShotLab.Ride] { get }
}

extension ShotLabHost {
    var shotLabProbes: [ShotLab.Probe] { [] }
    var shotLabMajorEvents: Set<String> { ShotLab.majorEvents }
    var shotLabCradleDelays: ClosedRange<Double> { ShotLab.minDelay...ShotLab.maxDelay }
    var shotLabInlaneDelays: ClosedRange<Double>? { nil }
    var shotLabContext: Double? { nil }
    func shotLabValidScatterDrop(_ point: CGPoint) -> Bool { true }
    var shotLabWorld: CGRect { CGRect(x: 0, y: 0, width: 600, height: 1300) }
    var shotLabBallRadius: CGFloat? { nil }
    var shotLabPlungerRest: CGPoint? { nil }
    var shotLabDrains: [ShotLab.Line] { [] }
    var shotLabLossEvents: Set<String> { [] }
    var shotLabRides: [ShotLab.Ride] { [] }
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
        /// Which pair it belongs to: a post-pass goes to the other flipper of the same pair.
        var pair = 0
        /// The heights that say what became of its ball (nil: ShotLab's own, for a pair at the foot of a 600 x 1300 table).
        var heights: Heights? = nil
        /// The resting flipper from its pivot to its tip, for the ride test's "which flipper gets the ball" (nil: close to the pivot).
        var lies: CGVector? = nil

        /// Whether a ball at `p` is on the resting flipper.
        func has(_ p: CGPoint) -> Bool {
            let x = p.x - pivot.x, y = p.y - pivot.y
            guard let l = lies else { return hypot(x, y) < hypot(cradle.x - pivot.x, cradle.y - pivot.y) * 1.6 }
            let long = max(hypot(l.dx, l.dy), 1), along = (x * l.dx + y * l.dy) / long, off = abs(x * l.dy - y * l.dx) / long
            return along > -10 && along < long + 6 && off < hypot(cradle.x - pivot.x, cradle.y - pivot.y) * 1.1
        }
    }

    struct Heights {
        /// A ball that went above `risen` and comes back below `back` moving down missed everything; below `lost` it's gone.
        let risen: CGFloat, back: CGFloat, lost: CGFloat
    }

    struct Line {
        let a: CGPoint, b: CGPoint
    }

    /// A ramp, loop or lift: the middle of its mouth, the way in, and half the mouth's width. The host reports what happens
    /// with `ride(_:_:speed:at:)`.
    struct Ride {
        let name: String
        let mouth: CGPoint
        let way: CGVector
        let halfWidth: CGFloat
        /// How far before the mouth the ball is let go (it must be open floor).
        var runUp: CGFloat = 60
    }

    enum RideStep: String { case enter, made, back, out }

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
        /// The ride test: balls rolled at each ramp, loop and lift at many speeds, angles and distances from the middle.
        /// Outcomes: made (over the top), back (rolled back out), missed (never went in), stuck, drain.
        /// tools/shotlab_rides.py reads them.
        case rides
        /// The sling test: balls thrown at the slingshots, each followed until it reaches a flipper, an outlane, the drain
        /// or goes back up. The shots file (tools/slinglab.py) also holds the table's end zones and flippers, and walls to
        /// take out for a what-if. Outcomes: the zone's name, flipper, timeout, gone.
        case sling
        var delayRange: ClosedRange<Double> {
            switch self {
            case .scatter, .leak, .rides, .sling: return 0...0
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
        var rests: [[Double]]?           // scatter with several balls: where each one that stuck sat
        var drops: [[Double]]?           // … and where each was dropped
        var touching: [String]?          // scatter: what a stuck ball lay against
        var stop: LabStop?               // scatter, leak: what held a stuck ball there
        var stops: [LabStop]?            // … each of several balls
        var flipFreed: Bool?             // scatter: it sat still until the flip test moved it
        var ride: RideRun?               // rides: what the ball did at the ramp; a sweep: the first ramp a flip got into
        var path: String?                // fine sweep: the ball from the flip to the shot, "x,y;…", every fourth step; scatter: a stuck ball's last 3 s
        var trace: String?               // leak: the ball after every step, "x,y,1;…" (1 = floor walls stop it, 0 = up on a ramp)
    }

    struct RideRun: Codable {
        var name: String
        var speed: Double = 0            // rides: how fast it was rolled at the mouth
        var angle: Double = 0            // rides: degrees off the way in
        var aside: Double = 0            // rides: from the middle of the mouth, as a share of half its width
        var enter: Double?               // its speed going in
        var made: Double?                // seconds from going in to the top
        var back: Double?                // seconds from going in until it rolled back out
        var out: Double?                 // seconds from going in until it came out at the far end
        var outAt: [Double]?             // where it came out, and its speed there [x, y, vx, vy]
        var to: String?                  // where the ball went next: a flipper's name, "drain", a loss event ("hole") or "stuck"
        var toAfter: Double?             // … that many seconds after it came out (or rolled back)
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
        var world: [Double]? = nil        // [x, y, w, h] of a table that isn't 600 x 1300
        var plunger: [Double]? = nil
        var cradles: [String: [Double]]? = nil      // cradle sweeps: flipper → [the held ball rests at x, y, set down at x, y, pt between, pt crept after settling]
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
        case riding(at: TimeInterval)
    }

    /// Rides: the speeds, angles and places at the mouth each ramp is tried at, and how long a ball is followed.
    /// `-shotlab-ride-speeds 200,300,…` replaces the speeds.
    nonisolated static let rideSpeeds: [CGFloat] = {
        let given = (UserDefaults.standard.string(forKey: "shotlab-ride-speeds") ?? "").split(separator: ",").compactMap { Double($0) }
        return given.isEmpty ? Array(stride(from: 200, through: 2600, by: 100)) : given.map { CGFloat($0) }
    }()
    static let rideAngles: [CGFloat] = [-20, -10, 0, 10, 20]
    static let rideAsides: [CGFloat] = [-0.4, 0, 0.4]
    static let rideTimeout: TimeInterval = 40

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
    /// The fine sweep, `-shotlab-fine N` (FINE=N tools/shotlab_run.sh, for tools/shotlab_cards.py): every step once or twice, then N
    /// more tries at the edges of every shot and all over the narrow ones, each from a start that varies a little.
    private let fine = max(0, UserDefaults.standard.integer(forKey: "shotlab-fine"))
    static let fineStep = 1.0 / 120
    private var fineRange: ClosedRange<Double> = 0...0
    private var refined = false, finePath: [String] = []
    private var speeds: [Int] = [], wayIn: (speeds: [Int], path: [String]) = ([], [])     // a dropped ball's, and as they were when it lay still
    private var varies: Bool { fine > 0 && (refined || index % 2 == 1) }
    /// Scatter, `-shotlab-balls 3` (BALLS=3 tools/shotlab_run.sh): that many balls dropped together.
    private let together = max(1, UserDefaults.standard.integer(forKey: "shotlab-balls"))
    private struct GroupBall { let node: SKNode; var at: CGPoint; var since: TimeInterval }
    private var group: [GroupBall] = []
    static let circleSize: CGFloat = 60, circleTime: TimeInterval = 6
    private var box = CGRect.zero, boxSince: TimeInterval = 0
    static let cradleSlack: CGFloat = 1.5        // pt a held ball may still creep after its time to settle
    private var cradleChecked: Set<Int> = []
    private var cradles: [String: [Double]] = [:]     // flipper → [rests at x, y, set down at x, y, pt between, pt crept after settling]
    private var cradleFrom: CGPoint?                  // where the ball was when its usual time to settle was over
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
    private var sling = SlingPlan()
    private var leakSlowAt: CGPoint?
    private var rides: [Ride] = []
    private var rideShots: [(ride: Int, speed: CGFloat, angle: CGFloat, aside: CGFloat)] = []
    private var rideEnteredAt: TimeInterval?, rideLeftAt: TimeInterval?
    private let world: CGRect
    private let lossEvents: Set<String>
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
        world = host.shotLabWorld
        lossEvents = host.shotLabLossEvents
        if start == .rides {
            rides = host.shotLabRides
            for speed in Self.passes {
                for (i, _) in rides.enumerated() {
                    for v in Self.rideSpeeds {
                        for angle in Self.rideAngles {
                            for aside in Self.rideAsides {
                                plan.append((0, 0, speed))
                                rideShots.append((i, v, angle, aside))
                            }
                        }
                    }
                }
            }
            self.rng = rng
            return
        }
        let file = UserDefaults.standard.string(forKey: "shotlab-shots") ?? ""
        if start == .leak || start == .sling || start == .scatter && !file.isEmpty {     // scatter: tools/shotlab_drops.py chose the spots
            for line in ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n") {
                if start == .sling, sling.read(line) { continue }
                let p = line.split(separator: ",").compactMap { Double($0) }
                guard p.count == 4 else { continue }
                plan.append((0, 0, Self.passes[0]))
                scatterDrops.append((CGPoint(x: p[0], y: p[1]), CGVector(dx: p[2], dy: p[3])))
            }
            if start == .scatter, together > 1 { plan = Array(plan.prefix(plan.count / together)) }      // that many lines a try
            self.rng = rng
            return
        }
        if start == .scatter {
            // Random drops over the whole world (150 on 600 × 1300, more on a bigger table), any direction, 0–600 pt/s. A point inside a
            // wall or outside the table just drains or rests out of reach; the tool checks rests against the Play Lab's
            // replays to tell real traps from those.
            // 2026-12-23, `-shotlab-paths "x,y,vx,vy[,spread];…"` (PATHS=… tools/shotlab_run.sh): drops along these paths instead, each
            // a little off (± 5 pt, ± 3°, ± 10 % speed; times `spread`) — to fire at a spot where a game's ball got stuck.
            let paths = (UserDefaults.standard.string(forKey: "shotlab-paths") ?? "").split(separator: ";")
                .map { $0.split(separator: ",").compactMap { Double($0) } }.filter { $0.count >= 4 }
            for speed in Self.passes {
                let drops = paths.isEmpty ? Int((Double(Self.launchDrops) * world.width * world.height / 780_000).rounded()) : Self.launchDrops
                let xs = world.minX + 15...world.maxX - 15, ys = world.minY + 60...world.maxY - 15
                for i in 0..<drops {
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
                    var pt = CGPoint(x: CGFloat.random(in: xs, using: &rng), y: CGFloat.random(in: ys, using: &rng))
                    for _ in 0..<200 {
                        if host.shotLabValidScatterDrop(pt) { break }
                        pt = CGPoint(x: CGFloat.random(in: xs, using: &rng), y: CGFloat.random(in: ys, using: &rng))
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
        if fine > 0 {
            // A coarse sweep: every 1/120 s step, once from the usual start and once from one that varies a little. More follow
            // where it matters (refine).
            fineRange = range
            for f in chosen {
                for i in 0...Int((range.upperBound - range.lowerBound) / Self.fineStep) {
                    for _ in 0..<2 { plan.append((f, range.lowerBound + (Double(i) + 0.5) * Self.fineStep, Self.passes[0])) }
                }
            }
            self.rng = rng
            return
        }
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
        case .dropped, .flipped, .scattered, .fired, .riding: return plan[index].speed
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
        if case .riding = stage { current?.events.append(name); return }
        if case .scattered = stage {                     // scatter: what the ball hit last (the newest 12)
            current?.events.append(name)
            if let n = current?.events.count, n > 12 { current?.events.removeFirst(n - 12) }
            return
        }
        guard case .flipped(let at) = stage, var trial = current else { return }
        trial.events.append(name)
        if trial.outcome.isEmpty, majorEvents.contains(name) || lossEvents.contains(name) {
            trial.outcome = lossEvents.contains(name) ? "drain" : name
            trial.seconds = now - at
        }
        current = trial
    }

    /// From the host: a ball at a ramp, loop or lift. `enter` with the speed it went in at, `made` over the top (or round the
    /// loop), `back` when it rolled out again where it came in, `out` when the far end let it go. In a flipper sweep the first
    /// ramp a flip got into is noted, so tools/shotlab_rides.py can say how much speed real shots have to spare.
    func ride(_ step: RideStep, _ name: String, speed: CGFloat = 0, at now: TimeInterval) {
        if case .flipped = stage, step == .enter, current?.ride == nil {
            current?.ride = RideRun(name: name, enter: Double(speed).rounded())
            return
        }
        guard case .riding = stage, var run = current?.ride, run.name == name else { return }
        let since = rideEnteredAt.map { ((now - $0) * 1000).rounded() / 1000 }
        switch step {
        case .enter:
            guard rideEnteredAt == nil else { break }
            rideEnteredAt = now
            run.enter = Double(speed).rounded()
        case .made: if run.made == nil { run.made = since }
        case .back:
            if run.made == nil, run.back == nil { run.back = since; rideLeftAt = now }
        case .out:
            guard run.out == nil else { break }
            run.out = since
            rideLeftAt = now
            if let b = host.shotLabBall { run.outAt = [b.position.x, b.position.y, b.velocity.dx, b.velocity.dy].map { Double($0).rounded() } }
        }
        current?.ride = run
    }

    /// Rides: wait for the ball to go in, over and out, then see where it goes: a flipper, the drain or a standstill.
    private func updateRide(at: TimeInterval, now: TimeInterval) {
        guard var run = current?.ride else { finishTrial("invalid", now: now); return }
        func done(_ to: String?) {
            run.to = to
            run.toAfter = rideLeftAt.map { ((now - $0) * 1000).rounded() / 1000 }
            current?.ride = run
            finishTrial(run.made != nil ? "made" : run.back != nil ? "back" : run.enter != nil ? "inside" : "missed", now: now, seconds: now - at)
        }
        guard let ball = host.shotLabBall else { done("drain"); return }
        if run.enter == nil {
            // It has three seconds to get in; one that turns back below its start has missed.
            let r = rides[rideShots[index].ride], along = (ball.position.x - r.mouth.x) * r.way.dx + (ball.position.y - r.mouth.y) * r.way.dy
            if now - at > 3 || along < -r.runUp - 40 { done(nil) }
            return
        }
        if now - at > Self.rideTimeout { current?.rest = [Double(ball.position.x).rounded(), Double(ball.position.y).rounded()]; done("stuck"); return }
        guard rideLeftAt != nil else { return }
        if ball.position.y < Self.drainY { done("drain"); return }
        if let hole = current?.events.last(where: { lossEvents.contains($0) }) { done(hole); return }
        if let f = flippers.first(where: { $0.has(ball.position) }) {
            done(f.name)
            return
        }
        if let since = restSince, hypot(ball.position.x - restPoint.x, ball.position.y - restPoint.y) < 5 {
            if now - since >= Self.scatterRest { current?.rest = [Double(ball.position.x).rounded(), Double(ball.position.y).rounded()]; done("stuck") }
        } else { restSince = now; restPoint = ball.position }
    }

    /// Runs the robot. Returns false when every trial is done.
    func update(now: TimeInterval) -> Bool {
        frames += 1
        if startedAt == nil { startedAt = CACurrentMediaTime() }
        if index >= plan.count, fine > 0, !refined { refine() }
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
            if startKind == .rides {
                let s = rideShots[index], r = rides[s.ride], turn = s.angle * .pi / 180
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                let way = CGVector(dx: r.way.dx * cos(turn) - r.way.dy * sin(turn), dy: r.way.dx * sin(turn) + r.way.dy * cos(turn))
                let at = CGPoint(x: r.mouth.x - r.way.dy * s.aside * r.halfWidth - way.dx * r.runUp,
                                 y: r.mouth.y + r.way.dx * s.aside * r.halfWidth - way.dy * r.runUp)
                let v = CGVector(dx: way.dx * s.speed, dy: way.dy * s.speed)
                host.shotLabPlaceBall(at: at, velocity: v)
                current?.flipper = "ride"
                current?.drop = [at.x, at.y, v.dx, v.dy].map { (Double($0) * 10).rounded() / 10 }
                current?.ride = RideRun(name: r.name, speed: Double(s.speed), angle: Double(s.angle), aside: Double(s.aside))
                rideEnteredAt = nil
                rideLeftAt = nil
                restSince = nil
                stage = .riding(at: now)
                noteStep(step.speed)
                break
            }
            if startKind == .leak || startKind == .sling {
                let d = scatterDrops[index]
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                host.shotLabPlaceBall(at: d.point, velocity: d.velocity)
                current?.flipper = startKind.rawValue
                if index == 0, let scene = host as? SKScene {
                    for cut in sling.cuts { print("SHOT LAB: took out \(LabLayout.takeOut(cut, in: scene)) walls") }
                }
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
            if startKind == .scatter, together > 1, (index + 1) * together <= scatterDrops.count {
                let mine = Array(scatterDrops[index * together..<(index + 1) * together])
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                group = mine.compactMap { d in
                    host.shotLabPlaceBall(at: d.point, velocity: d.velocity)
                    return ballNode(near: d.point).map { GroupBall(node: $0, at: d.point, since: now) }
                }
                current?.flipper = "scatter"
                let drops = mine.map { [$0.point.x, $0.point.y, $0.velocity.dx, $0.velocity.dy].map { Double($0).rounded() } }
                current?.drops = drops
                current?.drop = drops.first
                flipTestAt = nil
                flipTestReleased = false
                stage = .scattered(at: now)
                noteStep(step.speed)
                break
            }
            if startKind == .scatter, index < scatterDrops.count {
                let d = scatterDrops[index]
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                host.shotLabPlaceBall(at: d.point, velocity: d.velocity)
                current?.flipper = "scatter"
                finePath.removeAll()
                boxSince = now
                box = CGRect(origin: d.point, size: .zero)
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
                // Fine sweep: no two feeds are quite alike (± 2 pt, ± 6 % speed).
                let k = varies ? 1 + CGFloat.random(in: -0.06...0.06, using: &rng) : 1
                let dx = varies ? CGFloat.random(in: -2...2, using: &rng) : 0
                host.shotLabPlaceBall(at: CGPoint(x: s.point.x + dx, y: s.point.y), velocity: CGVector(dx: v.dx * k, dy: v.dy * k))
                holdSettledSince = nil
                stage = .dropped(at: now)
                noteStep(step.speed)
                break
            }
            for f in flippers.indices { host.shotLabSetFlipper(f, pressed: f == step.flipper) }
            stage = .raising(until: now + Self.raiseTime)     // v2: let the flipper get all the way up first

        case .raising(let until):
            guard now >= until else { break }
            host.shotLabPlaceBall(at: varies ? CGPoint(x: spec.cradle.x + .random(in: -4...4, using: &rng), y: spec.cradle.y + 5) : spec.cradle)
            // Fine sweep: a player doesn't always wait until the ball is quite still.
            stage = .settling(until: now + (varies ? Double.random(in: 0.5...1.2, using: &rng) : Self.settleTime))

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
            if startKind == .cradle, !cradleChecked.contains(step.flipper) {
                if cradleFrom == nil { cradleFrom = ball.position; stage = .settling(until: now + 3); break }
                let still = checkCradle(step.flipper, ball)
                cradleFrom = nil
                if !still { return false }
                stage = .start                                        // this ball was only looked at: the sweep begins afresh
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
            if fine > 0, frames % 4 == 0, let p = host.shotLabBall?.position { finePath.append("\(Int(p.x)),\(Int(p.y))") }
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
                } else if ball.position.y > spec.heights?.risen ?? Self.leftFlippersY {
                    finishTrial("launched", now: now, seconds: now - at)
                } else if now - at > Self.timeout {
                    finishTrial("none", now: now, seconds: now - at)
                } else if ball.position.y < spec.heights?.lost ?? Self.drainY {
                    finishTrial("drain", now: now, seconds: now - at)
                }
                break
            }
            if startKind == .pass, now - at >= 0.15,
               let other = flippers.indices.first(where: { $0 != step.flipper && flippers[$0].starts != nil && flippers[$0].pair == spec.pair }) {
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
            } else if ball.position.y < spec.heights?.lost ?? Self.drainY {
                finishTrial("drain", now: now, seconds: now - at)
            } else if startKind != .pass, ball.position.y > spec.heights?.risen ?? Self.leftFlippersY {
                leftFlippers = true
            } else if startKind != .pass, leftFlippers, ball.position.y < spec.heights?.back ?? Self.returnY, ball.velocity.dy < 0 {
                finishTrial("none", now: now, seconds: now - at)       // came back without hitting a shot
            }

        case .scattered(let at):
            updateScatter(at: at, now: now)

        case .fired(let at):
            updateLeak(at: at, now: now)

        case .riding(let at):
            updateRide(at: at, now: now)
        }
        return index < plan.count || (fine > 0 && !refined)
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

    /// A flipper at rest, thicker at the pivot (a) than at the tip (b); `reach` = how near a ball's centre counts as on it.
    private struct RestingFlipper {
        let a: CGPoint, b: CGPoint, reachA: CGFloat, reachB: CGFloat
        func touches(_ p: CGPoint) -> Bool {
            let dx = b.x - a.x, dy = b.y - a.y
            let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / max(dx * dx + dy * dy, 0.001)))
            return hypot(p.x - a.x - dx * t, p.y - a.y - dy * t) <= reachA + (reachB - reachA) * t
        }
    }

    /// What tools/slinglab.py wrote above its balls: where a path ends, the flippers, and walls taken out (a what-if).
    private struct SlingPlan {
        var zones: [(name: String, area: CGRect)] = []
        var flippers: [RestingFlipper] = []
        var cuts: [CGRect] = []
        var time: TimeInterval = 6

        /// "end <name> x0,y0,x1,y1", "flipper ax,ay,bx,by,reachA,reachB", "cut x0,y0,x1,y1" or "time <seconds>".
        mutating func read(_ line: Substring) -> Bool {
            let w = line.split(separator: " ")
            guard w.count >= 2 else { return false }
            let n = w[w.count - 1].split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
            func area() -> CGRect { CGRect(x: min(n[0], n[2]), y: min(n[1], n[3]), width: abs(n[2] - n[0]), height: abs(n[3] - n[1])) }
            switch w[0] {
            case "end" where w.count == 3 && n.count == 4: zones.append((String(w[1]), area()))
            case "flipper" where n.count == 6:
                flippers.append(RestingFlipper(a: CGPoint(x: n[0], y: n[1]), b: CGPoint(x: n[2], y: n[3]), reachA: n[4], reachB: n[5]))
            case "cut" where n.count == 4: cuts.append(area())
            case "time" where n.count == 1: time = TimeInterval(n[0])
            default: return false
            }
            return true
        }
    }

    /// Leak: write the ball's path down for 0.75 s. One that is slow by then is watched as the stuck-ball finder does.
    private func updateLeak(at: TimeInterval, now: TimeInterval) {
        guard let ball = host.shotLabBall else { finishLeak("gone", now: now, at: at); return }
        let p = ball.position
        if startKind == .sling {
            let onFloor = (leakBall?.physicsBody?.collisionBitMask ?? 2) & 2 != 0
            leakTrace.append(String(format: "%.1f,%.1f,%d", Double(p.x), Double(p.y), onFloor ? 1 : 0))
            if let zone = sling.zones.first(where: { $0.area.contains(p) }) {
                finishLeak(zone.name, now: now, at: at)
            } else if sling.flippers.contains(where: { $0.touches(p) }) {
                finishLeak("flipper", now: now, at: at)
            } else if now - at > sling.time {
                finishLeak("timeout", now: now, at: at)
            }
            return
        }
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
        if !group.isEmpty { updateGroup(at: at, now: now); return }
        guard let ball = host.shotLabBall else { finishTrial("gone", now: now, seconds: now - at); return }
        let p = ball.position
        let here = [(Double(p.x) * 10).rounded() / 10, (Double(p.y) * 10).rounded() / 10]
        if p.y < Self.drainY { finishTrial("drain", now: now, seconds: now - at); return }
        if frames % 12 == 0 { speeds.append(Int(hypot(ball.velocity.dx, ball.velocity.dy))); if speeds.count > 50 { speeds.removeFirst() } }
        if startKind == .scatter {
            if frames % 4 == 0 { finePath.append("\(Int(p.x)),\(Int(p.y))"); if finePath.count > 90 { finePath.removeFirst() } }
            // Moving, but going nowhere: six seconds inside a square of 60 pt without lying still.
            let wider = box.union(CGRect(origin: p, size: .zero))
            if max(wider.width, wider.height) > Self.circleSize { box = CGRect(origin: p, size: .zero); boxSince = now } else { box = wider }
            if flipTestAt == nil, now - boxSince > Self.circleTime, restSince.map({ now - $0 < 1 }) ?? true {
                current?.rest = here
                wayIn = (speeds, finePath)
                noteStuck(p)
                finishTrial("circling", now: now, seconds: now - at)
                return
            }
        }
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
                noteStuck(p)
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
                noteStuck(p)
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
            wayIn = (speeds, finePath)
        }
    }

    /// Fine sweep: the tries that follow the coarse ones, where the answer isn't clear yet.
    private func refine() {
        refined = true
        func slot(_ d: Double) -> Int { Int((d - fineRange.lowerBound) / Self.fineStep) }
        for (f, spec) in flippers.enumerated() {
            var got: [Int: Set<String>] = [:]
            for t in trials where t.flipper == spec.name && t.outcome != "invalid" {
                got[slot(t.plannedDelay), default: []].insert(["none", "drain"].contains(t.outcome) ? "-" : t.outcome)
            }
            for i in got.keys.sorted() {
                let near = (i - 2...i + 2).compactMap { got[$0] }
                // All five alike: inside a wide shot, or far from any.
                guard Set(near).count > 1 || got[i]!.count > 1 else { continue }
                for _ in 0..<fine { plan.append((f, fineRange.lowerBound + (Double(i) + 0.5) * Self.fineStep, Self.passes[0])) }
            }
        }
        print("SHOT LAB: fine sweep: \(index) tries, then \(plan.count - index) more where shots begin and end")
    }

    /// Before a flipper's sweep, once: does the held ball lie still where the sweep flips it from? The ball gets its usual time to
    /// settle, then three seconds more. If it moved on in those, the sweep would measure a ball that is still rolling, and a held
    /// ball in a game rests somewhere else: false stops the run. (The table's cradle point is only where the ball is dropped, so
    /// how far it rests from that is noted, not judged.)
    private func checkCradle(_ f: Int, _ ball: (position: CGPoint, velocity: CGVector)) -> Bool {
        cradleChecked.insert(f)
        let spec = flippers[f], p = ball.position, from = cradleFrom ?? p, crept = hypot(p.x - from.x, p.y - from.y)
        let off = hypot(p.x - spec.cradle.x, p.y - spec.cradle.y)
        cradles[spec.name] = [p.x, p.y, spec.cradle.x, spec.cradle.y, off, crept].map { (Double($0) * 10).rounded() / 10 }
        print(String(format: "SHOT LAB: cradle %@: the held ball rests at (%.1f, %.1f), %.1f pt from where it was set down; it crept %.1f pt after its time to settle",
                     spec.name, p.x, p.y, off, crept))
        guard crept > Self.cradleSlack, !UserDefaults.standard.bool(forKey: "shotlab-anycradle") else { return true }
        print("SHOT LAB: STOPPED: the \(spec.name) flipper's ball is still rolling when the sweep flips it; set shotLabFlippers' cradle to where it rests (ANYCRADLE=1 sweeps anyway)")
        return false
    }

    private func noteStuck(_ p: CGPoint) {
        current?.stop = LabStop.look(at: p, in: host)
        current?.stop?.way = wayIn.speeds
        guard startKind == .scatter else { return }
        current?.touching = touched(ballNode(near: p))
        current?.path = wayIn.path.joined(separator: ";")
    }

    /// The ball the table put (or has) at a point: the nearest moving round body.
    private func ballNode(near p: CGPoint) -> SKNode? {
        guard let scene = host as? SKScene else { return nil }
        var best: (SKNode, CGFloat)?
        func visit(_ n: SKNode) {
            if let b = n.physicsBody, b.isDynamic, !b.pinned, b.mass > 0, !group.contains(where: { $0.node === n }) {
                let q = n.parent.map { scene.convert(n.position, from: $0) } ?? n.position, d = hypot(q.x - p.x, q.y - p.y)
                if d < 3, best == nil || d <= best!.1 { best = (n, d) }
            }
            n.children.forEach(visit)
        }
        visit(scene)
        return best?.0
    }

    private func touched(_ node: SKNode?) -> [String]? {
        node?.physicsBody?.allContactedBodies().map { b in
            b.node?.name ?? b.node.map { String(describing: type(of: $0)) } ?? "category \(b.categoryBitMask)"
        }.sorted()
    }

    /// Several balls at once: each is watched until it is gone or lies still. When every one left lies still, one flip of every
    /// flipper; the ones that still haven't moved are stuck.
    private func updateGroup(at: TimeInterval, now: TimeInterval) {
        group.removeAll { $0.node.parent == nil || $0.node.position.y < Self.drainY }
        guard !group.isEmpty else { finishTrial("drain", now: now, seconds: now - at); return }
        for i in group.indices where hypot(group[i].node.position.x - group[i].at.x, group[i].node.position.y - group[i].at.y) >= 5 {
            group[i].at = group[i].node.position
            group[i].since = now
        }
        let still = group.filter { now - $0.since >= Self.scatterRest }
        if let t = flipTestAt {
            if !flipTestReleased, now - t >= Self.flipHold {
                for f in flippers.indices { host.shotLabSetFlipper(f, pressed: false) }
                flipTestReleased = true
            }
            guard now - t >= Self.scatterFlipWatch else { return }
            flipTestAt = nil
            if !still.isEmpty {
                let rests = still.map { [(Double($0.at.x) * 10).rounded() / 10, (Double($0.at.y) * 10).rounded() / 10] }
                current?.rests = rests
                current?.rest = rests.first
                current?.touching = still.flatMap { touched($0.node) ?? [] }
                if let scene = host as? SKScene { current?.stops = still.map { LabStop.look(at: $0.node, in: scene) } }
                finishTrial("stuck", now: now, seconds: now - at)
            }
            return
        }
        if still.count == group.count || now - at > Self.scatterTimeout * 1.5 {
            guard !still.isEmpty else { finishTrial("moving", now: now, seconds: now - at); return }
            flipTestAt = now
            flipTestReleased = false
            for f in flippers.indices { host.shotLabSetFlipper(f, pressed: true) }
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
            if fine > 0, !["none", "drain", "invalid"].contains(outcome) { trial.path = finePath.joined(separator: ";") }
            finePath.removeAll()
            speeds.removeAll()
            lateDrain = (startKind == .cradle || startKind == .pass)
                && trial.plannedDelay >= 0.55 && outcome == "drain"
                && trial.crossings.isEmpty && trial.events.isEmpty && fine == 0
            trials.append(trial)
        }
        current = nil
        group.removeAll()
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
                              majorEvents: majorEvents.sorted(), trials: trials, start: startKind.rawValue, seed: seed,
                              world: world == CGRect(x: 0, y: 0, width: 600, height: 1300) ? nil : [world.minX, world.minY, world.width, world.height].map(Double.init),
                              plunger: host.shotLabPlungerRest.map { [Double($0.x), Double($0.y)] }, cradles: cradles.isEmpty ? nil : cradles, layout: layout)
        let encoder = JSONEncoder()
        encoder.outputFormatting = startKind == .leak || startKind == .sling ? [.sortedKeys] : [.prettyPrinted, .sortedKeys]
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
