// Pinball Lab Table 07 (CHOMP!), M6 v12: SALTY'S BAIT, TACKLE & THERAPY — the real table's Quint's Shack, renamed (the
// plan). Pure rules: the scene feeds it wave ramp shots and the right ramp, and says which awards are free right now.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): the right ramp is lit after advancing ORCA with
// strong shots up the left wave ramp (here: a made wave ramp — our S-A-L-T letters stand in for ORCA); if the bounty
// hunt isn't lit, the shack always lights a bounty hunt; otherwise the rewards are: light shark encounter, 1 or 2
// beachgoers, activate fish finder, gear, max quickshot (7x), Quint's Challenge, life ring, shark ramps (Pro), add 5M to
// bonus, +1x bonus, or 5M. Not given (p): how it picks (here at random among the awards not already lit), "light shark
// encounter" and "shark ramps" (left out), +1x bonus for this ball only.
import Foundation

@MainActor
final class ChompShack {
    enum Award: CaseIterable {
        case lightHunt, tourists, fishPhone, junk, maxQuickshot, knot, tube, bonus5M, bonusX, points5M
        var title: String {
            switch self {
            case .lightHunt: return "RIVAL SHARK LIT"
            case .tourists: return "TOURISTS ON THE BEACH"
            case .fishPhone: return "FISH PHONE LIT"
            case .junk: return "BEACH JUNK LIT"
            case .maxQuickshot: return "QUICKSHOT 7X"
            case .knot: return "KNOT SCHOOL LIT"
            case .tube: return "INNER TUBE LIT"
            case .bonus5M: return "+5M BONUS"
            case .bonusX: return "+1X BONUS"
            case .points5M: return "5M"
            }
        }
    }

    enum Effect {
        case score(Int, String?)
        case award(Award)
    }

    private(set) var lit = false
    private(set) var visits = 0

    func newGame() { lit = false; visits = 0 }

    func waveRamp() -> [Effect] {
        guard !lit else { return [] }
        lit = true
        return [.score(0, "SALTY'S SHACK LIT · RIGHT RAMP")]
    }

    /// The lit right ramp. `huntCanLight`: no hunt lit or running (then that's the award); `free`: awards available now.
    func rightRamp(huntCanLight: Bool, free: [Award]) -> [Effect] {
        guard lit else { return [] }
        lit = false
        visits += 1
        var a: Award = huntCanLight ? .lightHunt : (free.filter { $0 != .lightHunt }.randomElement() ?? .points5M)
        if !huntCanLight, let p = debugPick, free.contains(p) { a = p }   // M6 v22: the Rules Lab's pick
        debugPick = nil
        return [.score(a == .points5M ? 5_000_000 : 0, "SALTY'S BAIT, TACKLE & THERAPY · \(a.title)"), .award(a)]
    }

    func statusText() -> String? { lit ? "SALTY'S SHACK LIT · RIGHT RAMP" : nil }
    var debugPick: Award?                                           // M6 v22 (Rules Lab only)
}
