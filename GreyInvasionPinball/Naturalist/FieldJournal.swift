// The field journal: every creature that can be caught, what has been caught, and which ones travel with the player.
// Written for all of Pinball Lab, not for one table. The roster is data (nat_roster.json): add a creature there and it
// shows up in the journal. A table asks `FieldJournal.shared.has(.kickback)` for the companion abilities it supports.
// Table 11 (The Naturalist) is the first table that uses it.
import Foundation
import Observation

enum Habitat: String, Codable, CaseIterable, Identifiable {
    case sky, cave, pond, grove                       // left to right across Table 11's shots
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// What a companion does. Every one is built from parts that every Pinball Lab table has.
enum CompanionAbility: String, Codable, CaseIterable {
    case kickback, outlaneGuard, ballSave, softCatch, skillShot
    case spinner, holdBonus, repeatAward, holdLanes, tiltWarning
    case doubleScoop, comboTime, headStart, moreTime, bumpers
    case doubleRamp, foresight, addBall, kindSlings, twinLanes
    case returnBall, bothGuards, stopClock, goodStart
}

struct Creature: Codable, Identifiable, Equatable {
    struct Move: Codable, Equatable { let kind: String; let size: Double }
    let id: String
    let name: String
    let habitat: Habitat
    let twist: String
    let move: Move
    /// 1 common, 2 uncommon, 3 rare, 4 legendary.
    let rarity: Int
    let hits: Int
    let ability: CompanionAbility
    let abilityText: String
    let note: String
    /// "any" or "night" (by the device's clock).
    let when: String
    let hint: String

    var isLegendary: Bool { rarity == 4 }
    var rarityName: String { ["", "Common", "Uncommon", "Rare", "Legendary"][min(max(rarity, 1), 4)] }
    static func == (a: Creature, b: Creature) -> Bool { a.id == b.id }
}

/// A long goal written in the journal. Its reward lasts for every later game.
enum ResearchGoal: String, CaseIterable, Identifiable {
    case pond, cave, grove, sky, night, quick, survey, ten, twenty, legend
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pond: return "Net 3 pond creatures"
        case .cave: return "Net 3 cave creatures"
        case .grove: return "Net 3 grove creatures"
        case .sky: return "Net 3 sky creatures"
        case .night: return "Net any creature after dark"
        case .quick: return "Net a creature within 5 seconds of stunning it"
        case .survey: return "Start the Great Migration"
        case .ten: return "Record 10 different creatures"
        case .twenty: return "Record 18 different creatures"
        case .legend: return "Record a legendary"
        }
    }
    var reward: String {
        switch self {
        case .pond: return "Pond needs one bait less"
        case .cave: return "Cave needs one bait less"
        case .grove: return "Grove needs one bait less"
        case .sky: return "Sky needs one bait less"
        case .night: return "Creatures stay 10 seconds longer"
        case .quick: return "Stunned creatures sleep 5 seconds longer"
        case .survey: return "Each expedition starts with a longer ball save"
        case .ten: return "Room for a second companion"
        case .twenty: return "Room for a third companion"
        case .legend: return "Legendaries need one hit less"
        }
    }
    static func forHabitat(_ h: Habitat) -> ResearchGoal {
        switch h { case .pond: return .pond; case .cave: return .cave; case .grove: return .grove; case .sky: return .sky }
    }
}

@MainActor
@Observable
final class FieldJournal {
    static let shared = FieldJournal()

    let roster: [Creature]
    /// How many times each creature has been caught, by id.
    private(set) var caught: [String: Int]
    private(set) var firstCaught: [String: Date]
    private(set) var goals: Set<String>
    private(set) var companions: [String]
    /// Off for shared-seed leaderboard runs and tests that need the bare table.
    @ObservationIgnored var companionsOff = false
    /// Robots and tests play from a journal of their own and never write to the player's.
    @ObservationIgnored private let saves: Bool
    @ObservationIgnored private let store: UserDefaults
    private static let key = "fieldJournal.v1"

    private struct Roster: Codable { let version: Int; let creatures: [Creature] }
    private struct Saved: Codable { var caught: [String: Int]; var first: [String: Date]; var goals: [String]; var companions: [String] }

    init(store: UserDefaults = .standard, saves: Bool = true) {
        self.store = store
        self.saves = saves
        var list: [Creature] = []
        if let url = Bundle.main.url(forResource: "nat_roster", withExtension: "json"), let data = try? Data(contentsOf: url),
           let r = try? JSONDecoder().decode(Roster.self, from: data) { list = r.creatures }
        assert(!list.isEmpty, "nat_roster.json is missing or doesn't decode")
        roster = list
        let s = saves ? store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } : nil
        caught = s?.caught ?? [:]
        firstCaught = s?.first ?? [:]
        goals = Set(s?.goals ?? [])
        companions = s?.companions ?? []
    }

    private func save() {
        guard saves else { return }
        let s = Saved(caught: caught, first: firstCaught, goals: goals.sorted(), companions: companions)
        if let data = try? JSONEncoder().encode(s) { store.set(data, forKey: Self.key) }
    }

    // MARK: Reading it

    func creature(_ id: String) -> Creature? { roster.first { $0.id == id } }
    func creatures(in h: Habitat) -> [Creature] { roster.filter { $0.habitat == h && !$0.isLegendary } }
    func legendary(of h: Habitat) -> Creature? { roster.first { $0.habitat == h && $0.isLegendary } }
    func isCaught(_ c: Creature) -> Bool { (caught[c.id] ?? 0) > 0 }
    var recorded: Int { roster.filter { isCaught($0) }.count }
    func recorded(in h: Habitat) -> Int { creatures(in: h).filter { isCaught($0) }.count }
    func isPageFull(_ h: Habitat) -> Bool { recorded(in: h) == creatures(in: h).count }
    func isDone(_ g: ResearchGoal) -> Bool { goals.contains(g.rawValue) }

    // MARK: Writing in it

    /// Returns true the first time this creature is caught.
    @discardableResult
    func record(_ c: Creature) -> Bool {
        let isNew = !isCaught(c)
        caught[c.id, default: 0] += 1
        if isNew { firstCaught[c.id] = Date() }
        save()
        return isNew
    }
    /// Returns true if the goal wasn't done before.
    func complete(_ g: ResearchGoal) -> Bool {
        guard goals.insert(g.rawValue).inserted else { return false }
        save()
        return true
    }

    // MARK: Companions

    var companionSlots: Int { 1 + (isDone(.ten) ? 1 : 0) + (isDone(.twenty) ? 1 : 0) }
    func isCompanion(_ c: Creature) -> Bool { companions.contains(c.id) }
    /// Takes a caught creature along, or leaves it home. The oldest companion makes room when the slots are full.
    func toggleCompanion(_ c: Creature) {
        guard isCaught(c) else { return }
        if let i = companions.firstIndex(of: c.id) { companions.remove(at: i) }
        else {
            companions.append(c.id)
            while companions.count > companionSlots { companions.removeFirst() }
        }
        save()
    }
    func has(_ a: CompanionAbility) -> Bool {
        !companionsOff && companions.contains { creature($0)?.ability == a }
    }

    // MARK: Time of day

    /// Night by the device's clock: 7 pm to 6 am.
    static var isNight: Bool {
        #if DEBUG
        if let s = UserDefaults.standard.object(forKey: "natNight") as? String { return s == "1" }
        #endif
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 19 || h < 6
    }
}
