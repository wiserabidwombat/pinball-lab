// Pinball Lab Table 09 (Quest & Flipper) T9 M7 v1: boss perks (Notion: "beating a boss lets you pick 1 of 3 permanent
// perks for that run"). Banishing the Lantern Witch pauses the table and offers three; the one picked changes the run
// at once and rides back to the map with it. Kept in QfRunState.loot by name. Numbers are first guesses. A stronger
// flipper and a bigger ball save come with round 3 (the Knight's kit and the ball save), since a flipper change moves
// every shot's timing.
import CoreGraphics
import Foundation

struct QfPerk: Identifiable {
    let id: String
    let name: String
    let what: String
    let symbol: String
    /// Can be picked again on a later banishing.
    let stacks: Bool
}

enum QfPerks {
    static let fortune = "Fortune"
    static let longSave = "Long Save"

    static let all: [QfPerk] = [
        QfPerk(id: "vigour", name: "Vigour", what: "+10 max HP, and heal 10 now.", symbol: "heart.circle.fill", stacks: true),
        QfPerk(id: "might", name: "Might", what: "The ball hits 25% harder.", symbol: "bolt.fill", stacks: true),
        QfPerk(id: "hide", name: "Thick Hide", what: "Each drain costs 1 HP less.", symbol: "shield.lefthalf.filled", stacks: true),
        QfPerk(id: "fortune", name: fortune, what: "Monsters drop half as much gold again.", symbol: "diamond.fill", stacks: false),
        QfPerk(id: "secondWind", name: "Second Wind", what: "Heal to full HP now.", symbol: "wind", stacks: true),
        QfPerk(id: "longSave", name: longSave, what: "The ball save after each launch lasts 5 seconds longer.",
               symbol: "timer", stacks: false),                // T9 M8
    ]

    static func perk(_ id: String) -> QfPerk? { all.first { $0.id == id } }

    /// Three different perks the run can still take.
    static func offer(for run: QfRunState) -> [String] {
        Array(all.filter { $0.stacks || !run.loot.contains($0.name) }.shuffled(using: &labRandom).prefix(3)).map(\.id)
    }

    static func apply(_ id: String, to run: inout QfRunState) {
        guard let p = perk(id) else { return }
        switch id {
        case "vigour":
            run.maxHP += 10
            run.hp = min(run.maxHP, run.hp + 10)
        case "might": run.ballStrength += 0.25
        case "hide": run.armour += 1
        case "secondWind": run.hp = run.maxHP
        default: break                                   // Fortune is read by earn(_:)
        }
        run.loot.append(p.name)
    }
}

extension QfRunState {
    /// Gold from a monster (Fortune: half as much again).
    mutating func earn(_ amount: Int) {
        gold += loot.contains(QfPerks.fortune) ? Int((Double(amount) * 1.5).rounded()) : amount
    }
}
