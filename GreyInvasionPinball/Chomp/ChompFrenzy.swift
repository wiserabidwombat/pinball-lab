// Pinball Lab Table 07 (CHOMP!), M6 v7: FEEDING FRENZY — the real table's, same name (the plan keeps it).
// Pure rules: the scene feeds it shark tower set completions, every switch, reel turns, the flashing target hits and
// time; the points go to the game-long frenzy bank (game.frenzyBank), paid in every end-of-ball bonus.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): it starts after enough complete shark tower target
// sets — 2 for the first, then 5 for the second, and so on; it's timed; the flashing shark tower targets score per hit;
// the base value rises with each switch hit (15K for spins, 75K for other hits); multipliers 1x, 2x and 3x for the
// first, second and third flashing target hit; the total is kept for the whole game and paid in the end-of-ball bonus
// (× the bonus multiplier); each later frenzy adds 250K to the base target value; the bounty gets 2.5M per flashing
// target hit during a frenzy. Not given (p): the duration (20 s), the starting base (500K), the later set counts (+3
// each: 2, 5, 8, …), what happens after all three are hit (they flash again, back to 1x).
import Foundation

@MainActor
final class ChompFrenzy {
    enum Effect {
        case bank(Int, String?)              // points into the frenzy bank (+ a banner)
        case note(String)
        case started
        case targetHit                       // a flashing target was hit (the bounty's 2.5M)
    }

    static let seconds: TimeInterval = 20
    static let startBase = 500_000, laterStep = 250_000
    static let perSpin = 15_000, perSwitch = 75_000
    static let firstSets = 2, nextSets = 5, setsStep = 3

    private(set) var active = false
    private(set) var left: TimeInterval = 0
    private(set) var flashing: Set<Int> = []
    private(set) var frenzies = 0
    private(set) var setsTowardNext = 0
    private(set) var total = 0                     // this frenzy
    private var base = startBase
    private var hitsThisRound = 0
    var debugHits: Int { hitsThisRound }                    // M6 v22 (Rules Lab)

    var setsNeeded: Int { frenzies == 0 ? Self.firstSets : Self.nextSets + Self.setsStep * (frenzies - 1) }
    var value: Int { base }

    func newGame() { active = false; left = 0; flashing = []; frenzies = 0; setsTowardNext = 0; total = 0; base = Self.startBase; hitsThisRound = 0 }

    /// All three shark tower targets down (single-ball play).
    func towerSetComplete() -> [Effect] {
        guard !active else { return [] }
        setsTowardNext += 1
        guard setsTowardNext >= setsNeeded else { return [.note("FEEDING FRENZY \(setsTowardNext)/\(setsNeeded)")] }
        setsTowardNext = 0
        active = true
        left = Self.seconds
        base = Self.startBase + Self.laterStep * frenzies
        frenzies += 1
        flashing = [0, 1, 2]
        hitsThisRound = 0
        total = 0
        return [.started, .bank(0, "FEEDING FRENZY! · HIT THE FLASHING TOWER TARGETS · \(Int(Self.seconds))s")]
    }

    /// Any other switch raises the value.
    func switchHit(_ name: String) {
        guard active, name != "sharkTower" else { return }
        base += name == "spinner" ? Self.perSpin : Self.perSwitch
    }

    func spins(_ n: Int) { if active { base += Self.perSpin * n } }

    func targetHit(_ i: Int) -> [Effect] {
        guard active, flashing.contains(i) else { return [] }
        flashing.remove(i)
        hitsThisRound += 1
        let pay = base * hitsThisRound
        total += pay
        if flashing.isEmpty { flashing = [0, 1, 2]; hitsThisRound = 0 }
        return [.targetHit, .bank(pay, "FRENZY \(ChompCameos.millions(pay)) · BANKED \(ChompCameos.millions(total))")]
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard active else { return [] }
        left -= dt
        guard left <= 0 else { return [] }
        return end()
    }

    /// The ball was lost (or a mode that plays alone started): the frenzy ends.
    func end() -> [Effect] {
        guard active else { return [] }
        active = false
        left = 0
        flashing = []
        return [.note("FEEDING FRENZY OVER · \(ChompCameos.millions(total)) TO THE BONUS")]
    }

    func statusText() -> String? {
        guard active else { return nil }
        return "FEEDING FRENZY · \(ChompCameos.millions(base)) · \(hitsThisRound + 1)X NEXT · \(Int(left.rounded(.up)))s"
    }
}
