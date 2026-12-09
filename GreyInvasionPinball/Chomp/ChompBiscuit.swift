// Pinball Lab Table 07 (CHOMP!), M6 v11: BISCUIT — the real table's Pipit (the dog), renamed (the plan).
// Pure rules: the scene feeds it the Fish Phone bank completion, shots and time, and says which awards are free.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com) and Kineticist: completing the left target bank
// throws a stick for Pipit to fetch at a random lit shot; collect it before time runs out to score 5M × a multiplier
// that rises each time Pipit succeeds; every fetch also finds an award, in order (Pro): +1x machete (temporary), light
// gear, light life ring, light gear, light Quint's Challenge, then +1x machete; an award that's already available
// (life ring / Quint's Challenge lit) becomes +1x machete. Not given (p): the stick's time (15 s), which shots (the
// five beach shots), whether Pipit needs lighting first (here a stick is thrown on every bank completion while none
// is out, single-ball play), the multiplier's step (+1x a fetch).
import Foundation

@MainActor
final class ChompBiscuit {
    enum Award { case smack, junk, tube, knot }
    enum Effect {
        case score(Int, String?)
        case note(String)
        case award(Award)
    }

    static let order: [Award] = [.smack, .junk, .tube, .junk, .knot]
    static let seconds: TimeInterval = 15
    static let value = 5_000_000

    private(set) var stick: ChompShot?
    private(set) var left: TimeInterval = 0
    private(set) var fetches = 0
    private var mult: Int { fetches + 1 }

    func newGame() { stick = nil; left = 0; fetches = 0 }

    /// The Fish Phone bank completed (single-ball play): throw a stick.
    func bankComplete() -> [Effect] {
        guard stick == nil, let s = ChompShot.beach.randomElement() else { return [] }
        stick = s
        left = Self.seconds
        return [.score(0, "BISCUIT'S STICK · \(s.label) · \(Int(Self.seconds))s")]
    }

    /// A shot; `tubeLit` / `knotLit` say whether those awards are already out (then the smack takes their place).
    func shot(_ s: ChompShot, tubeLit: Bool, knotLit: Bool) -> [Effect] {
        guard let target = stick, s == target else { return [] }
        stick = nil
        left = 0
        let pay = Self.value * mult
        var award = fetches < Self.order.count ? Self.order[fetches] : .smack
        if (award == .tube && tubeLit) || (award == .knot && knotLit) { award = .smack }
        fetches += 1
        let name: String
        switch award {
        case .smack: name = "+1X FLIP-FLOP SMACK"
        case .junk: name = "BEACH JUNK LIT"
        case .tube: name = "INNER TUBE LIT"
        case .knot: name = "KNOT SCHOOL LIT"
        }
        return [.score(pay, "GOOD BOY, BISCUIT! · \(ChompCameos.millions(pay)) · \(name)"), .award(award)]
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard stick != nil else { return [] }
        left -= dt
        guard left <= 0 else { return [] }
        stick = nil
        left = 0
        return [.note("BISCUIT LOST THE STICK")]
    }

    func ballLost() { stick = nil; left = 0 }

    func statusText() -> String? {
        guard let s = stick else { return nil }
        return "BISCUIT'S STICK · \(s.label) · \(Int(left.rounded(.up)))s"
    }

    #if DEBUG
    func debugThrow(_ s: ChompShot) { stick = s; left = Self.seconds }
    #endif
}
