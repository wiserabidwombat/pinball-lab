// Pinball Lab Table 11 (The Naturalist): the rules. No SpriteKit in here: the scene reports what the ball did, the
// rules answer with events for the scene, and the screen reads the state.
//
//   Bait a habitat (three shots) -> a creature comes out -> hit it until it's stunned -> net it at the station.
//   Two catches light an expedition (multiball). One catch from each habitat lights the Great Migration.
import Foundation
import Observation

/// The five shots of the main table, left to right.
enum NatShot: String, CaseIterable {
    case sky, cave, station, pond, grove
    var habitat: Habitat? { Habitat(rawValue: rawValue) }
    init(_ h: Habitat) { self = NatShot(rawValue: h.rawValue)! }
}

enum NatPoints {
    static let slingshot = 50
    static let bumper = 250
    static let spin = 200
    static let lane = 2_500
    static let bait = 5_000
    static let lily = 500
    static let heron = 1_500
    static let heronBank = 15_000
    static let reed = 5_000
    static let orbit = 5_000
    static let combo = 5_000
    static let letter = 1_000
    static let skill = 15_000
    static let stun = 15_000
    static let hit = 5_000
    static let catchBase = 40_000
    static let newCreature = 50_000
    static let jackpot = 25_000
    static let jackpotStep = 5_000
    static let superJackpot = 150_000
    static let legendary = 500_000
    static let migrationHit = 30_000
    static let migrationStep = 3_000
    static let supplies = 10_000
    static let shelf = 1_000
    static let level = 100_000
    static let bonusShot = 1_000
    static let bonusCatch = 15_000
}

enum NatEvent {
    case bait(Habitat), emerged(Creature), knocked(Creature), stunned(Creature), recovered(Creature), escaped(Creature)
    case netted(Creature, isNew: Bool)
    case expedition(Habitat), jackpot(Int), superLit, superJackpot(Int), legendary(Creature)
    case migration, migrationOver(hits: Int), multiballOver
    case netLit, netUsed(left: Bool, by: String), ballSaved, returned
    case station(level: Int), goal(ResearchGoal), combo(Int), multiplier(Int), skill, supplies(String), heronBank, repeated, bonus(Int)
}

@MainActor
@Observable
final class NatGame {
    enum Mode: Equatable { case field, expedition(Habitat), migration }

    /// The creature being chased.
    struct Quarry {
        let creature: Creature
        var hitsLeft: Int
        var timeLeft: TimeInterval
        var stunLeft: TimeInterval = 0
        var isStunned: Bool { stunLeft > 0 }
    }

    let journal: FieldJournal
    @ObservationIgnored var onEvent: (NatEvent) -> Void = { _ in }

    // The screen
    private(set) var score = 0
    private(set) var ball = 1
    var ballOnPlunger = false
    var banner: String?
    private(set) var highScore: Int
    private(set) var isNewHighScore = false
    private(set) var isGameOver = false

    // The field
    private(set) var mode: Mode = .field
    private(set) var bait: [Habitat: Int] = [:]
    /// Fully baited habitats waiting for the current chase to end.
    private(set) var waiting: [Habitat] = []
    private(set) var quarry: Quarry?
    private(set) var nettedThisGame: [Creature] = []
    private(set) var newThisGame: [Creature] = []
    private(set) var surveyed: Set<Habitat> = []
    private(set) var sinceExpedition = 0
    private(set) var next: [Habitat: Creature] = [:]
    private(set) var supplyStep = 0
    private(set) var shelves: Set<Int> = []
    private(set) var herons: Set<Int> = []

    // Multiball
    private(set) var ballsInPlay = 1
    private(set) var jackpots = 0
    /// Jackpots left until the habitat's legendary comes out, or the super jackpot is lit.
    private(set) var jackpotsToGo = 3
    static let jackpotsNeeded = 3
    private(set) var isSuperLit = false
    private(set) var migrationLeft: TimeInterval = 0
    private(set) var migrationHits = 0
    private(set) var round = 1
    /// The migration's last seconds are done: the balls play out.
    private(set) var isWindingDown = false

    // Lanes, bonus, saves
    /// N-O-T-E: left outlane, left inlane, right inlane, right outlane.
    private(set) var letters = [false, false, false, false]
    private(set) var multiplier = 1
    private(set) var bonusShots = 0
    private(set) var isNetLit = true
    private(set) var saveLeft: TimeInterval = 0
    private(set) var comboLeft: TimeInterval = 0
    private(set) var combo = 0
    private(set) var litMushroom = 0
    private(set) var skillLeft: TimeInterval = 0
    private var usedThisBall: Set<CompanionAbility> = []
    private var suppliedSave = false
    private var usedThisGame: Set<CompanionAbility> = []
    /// For the robots' report.
    private(set) var stats: [String: Int] = [:]

    static let ballsPerGame = 3
    static let lettersText = ["N", "O", "T", "E"]
    static let levelNames = ["Tent", "Cabin", "Tower", "Observatory", "Grand Station"]
    static let levelNeeds = [0, 3, 8, 14, 20]
    private static let scoreKey = "naturalist.highScore"

    init(journal: FieldJournal) {
        self.journal = journal
        highScore = UserDefaults.standard.integer(forKey: Self.scoreKey)
    }

    // MARK: What's true now

    var stationLevel: Int { Self.levelNeeds.lastIndex { journal.recorded >= $0 }! + 1 }
    var isMultiball: Bool { mode != .field }
    var isExpeditionReady: Bool { mode == .field && sinceExpedition >= 2 }
    var isMigrationReady: Bool { mode == .field && surveyed.count == Habitat.allCases.count }
    func need(_ h: Habitat) -> Int {
        let first = nettedThisGame.isEmpty && quarry == nil && waiting.isEmpty
        return max(1, 3 - (journal.isDone(.forHabitat(h)) ? 1 : 0) - (first ? 1 : 0))
    }
    /// Is the station's shot worth something special right now?
    var isStationLit: Bool {
        switch mode {
        case .field: return quarry?.isStunned == true || isExpeditionReady || isMigrationReady
        case .expedition: return isSuperLit || quarry?.isStunned == true
        case .migration: return !isWindingDown
        }
    }
    func isLit(_ s: NatShot) -> Bool {
        guard let h = s.habitat else { return isStationLit }
        switch mode {
        case .field: return !waiting.contains(h) && quarry?.creature.habitat != h
        case .expedition(let e): return e == h && !isSuperLit
        case .migration: return false
        }
    }
    /// One line on what to do next.
    var status: String {
        switch mode {
        case .migration:
            return isWindingDown ? "The herd has passed" : "Great Migration: hit everything  \(Int(migrationLeft.rounded(.up)))"
        case .expedition(let h):
            if let q = quarry { return q.isStunned ? "Net \(q.creature.name) at the station" : "\(q.creature.name)! Hit it \(q.hitsLeft) more" }
            if isSuperLit { return "Station: super jackpot" }
            return "\(h.title) Expedition: hit creatures, \(jackpotsToGo) to go"
        case .field: break
        }
        if let q = quarry {
            if q.isStunned { return "Net the \(q.creature.name)  \(Int(q.stunLeft.rounded(.up)))" }
            return "Hit the \(q.creature.name)" + (q.hitsLeft > 1 ? " \(q.hitsLeft) times" : "") + "  \(Int(q.timeLeft.rounded(.up)))"
        }
        if isMigrationReady { return "Station: start the Great Migration" }
        if isExpeditionReady { return "Station: start an expedition" }
        let best = Habitat.allCases.map { ($0, need($0) - (bait[$0] ?? 0)) }.min { $0.1 < $1.1 }!
        if best.1 < 3, (bait[best.0] ?? 0) > 0 { return "\(best.0.title): \(best.1) more to lure \(journal.has(.foresight) ? next[best.0].map { "the " + $0.name.replacingOccurrences(of: "The ", with: "") } ?? "a creature" : "a creature")" }
        return "Shoot a habitat to set bait"
    }

    // MARK: Points

    func add(_ p: Int) { score += p }
    private func count(_ s: String) { stats[s, default: 0] += 1 }
    private var creatureTime: TimeInterval { 45 + (journal.isDone(.night) ? 10 : 0) + extraTime }
    private var stunTime: TimeInterval { 15 + (journal.isDone(.quick) ? 5 : 0) + extraTime }
    private var extraTime: TimeInterval { journal.has(.moreTime) ? 10 : 0 }
    /// A companion's once-per-ball help: true the first time it's asked for each ball.
    private func spend(_ a: CompanionAbility) -> Bool { journal.has(a) && usedThisBall.insert(a).inserted }
    private func spendOnce(_ a: CompanionAbility) -> Bool { journal.has(a) && usedThisGame.insert(a).inserted }

    // MARK: The game's course

    func reset() {
        score = 0; ball = 1; ballOnPlunger = false; banner = nil
        isNewHighScore = false; isGameOver = false
        mode = .field; bait = [:]; waiting = []; quarry = nil
        nettedThisGame = []; newThisGame = []; surveyed = []; sinceExpedition = 0
        supplyStep = 0; shelves = []; herons = []
        ballsInPlay = 1; jackpots = 0; isSuperLit = false; migrationLeft = 0; migrationHits = 0; round = 1; isWindingDown = false
        letters = [false, false, false, false]; multiplier = 1; bonusShots = 0
        comboLeft = 0; combo = 0; usedThisBall = []; usedThisGame = []; bearUsed = []; isTilted = false; stats = [:]
        highScore = UserDefaults.standard.integer(forKey: Self.scoreKey)
        for h in Habitat.allCases { next[h] = pick(h) }
        startBall()
    }

    private func startBall() {
        usedThisBall = []
        suppliedSave = false
        isNetLit = true
        ballsInPlay = 1
        saveLeft = 0
        skillLeft = 0
        combo = 0; comboLeft = 0
        litMushroom = Int.random(in: 0..<3)
        if journal.has(.headStart), let h = Habitat.allCases.filter({ !waiting.contains($0) && quarry?.creature.habitat != $0 })
            .min(by: { need($0) - (bait[$0] ?? 0) < need($1) - (bait[$1] ?? 0) }) { setBait(h) }
    }

    /// The plunger sent a ball up the lane.
    func launched() {
        guard mode == .field else { return }
        skillLeft = 6
        saveLeft = 9 + (journal.has(.ballSave) ? 6 : 0) + (ball == 1 && journal.has(.goodStart) ? 12 : 0)
    }

    func tick(_ dt: TimeInterval, isFree: Bool) {
        guard !isGameOver, isFree else { return }
        if saveLeft > 0 { saveLeft = max(0, saveLeft - dt) }
        if skillLeft > 0 { skillLeft = max(0, skillLeft - dt) }
        if comboLeft > 0 { comboLeft -= dt; if comboLeft <= 0 { comboLeft = 0; combo = 0 } }
        if isMultiball && journal.has(.stopClock) && mode != .migration { return }
        if var q = quarry {
            if q.isStunned {
                q.stunLeft -= dt
                if q.stunLeft <= 0 {
                    q.stunLeft = 0; q.hitsLeft = 1
                    q.timeLeft = max(q.timeLeft, 12)
                    quarry = q
                    onEvent(.recovered(q.creature))
                    return
                }
            } else {
                q.timeLeft -= dt
                if q.timeLeft <= 0 {
                    quarry = nil
                    count("escaped")
                    if !isMultiball { bait[q.creature.habitat] = 1 }
                    onEvent(.escaped(q.creature))
                    emergeNext()
                    return
                }
            }
            quarry = q
        }
        if mode == .migration, !isWindingDown {
            migrationLeft -= dt
            if migrationLeft <= 0 {
                migrationLeft = 0
                isWindingDown = true
                saveLeft = 0
                onEvent(.migrationOver(hits: migrationHits))
                endMultiballIfDone()
            }
        }
    }

    // MARK: Shots

    func shot(_ s: NatShot) {
        count("shot \(s.rawValue)")
        bonusShots += 1
        guard let h = s.habitat else { return }
        add(NatPoints.lane)
        if comboLeft > 0 {
            combo += 1
            add(NatPoints.combo * min(combo, 10))
            onEvent(.combo(combo))
        }
        comboLeft = journal.has(.comboTime) ? 10 : 5
        let twice = s == .pond && spend(.doubleRamp)
        for _ in 0..<(twice ? 2 : 1) { award(h) }
        if case .field = mode, spend(.repeatAward) { onEvent(.repeated); award(h) }
    }

    private func award(_ h: Habitat) {
        switch mode {
        case .field: setBait(h)
        case .expedition(let e) where e == h && quarry == nil && !isSuperLit: jackpot()
        default: break
        }
    }

    private func setBait(_ h: Habitat) {
        guard !waiting.contains(h), quarry?.creature.habitat != h else { return }
        let wanted = need(h)
        bait[h, default: 0] += 1
        add(NatPoints.bait)
        onEvent(.bait(h))
        if bait[h]! >= wanted {
            bait[h] = wanted
            waiting.append(h)
            emergeNext()
        }
    }

    private func emergeNext() {
        guard mode == .field, quarry == nil, let h = waiting.first else { return }
        waiting.removeFirst()
        bait[h] = 0
        let c = next[h] ?? pick(h)
        next[h] = pick(h, not: c)
        quarry = Quarry(creature: c, hitsLeft: c.hits, timeLeft: creatureTime)
        count("emerged")
        onEvent(.emerged(c))
    }

    /// Which creature comes next: common ones more often, ones missing from the journal twice as often as that.
    private func pick(_ h: Habitat, not last: Creature? = nil) -> Creature {
        let all = journal.creatures(in: h).filter { $0.when != "night" || FieldJournal.isNight }
        let pool = all.filter { $0 != last }
        let weights = pool.map { c in [6, 5, 4, 3][min(c.rarity, 3)] * (journal.isCaught(c) ? 1 : 2) }
        var r = Int.random(in: 0..<max(1, weights.reduce(0, +)))
        for (c, w) in zip(pool, weights) { r -= w; if r < 0 { return c } }
        return pool[0]
    }

    // MARK: Creatures

    /// The ball touched the creature being chased.
    func hitQuarry() {
        guard var q = quarry, !q.isStunned else { return }
        q.hitsLeft -= 1
        count("hits")
        if q.hitsLeft > 0 {
            quarry = q
            add(NatPoints.hit)
            onEvent(.knocked(q.creature))
        } else {
            q.stunLeft = stunTime
            quarry = q
            add(NatPoints.stun)
            count("stunned")
            onEvent(.stunned(q.creature))
        }
    }

    /// The ball touched one of the crowd in a multiball.
    func hitCrowd() {
        switch mode {
        case .expedition: if quarry == nil, !isSuperLit { jackpot() } else { add(NatPoints.hit) }
        case .migration where !isWindingDown:
            migrationHits += 1
            let p = (NatPoints.migrationHit + NatPoints.migrationStep * migrationHits) * round
            add(p)
            onEvent(.jackpot(p))
        default: break
        }
    }

    private func jackpot() {
        guard case .expedition(let h) = mode else { return }
        jackpots += 1
        count("jackpots")
        let p = NatPoints.jackpot + NatPoints.jackpotStep * jackpots
        add(p)
        onEvent(.jackpot(p))
        jackpotsToGo -= 1
        guard jackpotsToGo <= 0 else { return }
        jackpotsToGo = Self.jackpotsNeeded
        if journal.isDone(.forHabitat(h)), let c = journal.legendary(of: h) {
            quarry = Quarry(creature: c, hitsLeft: max(1, c.hits - (journal.isDone(.legend) ? 1 : 0)), timeLeft: 60 + extraTime)
            count("legendary out")
            onEvent(.legendary(c))
        } else {
            isSuperLit = true
            onEvent(.superLit)
        }
    }

    /// Nets the stunned creature, at the station or (pond creatures) in the Reed Bed. True if there was one.
    @discardableResult
    func net() -> Bool {
        guard let q = quarry, q.isStunned else { return false }
        let c = q.creature
        quarry = nil
        let oldLevel = stationLevel, hadPage = journal.isPageFull(c.habitat)
        let isNew = journal.record(c)
        nettedThisGame.append(c)
        if isNew { newThisGame.append(c) }
        surveyed.insert(c.habitat)
        if !isMultiball { sinceExpedition += 1 }
        count("netted"); if isNew { count("new") }
        add(c.isLegendary ? NatPoints.legendary : NatPoints.catchBase * c.rarity + (isNew ? NatPoints.newCreature : 0))
        onEvent(.netted(c, isNew: isNew))
        if stationLevel > oldLevel { add(NatPoints.level * stationLevel); onEvent(.station(level: stationLevel)) }
        // Research
        if journal.creatures(in: c.habitat).reduce(0, { $0 + (journal.caught[$1.id] ?? 0) }) >= 3 { finish(.forHabitat(c.habitat)) }
        if FieldJournal.isNight { finish(.night) }
        if stunTime - q.stunLeft <= 5 { finish(.quick) }
        if journal.recorded >= 10 { finish(.ten) }
        if journal.recorded >= 18 { finish(.twenty) }
        if c.isLegendary { finish(.legend) }
        if isNew, !hadPage, journal.isPageFull(c.habitat), mode == .field { startExpedition(c.habitat) }
        emergeNext()
        return true
    }

    private func finish(_ g: ResearchGoal) {
        if journal.complete(g) { onEvent(.goal(g)) }
    }

    // MARK: The station

    /// The ball dropped into the station's scoop.
    func enterStation() {
        shot(.station)
        let pays = spend(.doubleScoop) ? 2 : 1
        if net() { add(NatPoints.supplies * (pays - 1) * 4); return }
        switch mode {
        case .expedition:
            if isSuperLit {
                isSuperLit = false
                let p = NatPoints.superJackpot * pays
                add(p)
                count("supers")
                onEvent(.superJackpot(p))
            } else { add(NatPoints.supplies * pays) }
        case .migration:
            guard !isWindingDown else { return }
            let p = (NatPoints.migrationHit + NatPoints.migrationStep * migrationHits) * 3 * round * pays
            add(p)
            onEvent(.superJackpot(p))
        case .field:
            if isMigrationReady { startMigration() }
            else if isExpeditionReady { startExpedition(busiest) }
            else { for _ in 0..<(stationLevel >= 4 ? 2 : 1) { supplies(pays) } }
        }
    }

    /// An ordinary visit: the next thing off the supply shelf.
    private func supplies(_ pays: Int) {
        add(NatPoints.supplies * pays)
        supplyStep += 1
        switch supplyStep % 4 {
        case 1: isNetLit = true; onEvent(.supplies("The net is set"))
        case 2: onEvent(.supplies("Bait for every habitat")); for h in Habitat.allCases { setBait(h) }
        case 3:
            if suppliedSave { add(NatPoints.supplies * pays); onEvent(.supplies("Maps, \((NatPoints.supplies * 2 * pays).formatted())")) }
            else { suppliedSave = true; saveLeft = max(saveLeft, 10); onEvent(.supplies("Ball save, 10 seconds")) }
        default: add(25_000 * pays); onEvent(.supplies("Field grant, \((25_000 * pays).formatted())"))
        }
    }

    /// The specimen shelves on the cabin's front (level 2 and up): both, and every habitat gets a bait.
    func hitShelf(_ i: Int) {
        guard stationLevel >= 2 else { return }
        add(NatPoints.shelf)
        shelves.insert(i)
        if shelves.count == 2 {
            shelves = []
            onEvent(.supplies("Shelves full: bait everywhere"))
            for h in Habitat.allCases { setBait(h) }
        }
    }

    // MARK: Multiball

    private var busiest: Habitat {
        let n = Dictionary(grouping: nettedThisGame, by: \.habitat).mapValues(\.count)
        let last = nettedThisGame.last?.habitat ?? .pond
        return Habitat.allCases.max { (n[$0] ?? 0, $0 == last ? 1 : 0) < (n[$1] ?? 0, $1 == last ? 1 : 0) } ?? last
    }
    private func startExpedition(_ h: Habitat) {
        mode = .expedition(h)
        sinceExpedition = 0
        jackpots = 0; jackpotsToGo = Self.jackpotsNeeded; isSuperLit = false
        ballsInPlay = (stationLevel >= 3 ? 3 : 2) + (journal.has(.addBall) ? 1 : 0)
        saveLeft = 9 + (journal.isDone(.survey) ? 8 : 0) + (journal.has(.ballSave) ? 6 : 0)
        count("expeditions")
        onEvent(.expedition(h))
    }
    private func startMigration() {
        finish(.survey)
        mode = .migration
        surveyed = []
        migrationLeft = 45 + extraTime
        migrationHits = 0
        isWindingDown = false
        ballsInPlay = (stationLevel >= 5 ? 4 : 3) + (journal.has(.addBall) ? 1 : 0)
        saveLeft = migrationLeft                       // nothing is lost while the herd passes
        count("migrations")
        onEvent(.migration)
    }
    private func endMultiballIfDone() {
        guard isMultiball, ballsInPlay <= 1 else { return }
        if mode == .migration {
            guard isWindingDown else { return }
            round += 1
            sinceExpedition = 0
        }
        if quarry?.creature.isLegendary == true, quarry?.isStunned == false { quarry = nil }
        mode = .field
        isSuperLit = false
        isWindingDown = false
        onEvent(.multiballOver)
        emergeNext()
    }

    // MARK: Lanes, bumpers and the pond

    func rollover(_ i: Int) {
        light(i)
        if journal.has(.twinLanes), let j = letters.firstIndex(of: false) { light(j) }
    }
    private func light(_ i: Int) {
        add(NatPoints.letter)
        letters[i] = true
        guard !letters.contains(false) else { return }
        letters = [false, false, false, false]
        multiplier = min(6, multiplier + 1)
        onEvent(.multiplier(multiplier))
    }
    /// A flipper press moves the lit letters and, before the first bumper, the lit mushroom.
    func flip(right: Bool) {
        letters = right ? [letters[3]] + Array(letters[0..<3]) : Array(letters[1..<4]) + [letters[0]]
        if skillLeft > 0 || ballOnPlunger { litMushroom = (litMushroom + (right ? 1 : 2)) % 3 }
    }
    func bumper(_ i: Int) {
        add(NatPoints.bumper * (journal.has(.bumpers) ? 3 : 1))
        guard skillLeft > 0 else { return }
        skillLeft = 0
        if i == litMushroom {
            add(NatPoints.skill * (journal.has(.skillShot) ? 2 : 1))
            count("skill")
            onEvent(.skill)
            setBait(.cave)
        }
    }
    func spin() { add(NatPoints.spin * (journal.has(.spinner) ? 3 : 1)) }
    func orbitMade() { add(NatPoints.orbit) }
    func sling() { add(NatPoints.slingshot) }
    func lily() { add(NatPoints.lily) }
    func heron(_ i: Int) {
        add(NatPoints.heron)
        herons.insert(i)
        guard herons.count == 3 else { return }
        herons = []
        add(NatPoints.heronBank)
        count("heron banks")
        isNetLit = true
        onEvent(.heronBank)
        for h in Habitat.allCases where h != .pond { setBait(h) }
    }
    /// The Reed Bed, up on the pond.
    func enterReedBed() {
        count("reed")
        add(NatPoints.reed)
        if net() { return }
        if mode == .field { setBait(.pond) }
        else if case .expedition(.pond) = mode, quarry == nil, !isSuperLit { jackpot() }
    }
    var isSoftCatchReady: Bool { journal.has(.softCatch) && !usedThisBall.contains(.softCatch) }
    func useSoftCatch() { _ = spend(.softCatch) }
    var hasKindSlings: Bool { journal.has(.kindSlings) }
    /// The Pale Olm lets one tilt a ball go by.
    func forgivesTilt() -> Bool { spend(.tiltWarning) }
    private(set) var isTilted = false
    func tilt() { isTilted = true; saveLeft = 0 }

    // MARK: Losing the ball

    /// A ball is on its way down an outlane. Returns true if something throws it back.
    func outlane(left: Bool) -> Bool {
        if left, isNetLit { isNetLit = false; count("net"); onEvent(.netUsed(left: true, by: "The net")); return true }
        if left, spend(.kickback) { onEvent(.netUsed(left: true, by: "Lantern Frog")); return true }
        if !left, ball == 1, spendOnce(.goodStart) { onEvent(.netUsed(left: left, by: "Storm Albatross")); return true }
        if spend(.outlaneGuard) { onEvent(.netUsed(left: left, by: "Mossback Turtle")); return true }
        if journal.has(.bothGuards) {
            let side = left ? "left" : "right"
            if !bearUsed.contains(side) { bearUsed.insert(side); onEvent(.netUsed(left: left, by: "The Geode Bear")); return true }
        }
        return false
    }
    private var bearUsed: Set<String> = []
    /// Would a companion throw a ball back from this outlane?
    func isGuarded(left: Bool) -> Bool {
        (left && isNetLit) || (left && journal.has(.kickback) && !usedThisBall.contains(.kickback))
            || (!left && ball == 1 && journal.has(.goodStart) && !usedThisGame.contains(.goodStart))
            || (journal.has(.outlaneGuard) && !usedThisBall.contains(.outlaneGuard))
            || (journal.has(.bothGuards) && !bearUsed.contains(left ? "left" : "right"))
    }

    enum Drain { case saved, stillPlaying, nextBall, over }
    /// A ball left the table. `others` are still in play.
    func drained(others: Int) -> Drain {
        if saveLeft > 0 {
            if mode == .field { saveLeft = 0; onEvent(.ballSaved) }
            count("saves")
            return .saved
        }
        if others > 0 {
            ballsInPlay = others
            endMultiballIfDone()
            return .stillPlaying
        }
        if mode != .field { ballsInPlay = 0; isWindingDown = true; endMultiballIfDone() }
        if spendOnce(.returnBall) { onEvent(.returned); return .saved }
        if !isTilted { add(bonus); if bonus > 0 { onEvent(.bonus(bonus)) } }
        isTilted = false
        if ball >= Self.ballsPerGame {
            isGameOver = true
            if score > highScore {
                highScore = score
                isNewHighScore = true
                if !Self.isTesting { UserDefaults.standard.set(score, forKey: Self.scoreKey) }
            }
            return .over
        }
        ball += 1
        if !journal.has(.holdBonus) { multiplier = 1 }
        bonusShots = 0
        if !journal.has(.holdLanes) { letters = [false, false, false, false] }
        startBall()
        return .nextBall
    }
    var bonus: Int { (bonusShots * NatPoints.bonusShot + nettedThisGame.count * NatPoints.bonusCatch) * multiplier }
    static var isTesting = false

    #if DEBUG
    /// A fresh game with nothing to save a ball: the net is off (the Shot Lab).
    func labBare() { reset(); isNetLit = false }
    /// Game over, with a few catches, for a picture.
    func labFinish() {
        nettedThisGame = ["lanternFrog", "emberBat", "vaneCrane", "drumBee", "lanternFrog"].compactMap { journal.creature($0) }
        newThisGame = Array(nettedThisGame.prefix(3)); score = 4_218_350; highScore = 5_100_000; isGameOver = true
    }
    /// Sets a state up for pictures and tests.
    func labSet(mode m: Mode? = nil, quarry q: String? = nil, stunned: Bool = false, bait b: [Habitat: Int]? = nil, balls: Int? = nil,
                ready: Bool = false, survey: Bool = false, superLit: Bool = false, letters l: [Bool]? = nil, points: Int? = nil, times: Int? = nil, save: TimeInterval? = nil) {
        if let times { multiplier = times }
        if let save { saveLeft = save }
        if let m { mode = m; if m == .migration { migrationLeft = 38; migrationHits = 7 } }
        if let q, let c = journal.creature(q) { quarry = Quarry(creature: c, hitsLeft: c.hits, timeLeft: 38, stunLeft: stunned ? 13 : 0) }
        if let b { bait = b }
        if let balls { ballsInPlay = balls }
        if ready { sinceExpedition = 2 }
        if survey { surveyed = Set(Habitat.allCases) }
        if superLit { isSuperLit = true }
        if let l { letters = l }
        if let points { score = points }
    }
    #endif
}
