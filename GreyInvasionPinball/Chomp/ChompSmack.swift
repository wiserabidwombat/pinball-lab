// Pinball Lab Table 07 (CHOMP!), M6 v10: the FLIP-FLOP SMACK — the real table's machete, renamed (the plan).
// Pure rules: the scene feeds it the Fish Phone bank completion, the left inlane, the harpoon lane and shots; while a
// smack is armed the scene multiplies everything the next shot scores (game.shotMultiplier for that switch).
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): completing the left target bank while "light
// machete" is lit lights a return lane for machete; the multiplier is awarded on the next shot made after rolling
// through that lane (or a ramp that feeds it); it starts at 2x and goes up +1x permanently for every completed shark
// encounter (cameo), a first-attempt bounty capture other than Mako, and completing night search; temporary +1x from
// rescuing Pipit (Biscuit, later) and completing the drop targets; once the base is at 4x the harpoon lane must be
// hit to relight "light machete"; it can't be lit during multiballs or wizard modes but carries its value into them;
// the gear cash-out can't be multiplied. Not given (p): which return lane (here the left inlane — the center ramp's
// U-turn wire feeds it), how long the armed shot waits (here until a shot is made or the ball drains), "light machete"
// lit at the start of a game.
import Foundation

@MainActor
final class ChompSmack {
    enum Effect {
        case note(String)
        case score(Int, String?)
    }

    static let baseMult = 2

    private(set) var lightLit = true            // "light machete"
    private(set) var laneLit = false
    private(set) var armed = false
    private(set) var needsHarpoon = false
    private var tempBonus = 0

    func newGame() { lightLit = true; laneLit = false; armed = false; needsHarpoon = false; tempBonus = 0 }

    /// The multiplier with `permanent` (+1x each from cameos, captures, Night Search).
    func mult(permanent: Int) -> Int { Self.baseMult + permanent + tempBonus }

    /// The Fish Phone (left) bank completed in single-ball play.
    func bankComplete(permanent: Int) -> [Effect] {
        guard lightLit, !laneLit, !armed else { return [] }
        lightLit = false
        laneLit = true
        return [.score(0, "FLIP-FLOP SMACK \(mult(permanent: permanent))X LIT · INLANES")]   // v11: either inlane
    }

    func leftInlane(permanent: Int) -> [Effect] {
        guard laneLit else { return [] }
        laneLit = false
        armed = true
        return [.note("SMACK \(mult(permanent: permanent))X · NEXT SHOT")]
    }

    /// A shot was made while armed: returns the multiplier to apply to what it scores (nil = not armed).
    func useOnShot(permanent: Int) -> Int? {
        guard armed else { return nil }
        let m = mult(permanent: permanent)
        armed = false
        tempBonus = 0
        if Self.baseMult + permanent >= 4 { needsHarpoon = true } else { lightLit = true }
        return m
    }

    /// At a 4x+ base the harpoon lane relights "light machete".
    func harpoonLane() -> [Effect] {
        guard needsHarpoon else { return [] }
        needsHarpoon = false
        lightLit = true
        return [.note("FLIP-FLOP SMACK RELIT · COMPLETE THE FISH PHONE BANK")]
    }

    /// Biscuit's temporary +1x (for the next smack).
    func addTemporary() { tempBonus += 1 }

    func ballLost() { armed = false }

    func statusText(permanent: Int) -> String? {
        if armed { return "SMACK \(mult(permanent: permanent))X · NEXT SHOT" }
        if laneLit { return "FLIP-FLOP SMACK \(mult(permanent: permanent))X · INLANES" }
        return nil
    }
}
