// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M4 v1: the rules, part 1 (docs/rules/kaiju-claude-cut.md).
// The upper table (KcUpperTable) is the toys and reports what happened (KcEvent); this file decides what it means:
// the score, the banners, the three Kaiju fights, the shield rule, the ball save, the lamps, the flashers and the mood.
//   - Three Kaiju in order: Tidebreaker (3 HP), Voltjaw (4 HP), Apex Rex (5 HP). The next one surfaces when a tower falls.
//   - The skyline shields the Kaiju: a jaw hit only counts through a fallen tower's channel; the railgun flies over the
//     skyline and always lands a crit (2 HP).
//   - Twists: Tidebreaker's tide raises every fallen tower after each hit; Voltjaw's Power Surge (the right orbit
//     spinner) charges +1 damage for the next hit; Apex Rex stomps every 18 s, and his foot blocks the plaza until the
//     Mecha bank is completed.
//   - Ball save 14 s from the launch, once per ball.
// T13 M5 v1: the two multiballs and the Evac hurry-up:
//   - Evacuation (2-ball): each subway ramp lights the Evac lock; the scoop takes it (a virtual lock: the ball comes
//     back out). The 3rd lock starts it, 12 s ball save. Both ramps are jackpots (50,000, +25,000 each); every 3rd
//     jackpot lights the Kaiju's jaw for a 250,000 super jackpot.
//   - Mecha Deployment (3-ball): 2 Mecha bank completions (or the 2nd Kaiju beaten) light it at the mecha ramp; 15 s ball
//     save. Every mecha ramp goes over the crossover wire into the railgun, and a railgun shot is a 150,000 double
//     jackpot. Both orbits and the subway ramp are 100,000 jackpots; all three light the jaw for a 500,000 super.
//   - One multiball at a time. A Kaiju fight goes on through either (the jaw pays the super and still does damage).
//   - Evac hurry-up: a lock while a Kaiju is out starts 15 s on the ramps, 50,000 counting down to 10,000.
// T13 M6 v1: the wizard and what follows:
//   - Omega Protocol (4-ball): lit by beating all three Kaiju; the next jaw hit (through a channel, or the railgun) starts
//     it. Every tower falls; the four major shots (both orbits, both ramps) light, 250,000 each. All four make the Omega
//     Core ready: every ramp then feeds the railgun, and its shot at the jaw is the Omega Core Sniper Shot: CITY SAVED,
//     2,500,000 plus the whole mode's points shown as the total. 20 s ball save; one ball left ends it, still lit.
//   - City Saved starts the next Protocol: the three Kaiju return, one by one, with the twists in `ProtocolSpec.spec`
//     (more HP, a faster stomp, a tide on a timer, a longer surge) and every score × the protocol number.
// T13 M7 v1: the last rules:
//   - Skill shot: each served ball pulses one D-E-F lane; plunging through it within 5 s pays 25,000 and charges the
//     railgun (the next subway ramp loads it).
//   - D-E-F completions raise the playfield multiplier, 1X-5X, for the ball (every score, the bonus included).
//   - City Defense bonus at the end of each ball: 15,000 a standing tower + 10,000 a Kaiju HP dealt, × the multiplier.
//   - Extra ball: beating the 2nd Kaiju lights it at the Evac scoop, once a game.
//   - City Rebuild: completing the Power Grid (the hex shield) also rebuilds one fallen tower and relights the
//     kickback; 2 City Rebuilds (or the 2nd Kaiju) light Mecha Deployment.
//   - Evacuation's second start: toppling 2 towers in one ball.
//   - The tilt also drops the hex shield, empties the railgun unfired and forfeits the bonus.
import SpriteKit
import Foundation

/// What the upper table (and the scene) report to the rules.
enum KcEvent {
    case towerHit(Int)
    case towerFall(Int, railgun: Bool)
    case jaw(railgun: Bool)
    case railgunLoaded
    case railgunFired
    case ramp(left: Bool, toRailgun: Bool)
    case orbit(left: Bool)
    case skyline
    case spinner(Int)
    case lane(Int)
    case lanesComplete
    case bumper
    case scoop
    case grid(Int)
    case gridComplete
    case mecha(Int)
    case mechaComplete
    case hexSave
    case sling

    /// The Rules Lab's "event:" name.
    var labName: String {
        switch self {
        case .towerHit(let i): return "tower\(["L", "C", "R"][i])"
        case .towerFall(let i, _): return "towerFall\(["L", "C", "R"][i])"
        case .jaw: return "jaw"
        case .railgunLoaded: return "railgunLoaded"
        case .railgunFired: return "railgunFired"
        case .ramp(let left, _): return left ? "subwayRamp" : "mechaRamp"
        case .orbit(let left): return left ? "harborOrbit" : "airstrikeOrbit"
        case .skyline: return "skyline"
        case .spinner: return "spinner"
        case .lane(let i): return "lane\(i)"
        case .lanesComplete: return "lanesComplete"
        case .bumper: return "bumper"
        case .scoop: return "evacScoop"
        case .grid(let i): return "grid\(i)"
        case .gridComplete: return "gridComplete"
        case .mecha(let i): return "mecha\(i)"
        case .mechaComplete: return "mechaComplete"
        case .hexSave: return "hexSave"
        case .sling: return "sling"
        }
    }
}

/// Table 13 point values (docs/rules/kaiju-claude-cut.md › Canonical Shots & Switches).
enum KcScore {
    static let sling = 500
    static let bumper = 1_000
    static let lane = 2_500
    static let lanesComplete = 10_000
    static let orbit = 10_000
    static let ramp = 15_000
    static let skyline = 1_000
    static let scoop = 10_000
    static let target = 2_500
    static let bankComplete = 10_000
    static let spin = 300
    static let surgeSpin = 1_000
    static let towerHit = 2_500
    static let towerFall = 15_000
    static let railgunFire = 5_000
    static let bossHitPerHP = 50_000
    static let core = 25_000
    static let footDown = 25_000
    static let evacJackpot = 50_000
    static let evacJackpotStep = 25_000
    static let evacSuper = 250_000
    static let mechaJackpot = 100_000
    static let mechaDouble = 150_000
    static let mechaSuper = 500_000
    static let hurryTop = 50_000
    static let hurryFloor = 10_000
    static let omegaJackpot = 250_000
    static let citySaved = 2_500_000
    static let skillShot = 25_000
    static let bonusTower = 15_000
    static let bonusHP = 10_000
    static let kickback = 5_000
}

@MainActor
final class KcRules {
    enum Boss: Int, CaseIterable {
        case tidebreaker, voltjaw, apexRex
        var name: String { ["TIDEBREAKER", "VOLTJAW", "APEX REX"][rawValue] }
        var hp: Int { [3, 4, 5][rawValue] }
        var award: Int { [150_000, 250_000, 400_000][rawValue] }
        var color: SKColor {
            [SKColor(red: 0.2, green: 0.65, blue: 1, alpha: 1), SKColor(red: 1, green: 0.9, blue: 0.2, alpha: 1),
             SKColor(red: 1, green: 0.3, blue: 0.1, alpha: 1)][rawValue]
        }
    }

    enum Multiball {
        case evac, mecha, omega
        var name: String { [.evac: "EVACUATION MULTIBALL", .mecha: "MECHA DEPLOYMENT", .omega: "OMEGA PROTOCOL"][self]! }
        var balls: Int { [.evac: 2, .mecha: 3, .omega: 4][self]! }
        var save: TimeInterval { [.evac: 12, .mecha: 15, .omega: 20][self]! }
    }
    /// The four Omega shots.
    enum OmegaShot: CaseIterable { case harbor, subway, mecha, airstrike }

    /// T13 M6 v1: what each Protocol changes (data: add a row to tune a level; past the last row it keeps climbing).
    struct ProtocolSpec {
        var hpBonus: Int            // added to every Kaiju's HP
        var scoreX: Int             // every score × this
        var surgeSpins: Int         // Voltjaw: spins for a Power Surge
        var stompFirst: TimeInterval   // Apex Rex: first stomp after he surfaces
        var stompEvery: TimeInterval   // and again after the foot is knocked down
        var tideEvery: TimeInterval?   // Tidebreaker: the tide also raises the towers on this clock
        static let table: [ProtocolSpec] = [
            ProtocolSpec(hpBonus: 0, scoreX: 1, surgeSpins: 20, stompFirst: 6, stompEvery: 18, tideEvery: nil),
            ProtocolSpec(hpBonus: 2, scoreX: 2, surgeSpins: 25, stompFirst: 4, stompEvery: 12, tideEvery: 20),
            ProtocolSpec(hpBonus: 3, scoreX: 3, surgeSpins: 30, stompFirst: 3, stompEvery: 9, tideEvery: 14),
        ]
        static func spec(_ n: Int) -> ProtocolSpec {
            if n <= table.count { return table[max(1, n) - 1] }
            var p = table[table.count - 1]
            p.hpBonus += n - table.count
            p.scoreX = n
            return p
        }
    }
    /// The Mecha jackpot shots.
    enum MechaShot: CaseIterable { case harbor, airstrike, subway }

    static var ballSaveSeconds: TimeInterval { KcTuning.ballSaveSeconds }   // T13 T1 v1: was 14
    /// T13 T1 v3: this ball's save (the game's first ball gets KcTuning.ballSaveFirst; an extra ball keeps its number).
    var saveSeconds: TimeInterval { game.ball == 1 ? KcTuning.ballSaveFirst : Self.ballSaveSeconds }
    /// T13 T1 v3: hits on Tidebreaker this fight (the tide skips the first: KcTuning.tideSkipFirst).
    private var tideHits = 0
    /// T13 T1 v3: a Kaiju's full HP (Apex Rex in Protocol 1: KcTuning.apexHPFirst).
    func fullHP(_ b: Boss) -> Int { (b == .apexRex && protocolLevel == 1 ? KcTuning.apexHPFirst : b.hp) + spec.hpBonus }
    static let locksForEvac = 3
    static let hurrySeconds: TimeInterval = 15

    private let game: KcGameState
    private unowned let upper: KcUpperTable
    var onBanner: (String) -> Void = { _ in }
    var onFlash: (KcFlashers.Flasher, SKColor, CGFloat) -> Void = { _, _, _ in }
    var onSound: (MonSound) -> Void = { _ in }
    var onShake: (CGFloat) -> Void = { _ in }
    /// Every event, for the Rules Lab ("event:<name>").
    var onEventLog: (String) -> Void = { _ in }

    // the Protocol and Omega (T13 M6 v1)
    private(set) var protocolLevel = 1
    var spec: ProtocolSpec { ProtocolSpec.spec(protocolLevel) }
    private(set) var omegaShotsLit: Set<OmegaShot> = []
    private(set) var omegaCoreReady = false
    private(set) var omegaPoints = 0
    private var tideAt: TimeInterval?

    // the last rules (T13 M7 v1)
    private(set) var playfieldX = 1
    private(set) var skillLane: Int?
    private var skillUntil: TimeInterval?
    private(set) var hpDealtThisBall = 0
    private(set) var extraBallLit = false
    private var extraBallUsed = false
    private(set) var cityRebuilds = 0
    private(set) var kickbackLit = true
    /// T13 T1 v1: Power Grids completed since the kickback fired (KcTuning.kickbackGrids relight it).
    private(set) var kickbackGridsDone = 0
    private var towersFallenThisBall = 0
    private(set) var lastBonus = 0

    /// A value as the player gets it (the Protocol × and the playfield multiplier), for the banners.
    func shown(_ points: Int) -> Int { points * spec.scoreX * playfieldX }

    private func add(_ points: Int) {
        let p = shown(points)
        game.add(p)
        if multiball == .omega { omegaPoints += p }
    }
    /// T13 M5 v1: put this many more balls into play (auto-launched up the shooter lane).
    var onServeBalls: (Int) -> Void = { _ in }

    // multiballs (T13 M5 v1)
    private(set) var multiball: Multiball?
    private(set) var locks = 0
    private(set) var lockLit = false
    private(set) var mechaCharges = 0
    private(set) var mechaLit = false
    private var multiballSaveUntil: TimeInterval = 0
    private(set) var jackpot = KcScore.evacJackpot          // Evac: the next jackpot
    private var jackpotsSinceSuper = 0
    private(set) var superLit = false
    private(set) var mechaShotsLit: Set<MechaShot> = []
    private(set) var hurryUntil: TimeInterval?
    var hurryValue: Int {
        guard let u = hurryUntil else { return 0 }
        let f = max(0, min(1, (u - now) / Self.hurrySeconds))
        return KcScore.hurryFloor + Int(Double(KcScore.hurryTop - KcScore.hurryFloor) * f) / 10 * 10
    }
    var multiballSaveOn: Bool { multiball != nil && now < multiballSaveUntil }

    // the fight
    private(set) var boss: Boss?               // the Kaiju being fought
    private(set) var bossHP = 0
    private(set) var defeated = 0              // Kaiju beaten so far (the next is Boss(rawValue: defeated))
    private(set) var surge = 0                 // Voltjaw: spins toward the Power Surge
    private(set) var stompAt: TimeInterval = 0 // Apex Rex: the next stomp
    private var footUpAt: TimeInterval = 0     // T13 T1 v8: when the foot came up (it lifts by itself after Kc.stompFootTime)
    var omegaLit: Bool { defeated >= Boss.allCases.count }

    // the ball save
    private var launchedAt: TimeInterval?
    private var saveUsed = false
    private var now: TimeInterval = 0

    init(game: KcGameState, upper: KcUpperTable) {
        self.game = game
        self.upper = upper
    }

    func reset() {
        boss = nil
        bossHP = 0
        defeated = 0
        surge = 0
        launchedAt = nil
        saveUsed = false
        upper.setFoot(false)
        multiball = nil
        locks = 0
        lockLit = false
        mechaCharges = 0
        mechaLit = false
        superLit = false
        hurryUntil = nil
        upper.mechaRampToRailgun = false
        protocolLevel = 1
        omegaShotsLit = []
        omegaCoreReady = false
        omegaPoints = 0
        tideAt = nil
        upper.subwayRampToRailgun = false
        playfieldX = 1
        hpDealtThisBall = 0
        extraBallLit = false
        extraBallUsed = false
        cityRebuilds = 0
        kickbackLit = true
        kickbackGridsDone = 0
        tideHits = 0
        towersFallenThisBall = 0
        lastBonus = 0
        startSkill()
        #if DEBUG
        labSpins = 0
        labSpinPoints = 0
        #endif
    }

    // MARK: - What the table shows

    var exposed: Bool { boss != nil && upper.towersDown > 0 }
    var surgeReady: Bool { boss == .voltjaw && surge >= spec.surgeSpins }
    var ballSaveOn: Bool {
        guard let t = launchedAt, !saveUsed else { return false }
        return now - t < saveSeconds
    }

    var mood: KcFlashers.Mood {
        if multiball == .omega { return .alert }
        if upper.railgunLoaded, multiball == nil { return .blackout }    // not in multiball: the railgun keeps loading
        return exposed ? .alert : .normal
    }

    var statusLine: String {
        let save = ballSaveOn || multiballSaveOn ? " · BALL SAVE" : ""
        var proto = protocolLevel > 1 ? "PROTOCOL \(protocolLevel) · \(spec.scoreX)X · " : ""
        if playfieldX > 1 { proto += "\(playfieldX)X PLAYFIELD · " }
        if multiball == .omega {
            let goal = omegaCoreReady ? "OMEGA CORE READY · RAMP TO THE RAILGUN"
                : "OMEGA SHOTS \(OmegaShot.allCases.count - omegaShotsLit.count)/4"
            return proto + "OMEGA PROTOCOL · " + goal + save
        }
        if let m = multiball {
            let goal: String
            if superLit { goal = "SUPER JACKPOT AT THE JAW" }
            else if m == .evac { goal = "RAMPS: JACKPOT \(jackpot.formatted())" }
            else { goal = "JACKPOTS: ORBITS, SUBWAY · RAILGUN DOUBLES" }
            let fight = boss.map { " · \($0.name) \(bossHP)HP" } ?? ""
            return proto + "\(m.name) · \(goal)\(fight)" + save
        }
        if let _ = hurryUntil { return "EVAC HURRY-UP \(hurryValue.formatted()) · RAMPS" + save }
        if omegaLit { return "ALL KAIJU DOWN · OMEGA PROTOCOL LIT" + save }
        guard let boss else {
            let next = Boss(rawValue: defeated)!
            return proto + "TOPPLE A TOWER TO DRAW OUT \(next.name)" + save
        }
        let pips = String(repeating: "●", count: bossHP) + String(repeating: "○", count: max(0, fullHP(boss) - bossHP))
        var goal = exposed ? "HIT THE JAW" : "TOPPLE A TOWER"
        if boss == .voltjaw { goal += surgeReady ? " · SURGE READY" : " · SPIN FOR SURGE \(surge)/\(spec.surgeSpins)" }
        if boss == .apexRex, upper.footUp { goal = "MECHA BANK: KNOCK THE FOOT DOWN" }
        return proto + "\(boss.name) \(pips) · \(goal)" + save
    }

    // MARK: - Ball save

    /// The ball left the plunger lane: the save's clock starts (once per ball).
    func ballLaunched(at t: TimeInterval) {
        if launchedAt == nil { launchedAt = t }
        if skillLane != nil, skillUntil == nil { skillUntil = t + 5 }
    }

    /// A ball on the plunger: the skill shot's lane for it.
    private func startSkill() {
        skillLane = Int.random(in: 0..<3, using: &labRandom)
        skillUntil = nil
        upper.skillLane = skillLane
    }

    private func endSkill() {
        skillLane = nil
        skillUntil = nil
        upper.skillLane = nil
    }

    /// The last ball drained (not saved): the City Defense bonus (or nothing, tilted). Returns the points paid.
    @discardableResult
    func endOfBall(tilted: Bool) -> Int {
        defer {
            playfieldX = 1
            hpDealtThisBall = 0
            towersFallenThisBall = 0
            endSkill()
        }
        if tilted {
            lastBonus = 0
            say("BONUS FORFEITED · TILT")
            onEventLog("BONUS 0")
            return 0
        }
        let standing = 3 - upper.towersDown
        let base = KcScore.bonusTower * standing + KcScore.bonusHP * hpDealtThisBall
        lastBonus = shown(base)
        add(base)
        say("CITY DEFENSE BONUS \(lastBonus.formatted())")
        onEventLog("BONUS \(lastBonus)")
        return lastBonus
    }

    /// The tilt: the hex shield and a held railgun shot are lost (the bonus goes at the drain).
    func tilted() {
        upper.tiltCancel()
        endSkill()
        hurryUntil = nil
    }

    /// The left outlane's kickback took a ball (the scene fires it only while it's lit).
    func kickbackFired() {
        kickbackLit = false
        kickbackGridsDone = 0
        add(KcScore.kickback)
        say("KICKBACK!")
        onEventLog("KICKBACK")
    }

    /// A new ball on the plunger: a fresh save.
    func newBall() {
        launchedAt = nil
        saveUsed = false
        startSkill()
        upper.railgunAtJaw = boss != nil
    }

    /// The last ball drained: true if the ball save takes it (the ball comes back on the plunger and costs nothing).
    func saveDrain(at t: TimeInterval) -> Bool {
        guard let l = launchedAt, !saveUsed, t - l < saveSeconds else { return false }
        saveUsed = true
        launchedAt = nil
        onBanner("BALL SAVED")
        onEventLog("BALL SAVED")
        return true
    }

    // MARK: - Multiballs

    private func startMultiball(_ m: Multiball) {
        multiball = m
        multiballSaveUntil = now + m.save
        superLit = false
        jackpotsSinceSuper = 0
        jackpot = KcScore.evacJackpot
        mechaShotsLit = m == .mecha ? Set(MechaShot.allCases) : []
        if m == .mecha { mechaLit = false; mechaCharges = 0 }
        if m == .omega {
            omegaShotsLit = Set(OmegaShot.allCases)
            omegaCoreReady = false
            omegaPoints = 0
            hurryUntil = nil
            upper.toppleAll()
            upper.railgunAtJaw = true
        }
        say(m.name + "!")
        onEventLog("MULTIBALL START \(m.name)")
        for f in KcFlashers.Flasher.allCases {
            onFlash(f, m == .evac ? KcInserts.Hue.evac : m == .mecha ? KcInserts.Hue.mecha : Self.omegaHue, 1)
        }
        onShake(6)
        onSound(.lanesComplete)
        onServeBalls(m.balls - 1)
    }

    /// Balls drained in multiball: how many come back (the multiball's ball save).
    func multiballDrained(_ count: Int) -> Int {
        guard multiball != nil, now < multiballSaveUntil else { return 0 }
        say("BALL SAVED")
        return count
    }

    /// One ball (or none) left: the multiball is over.
    func endMultiball() {
        guard let m = multiball else { return }
        multiball = nil
        superLit = false
        mechaShotsLit = []
        upper.mechaRampToRailgun = false
        if m == .omega {
            // failed: the city stands again, Omega stays lit (a channel or the railgun at the jaw restarts it)
            omegaShotsLit = []
            omegaCoreReady = false
            upper.subwayRampToRailgun = false
            upper.raiseTowers()
            say("OMEGA PROTOCOL FAILED · STILL LIT")
            onEventLog("MULTIBALL END \(m.name)")
            return
        }
        say(m == .evac ? "EVACUATION OVER" : "MECHA DEPLOYMENT OVER")
        onEventLog("MULTIBALL END \(m.name)")
    }

    private func jackpotFlash(_ f: KcFlashers.Flasher) {
        onFlash(f, KcInserts.Hue.skyline, 1)
        onFlash(.skyline, KcInserts.Hue.skyline, 0.7)
        onSound(.jackpot)
    }

    private func evacJackpot(left: Bool) {
        add(jackpot)
        say("JACKPOT \(shown(jackpot).formatted())")
        jackpot += KcScore.evacJackpotStep
        jackpotFlash(left ? .leftRamp : .rightRamp)
        jackpotsSinceSuper += 1
        if jackpotsSinceSuper >= 3, !superLit {
            superLit = true
            say("SUPER JACKPOT LIT · THE JAW")
        }
    }

    private func mechaJackpot(_ shot: MechaShot) {
        guard mechaShotsLit.contains(shot) else { return }
        mechaShotsLit.remove(shot)
        add(KcScore.mechaJackpot)
        say("MECHA JACKPOT \(shown(KcScore.mechaJackpot).formatted())")
        jackpotFlash(shot == .airstrike ? .rightRamp : .leftRamp)
        if mechaShotsLit.isEmpty, !superLit {
            superLit = true
            say("SUPER JACKPOT LIT · THE JAW")
        }
    }

    /// The jaw in multiball: the super jackpot, if lit (the Kaiju fight is scored as well).
    private func collectSuper() {
        guard let m = multiball, superLit else { return }
        superLit = false
        let v = m == .evac ? KcScore.evacSuper : KcScore.mechaSuper
        add(v)
        say("SUPER JACKPOT \(shown(v).formatted())!")
        onEventLog("SUPER JACKPOT")
        for f in KcFlashers.Flasher.allCases { onFlash(f, .white, 1) }
        onShake(8)
        jackpotsSinceSuper = 0
        if m == .mecha { mechaShotsLit = Set(MechaShot.allCases) }
    }

    static let omegaHue = SKColor(red: 0.75, green: 0.95, blue: 1, alpha: 1)

    private func omegaJackpot(_ shot: OmegaShot) {
        guard omegaShotsLit.contains(shot) else { return }
        omegaShotsLit.remove(shot)
        add(KcScore.omegaJackpot)
        say("OMEGA JACKPOT \(shown(KcScore.omegaJackpot).formatted()) · \(omegaShotsLit.count) TO GO")
        onFlash(shot == .harbor || shot == .subway ? .leftRamp : .rightRamp, Self.omegaHue, 1)
        onFlash(.skyline, Self.omegaHue, 0.7)
        onSound(.jackpot)
        if omegaShotsLit.isEmpty {
            omegaCoreReady = true
            upper.subwayRampToRailgun = true
            say("OMEGA CORE READY · ANY RAMP TO THE RAILGUN")
            onEventLog("OMEGA CORE READY")
            onFlash(.railgun, Self.omegaHue, 1)
            onShake(5)
        }
    }

    /// The Omega Core Sniper Shot: the finale, then the next Protocol.
    private func citySaved() {
        add(KcScore.citySaved)
        let total = omegaPoints
        say("CITY SAVED! +\(shown(KcScore.citySaved).formatted())")
        say("OMEGA PROTOCOL TOTAL \(total.formatted())")
        onEventLog("CITY SAVED \(total)")
        for f in KcFlashers.Flasher.allCases { onFlash(f, .white, 1) }
        onShake(12)
        onSound(.lanesComplete)
        // the remaining balls play on (no multiball: they drain free until the last one)
        multiball = nil
        omegaShotsLit = []
        omegaCoreReady = false
        upper.subwayRampToRailgun = false
        upper.mechaRampToRailgun = false
        protocolLevel += 1
        defeated = 0
        boss = nil
        upper.setFoot(false)
        upper.raiseTowers()
        upper.railgunAtJaw = false
        say("PROTOCOL \(protocolLevel) · THE KAIJU RETURN · \(spec.scoreX)X SCORING")
        onEventLog("PROTOCOL \(protocolLevel)")
    }

    private func qualifyMecha() {
        guard !mechaLit, multiball != .mecha else { return }
        mechaLit = true
        say("MECHA DEPLOYMENT LIT · MECHA RAMP")
        onFlash(.rightRamp, KcInserts.Hue.mecha, 1)
    }

    #if DEBUG
    func debugStartMultiball(_ m: Multiball) { startMultiball(m) }
    func debugSetProtocol(_ n: Int) { protocolLevel = n }
    func debugSkill(_ lane: Int) { skillLane = lane; skillUntil = now + 5; upper.skillLane = lane }
    func debugSetRebuilds(_ n: Int) { cityRebuilds = n }
    func debugSetKickback(_ lit: Bool) { kickbackLit = lit; kickbackGridsDone = 0 }
    func debugExpireMultiballSave() { multiballSaveUntil = now - 1 }
    func debugQualifyMecha() { qualifyMecha() }
    func debugSetLocks(_ n: Int) { locks = n; lockLit = true }
    /// Rules Lab: points paid by the spinner, and the spins, so a script can check the rate.
    private(set) var labSpinPoints = 0
    private(set) var labSpins = 0
    func debugExpireBallSave() { saveUsed = true }
    func debugSetSurge(_ n: Int) { surge = n }
    func debugStompNow() { stompAt = now }
    func debugDefeat(_ n: Int) {
        defeated = min(n, Boss.allCases.count)
        boss = nil
        bossHP = 0
    }
    func debugSetHP(_ hp: Int) { bossHP = hp }
    #endif

    // MARK: - Events

    func handle(_ e: KcEvent) {
        onEventLog("event:" + e.labName)
        switch e {
        case .sling: add(KcScore.sling)
        case .bumper: add(KcScore.bumper)
        case .lane(let i):
            add(KcScore.lane)
            if let k = skillLane, let u = skillUntil {
                if i == k, now <= u {
                    add(KcScore.skillShot)
                    upper.chargeRailgun()
                    say("SKILL SHOT \(shown(KcScore.skillShot).formatted()) · RAILGUN CHARGED")
                    onEventLog("SKILL SHOT")
                    onFlash(.railgun, KcInserts.Hue.railgun, 1)
                    onSound(.lanesComplete)
                }
                endSkill()
            }
        case .lanesComplete:
            add(KcScore.lanesComplete)
            if playfieldX < 5 {
                playfieldX += 1
                say("D-E-F · \(playfieldX)X PLAYFIELD")
                onEventLog("MULTIPLIER \(playfieldX)")
            }
            say("D-E-F COMPLETE")
        case .orbit(let left):
            add(KcScore.orbit)
            if multiball == .omega {
                omegaJackpot(left ? .harbor : .airstrike)
            } else if multiball == .mecha, mechaShotsLit.contains(left ? .harbor : .airstrike) {
                mechaJackpot(left ? .harbor : .airstrike)
            } else {
                say(left ? "HARBOR ORBIT" : "AIRSTRIKE ORBIT")
            }
        case .skyline: add(KcScore.skyline)
        case .spinner(let spins):
            #if DEBUG
            labSpins += spins
            labSpinPoints += (boss == .voltjaw ? KcScore.surgeSpin : KcScore.spin) * spins
            #endif
            if boss == .voltjaw {
                add(KcScore.surgeSpin * spins)
                let was = surge
                surge = min(spec.surgeSpins, surge + spins)
                if was < spec.surgeSpins, surge >= spec.surgeSpins {
                    say("POWER SURGE READY · HIT VOLTJAW")
                    onFlash(.railgun, Boss.voltjaw.color, 0.8)
                    onFlash(.rightRamp, Boss.voltjaw.color, 0.8)
                    onSound(.lanesComplete)
                }
            } else {
                add(KcScore.spin * spins)
            }
        case .scoop:
            add(KcScore.scoop)
            if extraBallLit {
                extraBallLit = false
                extraBallUsed = true
                game.ballsLeft += 1
                say("EXTRA BALL!")
                onEventLog("EXTRA BALL")
                for f in KcFlashers.Flasher.allCases { onFlash(f, .white, 0.9) }
                onShake(5)
            }
            if lockLit, multiball == nil {
                lockLit = false
                locks += 1
                if locks >= Self.locksForEvac {
                    locks = 0
                    startMultiball(.evac)
                } else {
                    say("BALL \(locks) LOCKED · \(Self.locksForEvac - locks) TO EVACUATE")
                    onFlash(.leftRamp, KcInserts.Hue.evac, 0.8)
                }
                if boss != nil, multiball == nil {
                    hurryUntil = now + Self.hurrySeconds
                    say("EVAC HURRY-UP · SHOOT A RAMP")
                }
            } else {
                say(multiball == nil ? "EVAC · SUBWAY RAMP LIGHTS THE LOCK" : "EVAC")
            }
        case .grid: add(KcScore.target)
        case .gridComplete:
            add(KcScore.bankComplete)
            say("POWER GRID · HEX SHIELD UP")
            if !kickbackLit {
                kickbackGridsDone += 1
                if kickbackGridsDone >= KcTuning.kickbackGrids {
                    kickbackLit = true
                    say("KICKBACK LIT")
                } else {
                    say("KICKBACK \(kickbackGridsDone)/\(KcTuning.kickbackGrids)")
                }
            }
            if upper.rebuildOne() {
                cityRebuilds += 1
                say("CITY REBUILD \(cityRebuilds)")
                onEventLog("CITY REBUILD")
                onFlash(.skyline, KcInserts.Hue.grid, 0.9)
                if cityRebuilds >= 2 {
                    cityRebuilds = 0
                    qualifyMecha()
                }
            }
        case .mecha: add(KcScore.target)
        case .mechaComplete:
            add(KcScore.bankComplete)
            if boss == .apexRex, upper.footUp {
                upper.setFoot(false)
                add(KcScore.footDown)
                say("FOOT KNOCKED DOWN!")
                onFlash(.rightRamp, Boss.apexRex.color, 1)
                stompAt = now + spec.stompEvery
            } else {
                say("MECHA BANK")
            }
        case .hexSave:
            say("ZAP! HEX SHIELD SAVE")
        case .ramp(let left, let toRailgun):
            add(KcScore.ramp)
            onFlash(left ? .leftRamp : .rightRamp, left ? KcInserts.Hue.subway : KcInserts.Hue.mecha, 1)
            if hurryUntil != nil {
                let v = hurryValue
                add(v)
                hurryUntil = nil
                say("EVACUATED! +\(shown(v).formatted())")
            }
            if multiball == .omega {
                omegaJackpot(left ? .subway : .mecha)
                if toRailgun { say("OMEGA CORE → RAILGUN") }
            } else if multiball == .evac {
                evacJackpot(left: left)
            } else if multiball == .mecha, left, mechaShotsLit.contains(.subway) {
                mechaJackpot(.subway)
            } else if left {
                say(toRailgun ? "SUBWAY RAMP → RAILGUN" : "SUBWAY RAMP \(upper.subwayRampsTowardRailgun)/\(KcTuning.railgunEvery - 1)")
            } else if multiball == nil, mechaLit {
                startMultiball(.mecha)
            } else {
                say(toRailgun ? "MECHA RAMP → RAILGUN" : "MECHA RAMP")
            }
            if left, multiball == nil, !lockLit {
                lockLit = true
                say("EVAC LOCK LIT")
            }
        case .railgunLoaded:
            if boss != nil, upper.railgunAtJaw, upper.railgunFromPortal, KcTuning.railgunKillsFromPortal,
               !KcTuning.railgunCanKill {
                say("RAILGUN ARMED · FINISHER")        // T13 T1 v2: the portal's shot can finish the Kaiju
                onEventLog("RAILGUN FINISHER")
            } else {
                say(boss != nil ? "RAILGUN LOCKED ON \(boss!.name)" : "RAILGUN CHARGING")
            }
        case .railgunFired:
            add(KcScore.railgunFire)
            if multiball == .mecha {
                add(KcScore.mechaDouble)
                say("DOUBLE JACKPOT \(shown(KcScore.mechaDouble).formatted())")
                onEventLog("DOUBLE JACKPOT")
            }
            onFlash(.railgun, KcInserts.Hue.railgun, 1)
            onFlash(.skyline, KcInserts.Hue.railgun, 0.6)
        case .towerHit:
            add(KcScore.towerHit)
        case .towerFall(let i, _):
            add(KcScore.towerFall)
            if !upper.debugToppling { towersFallenThisBall += 1 }
            onFlash(.skyline, SKColor(red: 1, green: 0.55, blue: 0.18, alpha: 1), 1)
            let name = ["L", "C", "R"][i]
            if boss == nil, !omegaLit {
                let b = Boss(rawValue: defeated)!
                boss = b
                bossHP = fullHP(b)                                 // T13 T1 v3: was b.hp + spec.hpBonus
                tideHits = 0
                surge = 0
                stompAt = now + spec.stompFirst
                tideAt = spec.tideEvery.map { now + $0 }
                upper.railgunAtJaw = true
                if KcTuning.railgunResetOnSurface { upper.resetRailgunCount() }   // T13 T1 v1
                say("\(b.name) SURFACES!")
                onFlash(.leftRamp, b.color, 1)
                onFlash(.rightRamp, b.color, 1)
                onShake(6)
            } else {
                say("TOWER \(name) DOWN · CHANNEL OPEN")
            }
            if towersFallenThisBall >= 2, multiball == nil {
                towersFallenThisBall = 0
                locks = 0
                lockLit = false
                say("TWO TOWERS DOWN · EVACUATE!")
                startMultiball(.evac)
            }
        case .jaw(let railgun):
            jawHit(railgun: railgun)
        }
    }

    private func say(_ text: String) { onBanner(text) }

    /// T13 T1 v2: may the railgun shot now landing take this Kaiju's last HP? (KcTuning)
    private func railgunFinishes(_ b: Boss) -> Bool {
        if KcTuning.railgunCanKill { return true }
        if KcTuning.firstKaijuEasyFinish, b == .tidebreaker, protocolLevel == 1 { return true }
        return KcTuning.railgunKillsFromPortal && upper.railgunShotFromPortal
    }

    private func jawHit(railgun: Bool) {
        collectSuper()
        if multiball == .omega {
            if railgun, omegaCoreReady { citySaved() } else { add(KcScore.core); say("OMEGA CORE SHIELDED · LIGHT ALL 4") }
            return
        }
        if omegaLit, boss == nil, multiball == nil, railgun || upper.towersDown > 0 {
            startMultiball(.omega)
            return
        }
        guard let b = boss else {
            add(KcScore.core)
            say(omegaLit ? "KAIJU CORE · OMEGA PROTOCOL COMES NEXT" : "KAIJU CORE")
            return
        }
        // the shield: only through a fallen tower's channel, or the railgun
        guard railgun || upper.towersDown > 0 else {
            say("SHIELDED")
            return
        }
        var damage = railgun ? KcTuning.railgunDamage : 1          // T13 T1 v1: the railgun was 2 (KcTuning)
        var how = railgun ? "RAILGUN HIT" : "\(b.name) HIT"
        if surgeReady {
            damage += 1
            surge = 0
            how = "SURGE " + how
        }
        damage = min(damage, bossHP)
        // T13 T1 v1: the railgun can't land the killing blow: the last HP comes through a channel (KcTuning).
        // T1 v2: except a portal-loaded railgun (an aimed centre-channel shot), and any railgun on the first Kaiju.
        if railgun, !railgunFinishes(b) { damage = min(damage, bossHP - 1) }
        guard damage > 0 else {
            add(KcScore.core)
            say("RAILGUN · \(b.name) 1 HP · FINISH IT THROUGH A CHANNEL")
            return
        }
        bossHP -= damage
        hpDealtThisBall += damage
        add(KcScore.bossHitPerHP * damage)
        onFlash(.skyline, b.color, 1)
        onFlash(.leftRamp, KcInserts.Hue.jaw, 0.8)
        onFlash(.rightRamp, KcInserts.Hue.jaw, 0.8)
        if bossHP <= 0 {
            defeated += 1
            boss = nil
            if defeated == 2 {
                qualifyMecha()
                if !extraBallUsed, !extraBallLit {
                    extraBallLit = true
                    say("EXTRA BALL LIT · EVAC SCOOP")
                }
            }
            add(b.award)
            upper.setFoot(false)
            upper.raiseTowers()
            upper.railgunAtJaw = false
            say("\(b.name) DEFEATED! +\(shown(b.award).formatted())")
            onEventLog("BOSS DEFEATED \(b.name)")
            for f in KcFlashers.Flasher.allCases { onFlash(f, b.color, 1) }
            onShake(9)
            if omegaLit {
                upper.railgunAtJaw = true
                say("ALL KAIJU DEFEATED · OMEGA PROTOCOL LIT")
            }
        } else {
            say("\(how) · \(bossHP) TO GO")
            // the tide: the rubble rises again after every hit (T13 T1 v3: but the first, KcTuning.tideSkipFirst)
            if b == .tidebreaker {
                tideHits += 1
                if tideHits > 1 || !KcTuning.tideSkipFirst { upper.raiseTowers() } else { say("THE TIDE HOLDS BACK · HIT IT AGAIN") }
            }
        }
    }

    // MARK: - Each frame

    func update(now t: TimeInterval, balls: [KcBall]) {
        now = t
        if let u = hurryUntil, t >= u {
            hurryUntil = nil
            say("EVAC HURRY-UP OVER")
        }
        upper.mechaRampToRailgun = multiball == .mecha || (multiball == .omega && omegaCoreReady)
        if boss == .tidebreaker, let at = tideAt, let every = spec.tideEvery, t >= at {
            tideAt = t + every
            if upper.towersDown > 0 {
                upper.raiseTowers()
                say("THE TIDE RISES · TOWERS REBUILT")
                onFlash(.skyline, Boss.tidebreaker.color, 0.8)
            }
        }
        // T13 T1 v8: the foot lifts by itself after Kc.stompFootTime (the lab: experts' aimed portal shots went in 5 of
        // 35 against Apex Rex, 95 of 96 on the first two Kaiju; his foot was up for 68%+ of the fight). The Mecha bank
        // still knocks it down sooner, for the 25,000. The next stomp is stompEvery after either.
        if boss == .apexRex, upper.footUp, KcTuning.stompFootTime > 0, t - footUpAt >= KcTuning.stompFootTime {
            upper.setFoot(false)
            say("APEX REX STEPS BACK · PLAZA OPEN")
            onEventLog("FOOT LIFTS")
            stompAt = t + spec.stompEvery
        }
        if boss == .apexRex, !upper.footUp, !upper.footPending, t >= stompAt {
            upper.setFoot(true)
            footUpAt = t
            upper.stompJolt(balls)
            onShake(8)
            onSound(.jackpot)
            onFlash(.skyline, Boss.apexRex.color, 1)
            say("STOMP! FOOT BLOCKS THE PLAZA")
            onEventLog("STOMP")
        }
        lightInserts()
        let s = statusLine
        if game.status != s { game.status = s }
    }

    /// The arrow inserts, from the rules.
    private func lightInserts() {
        typealias H = KcInserts.Hue
        let ins = upper.inserts!
        if let m = multiball {
            lightMultiballInserts(m)
            return
        }
        ins.setShot(0, .lit, H.orbit)
        ins.setShot(1, upper.scoopHolding ? .flash(6) : lockLit ? .flash(4) : .lit, H.evac)
        if upper.railgunLoaded {
            ins.setShot(2, .flash(6), H.railgun)
        } else if upper.subwayRampsTowardRailgun == KcTuning.railgunEvery - 1 {   // T1 v2: was 2
            ins.setShot(2, .chase(6), H.railgun)
        } else {
            ins.setShot(2, .lit, H.subway)
        }
        if let b = boss {
            ins.setShot(3, exposed ? .flash(5) : .chase(5), exposed ? H.jaw : b.color)
        } else if omegaLit {
            ins.setShot(3, .flash(3), H.jaw)
        } else if upper.weakestTowerHP == 1 {
            ins.setShot(3, .chase(5), H.weak)
        } else {
            ins.setShot(3, .lit, H.skyline)
        }
        if hurryUntil != nil {
            ins.setShot(2, .chase(9), H.evac)
            ins.setShot(4, .chase(9), H.evac)
        } else {
            ins.setShot(4, mechaLit ? .chase(6) : .lit, H.mecha)
        }
        if boss == .apexRex, upper.footUp {
            ins.setShot(5, .flash(7), Boss.apexRex.color)
        } else {
            ins.setShot(5, upper.mechaBankLit ? .off : .lit, H.mecha)
        }
        if boss == .voltjaw {
            ins.setShot(6, surgeReady ? .flash(8) : .chase(7), Boss.voltjaw.color)
        } else {
            ins.setShot(6, .lit, H.spinner)
        }
        ins.setShot(7, upper.hexUp ? .flash(2) : .lit, H.grid)
    }

    /// T13 M5 v1: the inserts in multiball: the jackpot shots flash, the skyline flashes white when the super is lit.
    private func lightMultiballInserts(_ m: Multiball) {
        typealias H = KcInserts.Hue
        let ins = upper.inserts!
        if m == .omega {
            // its own chase: the four Omega shots chase in Omega white-blue; the core ready: the ramps and jaw flash
            let o = Self.omegaHue
            ins.setShot(0, omegaShotsLit.contains(.harbor) ? .chase(8) : .off, o)
            ins.setShot(2, omegaCoreReady ? .flash(8) : omegaShotsLit.contains(.subway) ? .chase(8) : .off,
                        omegaCoreReady ? H.railgun : o)
            ins.setShot(4, omegaCoreReady ? .flash(8) : omegaShotsLit.contains(.mecha) ? .chase(8) : .off,
                        omegaCoreReady ? H.railgun : o)
            ins.setShot(6, omegaShotsLit.contains(.airstrike) ? .chase(8) : .off, o)
            ins.setShot(3, omegaCoreReady ? .flash(10) : .chase(4), omegaCoreReady ? .white : H.jaw)
            ins.setShot(1, .off, o)
            ins.setShot(5, .off, o)
            ins.setShot(7, upper.hexUp ? .flash(2) : .off, H.grid)
            return
        }
        let skyline: KcInserts.State = superLit ? .flash(8) : (exposed ? .flash(5) : .lit)
        ins.setShot(3, skyline, superLit ? .white : (exposed ? H.jaw : H.skyline))
        ins.setShot(1, upper.scoopHolding ? .flash(6) : .lit, H.evac)
        ins.setShot(5, upper.mechaBankLit ? .off : .lit, H.mecha)
        ins.setShot(7, upper.hexUp ? .flash(2) : .lit, H.grid)
        if m == .evac {
            ins.setShot(0, .lit, H.orbit)
            ins.setShot(2, .flash(6), H.evac)
            ins.setShot(4, .flash(6), H.evac)
            ins.setShot(6, .lit, H.spinner)
        } else {
            ins.setShot(0, mechaShotsLit.contains(.harbor) ? .flash(6) : .off, H.mecha)
            ins.setShot(2, mechaShotsLit.contains(.subway) ? .flash(6) : .off, H.mecha)
            ins.setShot(6, mechaShotsLit.contains(.airstrike) ? .flash(6) : .off, H.mecha)
            ins.setShot(4, upper.railgunBusy ? .flash(8) : .chase(7), H.railgun)
        }
    }
}
