// Pinball Lab Table 09 (Quest & Flipper) T9 M5 v1: the run map. A run is one Knight's journey across a small map with
// fog of war: every move costs a day, HP and gold carry from visit to visit, and a few points of interest wait to be
// found. Only the Haunted Forest has a table so far; the other regions, the classes and the final boss come later
// (the Notion design: Quest & Flipper). Saved between launches (UserDefaults "quest.run").
// T9 M8: more places (a shrine, a mystery event, the Haunted Grove: an elite visit to the forest), bosses counted, and
// a run score when the journey ends (at 0 HP, or by choice).
import Foundation
import Observation

/// What's on a map tile.
enum QfTileKind: String, Codable {
    case camp        // where the run starts
    case wilds       // nothing here (yet)
    case forest      // the Haunted Forest: plays the table
    case merchant    // spend gold (QfShop)
    case rest        // a rest camp: heal once
    case shrine      // T9 M8: a blessing, once
    case mystery     // T9 M8: a risky choice, once
    case grove       // T9 M8: the Haunted Grove, an elite visit to the forest (cleared by felling its Treant)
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

/// T9 M8: a mystery event: what you see, and what trying it can bring.
struct QfMystery {
    let text: String
    let tryLabel: String
    let needsGold: Int
}

enum QfMysteries {
    static let all: [QfMystery] = [
        QfMystery(text: "A hollow stump hums with a low voice. Something glints inside.", tryLabel: "Reach in", needsGold: 0),
        QfMystery(text: "A cracked mirror leans on a gravestone. Your reflection looks stronger than you.",
                  tryLabel: "Touch the glass", needsGold: 0),
        QfMystery(text: "A lost pilgrim asks for 15 gold to light her way home.", tryLabel: "Give 15 gold", needsGold: 15),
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
    // T9 M8 (optional, so saves from M5–M7 still load)
    var treants: Int?
    var witches: Int?
    var retired: Bool?
}

@MainActor
@Observable
final class QfRunMap {
    static let columns = 5
    static let rows = 7
    static let potionHeal = 10
    static let restHeal = 15
    private static let saveKey = "quest.run"
    private static let bestKey = "quest.runBest"

    private(set) var isActive = false
    private(set) var run = QfRunState.knight
    private(set) var day = 1
    private(set) var tiles: [QfTileKind] = []
    private(set) var position = 0
    private(set) var revealed: Set<Int> = []
    /// Places already used up (rest camps, shrines, mysteries, a cleared grove).
    private(set) var used: Set<Int> = []
    private(set) var bought: Set<String> = []
    private(set) var visits = 0
    /// One line about the last thing that happened, shown on the map.
    private(set) var lastVisit: String?
    /// T9 M8: bosses beaten this run, and a journey ended by choice.
    private(set) var treants = 0
    private(set) var witches = 0
    private(set) var retired = false
    /// The visit now being played is the Haunted Grove's (elite).
    private(set) var inGrove = false
    private(set) var bestScore = UserDefaults.standard.integer(forKey: QfRunMap.bestKey)
    /// The run ended: at 0 HP, or by choice (shown until a new run starts).
    var isOver: Bool { isActive && (run.hp <= 0 || retired) }

    init() { load() }

    // MARK: - Starting and moving

    func newRun() {
        let count = Self.columns * Self.rows
        var t = [QfTileKind](repeating: .wilds, count: count)
        let start = Self.index(col: Self.columns / 2, row: Self.rows - 1)
        t[start] = .camp
        // the forest in the top three rows; the Haunted Grove in rows 1–3, away from it; the other places in the middle
        // rows, spread out where there's room
        let forest = Self.index(col: Int.random(in: 0..<Self.columns, using: &labRandom), row: Int.random(in: 0...2, using: &labRandom))
        t[forest] = .forest
        if let g = (0..<count).filter({ (1...3).contains($0 / Self.columns) && t[$0] == .wilds
                                        && Self.distance($0, forest) >= 3 }).randomElement(using: &labRandom) {
            t[g] = .grove
        }
        var placed: [Int] = []
        for kind in [QfTileKind.merchant, .rest, .shrine, .mystery] {
            let free = (0..<count).filter { let r = $0 / Self.columns; return r >= 2 && r <= 5 && t[$0] == .wilds }
            let apart = free.filter { i in placed.allSatisfy { Self.distance($0, i) >= 2 } }
            guard let i = (apart.isEmpty ? free : apart).randomElement(using: &labRandom) else { continue }
            t[i] = kind
            placed.append(i)
        }
        tiles = t
        run = .knight
        day = 1
        position = start
        revealed = []
        used = []
        bought = []
        visits = 0
        lastVisit = nil
        treants = 0
        witches = 0
        retired = false
        inGrove = false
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
    var hereUsed: Bool { used.contains(position) }

    // MARK: - Points of interest

    var canRestHere: Bool { here == .rest && !hereUsed && run.hp < run.maxHP }

    func rest() {
        guard here == .rest, !hereUsed else { return }
        run.hp = min(run.maxHP, run.hp + Self.restHeal)
        used.insert(position)
        lastVisit = "You rested by the fire: +\(Self.restHeal) HP."
        save()
    }

    /// T9 M8: the shrine's blessing, one of three at random.
    func pray() {
        guard here == .shrine, !hereUsed, !isOver else { return }
        switch Int.random(in: 0..<3, using: &labRandom) {
        case 0:
            run.maxHP += 5
            run.hp = min(run.maxHP, run.hp + 5)
            lastVisit = "The shrine blesses you: +5 max HP."
        case 1:
            run.ballStrength += 0.15
            lastVisit = "The shrine blesses you: your ball hits 15% harder."
        default:
            run.hp = run.maxHP
            lastVisit = "The shrine blesses you: you're healed to full."
        }
        used.insert(position)
        save()
    }

    /// T9 M8: the mystery here (the same one for a tile all run).
    var mystery: QfMystery { QfMysteries.all[position % QfMysteries.all.count] }

    var canTryMystery: Bool { here == .mystery && !hereUsed && !isOver && run.gold >= mystery.needsGold }

    func tryMystery() {
        guard canTryMystery else { return }
        let hurt = { (n: Int) in self.run.hp = max(1, self.run.hp - n) }       // a mystery never ends the run
        switch position % QfMysteries.all.count {
        case 0:
            if Double.random(in: 0..<1, using: &labRandom) < 0.6 { run.gold += 30; lastVisit = "Inside the stump: 30 gold." }
            else { hurt(5); lastVisit = "Something in the stump bites: −5 HP." }
        case 1:
            if Bool.random(using: &labRandom) { run.ballStrength += 0.15; lastVisit = "The mirror's strength is yours: the ball hits 15% harder." }
            else { hurt(8); lastVisit = "The glass cuts deep: −8 HP." }
        default:
            run.gold -= 15
            run.maxHP += 5
            run.hp = min(run.maxHP, run.hp + 5)
            lastVisit = "The pilgrim blesses you: +5 max HP."
        }
        used.insert(position)
        save()
    }

    func leaveMystery() {
        guard here == .mystery, !hereUsed else { return }
        used.insert(position)
        lastVisit = "You leave it be."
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

    /// A visit starts (the forest, or the Haunted Grove: elite).
    func visitStarting(grove: Bool) {
        inGrove = grove && here == .grove && !hereUsed
    }

    /// The table hands the run back when a visit ends: escaped (with what's left) or at 0 HP (the run is over).
    func visitEnded(run after: QfRunState, escaped: Bool, treants felled: Int = 0, witches banished: Int = 0) {
        let earned = after.gold - run.gold
        let place = inGrove ? "the Haunted Grove" : "the Haunted Forest"
        run = after
        visits += 1
        treants += felled
        witches += banished
        if inGrove && felled > 0 { used.insert(position) }     // the grove is cleared
        if escaped {
            lastVisit = "You left \(place) with \(after.hp) HP and \(earned) gold."
        } else if after.hp <= 0 {
            lastVisit = "\(place.prefix(1).uppercased() + place.dropFirst()) took you on day \(day)."
        } else {
            lastVisit = "You fled \(place) with \(after.hp) HP. The gold stayed behind."
        }
        inGrove = false
        recordBest()
        save()
    }

    /// Fleeing a visit from the pause card: keep your HP, finds, perks and bosses beaten, but not this visit's gold.
    func visitAbandoned(run during: QfRunState, treants felled: Int, witches banished: Int) {
        var after = during
        after.gold = run.gold
        visitEnded(run: after, escaped: false, treants: felled, witches: banished)
    }

    /// T9 M8: end the journey by choice (it scores like a run that ended at 0 HP, with the HP you kept).
    func retire() {
        guard isActive, !isOver else { return }
        retired = true
        lastVisit = "You ended your journey on day \(day)."
        recordBest()
        save()
    }

    // MARK: - Score

    /// T9 M8: gold, bosses beaten and HP left, with a bonus for finishing in fewer days (Notion: run scoring).
    var score: Int {
        run.gold * 10 + witches * 5000 + treants * 2000 + max(0, run.hp) * 100 + max(0, 30 - day) * 200
    }

    private func recordBest() {
        guard isOver, score > bestScore else { return }
        bestScore = score
        UserDefaults.standard.set(score, forKey: Self.bestKey)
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
                          used: Array(used), bought: Array(bought), visits: visits, lastVisit: lastVisit,
                          treants: treants, witches: witches, retired: retired)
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
        treants = s.treants ?? 0
        witches = s.witches ?? 0
        retired = s.retired ?? false
        isActive = true
    }
}
