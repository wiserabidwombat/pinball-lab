// Pinball Lab Table 07 (CHOMP!), M5 v17: SUPER CELEBRATION — the real table's 6-ball finale after the final wizard
// mode. Pure rules: the scene feeds it shots, the bumper and the end of the multiball.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): "a 6-ball multiball with a 30-second ball saver";
// it plays like the celebration multiball (green flashing shots for jackpots worth 250K + 75K per jackpot scored, the
// value kept for the whole game; each arrow unlights when collected; a super jackpot at the captive ball / shark shot
// once 2 or more arrows are unlit, worth (jackpot value) × (unlit arrows + 1); a super relights a green arrow, and
// relighting all of them unlights the super; collecting all the green arrows lights a massive super that relights them
// all); all reel spins score 250K; perks from earlier play: Rescue → every pop bumper hit scores 10M, Search → all
// jackpots stay lit; when it drains to one ball the game ends, with the end-of-ball bonus one last time. Not built yet:
// the other perks (fireworks, bounty hunts, Say Ah!) and the regular celebration multiballs. The massive super's
// value isn't given: here the super × 2 (p).
import Foundation

@MainActor
final class ChompCelebration {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case startMultiball(Int)
        case multiballOver
    }

    static let title = "SUPER CELEBRATION"
    static let balls = 6
    static let saveSeconds: TimeInterval = 30
    static let jackpotBase = 250_000, jackpotStep = 75_000
    static let reelSpin = 250_000
    static let bumperPerk = 10_000_000
    static let massiveFactor = 2                    // p

    private(set) var active = false
    private(set) var lit: Set<ChompShot> = []
    private(set) var jackpotsScored = 0             // kept for the whole game (the jackpot value grows with it)
    private(set) var bumperPerk = false
    private(set) var stayLit = false
    private(set) var total = 0

    var jackpotValue: Int { Self.jackpotBase + Self.jackpotStep * jackpotsScored }
    private var unlit: Int { ChompShot.beach.count - lit.count }
    var superLit: Bool { active && unlit >= 2 }
    var massiveLit: Bool { active && lit.isEmpty }

    func newGame() { active = false; lit = []; jackpotsScored = 0; total = 0; bumperPerk = false; stayLit = false }

    /// `rescuePlayed` / `searchPlayed`: the perks earned from the two beach multiballs this game.
    func start(rescuePlayed: Bool, searchPlayed: Bool) -> [Effect] {
        active = true
        lit = Set(ChompShot.beach)
        bumperPerk = rescuePlayed
        stayLit = searchPlayed
        total = 0
        var perks: [String] = []
        if rescuePlayed { perks.append("BUMPERS 10M") }
        if searchPlayed { perks.append("JACKPOTS STAY LIT") }
        return [.startMultiball(Self.balls),
                .score(0, Self.title + (perks.isEmpty ? "" : " · " + perks.joined(separator: " · ")))]
    }

    func shot(_ s: ChompShot) -> [Effect] {
        guard active else { return [] }
        if lit.contains(s) {
            let pay = jackpotValue
            jackpotsScored += 1
            total += pay
            if !stayLit { lit.remove(s) }
            var fx: [Effect] = [.score(pay, "CELEBRATION JACKPOT · \(ChompCameos.millions(pay))")]
            if lit.isEmpty { fx.append(.note("MASSIVE SUPER JACKPOT LIT · THE BOAT")) }
            return fx
        }
        guard s == .boat else { return [] }
        if massiveLit {
            let pay = jackpotValue * (unlit + 1) * Self.massiveFactor
            total += pay
            lit = Set(ChompShot.beach)
            return [.score(pay, "MASSIVE SUPER JACKPOT · \(ChompCameos.millions(pay))")]
        }
        guard superLit else { return [] }
        let pay = jackpotValue * (unlit + 1)
        total += pay
        if let back = ChompShot.beach.filter({ !lit.contains($0) }).randomElement() { lit.insert(back) }
        return [.score(pay, "SUPER JACKPOT · \(ChompCameos.millions(pay))")]
    }

    /// The Rescue perk: every pop bumper hit scores 10M.
    func bumperHit() -> [Effect] {
        guard active, bumperPerk else { return [] }
        total += Self.bumperPerk
        return [.score(Self.bumperPerk, nil)]
    }

    func multiballEnded() -> [Effect] {
        guard active else { return [] }
        active = false
        lit = []
        return [.multiballOver, .score(0, "THE CREW HEADS HOME · \(ChompCameos.millions(total))")]
    }

    /// Lamp state for a shot: green = a jackpot, gold = the super / massive super at the boat.
    enum Lamp { case off, green, superJackpot }
    func lamp(_ s: ChompShot) -> Lamp {
        guard active else { return .off }
        if lit.contains(s) { return .green }
        if s == .boat, superLit || massiveLit { return .superJackpot }
        return .off
    }

    func statusText() -> String? {
        guard active else { return nil }
        let sj = massiveLit ? " · MASSIVE SUPER AT THE BOAT" : superLit ? " · SUPER \(ChompCameos.millions(jackpotValue * (unlit + 1)))" : ""
        return "\(Self.title) · JACKPOT \(ChompCameos.millions(jackpotValue))" + sj
    }
}
