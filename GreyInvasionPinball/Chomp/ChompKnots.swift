// Pinball Lab Table 07 (CHOMP!), M6 v1: SALTY'S KNOT SCHOOL — the real table's Quint's Challenge, renamed (the plan:
// "spell S-A-L-T at the Surf ramp; timed combo knots raise the bonus multiplier").
// Pure rules: the scene feeds it switch names (from cameoEvent), the right inlane and time.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): completing the 4-letter word at the left "wave"
// ramp lights the right return lane for the challenge; the combo sequence starts only when its first shot is made
// (for knots 3 and 4 there's limited time to make that first shot); one attempt per knot; each challenge is harder,
// with shorter timers for each shot; the knot sequences (Pro): easy "left orbit – right ramp – chum bucket" or "center
// ramp – right ramp – chum bucket"; medium "left orbit – right ramp – wave ramp" or "center ramp – reel spinner – chum
// bucket"; hard "reel spinner – harpoon lane – right ramp" or "center ramp – right ramp – center ramp – reel"; extra
// hard "center ramp – reel – harpoon lane – life ring target" or "wave ramp – harpoon lane – life ring target"; the
// first knot of a game +1x bonus for that ball only, later knots +1x for the rest of the game; while it's lit at the
// return lane the word can't advance. Not given (placeholders, p): the shot timers (12 / 10 / 8 / 6 s), the first-shot
// time for knots 3–4 (10 s), points (1M a combo shot, 5M a knot); the 50M gear cash-out (Beach Junk) isn't built.
import Foundation

@MainActor
final class ChompKnots {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case knotTied(firstOfGame: Bool)
    }

    static let title = "SALTY'S KNOT SCHOOL"
    static let word = Array("SALT")
    static let sequences: [[[String]]] = [
        [["leftLoop", "rightRamp", "chumBucket"], ["centerRamp", "rightRamp", "chumBucket"]],
        [["leftLoop", "rightRamp", "waveRamp"], ["centerRamp", "reel", "chumBucket"]],
        [["reel", "harpoonGate", "rightRamp"], ["centerRamp", "rightRamp", "centerRamp", "reel"]],
        [["centerRamp", "reel", "harpoonGate", "buoy"], ["waveRamp", "harpoonGate", "buoy"]],
    ]
    static let shotSeconds: [TimeInterval] = [12, 10, 8, 6]   // p
    static let firstShotSeconds: TimeInterval = 10            // p (knots 3 and 4)
    static let comboShot = 1_000_000                          // p
    static let knotValue = 5_000_000                          // p
    static let labels = ["leftLoop": "LEFT LOOP", "rightRamp": "RIGHT RAMP", "chumBucket": "CHUM BUCKET",
                         "centerRamp": "CENTER RAMP", "waveRamp": "WAVE RAMP", "reel": "REEL",
                         "harpoonGate": "HARPOON LANE", "buoy": "BUOY"]

    private(set) var letters = 0
    private(set) var lit = false
    private(set) var running = false
    private(set) var knots = 0                     // tied this game
    /// M6 v15: Thrash's reward — a slipped knot gets one more try (the right inlane relights it).
    var twoTries = false
    private var retryUsed = false
    private var sequence: [String] = []
    private var step = 0
    private var timeLeft: TimeInterval = 0
    private var level: Int { min(knots, Self.sequences.count - 1) }

    /// The switch name of the next shot in the running knot (the Rules Lab aims at it; the scene lights it).
    var nextTarget: String? { running && step < sequence.count ? sequence[step] : nil }

    func newGame() { letters = 0; lit = false; running = false; knots = 0; sequence = []; step = 0; retryUsed = false }   // v16c

    /// A drain ends a knot in progress (it stays lost; the word starts again). A lit inlane stays lit.
    func ballEnded() { if running { running = false; letters = 0 } }

    /// M6 v11: Biscuit's award — the knot school lit without spelling SALT (false if it's already lit or running).
    func lightFromBiscuit() -> Bool {
        guard !lit, !running else { return false }
        lit = true                                      // v12b: a part-spelled SALT is kept (it can't advance while lit)
        return true
    }

    /// The right return lane: starts the lit challenge.
    func rightInlane() -> [Effect] {
        guard lit, !running else { return [] }
        lit = false
        running = true
        sequence = Self.sequences[level].randomElement()!
        step = 0
        timeLeft = level >= 2 ? Self.firstShotSeconds : 0     // knots 3–4: a clock for the first shot too
        let names = sequence.map { Self.labels[$0] ?? $0 }.joined(separator: " → ")
        return [.score(0, "KNOT \(knots + 1) · \(names)")]
    }

    /// Any switch (from cameoEvent): the wave ramp spells the word; the running knot takes its next shot.
    func event(_ name: String) -> [Effect] {
        if running {
            guard step < sequence.count, name == sequence[step] else { return [] }
            step += 1
            if step == sequence.count { return tie() }
            timeLeft = Self.shotSeconds[level]
            let next = Self.labels[sequence[step]] ?? sequence[step]
            return [.score(Self.comboShot, "KNOT \(knots + 1) · \(step)/\(sequence.count) · \(next)")]
        }
        guard name == "waveRamp", !lit else { return [] }
        letters += 1
        if letters >= Self.word.count {
            letters = 0
            lit = true
            return [.score(0, "\(Self.title) LIT · RIGHT INLANE")]
        }
        return [.note(String(Self.word.prefix(letters)) + String(repeating: "·", count: Self.word.count - letters))]
    }

    private func tie() -> [Effect] {
        running = false
        retryUsed = false                                  // M6 v15
        let first = knots == 0
        knots += 1
        return [.score(Self.knotValue, "KNOT \(knots) TIED · BONUS +1X" + (first ? " THIS BALL" : "")),
                .knotTied(firstOfGame: first)]
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard running, timeLeft > 0 else { return [] }     // 0 = the first shot isn't timed
        timeLeft -= dt
        guard timeLeft <= 0 else { return [] }
        running = false
        if twoTries, !retryUsed {                          // M6 v15
            retryUsed = true
            lit = true
            return [.note("KNOT SLIPPED · ONE MORE TRY · RIGHT INLANE")]
        }
        retryUsed = false
        return [.note("KNOT SLIPPED · SPELL SALT AGAIN")]
    }

    func statusText() -> String? {
        if running, let n = nextTarget {
            let t = timeLeft > 0 ? " · \(max(0, Int(timeLeft.rounded(.up))))s" : ""
            return "KNOT \(knots + 1) · \(Self.labels[n] ?? n)" + t
        }
        if lit { return "\(Self.title) LIT · RIGHT INLANE" }
        return nil
    }
}
