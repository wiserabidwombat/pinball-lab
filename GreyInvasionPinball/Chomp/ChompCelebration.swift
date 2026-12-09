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
// M6 v2: the regular CELEBRATION multiball (after a rival shark is captured) plays here too: the same green jackpots
// and supers with the same game-long jackpot value, no new balls, no perks, and its end doesn't end the game; each
// bounty collected adds +1x to SUPER CELEBRATION's super jackpot multiplier (rulesheet).
import Foundation

@MainActor
final class ChompCelebration {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case startMultiball(Int)
        case multiballOver(endsGame: Bool)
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
    /// M6 v2: false = the regular celebration after a capture.
    private(set) var superMode = false
    /// M6 v2: rival-shark bounties collected this game (+1x each to the super's multiplier in SUPER CELEBRATION).
    var bounties = 0
    var superActive: Bool { active && superMode }

    /// M6 v13: Sandcastle Festival fireworks — +150K each to SUPER CELEBRATION's jackpots (rulesheet).
    var fireworks = 0
    static let fireworkStep = 150_000
    var jackpotValue: Int { Self.jackpotBase + Self.jackpotStep * jackpotsScored + (superMode ? Self.fireworkStep * fireworks : 0) }
    private var unlit: Int { ChompShot.beach.count - lit.count }
    var superLit: Bool { active && unlit >= 2 }
    var massiveLit: Bool { active && lit.isEmpty }

    func newGame() { active = false; lit = []; jackpotsScored = 0; total = 0; bumperPerk = false; stayLit = false; superMode = false; bounties = 0; fireworks = 0 }

    /// M6 v2: the regular celebration multiball — the balls already in play (the bounty multiball's).
    func startRegular() -> [Effect] {
        active = true
        superMode = false
        lit = Set(ChompShot.beach)
        bumperPerk = false
        stayLit = false
        total = 0
        return [.score(0, "CELEBRATION MULTIBALL · GREEN JACKPOTS")]
    }

    /// `rescuePlayed` / `searchPlayed`: the perks earned from the two beach multiballs this game.
    func start(rescuePlayed: Bool, searchPlayed: Bool) -> [Effect] {
        active = true
        superMode = true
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
            let pay = jackpotValue * (unlit + 1 + bonusX) * Self.massiveFactor
            total += pay
            lit = Set(ChompShot.beach)
            return [.score(pay, "MASSIVE SUPER JACKPOT · \(ChompCameos.millions(pay))")]
        }
        guard superLit else { return [] }
        let pay = jackpotValue * (unlit + 1 + bonusX)
        total += pay
        if let back = ChompShot.beach.filter({ !lit.contains($0) }).randomElement() { lit.insert(back) }
        return [.score(pay, "SUPER JACKPOT · \(ChompCameos.millions(pay))")]
    }

    private var bonusX: Int { superMode ? bounties : 0 }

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
        if !superMode { return [.multiballOver(endsGame: false), .score(0, "CELEBRATION OVER · \(ChompCameos.millions(total))")] }
        return [.multiballOver(endsGame: true), .score(0, "THE CREW HEADS HOME · \(ChompCameos.millions(total))")]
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
        let sj = massiveLit ? " · MASSIVE SUPER AT THE BOAT" : superLit ? " · SUPER \(ChompCameos.millions(jackpotValue * (unlit + 1 + bonusX)))" : ""
        return "\(superMode ? Self.title : "CELEBRATION") · JACKPOT \(ChompCameos.millions(jackpotValue))" + sj
    }
}
