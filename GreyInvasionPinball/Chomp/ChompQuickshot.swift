// Pinball Lab Table 07 (CHOMP!), M6 v9: QUICKSHOTS — the real table's, same name.
// Pure rules: the scene feeds it the mini lane, the harpoon lane, the fin and time.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): "If the harpoon lane isn't lit to attach a barrel to
// Jaws, it can be lit for quickshot by rolling through the right lane above the mini-flipper"; "shoot the fin drop target
// shortly following the harpoon lane shot to collect the quickshot award"; the base value is 3M + 200K per beachgoer
// rescued; the timer shortens with each quickshot collected; every completed quickshot raises the quickshot multiplier
// by 1x, up to 7x; a missed quickshot resets it; gear is lit at the right ramp for every quickshot; 3 quickshots award an
// extra ball; machete multiplies it (the Flip-Flop Smack shot multiplier isn't built yet). Not given (p): the timer
// (6 s, −1 s each, at least 3 s), whether the lane stays lit after a drain (here it does, a running one is missed), and
// the rollovers after the harpoon lane raising the multiplier (left out).
import Foundation

@MainActor
final class ChompQuickshot {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case lightJunk
        case extraBall
    }

    static let base = 3_000_000, perTourist = 200_000
    static let maxMult = 7
    static let firstSeconds: TimeInterval = 6, minSeconds: TimeInterval = 3

    private(set) var lit = false
    private(set) var running = false
    private(set) var left: TimeInterval = 0
    private(set) var mult = 1
    private(set) var made = 0
    private var extraBallGiven = false

    var seconds: TimeInterval { max(Self.minSeconds, Self.firstSeconds - Double(made)) }

    /// M6 v12: Salty's Shack — max quickshot (7x).
    func maxMultiplier() { mult = Self.maxMult }

    func newGame() { lit = false; running = false; left = 0; mult = 1; made = 0; extraBallGiven = false }

    /// The lane above the mini flipper lights the harpoon lane (unless Kevin wants it for a barrel).
    func miniLane(harpoonTaken: Bool) -> [Effect] {
        guard !lit, !running, !harpoonTaken else { return [] }
        lit = true
        return [.note("QUICKSHOT LIT · HARPOON LANE")]
    }

    func harpoonLane() -> [Effect] {
        guard lit, !running else { return [] }
        lit = false
        running = true
        left = seconds
        return [.score(0, "QUICKSHOT · HIT THE FIN · \(Int(left))s · \(mult)X")]
    }

    func fin(tourists: Int) -> [Effect] {
        guard running else { return [] }
        running = false
        let pay = (Self.base + Self.perTourist * tourists) * mult
        made += 1
        mult = min(Self.maxMult, mult + 1)
        var fx: [Effect] = [.score(pay, "QUICKSHOT \(made) · \(ChompCameos.millions(pay))"), .lightJunk]
        if made >= 3, !extraBallGiven { extraBallGiven = true; fx.append(.extraBall) }
        return fx
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard running else { return [] }
        left -= dt
        guard left <= 0 else { return [] }
        return miss()
    }

    /// The fin wasn't hit in time (or the ball was lost): the multiplier goes back to 1x.
    func miss() -> [Effect] {
        guard running else { return [] }
        running = false
        left = 0
        mult = 1
        return [.note("QUICKSHOT MISSED · BACK TO 1X")]
    }

    func statusText() -> String? {
        if running { return "QUICKSHOT · HIT THE FIN · \(Int(left.rounded(.up)))s · \(mult)X" }
        if lit { return "QUICKSHOT LIT · HARPOON LANE · \(mult)X" }
        return nil
    }
}
