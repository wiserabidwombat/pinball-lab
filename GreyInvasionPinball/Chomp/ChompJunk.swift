// Pinball Lab Table 07 (CHOMP!), M6 v5: BEACH JUNK — the real table's gear, renamed (the plan: Bird-watching
// Binoculars, Snorkel, Fitness Tracker, Pool Noodle, Dog Crate, Lawn Darts; sold to Captain Salty).
// Pure rules: the scene owns the lit count (game.beachJunkLit, raised by skill shots 2–3, the 2nd cameo boost, the 8th
// tourist and a first-try Mako-Moto) and asks this class whether each piece's effect applies.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): one right ramp shot collects the flashing gear; the
// right flipper cycles the lit options; in cycle order — Binoculars: two beachgoers per shark tower target, used up
// after 3; Oxygen Tank: for the ball, ball save +5 s and mode timers +8 s; Tracker: the next three chum line advances
// go twice as fast; Barrel Hook: extends Jaws Multiball, another ball launches when it would return to single-ball
// play; Shark Cage: a one-time ball save armed by a fin hit, kept until it saves a ball; Dart: the next bounty hunt
// advances twice as fast and its bounty gets +1x. After all six are found, the right ramp again lets you sell or keep:
// selling pays by unused pieces (partly used counts as unused): 1 = 45M, 2 = 75M, 3 = 120M, 4 = 180M, 5 = 240M,
// 6 = 375M, plus 50M per Quint's Challenge knot; keeping pays 15M + 5M per earlier cash-out. Selling all gear also
// qualifies the Great White hunt. Not built / p: the Snorkel's +8 s on mode timers; later cash-outs repeat the table
// (the rulesheet's are "first-time values"); the sell offer needs a lit Beach Junk (p), so it isn't on every ramp.
import Foundation

@MainActor
final class ChompJunk {
    enum Piece: Int, CaseIterable {
        case binoculars, snorkel, tracker, noodle, crate, darts
        var title: String {
            switch self {
            case .binoculars: return "BIRD-WATCHING BINOCULARS"
            case .snorkel: return "SNORKEL"
            case .tracker: return "FITNESS TRACKER"
            case .noodle: return "POOL NOODLE"
            case .crate: return "DOG CRATE"
            case .darts: return "LAWN DARTS"
            }
        }
        var effect: String {
            switch self {
            case .binoculars: return "2 TOURISTS A TOWER HIT ×3"
            case .snorkel: return "+5s BALL SAVE"
            case .tracker: return "STINK LINE 2X ×3"
            case .noodle: return "KEVIN MULTIBALL +1 BALL"
            case .crate: return "THE FIN ARMS A BALL SAVE"
            case .darts: return "NEXT RIVAL SHARK 2X"
            }
        }
    }

    enum Effect {
        case score(Int, String?)
        case note(String)
        case collected(Piece)
        case sellOffer(sell: Int, keep: Int)
    }

    static let sellTable = [0, 45_000_000, 75_000_000, 120_000_000, 180_000_000, 240_000_000, 375_000_000]
    static let perKnot = 50_000_000
    static let keepBase = 15_000_000, keepStep = 5_000_000

    private(set) var found: Set<Piece> = []
    private(set) var used: Set<Piece> = []
    private(set) var flashing: Piece = .binoculars
    private(set) var cashOuts = 0
    private(set) var everSold = false
    private var binocularsLeft = 0
    private var trackerLeft = 0
    private var noodleReady = false
    private var crateReady = false
    private(set) var crateArmed = false
    private var dartReady = false
    private var snorkelThisBall = false

    var allFound: Bool { found.count == Piece.allCases.count }
    private var unused: Int { found.subtracting(used).count }

    func newGame() {
        found = []; used = []; flashing = .binoculars; cashOuts = 0; everSold = false
        resetUses()
    }

    private func resetUses() {
        binocularsLeft = 0; trackerLeft = 0; noodleReady = false; crateReady = false; crateArmed = false
        dartReady = false; snorkelThisBall = false
    }

    /// The right flipper: the next piece not yet found flashes.
    func cycle() {
        let order = Piece.allCases.filter { !found.contains($0) }
        guard !order.isEmpty else { return }
        if let i = order.firstIndex(of: flashing) { flashing = order[(i + 1) % order.count] } else { flashing = order[0] }
    }

    private func settleFlashing() {
        if found.contains(flashing), let next = Piece.allCases.first(where: { !found.contains($0) }) { flashing = next }
    }

    /// The right ramp with `lit` Beach Junk lit: collect the flashing piece, or (all six found) the sell / keep offer.
    func rightRamp(lit: Int, knots: Int) -> [Effect] {
        guard lit > 0 else { return [] }
        if allFound {
            let sell = Self.sellTable[unused] + Self.perKnot * knots
            let keep = Self.keepBase + Self.keepStep * cashOuts
            return [.sellOffer(sell: sell, keep: keep)]
        }
        settleFlashing()
        let p = flashing
        found.insert(p)
        switch p {
        case .binoculars: binocularsLeft = 3
        case .snorkel: snorkelThisBall = true
        case .tracker: trackerLeft = 3
        case .noodle: noodleReady = true
        case .crate: crateReady = true
        case .darts: dartReady = true
        }
        settleFlashing()
        var fx: [Effect] = [.collected(p), .score(0, "BEACH JUNK · \(p.title) · \(p.effect)")]
        if allFound { fx.append(.note("ALL SIX FOUND · SALTY'S BUYING AT THE RIGHT RAMP")) }
        return fx
    }

    /// The card's answer (robots and the Rules Lab sell).
    func sell(_ yes: Bool, offer: (sell: Int, keep: Int)) -> [Effect] {
        guard allFound else { return [] }
        if yes {
            cashOuts += 1
            everSold = true
            found = []; used = []; flashing = .binoculars
            resetUses()
            return [.score(offer.sell, "SOLD TO SALTY · \(ChompCameos.millions(offer.sell))")]
        }
        return [.score(offer.keep, "KEEPING THE JUNK · \(ChompCameos.millions(offer.keep))")]
    }

    // MARK: the pieces' effects (each returns whether it applies, and uses it up)

    func useBinoculars() -> Bool {
        guard binocularsLeft > 0 else { return false }
        binocularsLeft -= 1
        if binocularsLeft == 0 { used.insert(.binoculars) }
        return true
    }

    func useTracker() -> Bool {
        guard trackerLeft > 0 else { return false }
        trackerLeft -= 1
        if trackerLeft == 0 { used.insert(.tracker) }
        return true
    }

    /// Kevin Multiball would end: one more ball instead (once).
    func useNoodle() -> Bool {
        guard noodleReady else { return false }
        noodleReady = false
        used.insert(.noodle)
        return true
    }

    /// A fin hit arms the Dog Crate's save (kept until it saves a ball).
    func armCrate() -> Bool {
        guard crateReady, !crateArmed else { return false }
        crateArmed = true
        return true
    }

    func useCrateSave() -> Bool {
        guard crateArmed else { return false }
        crateArmed = false
        crateReady = false
        used.insert(.crate)
        return true
    }

    func useDart() -> Bool {
        guard dartReady else { return false }
        dartReady = false
        used.insert(.darts)
        return true
    }

    /// The Snorkel lasts for the ball it was collected on.
    func ballEnded() {
        if snorkelThisBall { snorkelThisBall = false; used.insert(.snorkel) }
    }

    func statusText(lit: Int) -> String? {
        guard lit > 0 else { return nil }
        if allFound { return "SALTY'S BUYING · RIGHT RAMP" }
        settleFlashing()
        return "BEACH JUNK · RIGHT RAMP: \(flashing.title) · RIGHT FLIPPER CHANGES"
    }

    #if DEBUG
    func debugFindAll() { for p in Piece.allCases { found.insert(p) } }
    func debugFlash(_ p: Piece) { flashing = p }                                // M6 v22
    #endif
}
