// Pinball Lab Table 09 (Quest & Flipper) T9 M5 v1: the run map. A run is one Knight's journey across a small map with
// fog of war: every move costs a day, HP and gold carry from visit to visit, and a few points of interest wait to be
// found. Only the Haunted Forest has a table so far; the other regions, the classes and the final boss come later
// (the Notion design: Quest & Flipper). Saved between launches (UserDefaults "quest.run").
import Foundation
import Observation

/// What's on a map tile.
enum QfTileKind: String, Codable {
    case camp        // where the run starts
    case wilds       // nothing here (yet)
    case forest      // the Haunted Forest: plays the table
    case merchant    // spend gold (QfShop)
    case rest        // a rest camp: heal once
}

/// One thing the merchant sells. Gear is bought once a run; potions as often as you like.
struct QfShopItem: Identifiable {
    let id: String
    let name: String
    let what: String
    let price: Int
    let symbol: String
    let once: Bool
}

enum QfShop {
    /// Prices are placeholders, set against the Haunted Forest's gold (a good visit earns ~40–90).
    static let items: [QfShopItem] = [
        QfShopItem(id: "potion", name: "Healing Potion", what: "Drink it now: +\(QfRunMap.potionHeal) HP, up to your maximum.",
                   price: 15, symbol: "cross.vial.fill", once: false),
        QfShopItem(id: "barkShield", name: "Bark Shield", what: "Armour: each drain costs 1 HP less.",
                   price: 40, symbol: "shield.fill", once: true),
        QfShopItem(id: "lanternBall", name: "Lantern Ball", what: "Its light hits ghosts even while they're faded.",
                   price: 50, symbol: "lightbulb.fill", once: true),
    ]
}

/// The saved form of a run.
private struct QfRunSave: Codable {
    var run: QfRunState
    var day: Int
    var tiles: [QfTileKind]
    var position: Int
    var revealed: [Int]
    var used: [Int]
    var bought: [String]
    var visits: Int
    var lastVisit: String?
}

@MainActor
@Observable
final class QfRunMap {
    static let columns = 5
    static let rows = 7
    static let potionHeal = 10
    static let restHeal = 15
    private static let saveKey = "quest.run"

    private(set) var isActive = false
    private(set) var run = QfRunState.knight
    private(set) var day = 1
    private(set) var tiles: [QfTileKind] = []
    private(set) var position = 0
    private(set) var revealed: Set<Int> = []
    /// Rest camps already used.
    private(set) var used: Set<Int> = []
    private(set) var bought: Set<String> = []
    private(set) var visits = 0
    /// One line about how the last visit ended, shown on the map.
    private(set) var lastVisit: String?
    /// The run ended at 0 HP (shown until a new run starts).
    var isOver: Bool { isActive && run.hp <= 0 }

    init() { load() }

    // MARK: - Starting and moving

    func newRun() {
        let count = Self.columns * Self.rows
        var t = [QfTileKind](repeating: .wilds, count: count)
        let start = Self.index(col: Self.columns / 2, row: Self.rows - 1)
        t[start] = .camp
        // the forest in the top three rows; the merchant and the rest camp in the middle rows, apart from each other
        let forest = Self.index(col: Int.random(in: 0..<Self.columns), row: Int.random(in: 0...2))
        t[forest] = .forest
        var middle = (0..<count).filter { let r = $0 / Self.columns; return r >= 2 && r <= 5 && t[$0] == .wilds }
        middle.shuffle()
        if let m = middle.first { t[m] = .merchant }
        if let r = middle.dropFirst().first(where: { Self.distance($0, middle[0]) >= 2 }) { t[r] = .rest }
        tiles = t
        run = .knight
        day = 1
        position = start
        revealed = []
        used = []
        bought = []
        visits = 0
        lastVisit = nil
        isActive = true
        reveal(around: start)
        save()
    }

    func canMove(to i: Int) -> Bool {
        isActive && !isOver && Self.distance(i, position) == 1
    }

    /// One step to a neighbouring tile: a day passes and the fog lifts round it.
    func move(to i: Int) {
        guard canMove(to: i) else { return }
        position = i
        day += 1
        reveal(around: i)
        save()
    }

    var here: QfTileKind { tiles.indices.contains(position) ? tiles[position] : .wilds }

    // MARK: - Points of interest

    var canRestHere: Bool { here == .rest && !used.contains(position) && run.hp < run.maxHP }

    func rest() {
        guard here == .rest, !used.contains(position) else { return }
        run.hp = min(run.maxHP, run.hp + Self.restHeal)
        used.insert(position)
        save()
    }

    func canBuy(_ item: QfShopItem) -> Bool {
        guard here == .merchant, run.gold >= item.price, !isOver else { return false }
        if item.once && owns(item) { return false }
        if item.id == "potion" && run.hp >= run.maxHP { return false }
        return true
    }

    /// Bought here, or found in the forest (T9 M6 v1: the Old Well finds the same gear).
    func owns(_ item: QfShopItem) -> Bool { bought.contains(item.id) || run.loot.contains(item.name) }

    func buy(_ item: QfShopItem) {
        guard canBuy(item) else { return }
        run.gold -= item.price
        switch item.id {
        case "potion": run.hp = min(run.maxHP, run.hp + Self.potionHeal)
        case "barkShield": run.armour += 1
        case "lanternBall": run.lightBall = true
        default: break
        }
        if item.once {
            bought.insert(item.id)
            run.loot.append(item.name)
        }
        save()
    }

    // MARK: - Visits

    /// The table hands the run back when a visit ends: escaped (with what's left) or at 0 HP (the run is over).
    func visitEnded(run after: QfRunState, escaped: Bool) {
        let earned = after.gold - run.gold
        run = after
        visits += 1
        if escaped {
            lastVisit = "You left the Haunted Forest with \(after.hp) HP and \(earned) gold."
        } else if after.hp <= 0 {
            lastVisit = "The Haunted Forest took you on day \(day)."
        } else {
            lastVisit = "You fled the Haunted Forest with \(after.hp) HP. The gold stayed behind."
        }
        save()
    }

    /// Fleeing a visit from the pause card: keep the HP you have, lose what you picked up on this visit.
    func visitAbandoned(hp: Int) {
        var after = run
        after.hp = hp
        visitEnded(run: after, escaped: false)
    }

    func endRun() {
        isActive = false
        UserDefaults.standard.removeObject(forKey: Self.saveKey)
    }

    // MARK: - Grid

    static func index(col: Int, row: Int) -> Int { row * columns + col }

    static func distance(_ a: Int, _ b: Int) -> Int {
        abs(a % columns - b % columns) + abs(a / columns - b / columns)
    }

    func isRevealed(_ i: Int) -> Bool { revealed.contains(i) }

    private func reveal(around i: Int) {
        for j in tiles.indices where Self.distance(i, j) <= 1 { revealed.insert(j) }
    }

    // MARK: - Saving

    private func save() {
        let s = QfRunSave(run: run, day: day, tiles: tiles, position: position, revealed: Array(revealed),
                          used: Array(used), bought: Array(bought), visits: visits, lastVisit: lastVisit)
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: Self.saveKey) }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.saveKey),
              let s = try? JSONDecoder().decode(QfRunSave.self, from: data),
              s.tiles.count == Self.columns * Self.rows else { return }
        run = s.run
        day = s.day
        tiles = s.tiles
        position = s.position
        revealed = Set(s.revealed)
        used = Set(s.used)
        bought = Set(s.bought)
        visits = s.visits
        lastVisit = s.lastVisit
        isActive = true
    }
}
