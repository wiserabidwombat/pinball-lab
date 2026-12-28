// Pinball Lab Table 09 (Quest & Flipper) T9 M6 v1: loot from the search shots (Notion: "search shots find hidden
// items"). Each search spot gives one find per visit: the Hollow Log's first catch, the Graveyard once the spinner has
// dug enough, and the Old Well's first catch (the risky shot, so the best pool). A find changes the run at once (HP,
// gold, gear), so it goes back to the map with the rest of the run. Numbers are first guesses.
import CoreGraphics
import Foundation

enum QfSearchSpot { case log, graveyard, well }

enum QfLoot {
    /// Graveyard spins needed to unearth its find (a fast pass through the spinner digs ~5–7).
    static let digNeeded: CGFloat = 25

    /// Gear names, as kept in QfRunState.loot (the shop sells some of the same gear).
    static let barkShield = "Bark Shield"
    static let lanternBall = "Lantern Ball"
    static let ironRing = "Iron Ring"
    static let mothCharm = "Moth Charm"

    /// Iron Ring: the ball hits this much harder.
    static let ironRingStrength: CGFloat = 0.25

    /// Finds one thing at `spot` and applies it to the run. Returns the banner text (after "FOUND").
    static func search(_ spot: QfSearchSpot, run: inout QfRunState) -> String {
        switch spot {
        case .log:
            return Bool.random(using: &labRandom) ? heal(5, &run) : gold(10, &run)
        case .graveyard:
            return Bool.random(using: &labRandom) ? heal(10, &run) : gold(25, &run)
        case .well:
            var gear = [barkShield, lanternBall, ironRing, mothCharm].filter { !run.loot.contains($0) }
            if run.lightBall { gear.removeAll { $0 == lanternBall } }
            guard let pick = gear.randomElement(using: &labRandom) else { return gold(40, &run) }
            run.loot.append(pick)
            switch pick {
            case barkShield: run.armour += 1
            case lanternBall: run.lightBall = true
            case ironRing: run.ballStrength += ironRingStrength
            default: break                                    // the Moth Charm is read by the Witch's fight
            }
            return pick.uppercased()
        }
    }

    private static func heal(_ hp: Int, _ run: inout QfRunState) -> String {
        guard run.hp < run.maxHP else { return gold(hp * 2, &run) }   // already whole: the herb sells
        run.hp = min(run.maxHP, run.hp + hp)
        return "A HEALING HERB +\(hp) HP"
    }

    private static func gold(_ amount: Int, _ run: inout QfRunState) -> String {
        run.gold += amount
        return "\(amount) GOLD"
    }
}
