// Pinball Lab: the Play Lab (debug builds), shared by every table.
// Robot players at four skills (beginner, intermediate, advanced, expert) play whole games with a table's real rules
// and physics, in two passes: physics stepped like a 120 Hz phone and like a 60 Hz phone. The beginner flips whenever
// the ball is near, with sloppy timing; better players catch the ball on a raised flipper, then aim at the shot the
// table wants (what the host says is lit or asked for) using the Shot Lab's flip timings, with less timing error the
// better they are. Every game is recorded: score, balls, catches, every banner and shot, aims tried and made, when
// each of the table's objectives was first reached, and what the watchdog caught. The report lands in ShotLab/ on
// the Mac (from the Simulator) as playlab-<table>-<date>.json; tools/playlab_report.py reads it.
// Round 4b: flip delays per pass (the 60 Hz windows differ) and a drain log (where, how fast, what the robot was doing,
// how long since the plunge) so the report can say why a skill loses balls.
// Round 2: screenshots and shot tracks. The lab grabs a picture of the table (SKView.texture(from:)) the first time
// each objective is reached in a game, at every watchdog incident and at the end of each game, into a folder beside
// the JSON (playlab-<table>-<date>/NN-<reason>.jpg, half size, at most `maxCapturesPerGame`). Every aimed flip records the ball's
// path for the next few seconds (PlayTrack: flipper, target, outcome made / miss / drain, points), and the report tool
// draws the tracks over the table as an SVG.
//
// A table joins by adopting PlayLabHost (see LmpTableScene for the pattern): it names its objectives (the same
// goals its How to Play describes), gives its flippers with the Shot Lab's cradle points and flip delays, says what
// it wants shot right now, starts and ends games, and reports shots, banners and objectives as they happen.
//
// Unattended runs: launch the app with `-playlab <table>` (lamplight, greyinvasion, cthulhu, monsoon) and it opens
// that table, runs the lab and quits when the report is saved. Options: `-playlab-games N` (per skill and pass,
// default 2), `-playlab-hz 120|60|both` (default 120: since 2026-11-03 every device steps
// physics at 1/120 s or finer, so the 60 Hz pass only models old devices), `-playlab-skills beginner,expert` (default all),
// `-playlab-cap SECONDS` (a game that runs this long is closed early, default 480), `-playlab-plunge [REPEATS]` (plan 2
// round 7a: the plunge sweep — no flipping, every served ball plunged at the next power of 0.20…1.00 by 0.05, REPEATS
// balls per power (default 3), and what each plunge did recorded in the report's `plunges`). `-playlab-custom
// "base=advanced,sigma=0.013,catch=0.86"` sets the custom skill's profile (run it with `-playlab-skills custom`).
#if DEBUG
import Foundation
import CoreGraphics
import QuartzCore
import SpriteKit
import UIKit

// MARK: - Skills

nonisolated enum PlaySkill: String, CaseIterable, Codable {
    case beginner, intermediate, advanced, expert
    /// A robot that plays like a recorded player: the habits of its profile's base skill (aiming, nudges, dead
    /// bounces, passes, traps, plunges) with the player's own timing and catching (`PlayCustom`, from
    /// tools/playlab_calibrate.py). Runs only when asked for by name (`-playlab-skills custom`).
    case custom

    /// The four built-in skills — what sweeps, Watch mode and an unnamed run play. `custom` is never among them.
    static var allCases: [PlaySkill] { [.beginner, .intermediate, .advanced, .expert] }

    /// The built-in skill whose habits this one plays with: itself, or the custom profile's base.
    var style: PlaySkill { self == .custom ? PlayCustom.base : self }

    /// Timing error (seconds, one standard deviation) on every flip (all tunable via LabOverrides).
    /// 2026-12-09 (Aaron): beginner 0.040 → 0.100 and intermediate 0.018 → 0.030, with the intermediate's catch 0.7 → 0.4
    /// and aim 0.6 → 0.3, to bring both toward the completion bands (hook / core / mini-wizard / final wizard, median
    /// of five tables, 60 headless games an arm): beginner 85/67/7/2 → 67/35/1/0 (band 35–50 / 5–15 / <2 / 0) and
    /// 73 → 43 s a ball; intermediate 93/80/28/18 → 88/75/9/6 (band 80–90 / 40–60 / 10–20 / 2–5), 94 s a ball. Core
    /// loop stayed high under every setting tried — a table question, not a robot one.
    var timingSigma: Double {
        switch self {
        case .beginner: return Double(LabOverrides.cg("Lab.sigmaBeginner", 0.100))
        case .intermediate: return Double(LabOverrides.cg("Lab.sigmaIntermediate", 0.030))
        case .advanced: return Double(LabOverrides.cg("Lab.sigmaAdvanced", 0.010))
        case .expert: return Double(LabOverrides.cg("Lab.sigmaExpert", 0.0045))
        case .custom: return PlayCustom.timingSigma
        }
    }

    /// How often they try to catch a ball coming down to a flipper (instead of just flipping at it).
    var catchChance: Double {
        switch self {
        case .beginner: return 0
        // 2026-12-04 (Aaron: "Make intermediate catch more often"): 0.4 → 0.7, so an intermediate holds the ball often
        // enough for its aim to show. Measured at 0.4 / 0.6 / 0.7 on five tables: catches and aimed flips up about
        // 1.5–2×, time per ball unchanged. `-override "Lab.intermediateCatch=0.4"` tries another value.
        // 2026-12-09: back to 0.4 with the other intermediate changes (see timingSigma) — "basic trapping".
        case .intermediate: return Double(LabOverrides.cg("Lab.intermediateCatch", 0.4))
        case .advanced: return Double(LabOverrides.cg("Lab.advancedCatch", 0.85))
        case .expert: return 0.95
        case .custom: return PlayCustom.catchChance
        }
    }

    /// 2026-12-10 (`Lab.feedSight`): how often they cradle a feed they see coming down the inlane (on top of the catch
    /// roll). A feed that isn't cradled is flipped at, as before. Expert 0.3, advanced and intermediate 0 (Aaron,
    /// 2026-12-10): seeing feeds early and cradling all of them took the stronger robots far past the completion
    /// bands. Median of five tables, 60 headless games an arm, hook / core / mini-wizard / final wizard:
    ///   expert    before 100/92/75/64 · 0.3 → 100/95/78/77 · 0.6 → 100/100/91/91 · 1.0 → 100/100/86/86 (band 99+/95+/75–85/40–65)
    ///   advanced  before 100/85/52/46 · 0 → 100/88/62/54 · 0.3 → 100/95/75/71 · 1.0 → 100/98/82/78 (band 95+/80–90/40–60/15–25)
    /// The expert's final wizard stays above its band at 0.3 because Grey Invasion (82%) and Cthulhu (98%) are finished
    /// almost every game by a player who holds the ball — a finding for those tables, not tuned away here.
    /// `Lab.feedCradleExpert=1` plays a table's feed loops at full strength (Grand Tour's Saturn ↔ Moon).
    var feedCradleChance: Double {
        switch style {
        case .expert: return Double(LabOverrides.cg("Lab.feedCradleExpert", 0.3))
        case .advanced: return Double(LabOverrides.cg("Lab.feedCradleAdvanced", 0))
        case .intermediate: return Double(LabOverrides.cg("Lab.feedCradleIntermediate", 0))
        default: return 1
        }
    }

    /// 2026-12-11 (`Lab.feedPolicy`): the cradle share for a feed seen coming down this flipper's inlane, where the
    /// table has a measured feed policy for the flipper (`PlayLabFeeds`). The expert plays the policy as measured;
    /// the other skills can only cradle less than they already do, never more.
    func feedCradleChance(policy: PlayLabFeeds.Policy?) -> Double {
        guard let policy else { return feedCradleChance }
        if policy.measured { return policy.cradle }
        return style == .expert ? policy.cradle : min(policy.cradle, feedCradleChance)
    }

    /// Whether they aim at what the table wants (otherwise a random shot from that flipper).
    var aims: Bool { PlayCustom.aims(for: self) ?? (style == .advanced || style == .expert) }

    /// 2026-11-30, intent by skill (playing with intent, step 4). Beginners don't aim. An intermediate player, holding
    /// the ball, goes for a blinking shot ~30% of the time (60% until 2026-12-09) and otherwise just shoots; they follow the lights, not the
    /// rules. Advanced players follow the table's goals. Experts also plan the way across (feeders).
    var aimChance: Double {
        aims ? 1 : (style == .intermediate && LabOverrides.on("Lab.intentBySkill") ? Double(LabOverrides.cg("Lab.intermediateAim", 0.3)) : 0)
    }
    var followsGoals: Bool { style == .advanced || style == .expert }
    var usesFeeders: Bool { style == .expert || (style == .advanced && !LabOverrides.on("Lab.intentBySkill")) }

    /// Round 6a: whether they tap a flipper to move the lit lanes under a ball heading into the top lanes.
    var changesLanes: Bool { aims }

    /// Round 9: whether they let a fast crossing ball hit the resting flipper and bounce to the other side (a dead
    /// bounce) instead of flipping at it.
    /// 2026-12-06: OFF by default (`-override "Lab.deadBounce=1"` turns it on). 24 expert games an arm on Grey Invasion and
    /// Monsoon: with this and the old multiball trap off the expert scored more and drained less on Grey Invasion
    /// (mean 3.5M → 6.0M, drains/min 1.31 → 1.08) and no worse on Monsoon; nowhere did either habit help.
    var deadBounces: Bool { style == .expert && LabOverrides.on("Lab.deadBounce", false) }

    /// Round 10: whether they pass a cradled ball to the other flipper when the wanted shot is over there.
    var passes: Bool { style == .expert && LabOverrides.on("Lab.postPass") }   // and see PlayRobotFlipper.passDelay

    /// Round 11: whether they trap one ball on a flipper during multiball and play the other.
    /// 2026-12-06: OFF by default while the new two-ball play is measured (`-override "Lab.mbTrap=1"`). The round-11
    /// version held one ball and only swatted at the other (one aimed shot at a time); now every flipper has its own
    /// catch → cradle → shoot sequence, so the free flipper can catch and AIM the loose ball while the other holds.
    var trapsInMultiball: Bool { style == .expert && LabOverrides.on("Lab.mbTrap", false) }

    /// Two-ball play: lets a free lower flipper on the other button catch and aim a second ball during multiball
    /// without forcing the first cradled ball to hold indefinitely (`trapsInMultiball`). `-override "Lab.twoBall=0"` turns it off.
    /// 2026-12-08: expert only. Measured over 80 games per skill on five tables: with it off the advanced robot scored
    /// better on Grey Invasion and no worse elsewhere, while the expert scored worse on Cthulhu Rising.
    /// `-override "Lab.twoBallAdvanced=1"` gives it back to the advanced robot for a measurement.
    var playsTwoBalls: Bool {
        guard LabOverrides.on("Lab.twoBall") else { return false }
        return style == .expert || (style == .advanced && LabOverrides.on("Lab.twoBallAdvanced", false))
    }

    /// Beginners often hit both buttons at once.
    var flailChance: Double { style == .beginner ? 0.5 : 0 }

    /// How far they pull the plunger (1 = all the way). Better players either go for a full plunge or a
    /// controlled medium one.
    func plungePower<R: RandomNumberGenerator>(_ rng: inout R) -> CGFloat {
        let r = Double.random(in: 0..<1, using: &rng)
        switch self {
        case .beginner: return CGFloat.random(in: 0.2...1, using: &rng)
        case .intermediate: return CGFloat.random(in: 0.4...1, using: &rng)
        case .advanced: return r < 0.3 ? 0.96 : CGFloat.random(in: 0.55...0.8, using: &rng)
        case .expert: return r < 0.6 ? 0.97 : CGFloat.random(in: 0.6...0.8, using: &rng)
        case .custom: return PlayCustom.base.plungePower(&rng)
        }
    }

    /// Default per-game time cap (seconds) when `-playlab-cap` is not explicitly set.
    var defaultCapSeconds: TimeInterval {
        switch style {
        case .beginner: return 480
        case .intermediate: return 600
        case .advanced: return 900
        case .expert: return 1200
        case .custom: return 900
        }
    }
}

/// Deterministic PRNG for reproducible Play Lab / Shot Lab runs (`-lab-seed <UInt64>`).
nonisolated struct LabRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9e37_79b9_7f4a_7c15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }

    /// Launch seed (`-lab-seed <UInt64>`), or nil when unseeded.
    nonisolated static let launchSeed: UInt64? = {
        guard let s = UserDefaults.standard.string(forKey: "lab-seed")?.trimmingCharacters(in: .whitespaces),
              !s.isEmpty else { return nil }
        return UInt64(s)
    }()

    /// Derives a per-game seed from a base seed and game index so game N is reproducible on its own.
    static func gameSeed(base: UInt64, index: Int) -> UInt64 {
        var r = LabRNG(seed: base ^ UInt64(truncatingIfNeeded: index &+ 1))
        return r.next()
    }
}

/// The custom skill's profile, from the launch argument `-playlab-custom "base=advanced,sigma=0.013,catch=0.86"`
/// (tools/playlab_run.sh passes CUSTOM=…; tools/playlab_calibrate.py prints the line for a Record me report).
/// base: the built-in skill whose habits it keeps (default advanced); sigma: flip timing error in seconds (one SD);
/// catch: how often it catches a ball coming down; aims (optional, 1/0): override whether it aims.
nonisolated enum PlayCustom {
    static let profile: [String: String] = {
        guard let s = UserDefaults.standard.string(forKey: "playlab-custom"), !s.isEmpty else { return [:] }
        var out: [String: String] = [:]
        for part in s.split(whereSeparator: { $0 == "," || $0 == ";" }) {
            let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, !kv[0].isEmpty { out[kv[0]] = kv[1] }
        }
        return out
    }()

    static var base: PlaySkill {
        guard let b = profile["base"].flatMap(PlaySkill.init(rawValue:)), b != .custom else { return .advanced }
        return b
    }
    static var timingSigma: Double {
        profile["sigma"].flatMap(Double.init).map { min(0.08, max(0.002, $0)) } ?? base.timingSigma
    }
    static var catchChance: Double {
        profile["catch"].flatMap(Double.init).map { min(1, max(0, $0)) } ?? base.catchChance
    }
    /// The profile's aims override, for the custom skill only.
    static func aims(for skill: PlaySkill) -> Bool? {
        guard skill == .custom, let a = profile["aims"].flatMap(Double.init) else { return nil }
        return a != 0
    }
    /// What a report records: the profile as given (nil when none).
    static var recorded: [String: String]? { profile.isEmpty ? nil : profile }
}

/// A pass: how the physics is stepped. The Simulator draws 60 frames a second, so half speed = 120 Hz steps.
nonisolated enum PlayPass: String, CaseIterable, Codable {
    case hz120, hz60

    var physicsSpeed: CGFloat { self == .hz120 ? 0.5 : 1 }
    var stepMs: Double { self == .hz120 ? 1000 / 120 : 1000 / 60 }
    var label: String { self == .hz120 ? "120 Hz" : "60 Hz" }
}

// MARK: - What the robot sees and does

/// What the robot sees each frame.
struct PlayRobotView {
    struct Ball {
        let position: CGPoint
        let velocity: CGVector
        let isUpper: Bool         // on a raised layer (ramp, loft)
        let isHeld: Bool          // in a hole or on a ride
        let onPlunger: Bool
        /// Optional: a stable id per ball (hosts may leave it 0; the lab then follows the aimed ball by proximity).
        var id: Int = 0
    }
    /// Round 6a: the top lanes, for lane changes — each lane's x, their y, and which are lit now. Hosts whose
    /// flippers rotate the lit lanes (a tap of the left button shifts the pattern one lane left, right one lane
    /// right) pass this; nil while the lanes are blinking complete, or on tables without the rule.
    struct Lanes {
        let xs: [CGFloat]
        let y: CGFloat
        let lit: [Bool]
    }
    let now: TimeInterval
    var balls: [Ball]
    /// The shots the table wants, most wanted first. (var: the lab puts the table's goals in front — step 2.)
    var wanted: [String]
    var lanes: Lanes? = nil
    /// Round 7b: the plunger power (0–1) that puts the ball through the table's ringed skill-shot lane right now, or
    /// nil when no ring is lit or that lane can't be reached from the plunger. From the table's plunge sweep.
    var skillPlunge: CGFloat? = nil
    /// 2026-11-29: the shots lit right now (PlayLabHost.playLabLit), filled in by the lab — hosts don't set it.
    var lit: Set<String>? = nil
}

/// One flipper as the robot knows it.
struct PlayRobotFlipper {
    let name: String            // "left", "right", "upper", "loft"
    let pivot: CGPoint
    let length: CGFloat
    /// The rest angle below horizontal (π/6 on every table so far).
    let restAngle: CGFloat
    let pointsLeft: Bool
    /// Where a caught ball rests on the raised flipper (the Shot Lab's cradle).
    let cradle: CGPoint
    let rightButton: Bool
    let upper: Bool             // works on upper-layer balls
    /// The shots from a cradle on this flipper and the Shot Lab's flip delay for each (seconds after dropping it):
    /// the middle of the shot's window in the 120 Hz pass.
    let shots: [(name: String, delay: Double)]
    /// Round 4b: the same for the 60 Hz pass, whose windows differ (the Shot Lab's 60 Hz strip). A shot left out
    /// here has no 60 Hz window: the robot doesn't try it on that pass and the report says so. Empty = use `shots`.
    var shots60: [(name: String, delay: Double)] = []
    /// Round 9b: the inlane Shot Lab's windows (round 15) — for a ball rolling onto this flipper from the inlane, the
    /// shot made by a flip with the ball `lo`…`hi` pt from the pivot, per pass. Empty = no live catch here (the robot
    /// flips a feed at mid-face without aiming).
    var inlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    var inlane60: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    /// The fastest inlane feed (pt/s) a raise-and-hold still cradles on this flipper. 900 on the 18 pt-ball tables
    /// (sweep 10-30: caught 117 of 143 below it). On CHOMP! (real scale, weaker gravity) raises were caught 91–98%
    /// under 300 pt/s but 32% at 300–400 and almost never above (740 raises, 2026-11-22): its host should give ~300.
    /// A faster feed is flipped live instead. `-override "Lab.feedCatchSpeed=300"` tries a value on any table.
    var feedCatchSpeed: CGFloat = 900
    /// 2026-11-29 (Neon M6 v5, Aaron's OK): how slow a ball in the cradle has to be (pt/s, held 0.3 s) before the
    /// catch counts and the shot clock can start. 60 everywhere before; a cradle that rocks a ball for a second (the
    /// angled-feed V) needs less, or every drop starts from a different state and narrow windows are missed.
    /// `-override "Lab.cradleStill=15"` tries a value on any table.
    var cradleStillSpeed: CGFloat = 60
    /// How long a raised flipper waits for the ball to settle before the robot lets go. On Neon the ball rocks between the
    /// guide and the flipper for longer than this, and has to be under 15 pt/s: of 103 raised feeds one settled in time, and
    /// about 55 balls were let go while still rocking (2026-12-24). `-override "Lab.catchSeconds=6"` tries a value.
    var catchSeconds: Double = 2.5
    /// The tip lead (seconds): for a ball falling just past this flipper's tip, the reactive flip comes this long before
    /// the ball reaches pivot height, where the swinging tip reaches furthest. 0 = the old rule only (timed to the
    /// resting face). About the flipper's stroke time works: CHOMP! measured best at 0.05 (its stroke is ~47 ms;
    /// drains/min 2.23 → 1.59). `-override "Lab.tipLead=0.03"` tries a value on any table.
    var tipLead: Double = 0
    /// 2026-11-23: the post-pass timing measured for THIS flipper on this table (seconds after the drop), or nil = the
    /// robot doesn't pass from here and takes its best shot instead. nil everywhere by default: on the four older
    /// tables no timing from 0.46 to 0.66 s passed reliably (Lab.passExplore runs) and games with passes off drained
    /// no faster and scored the same or higher. `-override "Lab.postPass=1"` brings the old guessed ladder back.
    var passDelay: Double? = nil
    var passDelay60: Double? = nil

    /// The shots the robot can aim at on a pass.
    func shots(for pass: PlayPass) -> [(name: String, delay: Double)] {
        pass == .hz60 && !shots60.isEmpty ? shots60 : shots
    }

    func passDelay(for pass: PlayPass) -> Double? {
        pass == .hz60 ? (passDelay60 ?? passDelay) : passDelay
    }

    /// Round 15c: no fallback — every table's 60 Hz feed windows are measured, so an empty `inlane60` means this
    /// flipper has no usable 60 Hz feed window (Cthulhu's right flipper was aiming at the 120 Hz orbit window).
    func inlane(for pass: PlayPass) -> [(name: String, lo: CGFloat, hi: CGFloat)] {
        pass == .hz60 ? inlane60 : inlane
    }

    /// The resting flipper's tip.
    var restTip: CGPoint {
        let s: CGFloat = pointsLeft ? -1 : 1
        return CGPoint(x: pivot.x + s * length * cos(restAngle), y: pivot.y - length * sin(restAngle))
    }
}

struct PlayRobotCommand {
    var left = false
    var right = false
    var plunge: CGFloat?
    /// A shot the robot just flipped for (to score aims), and the flipper it flipped.
    var aimedAt: String?
    var aimedFrom: Int?
    /// Round 6a: this frame's press is a lane change (a tap to rotate the lit lanes), not a flip at a ball.
    var laneTap = false
    /// Round 7b: this plunge went for the ringed lane (counted as an aim "skillShot").
    var skillPlunge = false
    /// Round 8b: shove the table this way (the host applies it through its own nudge, tilt rule included).
    var nudge: Nudge.Direction? = nil
    /// 2026-11-29: this aimed flip is a feeder — shot because it brings the ball back to the OTHER flipper, which has
    /// the lit shot.
    var feeder = false
}

final class PlayRobot {
    let skill: PlaySkill
    let pass: PlayPass
    private let flippers: [PlayRobotFlipper]
    private let ballRadius: CGFloat
    private var rng: LabRNG
    /// 2026-11-29, feeders: where each cradle shot of each lower flipper brings the ball back on this table
    /// (PlayLabReturns, measured by tools/playlab_returns.py), what is lit this frame, and whether the shot picked for
    /// the cradle in hand is a feeder.
    private let returns: [String: [String: PlayReturn]]
    /// 2026-12-11: this table's feed policy per lower flipper (`PlayLabFeeds`), used when `Lab.feedPolicy` is on.
    private let feedPolicies: [String: PlayLabFeeds.Policy]
    private var lit: Set<String>?
    private var pickedFeeder = false

    private enum Mode {
        case free
        case catching(flipper: Int, since: TimeInterval, steadySince: TimeInterval?)
        case cradled(flipper: Int, dropAt: TimeInterval, target: String, delay: Double)
        case dropped(flipper: Int, flipAt: TimeInterval, target: String)
        case shooting(flipper: Int, until: TimeInterval)
    }
    /// 2026-12-06: one sequence per flipper (it was a single one: one aimed shot at a time on the whole table). A
    /// second flipper may start its own only in the expert's two-ball play (`canStart` in `step`).
    private var modes: [Mode]
    private func isFree(_ m: Mode) -> Bool { if case .free = m { return true }; return false }
    private func isCradled(_ m: Mode) -> Bool { if case .cradled = m { return true }; return false }
    private func isFiring(_ m: Mode) -> Bool {
        switch m { case .dropped, .shooting: return true; default: return false }
    }
    /// Whether the shot picked for the cradle on each flipper is a feeder (pickShot sets `pickedFeeder`).
    private var feederPick: [Bool]
    /// Reactive flips: per flipper, the trigger drawn for the ball now approaching, and how long to hold a flip.
    private var trigger: [Double?]
    private var holdUntil: [TimeInterval]
    private var decidedCatch: [Bool?]
    /// Round 9: per flipper, whether the ball now approaching is being left to bounce off the resting flipper.
    private var decidedBounce: [Bool?]
    /// Round 9b: per flipper, the inlane feed in hand — the shot chosen for it and how far along the face (pt from
    /// the pivot) the ball must be when the flip goes.
    private var inlaneTarget: [(name: String, along: CGFloat)?]
    /// Round 9b: live catches — inlane feeds flipped on the fly at a measured window.
    private(set) var liveCatches = 0
    /// Round 9b⁗: what happened to each inlane feed — aim / none / raise, and for raises caught / launched / dropped.
    private(set) var feeds: [String: Int] = [:]
    /// Round 9b⁗: whether each flipper's current `.catching` began as a feed raise (tallied in `feeds`).
    private var catchFromFeed: [Bool]
    /// Round 9c′: every feed raise — [along at the press, ball speed at the press, outcome 0/1/2/3].
    private(set) var raiseLog: [[Double]] = []
    /// 2026-12-10: every inlane feed at first sight — [distance from the pivot, speed, branch (0 raise, 1 timed raise for
    /// a hot feed, 2 live aim, 3 blind mid-face flip), could catch (free flipper, calm, a catcher), catch roll won,
    /// flipper index, when (the lab's clock; seconds into the game in the report), seen out in the inlane (only those are
    /// up to the feed policy)]. Measurement only: why most feeds are flipped at instead of cradled.
    private(set) var sightLog: [[Double]] = []
    private var plungeAt: TimeInterval?
    /// Round 7a: set by the lab in a plunge sweep — plunge the next served ball at exactly this power, never flip.
    var sweepPower: CGFloat?
    /// Round 6a: lane changes — the tap being held (a couple of frames), which button, and the pause between taps.
    private var laneTapUntil: TimeInterval = -1
    private var laneTapRight = false
    private var laneCooldownUntil: TimeInterval = -1

    private(set) var catches = 0
    private(set) var laneTaps = 0
    /// Round 8b: nudges made, the expert's own count of them in the tilt window, and when the last one was.
    private(set) var nudges = 0
    /// Round 9: dead bounces — crossing balls left to hit the resting flipper and go across.
    private(set) var bounces = 0
    /// Round 10: post passes — the late-flip delays tried (seconds after the drop), the one in flight (which flipper
    /// should receive it, by when, under which name) and the tally per delay: "pass@0.54" → [tried, made].
    static let passLadder = [0.52, 0.54, 0.56]
    static let passExploreLadder: [Double] = [0.46, 0.48, 0.50, 0.52, 0.54, 0.56, 0.58, 0.60, 0.62, 0.64, 0.66]
    private var passExploreIndex: Int
    private var pendingPass: [Int: (until: TimeInterval, target: String)] = [:]
    private(set) var passResults: [String: [Int]] = [:]
    /// Round 11: multiball traps — whether the cradle in hand is being held because another ball is loose, and how
    /// many such holds there were.
    private var trapHeld: [Bool]
    private var trapSince: [TimeInterval]
    /// The longest one trap is held. Without a limit, two balls cradled on flippers that share a button (the Lamplight's
    /// loft flipper and its lower right flipper) each kept the other "trapped" for the rest of the game.
    static let trapMaxSeconds: TimeInterval = 8
    private(set) var traps = 0
    private var nudgeTimes: [TimeInterval] = []
    private var nudgeCooldownUntil: TimeInterval = -1
    private(set) var lastNudgeAt: TimeInterval = -.infinity

    init(skill: PlaySkill, pass: PlayPass, flippers: [PlayRobotFlipper], ballRadius: CGFloat,
         returns: [String: [String: PlayReturn]] = [:], feedPolicies: [String: PlayLabFeeds.Policy] = [:],
         seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        self.returns = returns
        self.feedPolicies = LabOverrides.on("Lab.feedPolicy") ? feedPolicies : [:]
        self.skill = skill
        self.pass = pass
        self.flippers = flippers
        self.ballRadius = ballRadius
        var rng = LabRNG(seed: seed)
        self.passExploreIndex = Int.random(in: 0..<11, using: &rng)
        self.rng = rng
        trigger = Array(repeating: nil, count: flippers.count)
        holdUntil = Array(repeating: -1, count: flippers.count)
        decidedCatch = Array(repeating: nil, count: flippers.count)
        decidedBounce = Array(repeating: nil, count: flippers.count)
        modes = Array(repeating: .free, count: flippers.count)
        feederPick = Array(repeating: false, count: flippers.count)
        trapHeld = Array(repeating: false, count: flippers.count)
        trapSince = Array(repeating: 0, count: flippers.count)
        inlaneTarget = Array(repeating: nil, count: flippers.count)
        catchFromFeed = Array(repeating: false, count: flippers.count)
    }

    /// What the robot is doing (for the drain log).
    var modeName: String {
        switch modes.first(where: { !isFree($0) }) ?? .free {
        case .free: return "free"
        case .catching: return "catching"
        case .cradled: return "cradled"
        case .dropped: return "dropped"
        case .shooting: return "shooting"
        }
    }

    private func gauss(_ sigma: Double) -> Double {
        // Box–Muller
        let u1 = max(Double.random(in: 0..<1, using: &rng), 1e-9), u2 = Double.random(in: 0..<1, using: &rng)
        return sigma * sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }

    private static func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / max(dx * dx + dy * dy, 0.0001)))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// How far past a flipper's ends a ball can still be reached: tip radius + ball radius, 14 pt on the 18 pt-ball
    /// tables (ball r 9), scaled by the ball for a real-scale table (CHOMP!, ball r 15 → 23). With the fixed 14 the
    /// robot never flipped at balls coming down CHOMP!'s centre gap just past a tip (table agent's note, 2026-11-22).
    private var tipReach: CGFloat { 14 * ballRadius / 9 }

    /// The flipper's "zone": above it and within its reach, on its layer.
    private func inZone(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper, height: CGFloat) -> Bool {
        guard b.isUpper == f.upper, !b.isHeld, !b.onPlunger else { return false }
        let tip = f.restTip
        let minX = min(f.pivot.x, tip.x) - tipReach, maxX = max(f.pivot.x, tip.x) + tipReach
        return b.position.x >= minX && b.position.x <= maxX
            && b.position.y >= tip.y - 12 && b.position.y <= f.pivot.y + height
    }

    /// Round 4d/4e: a ball worth holding the flipper up for: anything over the flipper except a ball crossing low from
    /// the other flipper — that one used to raise the flipper too, and the raised tip clipped it into the drain (run 6's
    /// repeated (251, 283) drains).
    private func catchable(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper) -> Bool {
        let tip = f.restTip
        let lo = min(f.pivot.x, tip.x), hi = max(f.pivot.x, tip.x)
        let span = (lo - tipReach)...(hi + tipReach)
        guard span.contains(b.position.x) else { return false }
        // Round 4e: only the crossing ball is refused — low (below pivot height + 20) and moving in from the tip side
        // at speed. Inlane feeds (slow, at the pivot end) and balls dropping from above are caught as before.
        return !isCrossing(b, f) && b.velocity.dy < 80
    }

    /// A ball coming across low and fast from the other flipper's side (round 4e's crossing ball; round 9's dead-bounce
    /// candidate).
    private func isCrossing(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper) -> Bool {
        let towardPivot = f.pointsLeft ? b.velocity.dx > 0 : b.velocity.dx < 0
        let low = b.position.y < f.pivot.y + 20
        return low && towardPivot && abs(b.velocity.dx) > 200 && abs(b.velocity.dx) > abs(b.velocity.dy)
    }

    /// Round 9: is a dead bounce the better play for a crossing ball at flipper i? Yes when the OTHER lower flipper
    /// has the table's most wanted shot and this one doesn't (the bounce delivers the ball there), or when the ball
    /// is too fast to catch anyway (a flip would only clip it off the raised tip).
    private func bounceWorthIt(_ i: Int, ball b: PlayRobotView.Ball, wanted: [String]) -> Bool {
        if hypot(b.velocity.dx, b.velocity.dy) >= 1100 { return true }
        guard let want = wanted.first,
              let other = flippers.indices.first(where: { $0 != i && !flippers[$0].upper }) else { return false }
        let mine = flippers[i].shots(for: pass).contains { $0.name == want }
        let theirs = flippers[other].shots(for: pass).contains { $0.name == want }
        return theirs && !mine
    }

    /// While catching: the ball is still over the flipper (not past the tip into the gap, not gone).
    /// Round 9c′: the outcome of the most recent feed raise (1 caught, 2 launched, 3 dropped).
    private func resolveRaise(_ outcome: Double) {
        if let i = raiseLog.indices.last, raiseLog[i][2] == 0 { raiseLog[i][2] = outcome }
    }

    /// Round 9c: a feed still coming down the inlane toward this flipper (above the pivot on the inlane side).
    /// 2026-12-10 (`Lab.feedSight`): a ball still out in the inlane that is a feed for this flipper — on the inlane side
    /// of the pivot, above it, coming down toward the tip, within 130 pt and under 1200 pt/s (the first-sight test
    /// itself). `tracked`: a feed already chosen for is followed until it reaches the ordinary zone.
    private func feedInSight(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper, tracked: Bool) -> Bool {
        guard b.isUpper == f.upper, !b.isHeld, !b.onPlunger else { return false }
        let inlaneSide = f.pointsLeft ? b.position.x > f.pivot.x + 4 : b.position.x < f.pivot.x - 4
        guard inlaneSide, b.position.y > f.pivot.y + 8, b.position.y < f.pivot.y + 140, b.velocity.dy < 0 else { return false }
        guard hypot(b.position.x - f.pivot.x, b.position.y - f.pivot.y) < 130 else { return false }
        if tracked { return true }
        let towardTip = f.pointsLeft ? b.velocity.dx < 0 : b.velocity.dx > 0
        return towardTip && hypot(b.velocity.dx, b.velocity.dy) < 1200
    }

    private func feedComing(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper) -> Bool {
        let inlaneSide = f.pointsLeft ? b.position.x > f.pivot.x : b.position.x < f.pivot.x
        return b.isUpper == f.upper && !b.isHeld && inlaneSide && abs(b.position.x - f.pivot.x) < 140
            && b.position.y > f.pivot.y - 10 && b.position.y < f.pivot.y + 160
    }

    private func overFlipper(_ b: PlayRobotView.Ball, _ f: PlayRobotFlipper) -> Bool {
        let tip = f.restTip
        let lo = min(f.pivot.x, tip.x), hi = max(f.pivot.x, tip.x)
        let span = f.pointsLeft ? (lo + 4)...(hi + tipReach) : (lo - tipReach)...(hi - 4)
        return b.isUpper == f.upper && !b.isHeld && span.contains(b.position.x) && b.position.y > tip.y - 12
            && b.position.y < f.pivot.y + 160
    }

    func step(_ view: PlayRobotView) -> PlayRobotCommand {
        var cmd = PlayRobotCommand()
        let now = view.now
        lit = view.lit
        var pressed = Array(repeating: false, count: flippers.count)

        // The plunger: pull after a moment, with this player's habit.
        if view.balls.contains(where: { $0.onPlunger }) {
            if plungeAt == nil { plungeAt = now + Double.random(in: 0.5...1.2, using: &rng) }
            if let at = plungeAt, now >= at {
                plungeAt = nil
                if sweepPower == nil, skill.aims, let p = view.skillPlunge {
                    // Round 7b: go for the ringed lane. The window per lane is ~0.02 of the pull; the expert's hand is
                    // steadier than the advanced player's.
                    let sigma: CGFloat = skill.style == .expert ? 0.01 : 0.02
                    let u1 = CGFloat.random(in: 0.0001...1, using: &rng), u2 = CGFloat.random(in: 0...1, using: &rng)
                    let noise = sigma * (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
                    cmd.plunge = min(1, max(0.1, p + noise))
                    cmd.skillPlunge = true
                } else {
                    cmd.plunge = sweepPower ?? skill.plungePower(&rng)
                }
            }
        } else {
            plungeAt = nil
        }
        if sweepPower != nil { return cmd }   // round 7a: the plunge sweep never flips

        let free = view.balls.filter { !$0.isHeld && !$0.onPlunger }
        let lowerFree = free.filter { !$0.isUpper }

        // The aimed-shot state machine, one per flipper (2026-12-06; one ball at a time unless the expert's two-ball
        // play is on).
        for i in flippers.indices {
        switch modes[i] {
        case .free:
            break
        case .catching(_, let since, let steadySince):
            let f = flippers[i]
            pressed[i] = true
            let near = free.first(where: { $0.isUpper == f.upper && hypot($0.position.x - f.cradle.x, $0.position.y - f.cradle.y) < 26 })
            if let b = near, hypot(b.velocity.dx, b.velocity.dy) < LabOverrides.cg("Lab.cradleStill", f.cradleStillSpeed) {
                let s = steadySince ?? now
                if now - s >= 0.3 {
                    catches += 1
                    if catchFromFeed[i] { feeds["caught", default: 0] += 1; catchFromFeed[i] = false; resolveRaise(1) }
                    let (target, delay) = pickShot(f, wanted: view.wanted)
                    feederPick[i] = pickedFeeder
                    modes[i] = .cradled(flipper: i, dropAt: now + Double.random(in: 0.4...1.0, using: &rng),
                                    target: target, delay: delay)
                } else {
                    modes[i] = .catching(flipper: i, since: since, steadySince: s)
                }
            } else if now - since > Double(LabOverrides.cg("Lab.catchSeconds", CGFloat(f.catchSeconds))) || !free.contains(where: { overFlipper($0, f) || (catchFromFeed[i] && feedComing($0, f)) }) {
                if catchFromFeed[i] {
                    // Round 9b⁗: a feed raise that didn't settle — was the ball thrown up the table (the crook-press
                    // shape) or did it just roll off / time out?
                    let b = lowerFree.min(by: { hypot($0.position.x - f.cradle.x, $0.position.y - f.cradle.y)
                                                < hypot($1.position.x - f.cradle.x, $1.position.y - f.cradle.y) })
                    let launched = b.map { $0.position.y > f.pivot.y + 80 || $0.velocity.dy > 100 } ?? false
                    feeds[launched ? "launched" : "dropped", default: 0] += 1
                    catchFromFeed[i] = false
                    resolveRaise(launched ? 2 : 3)
                }
                modes[i] = .free
            } else {
                modes[i] = .catching(flipper: i, since: since, steadySince: nil)
            }
        case .cradled(_, let dropAt, let target, let delay):
            // Round 11: multiball sense. The expert keeps the trapped ball while another lower ball is loose — the
            // other flipper plays that one — unless the table's most wanted shot is this flipper's. On release the
            // shot is picked afresh (the table may have moved on while the ball waited).
            let f = flippers[i]
            // A ball lying still in another flipper's cradle isn't loose: it is trapped too (this flipper's button may
            // be the one holding it up), and nothing will ever play it while this one waits.
            let anotherLoose = lowerFree.contains { b in
                hypot(b.position.x - f.cradle.x, b.position.y - f.cradle.y) > 40
                    && !flippers.contains { g in
                        hypot(b.position.x - g.cradle.x, b.position.y - g.cradle.y) < 26 && hypot(b.velocity.dx, b.velocity.dy) < 60
                    }
            }
            let wantedHere = view.wanted.first.map { w in f.shots(for: pass).contains { $0.name == w } } ?? false
            let trapSpent = trapHeld[i] && now - trapSince[i] > Self.trapMaxSeconds
            // Two-ball play: one shot at a time. Wait while another flipper is shooting, and with two balls held the
            // flipper that has the wanted shot goes first (then the lower index).
            func hasWanted(_ k: Int) -> Bool {
                view.wanted.first.map { w in flippers[k].shots(for: pass).contains { $0.name == w } } ?? false
            }
            let otherFiring = modes.indices.contains { $0 != i && isFiring(modes[$0]) }
            let otherFirst = modes.indices.contains { k in
                k != i && isCradled(modes[k]) && (hasWanted(k) != wantedHere ? hasWanted(k) : k < i)
            }
            let trapWait = skill.trapsInMultiball && anotherLoose && !wantedHere
            let pairWait = (skill.playsTwoBalls || skill.trapsInMultiball) && (otherFiring || otherFirst)
            if (trapWait || pairWait), !trapSpent {
                if trapWait && !trapHeld[i] { trapHeld[i] = true; trapSince[i] = now; traps += 1 }
                pressed[i] = true
                modes[i] = .cradled(flipper: i, dropAt: max(dropAt, now + 0.3), target: target, delay: delay)
            } else if now >= dropAt {
                var (target, delay) = (target, delay)
                if trapHeld[i] { trapHeld[i] = false; (target, delay) = pickShot(f, wanted: view.wanted); feederPick[i] = pickedFeeder }
                modes[i] = .dropped(flipper: i, flipAt: now + max(0.05, delay + gauss(skill.timingSigma)), target: target)
            } else {
                pressed[i] = true
            }
        case .dropped(_, let flipAt, let target):
            if now >= flipAt {
                pressed[i] = true
                if target.hasPrefix("pass@") {
                    // Round 10: a pass, scored by the robot itself (did the other flipper get it?), not as an aim.
                    passResults[target, default: [0, 0]][0] += 1
                    if let j = flippers.indices.first(where: { $0 != i && !flippers[$0].upper }) {
                        pendingPass[j] = (now + 3, target)
                    }
                } else if target != "none" {                    // a flipper with no shots just flips
                    cmd.aimedAt = target; cmd.aimedFrom = i
                    if feederPick[i] {
                        // A feeder: also scored by the robot itself, like a pass — did the other flipper get the ball?
                        cmd.feeder = true
                        passResults["feed>" + target, default: [0, 0]][0] += 1
                        if let j = flippers.indices.first(where: { $0 != i && !flippers[$0].upper && flippers[$0].name != "upper" }) {
                            pendingPass[j] = (now + 8, "feed>" + target)
                        }
                    }
                }
                feederPick[i] = false
                modes[i] = .shooting(flipper: i, until: now + 0.35)
            }
        case .shooting(_, let until):
            if now < until { pressed[i] = true } else { modes[i] = .free }
        }
        }

        // Round 10: did the pass arrive? Made when the ball is caught by, or settles over, the other flipper in time.
        for (flipperIdx, pp) in pendingPass {
            let f = flippers[flipperIdx]
            var caught = false
            if case .catching = modes[flipperIdx] { caught = true }
            if case .cradled = modes[flipperIdx] { caught = true }
            let slowEnough: CGFloat = pp.target.hasPrefix("feed>") ? .infinity : 160    // a feeder only has to arrive
            if caught || lowerFree.contains(where: { inZone($0, f, height: 60) && hypot($0.velocity.dx, $0.velocity.dy) < slowEnough }) {
                passResults[pp.target, default: [0, 0]][1] += 1
                pendingPass.removeValue(forKey: flipperIdx)
            } else if now > pp.until {
                pendingPass.removeValue(forKey: flipperIdx)
            }
        }

        // Reactive flips (and starting a catch) for every flipper not busy with an aimed shot.
        // A flipper may start a catch when nothing else is going on — or, in the expert's two-ball play, while every
        // other busy flipper is only HOLDING a ball on a different button (an upper flipper never joins in).
        func noneBusy() -> Bool { modes.allSatisfy { isFree($0) } }
        func canStart(_ i: Int) -> Bool {
            guard isFree(modes[i]) else { return false }
            let others = modes.indices.filter { $0 != i && !isFree(modes[$0]) }
            if others.isEmpty { return true }
            return (skill.playsTwoBalls || skill.trapsInMultiball) && !flippers[i].upper
                && others.allSatisfy { isCradled(modes[$0]) && flippers[$0].rightButton != flippers[i].rightButton }
        }
        for (i, f) in flippers.enumerated() where isFree(modes[i]) {
            if now < holdUntil[i] { pressed[i] = true; continue }
            // 2026-12-10: the zone starts only a ball and a half outside the pivot, so a ball rolling in along the
            // inlane was first seen ~40 pt from the pivot (70–86% of feeds on Grand Tour and Grey Invasion) — inside the
            // 55 pt a raise needs, so most feeds were flipped at blind instead of cradled. The robot now also looks
            // up the inlane (`feedInSight`), so first sight comes while the feed is still on its way: expert raises on
            // feeds 13 → 84% on Grand Tour, 8 → 83% on Grey Invasion, ~95% of raises cradled; from Saturn on Grand Tour,
            // Saturn visited 2 → 24 of 24 games. How often each skill cradles such a feed is `feedCradleChance`.
            // `-override "Lab.feedSight=0"` is the old view.
            let farSight = !f.upper && LabOverrides.on("Lab.feedSight")
            let approaching = free.filter { (inZone($0, f, height: 140) || (farSight && feedInSight($0, f, tracked: inlaneTarget[i] != nil)))
                                            && $0.velocity.dy < 80 }
            guard let b = approaching.min(by: { $0.position.y < $1.position.y }) else {
                trigger[i] = nil
                decidedCatch[i] = nil
                decidedBounce[i] = nil
                inlaneTarget[i] = nil
                continue
            }
            // Round 9: the dead bounce. A ball coming across low and fast is left to hit the resting flipper and
            // bounce to the other side — hands off this flipper until the ball has left its zone.
            if skill.deadBounces, !f.upper, noneBusy(), decidedBounce[i] == nil {
                let bounce = isCrossing(b, f) && bounceWorthIt(i, ball: b, wanted: view.wanted)
                decidedBounce[i] = bounce
                if bounce { bounces += 1 }
            }
            if decidedBounce[i] == true {
                trigger[i] = nil
                decidedCatch[i] = nil
                continue
            }
            // Round 9b: the live catch. An inlane feed — a slow ball near the face, rolling from the pivot end toward
            // the tip. The inlane Shot Lab (round 15) measured it: a press with the ball in the crook (< 30 pt from
            // the pivot) lifts it weakly and it falls back down the middle (held up, the flipper then leaves the gap
            // open: the "library · 1105" drains); a flip with the ball 30–75 pt out makes the shot whose window it is
            // in; past ~80 pt it is off the tip. So: hands off until the ball reaches the chosen window, then flip.
            // 9b″: a feed is known by where it comes from — above the pivot on the inlane side, dropping toward the
            // tip (it arrives at ~850 pt/s down the slant); `proj` is the ball's projection along the resting face,
            // negative in the crook, growing as it rolls out (its distance from the pivot shrinks first, so it can't
            // be the trigger). Dribbling balls already on the face don't qualify and keep the old reactive flip.
            let along = hypot(b.position.x - f.pivot.x, b.position.y - f.pivot.y)
            let proj = ((b.position.x - f.pivot.x) * (f.restTip.x - f.pivot.x) + (b.position.y - f.pivot.y) * (f.restTip.y - f.pivot.y))
                / max(f.length, 1)
            let towardTip = f.pointsLeft ? b.velocity.dx < 0 : b.velocity.dx > 0
            let inlaneSide = f.pointsLeft ? b.position.x > f.pivot.x + 4 : b.position.x < f.pivot.x - 4
            let fromInlane = inlaneSide && b.position.y > f.pivot.y + 8 && b.velocity.dy < 0
            if inlaneTarget[i] == nil, !f.upper, fromInlane, towardTip, along < 130, hypot(b.velocity.dx, b.velocity.dy) < 1200 {
                // First sight of a feed: choose the window (the table's wanted shot if this flipper has one for a
                // feed, else the first measured one), and turn this player's timing error into distance along the
                // face (the ball rolls out at ~450 pt/s there). Windows under 30 pt are the crook: never used.
                // 9b‴: live-flip only at the table's WANTED shot when this flipper has a feed window for it; a catcher
                // otherwise raises at the cradle point (38 pt, past the crook) and holds — the normal catch — and the
                // rest flip at mid-face.
                // 9c (the hold Shot Lab): a raise made while the ball is still 40+ pt out — coming down the inlane onto
                // an already-raised flipper — cradles every time; a raise once it is in the crook or on the face
                // launches it. So a catcher raises NOW, on first sight, while the feed is at least 45 pt out, and the
                // catch roll comes before the live aim (a player cradles a feed and shoots from the cradle).
                let windows = f.inlane(for: pass).filter { $0.lo >= 30 }
                // 9d: live-aim at the highest-priority active goal/lit shot that has an inlane window on this flipper.
                let goalSet = view.lit ?? (view.wanted.first.map { Set([$0]) } ?? [])
                let pick = view.wanted
                    .first(where: { name in goalSet.contains(name) && windows.contains(where: { $0.name == name }) })
                    .flatMap { name in windows.first(where: { $0.name == name }) }
                let noise = CGFloat(gauss(skill.timingSigma)) * 450
                let calm = lowerFree.count == 1 || skill.playsTwoBalls || skill.trapsInMultiball
                let feedSpeed = hypot(b.velocity.dx, b.velocity.dy)
                let couldCatch = canStart(i) && skill.catchChance > 0 && calm
                // A feed seen out in the inlane (Lab.feedSight) is cradled at the skill's own rate.
                let seenFar = farSight && !inZone(b, f, height: 140)
                let policy = feedPolicies[f.name]                  // 2026-12-11: Lab.feedPolicy
                let catchRoll = couldCatch && Double.random(in: 0..<1, using: &rng) < skill.catchChance
                    && (!seenFar || Double.random(in: 0..<1, using: &rng) < skill.feedCradleChance(policy: policy))

                let sight = { (branch: Double) -> [Double] in
                    [Double(along), Double(feedSpeed), branch, couldCatch ? 1 : 0, catchRoll ? 1 : 0, Double(i), now, seenFar ? 1 : 0]
                }
                // 9c″ (sweep 10-30, all four tables): raises on feeds under 900 pt/s were caught 117 / launched 8 /
                // dropped 18; at 900+ caught 7 / launched 41 / dropped 29 — a raise on first sight drains a hot feed.
                // 9d (holdfast Shot Lab, 1000 pt/s): held up early, a hot feed drains every time; raised with the
                // ball ~60–79 pt out it cradles about half the time and the rest stays in play. So a hot feed gets a
                // timed raise at ~70 pt (below).
                if catchRoll, feedSpeed >= 900, along > 80 {
                    let at = min(85, max(55, 70 + CGFloat(gauss(skill.timingSigma)) * feedSpeed))
                    inlaneTarget[i] = ("hotcatch", at)
                    sightLog.append(sight(1))
                } else if catchRoll, along >= 55, feedSpeed < LabOverrides.cg("Lab.feedCatchSpeed", f.feedCatchSpeed) {
                    // 9c′: 55 (was 45) — the lab cradles from 40 pt, but a 60 Hz feed moves 14–20 pt a frame and the
                    // flipper has to get up, so the press has to be decided with margin.
                    modes[i] = .catching(flipper: i, since: now, steadySince: nil)
                    catchFromFeed[i] = true
                    feeds["raise", default: 0] += 1
                    raiseLog.append([Double(along), Double(hypot(b.velocity.dx, b.velocity.dy)), 0])
                    sightLog.append(sight(0))
                    pressed[i] = true
                    trigger[i] = nil
                    decidedCatch[i] = nil
                    continue
                } else if let w = pick, skill.aims || Double.random(in: 0..<1, using: &rng) < skill.aimChance {
                    inlaneTarget[i] = (w.name, (w.lo + w.hi) / 2 + noise)
                    sightLog.append(sight(2))
                } else {
                    inlaneTarget[i] = ("none", 42 + noise)         // mid-face, clear of the crook (no aim)
                    sightLog.append(sight(3))
                }
            }
            if let t = inlaneTarget[i], t.name == "hotcatch" {
                // 9d: the timed raise for a hot feed — hands off until the ball is ~70 pt out, then raise and hold.
                if !fromInlane || !towardTip {
                    inlaneTarget[i] = nil                           // it left the inlane (bounced off, or past)
                } else if along <= t.along, canStart(i) {
                    modes[i] = .catching(flipper: i, since: now, steadySince: nil)
                    catchFromFeed[i] = true
                    feeds["raise", default: 0] += 1
                    raiseLog.append([Double(along), Double(hypot(b.velocity.dx, b.velocity.dy)), 0])
                    pressed[i] = true
                    inlaneTarget[i] = nil
                    trigger[i] = nil
                    decidedCatch[i] = nil
                    continue
                } else {
                    trigger[i] = nil
                    decidedCatch[i] = nil
                    continue
                }
            }
            if let t = inlaneTarget[i] {
                if !towardTip || b.velocity.dy > 200 || proj > 95 {
                    inlaneTarget[i] = nil                           // the feed is over (bounced off, past the tip)
                } else if proj >= t.along {
                    holdUntil[i] = now + 0.22
                    pressed[i] = true
                    liveCatches += 1
                    feeds[t.name == "none" ? "none" : "aim", default: 0] += 1
                    if t.name != "none" && t.name != "catch" { cmd.aimedAt = t.name; cmd.aimedFrom = i }
                    inlaneTarget[i] = nil
                    trigger[i] = nil
                    decidedCatch[i] = nil
                    continue
                } else {
                    trigger[i] = nil                                // hands off: the ball is still in the crook
                    decidedCatch[i] = nil
                    continue
                }
            }
            // A catch? Only one lower ball in play, not too fast, and nothing else going on.
            if canStart(i), decidedCatch[i] == nil {
                let calm = f.upper || lowerFree.count == 1 || skill.playsTwoBalls || skill.trapsInMultiball   // round 11: the expert traps
                decidedCatch[i] = calm && hypot(b.velocity.dx, b.velocity.dy) < 1100 && catchable(b, f)
                    && Double.random(in: 0..<1, using: &rng) < skill.catchChance
            }
            if canStart(i), decidedCatch[i] == true {
                modes[i] = .catching(flipper: i, since: now, steadySince: nil)
                catchFromFeed[i] = false
                pressed[i] = true
                decidedCatch[i] = nil
                continue
            }
            // Flip when the ball is about to reach the flipper, give or take this player's timing.
            if trigger[i] == nil { trigger[i] = max(0, 0.025 + gauss(skill.timingSigma)) }
            let d = Self.distance(b.position, toSegment: f.pivot, f.restTip) - ballRadius - 8
            let speed = max(40, hypot(b.velocity.dx, b.velocity.dy))
            var ttc = Double(max(0, d) / speed)
            // A ball falling just past the tip (into the centre gap) is only reachable by the tip in mid-stroke, near
            // pivot height — well above the resting tip. Measured on CHOMP! (2026-11-22): the rule above pressed when
            // such a ball was level with the resting tip, and 59–88% of those were lost. With a tip lead (seconds;
            // `-override "Lab.tipLead=0.04"`, 0 = off) the press comes that long before the ball reaches pivot height.
            let tipLead = Double(LabOverrides.cg("Lab.tipLead", CGFloat(f.tipLead)))
            let pastTip = (b.position.x - f.restTip.x) * (f.pointsLeft ? -1 : 1)
            if tipLead > 0, pastTip > 0, b.velocity.dy < -40 {
                let toPivotHeight = Double(max(0, b.position.y - ballRadius - f.pivot.y) / -b.velocity.dy)
                ttc = min(ttc, max(0, toPivotHeight - tipLead))
            }
            if ttc <= trigger[i] ?? 0 {
                holdUntil[i] = now + 0.22
                pressed[i] = true
                trigger[i] = nil
                decidedCatch[i] = nil
                if Double.random(in: 0..<1, using: &rng) < skill.flailChance {
                    for j in flippers.indices where j != i { holdUntil[j] = now + 0.22 }
                }
            }
        }

        for (i, f) in flippers.enumerated() where pressed[i] {
            if f.rightButton { cmd.right = true } else { cmd.left = true }
        }

        // Round 6a: lane changes. A ball heading into the top lanes toward a LIT lane while another is dark: tap the
        // button that brings a dark lane under it (left shifts the lit pattern one lane left, right one lane right),
        // the fewer taps the better, one tap every 0.3 s. Only when no ball is anywhere near the flippers (the tap
        // flips a lower flipper too) and the robot isn't mid-shot — the way a player picks the moment.
        if now < laneTapUntil {
            if laneTapRight { cmd.right = true } else { cmd.left = true }
        } else if let lanes = view.lanes, skill.changesLanes, noneBusy(), now >= laneCooldownUntil,
                  lanes.xs.count == lanes.lit.count, lanes.xs.count >= 2, lanes.lit.contains(false),
                  !pressed.contains(true) {
            let lowY = (flippers.map(\.pivot.y).max() ?? 220) + 260
            if lowerFree.allSatisfy({ $0.position.y > lowY }),
               let b = lowerFree.first(where: { ball in
                   let dy = ball.position.y - lanes.y
                   let toward = (dy > 0 && ball.velocity.dy < -40) || (dy < 0 && ball.velocity.dy > 40)
                   return toward && abs(dy) < 170 && ball.position.x > lanes.xs.min()! - 24 && ball.position.x < lanes.xs.max()! + 24
               }) {
                let n = lanes.xs.count
                let i = lanes.xs.indices.min(by: { abs(lanes.xs[$0] - b.position.x) < abs(lanes.xs[$1] - b.position.x) })!
                if lanes.lit[i] {
                    // Taps of the left button needed until the lane under the ball is dark, and of the right button.
                    let leftTaps = (1..<n).first(where: { !lanes.lit[(i + $0) % n] }) ?? n
                    let rightTaps = (1..<n).first(where: { !lanes.lit[((i - $0) % n + n) % n] }) ?? n
                    laneTapRight = rightTaps < leftTaps
                    laneTapUntil = now + 0.06
                    laneCooldownUntil = now + 0.3
                    laneTaps += 1
                    cmd.laneTap = true
                    if laneTapRight { cmd.right = true } else { cmd.left = true }
                }
            }
        }

        // Round 8b: the nudge.
        if skill.aims, LabOverrides.on("Lab.nudge"), let direction = nudgeDecision(lowerFree, now: now) { cmd.nudge = direction }
        return cmd
    }

    /// Round 8b: a free lower ball on its way out gets a shove. Down the outlane side of a flipper, above the lane
    /// guide (where the ball still chooses between the outlane and the inlane): toward the centre. Into the centre
    /// gap, slowly: back toward the nearer flipper, straight up when it's dead centre. Both aiming players react
    /// near the guide and wait 1.5 s between nudges; the advanced can tilt, the expert never makes the third nudge in 3 s.
    private func nudgeDecision(_ lowerFree: [PlayRobotView.Ball], now: TimeInterval) -> Nudge.Direction? {
        guard now >= nudgeCooldownUntil else { return nil }
        guard let left = flippers.first(where: { $0.name == "left" }),
              let right = flippers.first(where: { $0.name == "right" }) else { return nil }
        let py = max(left.pivot.y, right.pivot.y)
        let centreX = (left.restTip.x + right.restTip.x) / 2
        let gapHalf = max(0, (right.restTip.x - left.restTip.x) / 2 - ballRadius)
        // 2026-12-08: the expert now nudges by the advanced player's rules (reacts from 340 pt up, not with two balls
        // loose, 1.5 s between nudges); it keeps only its tilt guard. Its own rules (460 pt, in multiball, 0.6 s) cost
        // it balls — 60 expert games an arm, headless: The Lamplight drains/min 1.12 → 0.45, Grey Invasion 1.25 → 1.07,
        // Cthulhu mean score 154M → 203M, Monsoon and Grand Tour no difference. The old rules for a measurement:
        // `-override "Lab.expertNudgeReach=460,Lab.expertNudgeCooldown=0.6,Lab.expertNudgeMulti=1"`.
        let expert = skill.style == .expert
        let outlaneTop: CGFloat = expert ? LabOverrides.cg("Lab.expertNudgeReach", 340) : 340  // above py: how early the player reacts
        // 8b′: nobody nudges with two balls loose (the expert did until 2026-12-08).
        if !(expert && LabOverrides.on("Lab.expertNudgeMulti", false)), lowerFree.count > 1 { return nil }
        var choice: Nudge.Direction?
        for b in lowerFree where b.velocity.dy < -30 {
            let x = b.position.x, y = b.position.y
            // 8b′: the outlane proper only (x more than 110 pt outside a pivot — the inlane is nearer the flipper and a
            // shove there just skips the ball off the tip), from the guide post's height up.
            if y > py + 240, y < py + outlaneTop {
                if x < left.pivot.x - 110 { choice = .right; break }       // the left outlane
                if x > right.pivot.x + 110 { choice = .left; break }       // the right outlane
            }
            if y > py - 30, y < py + 60, abs(x - centreX) < gapHalf, hypot(b.velocity.dx, b.velocity.dy) < 220 {
                choice = abs(x - centreX) < 10 ? .up : (x < centreX ? .left : .right)
                break
            }
        }
        guard let direction = choice else { return nil }
        if skill.style == .expert {
            nudgeTimes = nudgeTimes.filter { now - $0 < Nudge.window }
            if nudgeTimes.count >= Nudge.tiltAt - 1 { return nil }         // the next one would tilt
            nudgeTimes.append(now)
        }
        nudgeCooldownUntil = now + (expert ? Double(LabOverrides.cg("Lab.expertNudgeCooldown", 1.5)) : 1.5)
        nudges += 1
        lastNudgeAt = now
        return direction
    }

    /// The shot to try from a cradle: the most wanted one this flipper has (if they aim), else one at random.
    private func pickShot(_ f: PlayRobotFlipper, wanted: [String]) -> (String, Double) {
        let shots = f.shots(for: pass)
        pickedFeeder = false
        if skill.aims || Double.random(in: 0..<1, using: &rng) < skill.aimChance {
            // 2026-11-29, the feeder. Something is lit, none of it from this flipper, and the other lower flipper has a
            // lit shot: shoot whichever of this flipper's shots most often brings the ball back to THAT flipper (the
            // table's measured returns: at least half the time, from at least 20 flips), instead of a lesser shot that
            // returns here. `-override "Lab.feeder=0"` turns it off.
            if skill.usesFeeders, LabOverrides.on("Lab.feeder"), f.name == "left" || f.name == "right", let lit, !lit.isEmpty,
               !shots.contains(where: { lit.contains($0.name) }),
               let other = flippers.first(where: { $0.name != f.name && ($0.name == "left" || $0.name == "right") }),
               other.shots(for: pass).contains(where: { lit.contains($0.name) }) {
                let feeders = shots.compactMap { s -> (name: String, delay: Double, worth: Double)? in
                    guard let r = returns[f.name]?[s.name], r.n >= 20, r.other >= 0.5 else { return nil }
                    return (s.name, s.delay, r.other - r.drain)
                }
                if let best = feeders.max(by: { $0.worth < $1.worth }) {
                    pickedFeeder = true
                    return (best.name, best.delay)
                }
            }
            // Round 10: the post pass. Only attempt a risky pass when NO lit shot is reachable from this flipper;
            // if a lit shot is already sitting on this flipper, take it instead of passing across the drain gap.
            let hasLitHere = lit.map { l in !l.isEmpty && shots.contains(where: { l.contains($0.name) }) } ?? false
            if skill.passes, !f.upper, !hasLitHere, let w = wanted.first, !shots.contains(where: { $0.name == w }),
               let other = flippers.first(where: { $0.name != f.name && !$0.upper }),
               other.shots(for: pass).contains(where: { $0.name == w }) {
                // 2026-11-22: `-override "Lab.passExplore=1"` measures the pass instead of playing it: every pass takes
                // the next delay of a wide ladder in turn and is tallied per delay AND flipper ("pass@0.58/left"), so a
                // run shows which delay passes from which flipper on this table (the 0.52–0.56 ladder was a guess:
                // 18–29% made on the four older tables).
                if LabOverrides.on("Lab.passExplore", false) {
                    let d = PlayRobot.passExploreLadder[passExploreIndex % PlayRobot.passExploreLadder.count]
                    passExploreIndex += 1
                    return ("pass@" + String(format: "%.2f", d) + "/" + f.name, d)
                }
                if let d = f.passDelay(for: pass) { return ("pass@" + String(format: "%.2f", d), d) }
                if LabOverrides.cg("Lab.postPass", 0) > 0 {      // set explicitly: the old guessed ladder, for A/B runs
                    let d = nextPassDelay()
                    return ("pass@" + String(format: "%.2f", d), d)
                }
            }
            if LabOverrides.on("Lab.riskPick"), let rMap = returns[f.name] {
                let candidates: [(name: String, delay: Double)]
                if let lit, !lit.isEmpty {
                    candidates = wanted.compactMap { w in lit.contains(w) ? shots.first(where: { $0.name == w }) : nil }
                } else {
                    candidates = wanted.compactMap { w in shots.first(where: { $0.name == w }) }
                }
                if candidates.count >= 2, let first = candidates.first,
                   let rFirst = rMap[first.name], rFirst.n >= 20 {
                    let safer = candidates.dropFirst().filter { c in
                        guard let rc = rMap[c.name], rc.n >= 20 else { return false }
                        return rFirst.drain - rc.drain > 0.05
                    }.min { (rMap[$0.name]?.drain ?? 1) < (rMap[$1.name]?.drain ?? 1) }
                    if let safer { return safer }
                }
                if let first = candidates.first { return first }
            }
            for w in wanted { if let s = shots.first(where: { $0.name == w }) { return (s.name, s.delay) } }
        }
        // No cradle shots from this flipper (Monsoon's upper flipper: the Shot Lab found only slivers there): just flip
        // it off the cradle somewhere, as a player would, without scoring an aim.
        let s = shots.randomElement(using: &rng) ?? (name: "none", delay: Double.random(in: 0.28...0.42, using: &rng))
        return (s.name, s.delay)
    }
}

extension PlayRobot {
    /// Round 10: the pass delay to try next — each rung of the ladder twice, then the one with the best rate.
    fileprivate func nextPassDelay() -> Double {
        let ladder = PlayRobot.passLadder
        func stats(_ d: Double) -> [Int] { passResults["pass@" + String(format: "%.2f", d)] ?? [0, 0] }
        if let d = ladder.first(where: { stats($0)[0] < 2 }) { return d }
        func rate(_ d: Double) -> Double { let s = stats(d); return s[0] > 0 ? Double(s[1]) / Double(s[0]) : 0 }
        return ladder.max(by: { rate($0) < rate($1) }) ?? 0.54
    }
}

// MARK: - Records

/// Something the watchdog caught.
nonisolated struct PlayIncident: Codable {
    let kind: String        // "stuck", "offTable", "heldTooLong", "atRest" (PlayLab.watchRests: its time is when it stopped)
    let x: Double
    let y: Double
    let upper: Bool
    let time: Double        // seconds into the game
    var flightFile: String? = nil   // 5-second 120 Hz flight-recorder dump beside the report
    var stop: LabStop? = nil        // what held the ball there (tools/lab_why.py says it in words)
}

/// One of a table's goals, as its How to Play describes it. The host reports `objective(name)` when it happens.
nonisolated struct PlayObjective: Codable {
    let name: String
    let text: String
}

/// The ball's path after one aimed flip: world points every other frame, until the shot resolves.
nonisolated struct PlayTrack: Codable {
    var flipper: String
    var target: String
    var outcome = "miss"            // "made" (the target's event came), "drain", or "miss"
    var at: Double                  // seconds into the game at the flip
    var points: [[Double]] = []     // [x, y], rounded
}

/// Round 4b: a ball lost — where it was last seen below the flipper pivots, what the robot was doing, how long it
/// had been in play. The report groups these to show WHY a skill drains (fast plunge returns, failed catches…).
nonisolated struct PlayDrain: Codable {
    var at: Double              // seconds into the game
    var x: Double               // the ball's x when last seen below the pivots, heading down
    var speed: Double           // its speed then (pt/s)
    var life: Double            // seconds since the last plunge (the ball's life, with one ball in play)
    var plunge: Double          // that plunge's power (0–1), -1 if no plunge was seen
    var mode: String            // the robot at the last sighting: free / catching / cradled / dropped / shooting
    /// Round 4c/4d: the ball's path over the ~4 s before it went out ([x, y, buttons] every 3rd frame; buttons 0 none,
    /// 1 left, 2 right, 3 both) and the shot events of the 4 s before (newest last), so the report can say what fed
    /// the drain and what the robot was holding.
    var path: [[Double]] = []
    var after: [String] = []
    /// Round 8b: the robot nudged within 1.5 s before the ball went.
    var nudged = false
    /// Optional 5-second 120 Hz flight-recorder dump (when `-lab-flight-drains 1` is set).
    var flightFile: String? = nil
}

/// 5-second high-resolution (120 Hz) flight-recorder ring buffer for PlayLab incidents and drains.
nonisolated struct FlightFrame: Codable {
    let t: Double           // seconds into the game (3 decimals)
    let b: Int              // buttons bitmask: 1 left, 2 right, 3 both
    let m: String           // robot mode (free / catching / cradled / dropped / shooting / you)
    /// Active balls: [x, y, vx, vy, upper(0/1), held(0/1)]
    let balls: [[Double]]
}

nonisolated struct FlightEvent: Codable {
    let t: Double
    let kind: String        // "shot", "banner", "aim", "nudge", "incident", "drain"
    let text: String
}

nonisolated struct FlightFlipper: Codable {
    let name: String
    let pivot: [Double]
    let length: Double
    let restAngle: Double
    let pointsLeft: Bool
    let rightButton: Bool
    let upper: Bool
}

nonisolated struct FlightDump: Codable {
    let table: String
    let date: String
    let skill: String
    let pass: String
    let gameIndex: Int
    let reason: String
    let at: Double
    let ballRadius: Double
    let flippers: [FlightFlipper]
    let frames: [FlightFrame]
    let events: [FlightEvent]
}

final class FlightRecorder {
    let windowSeconds: TimeInterval = 5.0
    private(set) var frames: [FlightFrame] = []
    private(set) var events: [FlightEvent] = []

    func reset() {
        frames.removeAll(keepingCapacity: true)
        events.removeAll(keepingCapacity: true)
    }

    func recordFrame(t: Double, buttons: Int, mode: String, balls: [PlayRobotView.Ball]) {
        let t3 = (t * 1000).rounded() / 1000
        let encoded: [[Double]] = balls.map { b in
            [(Double(b.position.x) * 10).rounded() / 10,
             (Double(b.position.y) * 10).rounded() / 10,
             Double(b.velocity.dx.rounded()),
             Double(b.velocity.dy.rounded()),
             b.isUpper ? 1 : 0,
             b.isHeld ? 1 : 0]
        }
        frames.append(FlightFrame(t: t3, b: buttons, m: mode, balls: encoded))
        let cutoff = t3 - windowSeconds
        while let first = frames.first, first.t < cutoff { frames.removeFirst() }
        while let first = events.first, first.t < cutoff { events.removeFirst() }
    }

    func recordEvent(t: Double, kind: String, text: String) {
        let t3 = (t * 1000).rounded() / 1000
        events.append(FlightEvent(t: t3, kind: kind, text: text))
        let cutoff = t3 - windowSeconds
        while let first = events.first, first.t < cutoff { events.removeFirst() }
    }
}

/// A screenshot the lab took.
nonisolated struct PlayCapture: Codable {
    let file: String                // relative to the run's folder beside the JSON
    let reason: String              // "objective:<name>", "incident:<kind>", "gameEnd"
    let at: Double                  // seconds into the game
}

/// `-lab-trace <file on the Mac>`: every step's exact ball state and every event as text, to find where two runs with the
/// same seed part (diff the two files). About 100 MB per hour of table time, so for a game or two.
nonisolated enum LabTrace {
    nonisolated(unsafe) private static let file: UnsafeMutablePointer<FILE>? =
        UserDefaults.standard.string(forKey: "lab-trace").flatMap { fopen($0, "w") }
    static var isOn: Bool { file != nil }
    private typealias Count = @convention(c) () -> UInt64
    private static func helper(_ name: String) -> Count? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: Count.self) }   // RTLD_DEFAULT
    }
    private static let order = helper("lab_fixed_physics_order"), missed = helper("lab_fixed_physics_missed")
    /// The order of the physics objects' addresses so far, and what the helper missed (tools/lab_fixed_physics.cpp).
    static var memory: String { order.map { "\(String($0(), radix: 16)) \(missed?() ?? 0)" } ?? "-" }
    static func line(_ text: @autoclosure () -> String) {
        guard let file else { return }
        fputs(text() + "\n", file)
    }
}

/// One robot game as two numbers (FNV-1a), to tell whether a run with the same seed played the same games again
/// (tools/playlab_replay_check.py): what happened and when (flips, plunges, nudges, shots, objectives, banners, drains,
/// the final score), and every ball's exact position and speed on every step.
nonisolated struct PlayFingerprint {
    private(set) var events = 0
    private var eventBits: UInt64 = 0xcbf2_9ce4_8422_2325
    private var stateBits: UInt64 = 0xcbf2_9ce4_8422_2325
    var eventHash: String { String(eventBits, radix: 16) }
    var stateHash: String { String(stateBits, radix: 16) }

    mutating func event(_ text: String, at t: Double) {
        events += 1
        LabTrace.line("\(t) \(text)")
        for b in text.utf8 { eventBits = (eventBits ^ UInt64(b)) &* 0x100_0000_01b3 }
        eventBits = (eventBits ^ UInt64(bitPattern: Int64((t * 1000).rounded()))) &* 0x100_0000_01b3
    }

    mutating func balls(_ balls: [PlayRobotView.Ball]) {
        if LabTrace.isOn {
            LabTrace.line("m \(LabTrace.memory)")
            LabTrace.line("· " + balls.map { "\($0.id):\($0.position.x),\($0.position.y),\($0.velocity.dx),\($0.velocity.dy)" }.joined(separator: " "))
        }
        for b in balls {
            for v in [b.position.x, b.position.y, b.velocity.dx, b.velocity.dy] {
                stateBits = (stateBits ^ Double(v).bitPattern) &* 0x100_0000_01b3
            }
        }
    }
}

/// One robot game.
nonisolated struct PlayGame: Codable {
    /// 2026-12-23: the game's place in the run's plan (1 = the first), and whether it had a launch of its own, which is
    /// what lets tools/lab_replay_game.py play it again without the games before it.
    var number = 0
    var ownLaunch = false
    /// 2026-12-22: the game's fingerprint (PlayFingerprint). Equal in two runs = the same game, event for event.
    var events = 0
    var eventHash = ""
    var stateHash = ""
    var skill: String
    var pass: String                    // "hz120" / "hz60"
    var physicsStepMs: Double
    var variant: String                 // what the host set up for this game ("" if nothing varies)
    var score = 0
    var seconds = 0.0
    var endedBy = ""                    // "gameOver" (balls gone) or "time" (the cap)
    var ballsPlayed = 0
    var catches = 0
    var laneTaps = 0                    // round 6a: flipper taps made to move the lit lanes under a ball
    var nudges = 0                      // round 8b: nudges the robot made
    var tilts = 0                       // round 8b: TILT banners (flippers dead for the rest of that ball)
    var bounces = 0                     // round 9: dead bounces (a crossing ball left to bounce off the resting flipper)
    var traps = 0                       // round 11: multiball traps (a cradle held while another ball was loose)
    var liveCatches = 0                 // round 9b: inlane feeds flipped on the fly at a measured window
    var feeds: [String: Int] = [:]      // round 9b⁗: aim / none / raise → caught / launched / dropped
    var feedSights: [[Double]] = []     // 2026-12-10: PlayRobot.sightLog — every inlane feed at first sight
    var feedRaises: [[Double]] = []     // round 9c′: per raise [along, speed, outcome 0/1 caught/2 launched/3 dropped]
    var banners: [String: Int] = [:]
    var shots: [String: Int] = [:]
    var aims: [String: [Int]] = [:]     // target → [tried, made]
    var objectives: [String: Double] = [:]      // objective → seconds into the game it was first reached
    var objectiveCounts: [String: Int] = [:]
    var extras: [String: Int] = [:]     // the host's own counters (requests, waves, regions…)
    /// 2026-11-28, playing with intent (hosts that give `playLabLit`). `intent`: every aimed flip sorted by what was
    /// lit at the flip — "lit" (went at a lit shot), "feeder" (shot to bring the ball to the other flipper),
    /// "upperFlipper" (an upper / loft flipper's flip at an unlit shot), "wrongFlipper" (something was lit but not from this flipper),
    /// "ignored" (this flipper had a lit shot and the flip went elsewhere), "nothingLit". `litGoals`: per shot
    /// [times it became lit, times made while lit, seconds from lit to made (summed), seconds lit (summed)].
    var intent: [String: Int] = [:]
    var litGoals: [String: [Double]] = [:]
    /// 2026-11-30 (hosts that give `playLabGoals`): per goal [times it became the first goal, seconds it was first].
    /// An aimed flip at a first-goal shot is counted as "goal" in `intent`.
    var goalTime: [String: [Double]] = [:]
    var incidents: [PlayIncident] = []
    var tracks: [PlayTrack] = []
    var captures: [PlayCapture] = []
    var drains: [PlayDrain] = []
    var plunges: [PlayPlunge] = []      // round 7a: the plunge sweep's record of every plunge (empty in normal runs)
    /// Plan 2 round 21: the whole game for the report's replay — every 0.1 s of table time "t,buttons,x,y,u,x,y,u…"
    /// (u 1 = on a ramp/loft; buttons 1 left, 2 right, 3 both), frames joined by ";".
    var replay: String?
    /// 2027-01-01 (`-playlab-timeline 1`): every shot event in order, "seconds name", so tools/playlab_rooms.py can follow
    /// the ball from room to room. Left out of normal runs.
    var timeline: [String]?
}

/// Round 7a: what one plunge did — for the sweep that maps plunger power to the top lanes / skill shot per table.
nonisolated struct PlayPlunge: Codable {
    var at: Double              // seconds into the game
    var power: Double           // 0–1
    var event: String           // the first shot event within 4 s ("" if none)
    var lane: Int               // the top lane the ball crossed first (index into the host's lanes), -1 if none seen
    var litLane: Int            // the lane that was lit at the plunge (one lit lane = the skill target), -1 if n/a
    var peakY: Double           // the highest the ball got in 4 s
    var skillShot: Bool         // the table's SKILL SHOT objective fired while watching
    var drained: Bool           // the ball was lost within the watch
}

// MARK: - Host

/// 2026-11-30, playing with intent, step 2: something the table is asking for — a wave's targets, the shot that starts
/// a mode, a jackpot — and the shots that advance it. A host lists its goals most important first (`playLabGoals`).
struct PlayGoal {
    let name: String
    let shots: [String]
}

/// What a table scene gives the lab.
protocol PlayLabHost: AnyObject {
    /// For the file name and the report ("The Lamplight").
    var playLabTableName: String { get }
    /// The table's goals, in the order a player meets them.
    var playLabObjectives: [PlayObjective] { get }
    /// The flippers with the Shot Lab's cradles and flip delays.
    var playLabFlippers: [PlayRobotFlipper] { get }
    var playLabBallRadius: CGFloat { get }
    /// How many set-ups the host rotates through (cozy pieces, settings…); 1 if nothing varies.
    var playLabVariantCount: Int { get }
    /// Set the table up for a game (sandbox the save, pick the variant) and start a new game. Returns a label for
    /// the variant ("" if nothing varies).
    func playLabStartGame(variant: Int) -> String
    /// The game is over or capped: tidy up and return the host's own counters for the record.
    func playLabEndGame() -> [String: Int]
    /// The run is over or was stopped: put the player's real table back.
    func playLabStop()
    /// The view the table is drawn in, for screenshots (scenes get this for free below).
    var playLabView: SKView? { get }
    /// 2026-11-28: the shots the table is asking for right now — lit arrows, the running mode's shots, wanted targets —
    /// WITHOUT the filler `wanted` ends with. Empty = nothing is lit; nil (the default) = this table doesn't say.
    var playLabLit: Set<String>? { get }
    /// 2026-11-30: the table's goals right now, most important first (nil, the default = this table doesn't say).
    /// The aiming robots then go for the first goal's shots before anything else that is lit, and use a feeder when
    /// the first goal's shots all belong to the other flipper. `-override "Lab.goals=0"` plays without them.
    var playLabGoals: [PlayGoal]? { get }
    /// Optional per-frame hook for table-specific actions (e.g. CHOMP!'s action button / flip-lock).
    func playLabAction(view: PlayRobotView, skill: PlaySkill, now: TimeInterval)
}

extension PlayLabHost {
    var playLabLit: Set<String>? { nil }
    var playLabGoals: [PlayGoal]? { nil }
    func playLabAction(view: PlayRobotView, skill: PlaySkill, now: TimeInterval) {}
}

extension PlayLabHost where Self: SKScene {
    var playLabView: SKView? { view }
}

/// The run's settings, from the launch arguments when there are any.
struct PlayLabConfig {
    var gamesPerSkill = 2
    var skills = PlaySkill.allCases
    var passes: [PlayPass] = [.hz120]          // 120 Hz by default; -playlab-hz 60|both for the old 60 Hz pass
    /// A game that runs this long (table time) is closed early.
    var maxGameSeconds: TimeInterval = 480
    var explicitCap = false
    func capSeconds(for skill: PlaySkill) -> TimeInterval {
        explicitCap ? maxGameSeconds : skill.defaultCapSeconds
    }
    /// A flip "made" its shot if that shot's event comes within this long.
    var aimWindow: TimeInterval = 3
    /// Screenshots per game at most (the first of each objective, incidents, the end of the game).
    var maxCapturesPerGame = 14
    /// A shot track records the ball every `trackEvery` frames, for at most `trackSeconds` after the flip.
    var trackEvery = 2
    var trackSeconds: TimeInterval = 3.5
    /// Plan 2 round 1: which build played. `-playlab-build` is written by tools/playlab_run.sh at build time (git hash,
    /// dirty files, branch); the rest the app reads about itself, so a phone run is identified too.
    var build = PlayLabBuild.current(fromArguments: nil)
    /// Deterministic seed (`-lab-seed <UInt64>`); random when omitted and recorded in `build.seed`.
    var seed: UInt64 = LabRNG.launchSeed ?? UInt64.random(in: 1...UInt64.max)
    /// Plan 2 round 6: play at the display's own physics step (speed 1) instead of the Simulator's scaled passes —
    /// the phone is the real thing. The pass label is picked from the display's refresh rate.
    var nativeSpeed = false
    /// Round 6: open the share sheet with the report when it is saved (the phone's Documents folder is otherwise
    /// out of reach).
    var shareOnSave = false
    /// Round 12: no robot — the lab only watches while YOU play (drains, shots, objectives, catches), and the game is
    /// labelled "you" in the report, so tools/playlab_calibrate.py can say which robot you play like.
    var recording = false
    /// 2026-12-23: play only this game of the plan (1 = the first), as the first and only game of the launch, so that it
    /// starts from the same state whether or not the games before it were played (`-playlab-only <n>`). tools/playlab_run.sh
    /// plays a replayable run this way, one launch per game, and tools/lab_replay_game.py plays one of its games again.
    var only: Int?
    /// `-playlab-into <file on the Mac>`: the report to add this launch's game to (made if it isn't there).
    var into: URL?
    /// Plan 2 round 20, "Watch the robots": real speed, the table's sound and camera, nothing saved.
    var watch = false

    /// Round 20: the four skills in turn (beginner → expert, round and round), 3-minute games at the device's own step,
    /// no screenshots, no report.
    static var watching: PlayLabConfig {
        var c = PlayLabConfig.quick
        c.skills = (0..<25).flatMap { _ in [PlaySkill.beginner, .intermediate, .advanced, .expert] }
        c.maxCapturesPerGame = 0
        c.shareOnSave = false
        c.watch = true
        return c
    }

    /// Round 12, the "Record me" button: one game of your own, at the phone's own step, a 15-minute cap, the report
    /// shared when it ends.
    static var recording: PlayLabConfig {
        var c = PlayLabConfig.quick
        c.maxGameSeconds = 900
        c.explicitCap = true
        c.recording = true
        return c
    }
    /// Round 7a: the plunge sweep — no flipping; every served ball is plunged at the next power in `plungePowers`
    /// (each repeated `plungeRepeats` times, in order), and what it did is recorded.
    var plungeSweep = false
    var plungePowers: [CGFloat] = stride(from: 0.20, through: 1.001, by: 0.025).map { CGFloat($0) }
    var plungeRepeats = 2   // the Simulator is deterministic at a fixed step: a finer power grid beats repeats

    /// Round 6, the "Play Lab · quick" button: one expert game, 120 Hz (or the phone's own rate), a 3-minute cap, a
    /// few screenshots, the report shared when done — a rule change checked in three minutes without the Mac.
    static var quick: PlayLabConfig {
        var c = PlayLabConfig()
        c.gamesPerSkill = 1
        c.skills = [.expert]
        let fps = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.maximumFramesPerSecond }.max() ?? 60
        c.passes = [fps >= 100 ? .hz120 : .hz60]
        c.maxGameSeconds = 180
        c.explicitCap = true
        c.maxCapturesPerGame = 4
        c.nativeSpeed = true
        c.shareOnSave = true
        return c
    }

    static func fromLaunchArguments() -> PlayLabConfig {
        var c = PlayLabConfig()
        let d = UserDefaults.standard
        c.build = PlayLabBuild.current(fromArguments: d.string(forKey: "playlab-build"))
        if let n = d.object(forKey: "playlab-games") as? String, let v = Int(n), v > 0 { c.gamesPerSkill = v }
        if let hz = d.string(forKey: "playlab-hz") {
            switch hz { case "120": c.passes = [.hz120]; case "60": c.passes = [.hz60]; case "both": c.passes = PlayPass.allCases; default: break }
        }
        // Lab fast-forward (-lab-fast N): the host already steps at exactly 1/120 s, so play at the scene's own speed.
        if LabFast.isOn {
            c.passes = [.hz120]
            c.nativeSpeed = true
        }
        if let s = d.string(forKey: "playlab-skills") {
            let picked = s.split(separator: ",").compactMap { PlaySkill(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
            if !picked.isEmpty { c.skills = picked }
        }
        if let cap = d.object(forKey: "playlab-cap") as? String, let v = Double(cap), v > 30 {
            c.maxGameSeconds = v
            c.explicitCap = true
        }
        if let r = d.object(forKey: "playlab-plunge") as? String {
            c.plungeSweep = true
            c.plungeRepeats = max(1, Int(r) ?? 2)
            c.skills = [.expert]
            // Three balls per game on every table; a short cap, since an unflipped ball rarely lives long.
            c.gamesPerSkill = (c.plungePowers.count * c.plungeRepeats + 2) / 3
            c.maxGameSeconds = 240
            c.explicitCap = true
            c.maxCapturesPerGame = 0
        }
        if let n = d.string(forKey: "playlab-only").flatMap(Int.init), n > 0 { c.only = n }
        c.into = d.string(forKey: "playlab-into").map { URL(fileURLWithPath: $0) }
        return c
    }
}

/// What was built and where it ran, for the report header: a run is only comparable with another when this matches.
struct PlayLabBuild: Codable {
    /// From the runner: "c6650e8 · dirty: MonTableScene.swift · main · 2026-10-23 21:10" (nil on a phone build).
    let id: String?
    /// The app's own facts: CFBundleVersion, when the executable was written (= built), and what ran it.
    let bundleVersion: String
    let builtAt: String
    let device: String
    /// Plan 2 round 18: the what-if overrides this run used (nil when none).
    var overrides: [String: Double]? = LabOverrides.recorded
    /// The custom skill's profile this run used (nil when none).
    var custom: [String: String]? = PlayCustom.recorded
    /// The RNG seed this run used (re-run with `-lab-seed <seed>`).
    var seed: UInt64? = nil
    /// 2026-12-23: the launch arguments that decide the games (skills, cap, overrides…), for tools/lab_replay_game.py.
    var arguments: [String]? = PlayLabBuild.gameArguments

    /// All but the ones that say which game to play, where things are written and how it is shown.
    private static let gameArguments: [String] = {
        let other: Set = ["-playlab-only", "-playlab-into", "-playlab-build", "-lab-folder", "-lab-trace", "-lab-show", "-lab-from"]
        var out: [String] = [], skip = false
        for a in ProcessInfo.processInfo.arguments.dropFirst() {
            if skip { skip = false } else if other.contains(a) { skip = true } else { out.append(a) }
        }
        return out
    }()

    static func current(fromArguments id: String?) -> PlayLabBuild {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        var built = "?"
        if let exe = Bundle.main.executableURL,
           let date = (try? FileManager.default.attributesOfItem(atPath: exe.path))?[.modificationDate] as? Date {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm"
            built = f.string(from: date)
        }
        let env = ProcessInfo.processInfo.environment
        let device = env["SIMULATOR_HOST_HOME"] != nil
            ? "simulator " + (env["SIMULATOR_DEVICE_NAME"] ?? "")
            : UIDevice.current.model + " " + UIDevice.current.systemVersion
        return PlayLabBuild(id: id, bundleVersion: version, builtAt: built, device: device.trimmingCharacters(in: .whitespaces))
    }
}

/// Which shot an event makes, for crediting aims and lit shots.
nonisolated enum PlayAim {
    /// Events that are the same physical shot as a target but have their own name: event → target. Everything else must
    /// match the target exactly. A table that adds such an event adds it here.
    static let sameShot: [String: String] = [
        "windowSeatRepeat": "windowSeat",     // The Lamplight: the second catch on one loft visit (scores less)
    ]

    static func shot(for event: String) -> String { sameShot[event] ?? event }
}

// MARK: - The lab

final class PlayLab {
    /// The table named by `-playlab <table>` at launch (lowercase, letters only: "lamplight"), or nil.
    static let launchTable: String? = {
        guard let t = UserDefaults.standard.string(forKey: "playlab") else { return nil }
        let slug = String(t.lowercased().filter { $0.isLetter })
        return slug.isEmpty ? nil : slug
    }()

    struct Plan {
        let skill: PlaySkill
        let pass: PlayPass
        let variant: Int
    }

    /// Whether a game has begun since launch (the headless host waits for it, so a run always starts on the same step).
    private(set) static var hasBegun = false
    /// Seconds into the game being played (a shown replay fast-forwards on it).
    private(set) static var gameSeconds: TimeInterval = 0

    /// Round 6: set by a view's "Play Lab · quick" button just before it calls the host's debugStartPlayLab(), so the
    /// hosts (which construct the lab with the default config) need no change. Consumed by init.
    static var nextRunIsQuick = false
    /// Round 12: set by a view's "Record me" button the same way.
    static var nextRunIsRecording = false
    /// Round 20: set by a view's "Watch the robots" button the same way.
    static var nextRunIsWatch = false

    private unowned let host: PlayLabHost
    let config: PlayLabConfig
    let plan: [Plan]
    /// Where this launch stops: the end of the plan, or after its only game.
    private let end: Int
    private(set) var index = 0
    private(set) var games: [PlayGame] = []
    private(set) var current: PlayGame?
    private(set) var robot: PlayRobot?
    private struct ActiveTrack {
        let index: Int
        let id: Int
        let target: String
        var last: CGPoint
        let until: TimeInterval
        var frame: Int
    }
    private var pendingAims: [(target: String, ballId: Int, until: TimeInterval)] = []
    /// Round 7b: a skill plunge is an aim at "skillShot", made if the objective fires within 4 s.
    private var pendingSkill: TimeInterval?
    private var gameStart: TimeInterval = 0
    private let startedAt = CACurrentMediaTime()
    private var frames = 0
    /// Round 2: the run's stamp (names the JSON and the screenshot folder), the tracks being recorded, the balls seen
    /// last frame (to follow each aimed ball), screenshots asked for by events (taken at the next frame, before the
    /// physics step) and how many were taken this game.
    private var stamp = ISO8601DateFormatter().string(from: Date())
    private var tracks: [ActiveTrack] = []
    private var captureQueue: [(reason: String, at: TimeInterval)] = []
    private var capturesThisGame = 0
    /// Round 4b (drain log): balls seen last frame, the lowest ball heading out per ball id, the last plunge.
    private var ballCount = 0
    private var seenBallIds: Set<Int> = []
    private var lowBalls: [Int: (x: CGFloat, speed: CGFloat, at: TimeInterval, mode: String)] = [:]
    private var lastPlunge: (at: TimeInterval, power: CGFloat)?
    /// Record me: whether a ball sat on the plunger last frame (the player's plunge is seen when it leaves).
    private var humanOnPlunger = false
    /// Round 7a: the plunge sweep — which scheduled plunge is next, and the plunge being watched (index into
    /// current.plunges, until when, the ball's last y so a lane crossing is seen).
    private var plungeIndex = 0
    private var watching: (index: Int, until: TimeInterval, lastY: CGFloat?)?
    /// Round 4c: where each free lower ball has been (every 3rd frame, ~4 s) and the recent shot events, for the
    /// drain log.
    private var lowPaths: [Int: [(x: CGFloat, y: CGFloat, at: TimeInterval, buttons: Double)]] = [:]
    private var recentShots: [(name: String, at: TimeInterval)] = []
    private var lastButtons = 0.0
    /// Round 21: the replay frames of the game in progress, and when the last was taken (table time).
    private var replayFrames: [String] = []
    private var lastReplayAt: TimeInterval = -1
    /// 2026-12-23: how long each ball has sat still where nothing holds it (watchRests).
    private var rests: [Int: (at: CGPoint, since: TimeInterval, still: TimeInterval, last: TimeInterval)] = [:]
    private static let restLimit: TimeInterval = 10
    /// 5-second 120 Hz flight recorder (auto-dumped on every incident, and on drains if `-lab-flight-drains 1`).
    private let flight = FlightRecorder()
    /// The table's layout when the lab took it over, for the report.
    private let layout: LabLayout?
    /// What happened in this game, as one number (`PlayGame.eventHash`), and each ball's own number: the hosts' ball ids
    /// are memory addresses, different at every launch.
    private var fingerprint = PlayFingerprint()
    private var ballNumbers: [Int: Int] = [:]
    private var lastBallNumber = 0
    private let flightDrains = UserDefaults.standard.bool(forKey: "lab-flight-drains")
    private var flightDumpCount = 0
    private var lastGameNow: TimeInterval = 0
    /// 2026-11-28, playing with intent: the shots lit right now (host.playLabLit) and when each became lit.
    private var litNow: [String: TimeInterval] = [:]
    /// Step 2: the table's first goal this frame (its shots), which goal that is and since when.
    private var topGoalShots: Set<String> = []
    private var topGoal: (name: String, since: TimeInterval)?

    private func trackGoal(_ goal: PlayGoal?, now: TimeInterval) {
        topGoalShots = Set(goal?.shots ?? [])
        guard goal?.name != topGoal?.name else { return }
        if let g = topGoal { current?.goalTime[g.name, default: [0, 0]][1] += ((now - g.since) * 10).rounded() / 10 }
        topGoal = goal.map { ($0.name, now) }
        if let g = goal { current?.goalTime[g.name, default: [0, 0]][0] += 1 }
    }

    /// Follows what the table has lit: a shot that becomes lit starts a "lighting"; one that goes dark unmade ends it.
    private func trackLit(now: TimeInterval) {
        guard let lit = host.playLabLit else { return }
        for s in lit where litNow[s] == nil {
            litNow[s] = now
            current?.litGoals[s, default: [0, 0, 0, 0]][0] += 1
        }
        for (s, since) in litNow where !lit.contains(s) {
            current?.litGoals[s, default: [0, 0, 0, 0]][3] += ((now - since) * 10).rounded() / 10
            litNow[s] = nil
        }
    }

    init(host: PlayLabHost, config given: PlayLabConfig? = nil) {
        self.host = host
        layout = LabLayout.measure(host)
        if LabLayout.isWanted { LabLayout.printAndQuit(layout) }
        let config: PlayLabConfig
        if let given {
            config = given
        } else if PlayLab.nextRunIsQuick {
            PlayLab.nextRunIsQuick = false
            config = .quick
        } else if PlayLab.nextRunIsRecording {
            PlayLab.nextRunIsRecording = false
            config = .recording
        } else if PlayLab.nextRunIsWatch {
            PlayLab.nextRunIsWatch = false
            config = .watching
        } else {
            config = .fromLaunchArguments()
        }
        var resolved = config
        resolved.build.seed = resolved.seed
        self.config = resolved
        var plan: [Plan] = []
        var k = 0
        let variants = max(1, host.playLabVariantCount)
        for pass in config.passes {
            for skill in config.skills {
                for _ in 0..<config.gamesPerSkill {
                    plan.append(Plan(skill: skill, pass: pass, variant: k % variants))
                    k += 1
                }
            }
        }
        self.plan = plan
        guard let only = config.only else { end = plan.count; return }
        end = min(only, plan.count)
        index = min(only - 1, plan.count)
        if let into = config.into, let data = try? Data(contentsOf: into) {
            struct Earlier: Decodable { let date: String; let games: [PlayGame] }
            // A report that can't be read must not be written over with one game.
            guard let earlier = try? JSONDecoder().decode(Earlier.self, from: data) else {
                print("LAB: can't read \(into.path)")
                exit(1)
            }
            stamp = earlier.date
            games = earlier.games
        }
        print("LAB: game \(only) of \(plan.count)")
        if index >= end { exit(1) }
    }

    var isDone: Bool { index >= end }

    /// Round 20: a watched run plays with the table's sound (the hosts check this where robots play silently).
    var isWatching: Bool { config.watch }

    /// The physics speed for the game in progress (1 between games).
    var physicsSpeed: CGFloat { index < end && !config.nativeSpeed ? plan[index].pass.physicsSpeed : 1 }

    var progressText: String {
        guard index < end else { return "PLAY LAB DONE" }
        let p = plan[index]
        if config.recording { return "RECORDING YOU · \(p.pass.label) · play as you always do" }
        if LabFast.show { return "REPLAY · \(p.skill.rawValue.uppercased()) · GAME \(index + 1) · \(Int(Self.gameSeconds)) s" }
        if config.watch { return "WATCHING · \(p.skill.rawValue.uppercased()) · \(p.pass.label) · Menu stops it" }
        return "PLAY LAB · \(p.skill.rawValue.uppercased()) · \(p.pass.label) · GAME \(index + 1)/\(plan.count)"
    }

    /// Starts the next game: the host sets the table up, the robot for this skill takes the flippers.
    func beginGame(now: TimeInterval) {
        guard index < end else { return }
        let p = plan[index]
        Self.hasBegun = true
        if !config.recording, !config.watch { LabRandom.beginLabGame(seed: config.seed, index: index) }
        fingerprint = PlayFingerprint()
        ballNumbers.removeAll()
        lastBallNumber = 0
        let label = host.playLabStartGame(variant: p.variant)
        robot = config.recording ? nil
            : PlayRobot(skill: p.skill, pass: p.pass, flippers: host.playLabFlippers, ballRadius: host.playLabBallRadius,
                        returns: PlayLabReturns.tables[host.playLabTableName] ?? [:],
                        feedPolicies: PlayLabFeeds.policies(table: host.playLabTableName, skill: p.skill),
                        seed: LabRNG.gameSeed(base: config.seed, index: index))
        current = PlayGame(skill: config.recording ? "you" : p.skill.rawValue, pass: p.pass.rawValue,
                           physicsStepMs: p.pass.stepMs, variant: label)
        current?.number = index + 1
        current?.ownLaunch = config.only != nil
        if Self.keepsTimeline { current?.timeline = [] }
        Self.gameSeconds = 0
        humanCatches = 0
        humanCradle = [:]
        pendingAims.removeAll()
        gameStart = now
        tracks.removeAll()
        ballCount = 0
        seenBallIds.removeAll()
        lowBalls.removeAll()
        lastPlunge = nil
        humanOnPlunger = false
        watching = nil
        lowPaths.removeAll()
        replayFrames.removeAll()
        lastReplayAt = -1
        rests.removeAll()
        flight.reset()
        flightDumpCount = 0
        lastGameNow = now
        litNow.removeAll()
        topGoal = nil
        topGoalShots = []
        recentShots.removeAll()
        captureQueue.removeAll()
        capturesThisGame = 0
        if let cell = Self.startCell { (host as? NlTableScene)?.debugSkip(to: cell) }
    }

    /// 2027-01-01, one room or floor at a time (tools/playlab_rooms.py): `-playlab-timeline 1` keeps every game's events in
    /// order, and `-playlab-cell N` starts Neon's and 9 to Alive's games in cell or floor N (0 = the first).
    private static let keepsTimeline = UserDefaults.standard.string(forKey: "playlab-timeline") == "1"
    private static let startCell = UserDefaults.standard.string(forKey: "playlab-cell").flatMap(Int.init)

    /// Seconds into the game in progress.
    func elapsed(now: TimeInterval) -> TimeInterval { now - gameStart }

    /// Whether the game in progress has run past the cap.
    func isTimeUp(now: TimeInterval) -> Bool {
        let cap = current.flatMap { PlaySkill(rawValue: $0.skill) }.map { config.capSeconds(for: $0) } ?? config.maxGameSeconds
        return now - gameStart > cap
    }

    /// The view with the balls numbered 1, 2, 3… in the order they came into the game, instead of by memory address.
    private func numbered(_ view: PlayRobotView) -> PlayRobotView {
        var view = view
        var now: [Int: Int] = [:]
        for i in view.balls.indices where view.balls[i].id != 0 {
            let id = view.balls[i].id
            if ballNumbers[id] == nil { lastBallNumber += 1 }
            let n = ballNumbers[id] ?? lastBallNumber
            now[id] = n
            view.balls[i].id = n
        }
        ballNumbers = now
        fingerprint.balls(view.balls)
        return view
    }

    /// One frame of play: the robot looks and decides. Returns nil between games.
    /// Round 12: catches made by a human — a lower ball resting at a flipper's cradle (within 26 pt, under 60 pt/s)
    /// for 0.3 s counts once, until the ball leaves the cradle again.
    private var humanCatches = 0
    private var humanCradle: [Int: (since: TimeInterval, counted: Bool)] = [:]

    private func watchHumanCatches(_ view: PlayRobotView) {
        for (i, f) in host.playLabFlippers.enumerated() {
            let resting = view.balls.first { b in
                !b.isHeld && !b.onPlunger && b.isUpper == f.upper
                    && hypot(b.position.x - f.cradle.x, b.position.y - f.cradle.y) < 26
                    && hypot(b.velocity.dx, b.velocity.dy) < 60
            }
            guard resting != nil else { humanCradle[i] = nil; continue }
            var c = humanCradle[i] ?? (view.now, false)
            if !c.counted, view.now - c.since >= 0.3 { humanCatches += 1; c.counted = true }
            humanCradle[i] = c
        }
    }

    /// A ball that has sat still for 10 s is logged as an "atRest" incident, once per stop, on every table: Monsoon had no
    /// watchdog of its own, and its stuck balls ran games to their cap unreported. Not counted: a ball the table holds and one
    /// on the plunger. (No flight file: the last 5 s are a ball lying still. tools/lab_replay_game.py --from shows how it
    /// got there.)
    /// 2026-12-24: a ball at a raised flipper counts too. The robots take a ball stuck beside a flipper for a cradle and hold
    /// the button for the rest of the game, which hid 4 of Cthulhu's 5 stuck games. A real cradle never lasted 5 s in 720
    /// games on the five finished tables.
    private func watchRests(_ view: PlayRobotView) {
        var now: [Int: (at: CGPoint, since: TimeInterval, still: TimeInterval, last: TimeInterval)] = [:]
        for b in view.balls where b.id != 0 && !b.isHeld && !b.onPlunger {
            guard var r = rests[b.id], hypot(b.position.x - r.at.x, b.position.y - r.at.y) < 4 else {
                now[b.id] = (b.position, view.now, 0, view.now)
                continue
            }
            let before = r.still
            r.still += view.now - r.last
            r.last = view.now
            if before < Self.restLimit, r.still >= Self.restLimit {
                current?.incidents.append(PlayIncident(kind: "atRest", x: Double(r.at.x).rounded(), y: Double(r.at.y).rounded(),
                                                       upper: b.isUpper, time: (r.since - gameStart).rounded(), stop: LabStop.look(at: b.position, in: host)))
                requestCapture("incident:atRest", now: view.now)
            }
            now[b.id] = r
        }
        rests = now
    }

    func frame(_ given: PlayRobotView) -> PlayRobotCommand? {
        frames += 1
        guard current != nil else { return nil }
        let view = numbered(given)
        lastGameNow = view.now
        Self.gameSeconds = view.now - gameStart
        trackLit(now: view.now)
        if config.recording {
            // Round 12: only watching. The host gets no command, so the flippers stay with the player.
            takeQueuedCaptures()
            // The player's plunge (no robot command logs it): a ball that sat on the plunger has left it. Its power
            // isn't known (-1); what matters is the time, so a drain's life counts from it.
            let onPlunger = view.balls.contains { $0.onPlunger }
            if humanOnPlunger, !onPlunger { lastPlunge = (view.now, -1) }
            humanOnPlunger = onPlunger
            flight.recordFrame(t: view.now - gameStart, buttons: Int(lastButtons), mode: "you", balls: view.balls)
            noteDrains(view, mode: "you")
            watchHumanCatches(view)
            return nil
        }
        guard let robot else { return nil }
        watchRests(view)
        takeQueuedCaptures()
        stepTracks(view)
        noteDrains(view, mode: robot.modeName)
        if config.plungeSweep {
            robot.sweepPower = config.plungePowers[(plungeIndex / config.plungeRepeats) % config.plungePowers.count]
            watchPlunge(view)
        }
        var seen = view
        seen.lit = host.playLabLit
        // Step 2: the table's goals come first — their shots in order ahead of the host's own wanted list — and the
        // first goal's shots are what the feeder tries to reach.
        let goals = host.playLabGoals
        trackGoal(goals?.first, now: view.now)
        if let goals, !goals.isEmpty, LabOverrides.on("Lab.goals"), index < end, plan[index].skill.followsGoals {
            var wanted: [String] = []
            for s in goals.flatMap(\.shots) + view.wanted where !wanted.contains(s) { wanted.append(s) }
            seen.wanted = wanted
            seen.lit = topGoalShots
        }
        let cmd = robot.step(seen)
        if index < end { host.playLabAction(view: seen, skill: plan[index].skill, now: view.now) }
        let buttons = (cmd.left ? 1.0 : 0) + (cmd.right ? 2 : 0)
        if buttons != lastButtons { fingerprint.event("flip\(Int(buttons))", at: view.now - gameStart) }
        if cmd.nudge != nil { fingerprint.event("nudge", at: view.now - gameStart) }
        if let power = cmd.plunge { fingerprint.event("plunge\(power)", at: view.now - gameStart) }
        lastButtons = buttons
        flight.recordFrame(t: view.now - gameStart, buttons: Int(lastButtons), mode: robot.modeName, balls: view.balls)
        if let dir = cmd.nudge { flight.recordEvent(t: view.now - gameStart, kind: "nudge", text: "\(dir)") }
        if let target = cmd.aimedAt {
            let flName = (cmd.aimedFrom ?? 0) < host.playLabFlippers.count ? host.playLabFlippers[cmd.aimedFrom ?? 0].name : "?"
            flight.recordEvent(t: view.now - gameStart, kind: "aim", text: "\(flName) → \(target)")
        }
        if let power = cmd.plunge {
            lastPlunge = (view.now, power)
            if cmd.skillPlunge {
                current?.aims["skillShot", default: [0, 0]][0] += 1
                pendingSkill = view.now + 4
            }
            if config.plungeSweep, var g = current {
                let lit = view.lanes.map { l in l.lit.filter { $0 }.count == 1 ? (l.lit.firstIndex(of: true) ?? -1) : -1 } ?? -1
                g.plunges.append(PlayPlunge(at: (view.now - gameStart).rounded(), power: (Double(power) * 100).rounded() / 100,
                                            event: "", lane: -1, litLane: lit, peakY: 0, skillShot: false, drained: false))
                current = g
                watching = (g.plunges.count - 1, view.now + 4, nil)
                plungeIndex += 1
            }
        }
        if let target = cmd.aimedAt {
            current?.aims[target, default: [0, 0]][0] += 1
            if let lit = host.playLabLit, index < end {
                // Playing with intent: was this flip at something the table has lit?
                let fl = host.playLabFlippers
                let i = cmd.aimedFrom ?? 0
                let pass = plan[index].pass
                let mine: Set<String> = i < fl.count
                    ? Set(fl[i].shots(for: pass).map(\.name) + fl[i].inlane(for: pass).map(\.name)) : []
                let key = topGoalShots.contains(target) ? "goal" : lit.isEmpty ? "nothingLit" : lit.contains(target) ? "lit"
                    : cmd.feeder ? "feeder"
                    // An upper / loft flipper has its own one or two shots and can't send the ball to a lit one: its
                    // flips are counted apart (they were 28–43% of all aimed flips and swelled "wrong flipper").
                    : i < fl.count && fl[i].name != "left" && fl[i].name != "right" ? "upperFlipper"
                    : mine.isDisjoint(with: lit) ? "wrongFlipper" : "ignored"
                current?.intent[key, default: 0] += 1
            }
            let trackedId = startTrack(view, target: target, flipper: cmd.aimedFrom ?? 0)
            pendingAims.removeAll { view.now > $0.until }
            pendingAims.append((target: target, ballId: trackedId, until: view.now + config.aimWindow))
        }
        return cmd
    }

    // MARK: Plunge sweep (round 7a)

    /// Follows the plunged ball for 4 s: its peak, the first top lane it crosses (the host's lanes), a drain.
    private func watchPlunge(_ view: PlayRobotView) {
        guard let w = watching, w.index < (current?.plunges.count ?? 0) else { return }
        let i = w.index
        if view.now > w.until { watching = nil; return }
        let free = view.balls.filter { !$0.isHeld && !$0.onPlunger && !$0.isUpper }
        guard let b = free.max(by: { $0.position.y < $1.position.y }) else {
            // No free ball a second after the plunge: it drained (the next ball may already sit on the plunger).
            if view.now > w.until - 3 { current?.plunges[i].drained = true; watching = nil }
            return
        }
        let y = b.position.y
        if Double(y) > current!.plunges[i].peakY { current?.plunges[i].peakY = Double(y.rounded()) }
        // A lane crossing in either direction: up from the plunge, or down from the top arch after an orbit ride.
        if let lanes = view.lanes, current!.plunges[i].lane < 0, let last = w.lastY, (last - lanes.y) * (y - lanes.y) <= 0, last != y,
           lanes.xs.count >= 2, b.position.x > lanes.xs.min()! - 24, b.position.x < lanes.xs.max()! + 24 {
            current?.plunges[i].lane = lanes.xs.indices.min(by: { abs(lanes.xs[$0] - b.position.x) < abs(lanes.xs[$1] - b.position.x) })!
        }
        watching = (i, w.until, y)
    }

    // MARK: Shot tracks

    /// Starts recording the ball the robot just flipped: the one nearest that flipper's cradle.
    /// Returns the tracked ball's id (0 if unkeyed) so concurrent aims can match their own ball.
    private func startTrack(_ view: PlayRobotView, target: String, flipper: Int) -> Int {
        let flippers = host.playLabFlippers
        guard flipper < flippers.count else { return 0 }
        let f = flippers[flipper]
        let candidates = view.balls.filter { $0.isUpper == f.upper && !$0.isHeld && !$0.onPlunger }
        guard let ball = candidates.min(by: {
            hypot($0.position.x - f.cradle.x, $0.position.y - f.cradle.y) < hypot($1.position.x - f.cradle.x, $1.position.y - f.cradle.y)
        }) else { return 0 }
        if ball.id != 0 {
            finishTracks(where: { $0.id == ball.id }, outcome: "miss")
        } else {
            finishTracks(where: { _ in true }, outcome: "miss")
        }
        current?.tracks.append(PlayTrack(flipper: f.name, target: target, at: (view.now - gameStart).rounded(),
                                         points: [[Double(ball.position.x.rounded()), Double(ball.position.y.rounded())]]))
        tracks.append(ActiveTrack(index: (current?.tracks.count ?? 1) - 1, id: ball.id, target: target,
                                  last: ball.position, until: view.now + config.trackSeconds, frame: 0))
        return ball.id
    }

    /// Follows each tracked ball by id (or proximity when id is 0), every `trackEvery` frames, until the time is up or
    /// it drains.
    private func stepTracks(_ view: PlayRobotView) {
        for i in tracks.indices.reversed() {
            var t = tracks[i]
            if view.now > t.until {
                finishTrack(at: i, outcome: "miss")
                continue
            }
            let near = t.id != 0 ? view.balls.first(where: { $0.id == t.id }) : view.balls.min(by: {
                hypot($0.position.x - t.last.x, $0.position.y - t.last.y) < hypot($1.position.x - t.last.x, $1.position.y - t.last.y)
            })
            guard let b = near, hypot(b.position.x - t.last.x, b.position.y - t.last.y) < 90 else {
                finishTrack(at: i, outcome: t.last.y < drainY ? "drain" : "miss")
                continue
            }
            t.last = b.position
            t.frame += 1
            if t.frame % max(1, config.trackEvery) == 0 {
                current?.tracks[t.index].points.append([Double(b.position.x.rounded()), Double(b.position.y.rounded())])
            }
            tracks[i] = t
        }
    }

    /// Below the lowest flipper pivot the ball is on its way out.
    private var drainY: CGFloat { (host.playLabFlippers.map(\.pivot.y).min() ?? 220) - 40 }

    // MARK: Drain log

    /// A ball that vanishes within 0.6 s of being seen below the flipper pivots, heading down, drained: note where it
    /// was, how fast, what the robot was doing and how long since the plunge that put it in play.
    private func noteDrains(_ view: PlayRobotView, mode: String) {
        // Round 21: the whole game for the replay — every ball every 0.1 s of table time, with the buttons.
        if lastReplayAt < 0 || view.now - lastReplayAt >= 0.1 {
            lastReplayAt = view.now
            var f = "\((((view.now - gameStart) * 10).rounded() / 10)),\(Int(lastButtons))"
            for b in view.balls { f += ",\(Int(b.position.x.rounded())),\(Int(b.position.y.rounded())),\(b.isUpper ? 1 : 0)" }
            replayFrames.append(f)
        }
        let count = view.balls.count
        let currentIds = Set(view.balls.map(\.id).filter { $0 != 0 })
        if !seenBallIds.isEmpty {
            for missingId in seenBallIds.sorted() where !currentIds.contains(missingId) {
                logDrain(ballId: missingId, now: view.now)
            }
        } else if count < ballCount {
            logDrain(ballId: 0, now: view.now)
        }
        seenBallIds = currentIds
        ballCount = count
        let pivots = drainY + 40
        let lower = view.balls.filter { !$0.isUpper && !$0.isHeld && !$0.onPlunger }
        for b in lower where b.id != 0 && b.position.y < pivots && b.velocity.dy < 0 {
            lowBalls[b.id] = (b.position.x, hypot(b.velocity.dx, b.velocity.dy), view.now, mode)
        }
        if let b = lower.filter({ $0.id == 0 && $0.position.y < pivots && $0.velocity.dy < 0 }).min(by: { $0.position.y < $1.position.y }) {
            lowBalls[0] = (b.position.x, hypot(b.velocity.dx, b.velocity.dy), view.now, mode)
        }
        // The path of each free lower ball, every 3rd frame, kept for 4 s, with the buttons the robot was holding.
        if frames % 3 == 0 {
            for b in lower where b.id != 0 {
                lowPaths[b.id, default: []].append((b.position.x, b.position.y, view.now, lastButtons))
                while let first = lowPaths[b.id]?.first, view.now - first.at > 4 { lowPaths[b.id]?.removeFirst() }
            }
            if let b = lower.filter({ $0.id == 0 }).min(by: { $0.position.y < $1.position.y }) {
                lowPaths[0, default: []].append((b.position.x, b.position.y, view.now, lastButtons))
                while let first = lowPaths[0]?.first, view.now - first.at > 4 { lowPaths[0]?.removeFirst() }
            }
        }
    }

    /// Records the drain if a ball was seen on its way out within the last 0.6 s.
    private func logDrain(ballId: Int, now: TimeInterval) {
        guard let low = lowBalls[ballId], now - low.at < 0.6 else {
            lowBalls[ballId] = nil
            lowPaths[ballId] = nil
            return
        }
        let life = now - (lastPlunge?.at ?? gameStart)
        fingerprint.event("drain", at: now - gameStart)
        let path = lowPaths[ballId] ?? []
        let drainNum = (current?.drains.count ?? 0) + 1
        let flightFile = (flightDrains && flightDumpCount < 6) ? dumpFlight(reason: "drain-\(drainNum)", at: now - gameStart) : nil
        current?.drains.append(PlayDrain(at: (now - gameStart).rounded(), x: Double(low.x.rounded()),
                                         speed: Double(low.speed.rounded()), life: (life * 10).rounded() / 10,
                                         plunge: lastPlunge.map { (Double($0.power) * 100).rounded() / 100 } ?? -1,
                                         mode: low.mode,
                                         path: path.map { [Double($0.x.rounded()), Double($0.y.rounded()), $0.buttons] },
                                         after: recentShots.filter { now - $0.at <= 4 }.map(\.name),
                                         nudged: now - (robot?.lastNudgeAt ?? -.infinity) < 1.5,
                                         flightFile: flightFile))
        lowBalls[ballId] = nil
        lowPaths[ballId] = nil
    }

    private func finishTrack(at i: Int, outcome: String) {
        let t = tracks.remove(at: i)
        if current?.tracks.indices.contains(t.index) == true, current?.tracks[t.index].outcome == "miss" {
            current?.tracks[t.index].outcome = outcome
        }
    }

    private func finishTracks(where predicate: (ActiveTrack) -> Bool, outcome: String) {
        for i in tracks.indices.reversed() where predicate(tracks[i]) {
            finishTrack(at: i, outcome: outcome)
        }
    }

    // MARK: Screenshots

    /// Asks for a screenshot at the next frame (events arrive mid-update; the picture is taken before the next
    /// physics step).
    private func requestCapture(_ reason: String, now: TimeInterval) {
        guard current != nil, capturesThisGame + captureQueue.count < config.maxCapturesPerGame else { return }
        captureQueue.append((reason, now - gameStart))
    }

    private func takeQueuedCaptures() {
        guard !captureQueue.isEmpty else { return }
        let queue = captureQueue
        captureQueue.removeAll()
        guard let view = host.playLabView, let scene = view.scene else { return }
        for item in queue {
            guard let texture = view.texture(from: scene) else { continue }
            // 2026-10-23: half-size JPEG (~0.3–0.5 MB) instead of a full-size PNG (~8 MB); full PNGs filled the Mac's disk
            // during an overnight sweep (~1.2 GB per run).
            let full = texture.cgImage()
            let half = CGSize(width: max(1, full.width / 2), height: max(1, full.height / 2))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: half, format: format).image { _ in
                UIImage(cgImage: full).draw(in: CGRect(origin: .zero, size: half))
            }
            guard let data = image.jpegData(compressionQuality: 0.7) else { continue }
            capturesThisGame += 1
            let reason = item.reason.replacingOccurrences(of: ":", with: "-")
            let name = "g" + String(format: "%02d", index + 1) + "-" + String(format: "%02d", capturesThisGame) + "-\(reason).jpg"
            if LabFiles.writeData(data, folder: runFolderName, name: name) {
                current?.captures.append(PlayCapture(file: name, reason: item.reason, at: item.at.rounded()))
            }
        }
    }

    /// The folder beside the JSON that holds this run's screenshots.
    private var runFolderName: String { LabFiles.fileStem(prefix: "playlab", table: host.playLabTableName, stamp: stamp) }

    /// Banners are counted by their first part, numbers blanked ("TEAPOT × #", "THANK YOU!", "COMES IN").
    func banner(_ text: String) {
        guard current != nil else { return }
        var key = String(text.split(separator: "·").first ?? Substring(text)).trimmingCharacters(in: .whitespaces)
        key = String(key.map { $0.isNumber ? "#" : $0 })
        while key.contains("##") { key = key.replacingOccurrences(of: "##", with: "#") }
        if key.hasSuffix(" COMES IN") { key = "COMES IN" }
        fingerprint.event("banner " + text, at: lastGameNow - gameStart)
        current?.banners[key, default: 0] += 1
        flight.recordEvent(t: lastGameNow - gameStart, kind: "banner", text: text)
    }

    /// A shot was made (the Shot Lab's event names).
    func shot(_ name: String, now: TimeInterval) {
        guard current != nil else { return }
        current?.shots[name, default: 0] += 1
        if Self.keepsTimeline { current?.timeline?.append(String(format: "%.2f ", now - gameStart) + name) }
        fingerprint.event("shot " + name, at: now - gameStart)
        flight.recordEvent(t: now - gameStart, kind: "shot", text: name)
        if let w = watching, w.index < (current?.plunges.count ?? 0), current!.plunges[w.index].event.isEmpty,
           !["bumper", "sling", "dustDevil", "spinner"].contains(name) {   // round 7a: the first real event after the plunge
            current?.plunges[w.index].event = name
        }
        recentShots.append((name, now))
        if recentShots.count > 12 { recentShots.removeFirst() }
        // Playing with intent: a lit shot was made (by anyone — an aim, a reactive flip, a bounce). The lighting ends;
        // if the shot is still lit next frame that is a new lighting.
        let made = PlayAim.shot(for: name)
        for (s, since) in litNow where s == made {
            let t = ((now - since) * 10).rounded() / 10
            var v = current?.litGoals[s] ?? [0, 0, 0, 0]
            v[1] += 1; v[2] += t; v[3] += t
            current?.litGoals[s] = v
            litNow[s] = nil
        }
        // An aim counts only for its own shot, by exact ID (2026-12-21; it was a prefix match, which until 2026-12-08
        // credited Grand Tour's "rocket" to aims at "roc"). An event with another name for the same shot is listed in
        // PlayAim.sameShot.
        pendingAims.removeAll { now > $0.until }
        if let ai = pendingAims.firstIndex(where: { $0.target == made }) {
            let aim = pendingAims.remove(at: ai)
            current?.aims[aim.target, default: [0, 0]][1] += 1
            if let ti = tracks.firstIndex(where: { aim.ballId != 0 ? $0.id == aim.ballId : $0.target == aim.target }) {
                finishTrack(at: ti, outcome: "made")
            }
        }
    }

    /// Credits a pending aim (and its track / litGoal) without double-counting `shots` — e.g. Monsoon's diverted
    /// `helix` ride satisfying an aim at `"mesaRamp"`.
    func creditAim(_ target: String, now: TimeInterval) {
        guard current != nil else { return }
        for (s, since) in litNow where s == target {
            let t = ((now - since) * 10).rounded() / 10
            var v = current?.litGoals[s] ?? [0, 0, 0, 0]
            v[1] += 1; v[2] += t; v[3] += t
            current?.litGoals[s] = v
            litNow[s] = nil
        }
        pendingAims.removeAll { now > $0.until }
        if let ai = pendingAims.firstIndex(where: { $0.target == target }) {
            let aim = pendingAims.remove(at: ai)
            current?.aims[aim.target, default: [0, 0]][1] += 1
            if let ti = tracks.firstIndex(where: { aim.ballId != 0 ? $0.id == aim.ballId : $0.target == aim.target }) {
                finishTrack(at: ti, outcome: "made")
            }
        }
    }

    /// One of the table's objectives happened.
    func objective(_ name: String, now: TimeInterval) {
        guard current != nil else { return }
        if name.hasPrefix("skillShot"), let w = watching, w.index < (current?.plunges.count ?? 0) { current?.plunges[w.index].skillShot = true }
        if name.hasPrefix("skillShot"), let until = pendingSkill, now <= until {
            current?.aims["skillShot", default: [0, 0]][1] += 1
            pendingSkill = nil
        }
        current?.objectiveCounts[name, default: 0] += 1
        fingerprint.event("objective " + name, at: now - gameStart)
        if current?.objectives[name] == nil {
            current?.objectives[name] = (now - gameStart).rounded()
            requestCapture("objective:" + name, now: now)
        }
    }

    func incident(_ i: PlayIncident) {
        var copy = i
        copy.flightFile = dumpFlight(reason: "incident-\(i.kind)", at: i.time)
        // Now, before the table's watchdog moves the ball.
        if i.kind == "stuck" || i.kind == "heldTooLong" { copy.stop = copy.stop ?? LabStop.look(at: CGPoint(x: i.x, y: i.y), in: host) }
        current?.incidents.append(copy)
        requestCapture("incident:" + i.kind, now: gameStart + i.time)
    }

    /// Writes the last 5 seconds of 120 Hz telemetry + events to ShotLab/flight-….json.
    @discardableResult
    private func dumpFlight(reason: String, at elapsedSec: Double) -> String? {
        guard !config.watch, let g = current, !flight.frames.isEmpty else { return nil }
        flightDumpCount += 1
        flight.recordEvent(t: elapsedSec, kind: reason.hasPrefix("drain") ? "drain" : "incident", text: reason)
        let fls = host.playLabFlippers.map {
            FlightFlipper(name: $0.name, pivot: [Double($0.pivot.x), Double($0.pivot.y)],
                          length: Double($0.length), restAngle: Double($0.restAngle),
                          pointsLeft: $0.pointsLeft, rightButton: $0.rightButton, upper: $0.upper)
        }
        let dump = FlightDump(table: host.playLabTableName, date: stamp, skill: g.skill, pass: g.pass,
                              gameIndex: index + 1, reason: reason, at: (elapsedSec * 100).rounded() / 100,
                              ballRadius: Double(host.playLabBallRadius), flippers: fls,
                              frames: flight.frames, events: flight.events)
        let safeReason = String(reason.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" })
        let stem = LabFiles.fileStem(prefix: "flight", table: host.playLabTableName, stamp: stamp)
        let name = "\(stem)-g\(index + 1)-\(safeReason)-\(flightDumpCount).json"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(dump) else { return nil }
        do {
            try FileManager.default.createDirectory(at: LabFiles.folder, withIntermediateDirectories: true)
            let url = LabFiles.folder.appendingPathComponent(name)
            try data.write(to: url)
            print("LAB: flight \(url.path)")
            return name
        } catch {
            print("LAB: flight save failed: \(error)")
            return nil
        }
    }

    /// The game in progress is over (or capped): record it; the host tidies up.
    func endGame(score: Int, ballsPlayed: Int, endedBy: String, now: TimeInterval) {
        finishTracks(where: { _ in true }, outcome: "miss")
        pendingAims.removeAll()
        if !seenBallIds.isEmpty {
            for id in seenBallIds.sorted() { logDrain(ballId: id, now: now) }
        } else if ballCount > 0 {
            logDrain(ballId: 0, now: now)
        }   // the game-ending drain: hosts stop calling frame() at game over
        requestCapture("gameEnd", now: now)
        takeQueuedCaptures()
        for (s, since) in litNow { current?.litGoals[s, default: [0, 0, 0, 0]][3] += ((now - since) * 10).rounded() / 10 }
        litNow.removeAll()
        trackGoal(nil, now: now)
        guard var g = current else { return }
        g.score = score
        fingerprint.event("end \(endedBy) \(score) \(ballsPlayed)", at: now - gameStart)
        g.events = fingerprint.events
        g.eventHash = fingerprint.eventHash
        g.stateHash = fingerprint.stateHash
        g.seconds = (now - gameStart).rounded()
        g.endedBy = endedBy
        g.ballsPlayed = ballsPlayed
        g.catches = robot?.catches ?? humanCatches
        g.laneTaps = robot?.laneTaps ?? 0
        g.nudges = robot?.nudges ?? 0
        g.tilts = g.banners["TILT"] ?? 0
        g.bounces = robot?.bounces ?? 0
        g.traps = robot?.traps ?? 0
        g.liveCatches = robot?.liveCatches ?? 0
        g.feeds = robot?.feeds ?? [:]
        g.feedRaises = robot?.raiseLog ?? []
        g.feedSights = (robot?.sightLog ?? []).map { s in
            var s = s
            if s.count > 6 { s[6] = ((s[6] - gameStart) * 100).rounded() / 100 }      // the lab's clock → seconds into the game
            return s
        }
        for (k, v) in robot?.passResults ?? [:] { g.aims[k] = v }      // round 10: "pass@0.54" → [tried, made]
        g.extras = host.playLabEndGame()
        g.replay = replayFrames.isEmpty ? nil : replayFrames.joined(separator: ";")    // round 21
        games.append(g)
        current = nil
        robot = nil
        index += 1
        // 2026-10-29: write the report after every game (the same file, overwritten), so a run stopped by the
        // runner's time limit keeps every finished game instead of losing them all.
        if index < end { _ = save() }
    }

    /// Stops the run (the host puts the table back); saves what was played if asked.
    @discardableResult
    func stop(saving: Bool) -> String? {
        current = nil
        robot = nil
        index = end
        LabRandom.endLab()
        host.playLabStop()
        return saving && !games.isEmpty ? save() : nil
    }

    /// Writes the report; returns the file name (or why it failed).
    func save() -> String {
        if config.watch { return "watching (nothing saved)" }      // round 20
        struct Flipper: Codable {
            let name: String
            let pivot: [Double]
            let length: Double
            let restAngle: Double
            let pointsLeft: Bool
            let upper: Bool
            let shots120: [String: Double]
            let shots60: [String: Double]
        }
        struct Report: Codable {
            let table: String
            let date: String
            let build: PlayLabBuild
            /// 2026-12-24: the table as it was played, so a plunge sweep's powers and old results can be told from stale ones.
            let layout: String?
            let fps: Double
            let gamesPerSkill: Int
            let maxGameSeconds: Double
            /// 2026-12-08: the cap each skill actually played under (per-skill defaults unless -playlab-cap was given).
            /// `maxGameSeconds` is the largest of them; the report tool judges time per ball with these.
            let capBySkill: [String: Double]
            let objectives: [PlayObjective]
            let flippers: [Flipper]
            let games: [PlayGame]
        }
        let real = CACurrentMediaTime() - startedAt
        var flippers: [Flipper] = []
        for f in host.playLabFlippers {
            var s120: [String: Double] = [:], s60: [String: Double] = [:]
            for s in f.shots { s120[s.name] = s.delay }
            for s in f.shots(for: .hz60) { s60[s.name] = s.delay }
            flippers.append(Flipper(name: f.name, pivot: [Double(f.pivot.x), Double(f.pivot.y)], length: Double(f.length),
                                    restAngle: Double(f.restAngle), pointsLeft: f.pointsLeft, upper: f.upper,
                                    shots120: s120, shots60: s60))
        }
        let report = Report(table: host.playLabTableName, date: stamp, build: config.build, layout: layout?.hash,
                            fps: real > 0 ? (Double(frames) / real * 10).rounded() / 10 : 0,
                            gamesPerSkill: config.gamesPerSkill,
                            maxGameSeconds: config.explicitCap ? config.maxGameSeconds : (config.skills.map(\.defaultCapSeconds).max() ?? config.maxGameSeconds),
                            capBySkill: Dictionary(config.skills.map { ($0.rawValue, config.capSeconds(for: $0)) },
                                                   uniquingKeysWith: { a, _ in a }),
                            objectives: host.playLabObjectives, flippers: flippers, games: games)
        let name = LabFiles.write(report, prefix: "playlab", table: host.playLabTableName, stamp: stamp, to: config.into)
        if config.shareOnSave, name.hasSuffix(".json") {
            let url = LabFiles.folder.appendingPathComponent(name)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { LabFiles.share(url) }
        }
        return name
    }

    /// Launched with `-playlab`: quit once the report is saved, so a script running the Simulator can move on.
    static func quitIfLaunchedForLab() {
        guard launchTable != nil else { return }
        // One launch per game: don't add a second to each.
        let one = UserDefaults.standard.string(forKey: "playlab-only") != nil && !LabFast.show
        DispatchQueue.main.asyncAfter(deadline: .now() + (one ? 0.05 : 1)) { exit(0) }
    }
}

/// Where lab reports go: ShotLab/ on the Mac from the Simulator, the app's Documents on a phone.
enum LabFiles {
    /// ShotLab/ on the Mac from the Simulator, the app's Documents on a phone.
    /// `-lab-folder <folder on the Mac>` sends them elsewhere (a replayed game's files don't belong among the reports).
    static var folder: URL {
        if let other = UserDefaults.standard.string(forKey: "lab-folder") { return URL(fileURLWithPath: other) }
        if let hostHome = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            return URL(fileURLWithPath: hostHome).appendingPathComponent("Documents/GreyInvasionPinball/ShotLab")
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ShotLab")
    }

    /// "playlab-the-lamplight-2026-10-17T22-50-36Z-p12345": the JSON's name without .json, and the screenshot folder.
    /// PID suffix prevents same-second collisions when parallel Simulators run the same table concurrently.
    static func fileStem(prefix: String, table: String, stamp: String) -> String {
        let slug = String(table.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" })
        let pid = ProcessInfo.processInfo.processIdentifier
        return "\(prefix)-\(slug)-" + stamp.replacingOccurrences(of: ":", with: "-") + "-p\(pid)"
    }

    /// Round 6: the share sheet for a report saved on the phone (AirDrop it to the Mac, save it to Files, …).
    static func share(_ url: URL) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow,
              let root = window.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(sheet, animated: true)
    }

    /// Writes a file into a subfolder of the lab folder (screenshots).
    static func writeData(_ data: Data, folder sub: String, name: String) -> Bool {
        let dir = folder.appendingPathComponent(sub)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent(name))
            return true
        } catch {
            print("LAB: couldn't write \(name): \(error)")
            return false
        }
    }

    static func write<T: Encodable>(_ value: T, prefix: String, table: String, stamp: String, to file: URL? = nil) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return "couldn't encode" }
        let folder = file?.deletingLastPathComponent() ?? Self.folder
        let name = file?.lastPathComponent ?? fileStem(prefix: prefix, table: table, stamp: stamp) + ".json"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(name), options: .atomic)
            print("LAB: saved \(folder.appendingPathComponent(name).path)")
            return name
        } catch {
            print("LAB: save failed: \(error)")
            return "save failed"
        }
    }
}
/// 2026-12-11 (`Lab.feedPolicy`, on by default; `=0` turns it off): per table and lower flipper, how much of a feed seen coming down the inlane is
/// cradled, from measured returns (tools/playlab_feeds.py, docs/LAMPLIGHT-CRADLE-DRAINS.md). It replaces the skill's
/// cradle share for that flipper (see `PlaySkill.feedCradleChance(policy:)`); a feed that isn't cradled is flipped
/// as before (a lit goal's inlane window, else mid-face). Tables without an entry play as before.
nonisolated enum PlayLabFeeds {
    struct Policy {
        let cradle: Double
        /// From PlayLabWindows.feedPolicy: measured for this skill itself, so it's played as it stands.
        var measured = false
    }

    /// 2026-12-24 (`Lab.feedMeasured=1`, off by default): the measured choices per skill that tools/playlab_feeds.py writes
    /// into PlayLabWindows.feedPolicy. A flipper without a clear winner has no entry there and plays as it does now: the
    /// hand-set choice below, else the skill's own cradle share.
    static func policies(table: String, skill: PlaySkill) -> [String: Policy] {
        var out = tables[table] ?? [:]
        guard LabOverrides.on("Lab.feedMeasured", false) else { return out }
        for (flipper, bySkill) in PlayLabWindows.feedPolicy[table] ?? [:] {
            if let share = bySkill[skill.rawValue] { out[flipper] = Policy(cradle: share, measured: true) }
        }
        return out
    }

    static let tables: [String: [String: Policy]] = [
        // Expert, 120 Hz: a left feed flipped live reaches the loft 92% (2.5% drain in 5 s), cradled and aimed 49-54%;
        // a right feed cradled drains 0.2-0.6%, flipped live 14-20%. The inlane Shot Lab (2026-12-11) has no reliable
        // aimed loft window from the left inlane (ramp at 30-37 pt, 6 of 14 trials; the rest drain or nothing), so the
        // left feed keeps the robot's mid-face flip, which is what reaches the loft.
        "The Lamplight": [
            "left": Policy(cradle: 0),
            "right": Policy(cradle: 1),
        ],
        // 2026-12-24, from the measured choices: cradled left feeds drain 5.1% within 15 s, flipped ones 7.5%, and in whole
        // games the expert scored twice as much. Expert only: the other skills keep their own share, which this can't raise.
        "Grand Tour": [
            "left": Policy(cradle: 1),
        ],
    ]
}

#endif
