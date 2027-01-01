import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): Milestone 2 Parallel Rules Engine.
// Track A: 3 sequential Kaiju Boss Battles (Tidebreaker -> Voltjaw -> Apex Rex).
// Track B: Evacuation 2-Ball Multiball (Primary Hook) + Mecha Deployment 3-Ball Multiball (Mini-Wizard).
// Finale:  Omega Protocol 4-Ball Wizard Mode (4 Omega Jackpots -> Final Railgun Sniper Shot -> CITY SAVED).

enum KaijuBoss: Int, CaseIterable {
    case tidebreaker = 0
    case voltjaw = 1
    case apexRex = 2

    var title: String {
        switch self {
        case .tidebreaker: return "TIDEBREAKER"
        case .voltjaw:     return "VOLTJAW"
        case .apexRex:     return "APEX REX"
        }
    }

    var maxHP: Int {
        switch self {
        case .tidebreaker: return 4
        case .voltjaw:     return 5
        case .apexRex:     return 6
        }
    }

    var defeatAward: Int {
        switch self {
        case .tidebreaker: return 250_000
        case .voltjaw:     return 400_000
        case .apexRex:     return 600_000
        }
    }

    var litShots: Set<String> {
        switch self {
        case .tidebreaker: return ["harborOrbit", "subwayRamp", "kaijuCore"]
        case .voltjaw:     return ["airstrikeOrbit", "mechaRamp", "kaijuCore"]
        case .apexRex:     return ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit", "kaijuCore"]
        }
    }
}

enum KaijuMultiballKind: String {
    case evacuation = "EVACUATION MULTIBALL"
    case mecha = "MECHA DEPLOYMENT"
    case omega = "OMEGA PROTOCOL"
}

@MainActor
final class KaijuModes {
    static let battleDuration: TimeInterval = 45
    static let coreTimeBonus: TimeInterval = 10
    static let majorShots: Set<String> = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit", "kaijuCore"]

    private(set) var defeatedBosses: Set<KaijuBoss> = []
    private(set) var activeBoss: KaijuBoss? = nil
    private(set) var bossHP: Int = 0
    private(set) var bossTimeLeft: TimeInterval = 0
    private(set) var coreSummonHits: Int = 0

    private(set) var subwayLocks: Int = 0
    private(set) var towersCollapsedThisCycle: Int = 0
    private(set) var evacuationCount: Int = 0
    private(set) var mechaCharges: Int = 0
    private(set) var mechaCount: Int = 0
    private(set) var railgunFiredThisGame: Bool = false
    private(set) var evacuationPlayed: Bool = false
    private(set) var mechaPlayed: Bool = false

    var subwayLocksNeeded: Int { 3 + evacuationCount * 2 }
    var mechaChargesNeeded: Int { 3 + mechaCount * 2 }

    private(set) var activeMultiball: KaijuMultiballKind? = nil
    private(set) var jackpotValue: Int = 100_000
    private(set) var litJackpots: Set<String> = []
    private(set) var superJackpotLit: Bool = false

    private(set) var omegaJackpotsCollected: Int = 0
    private(set) var omegaSniperLit: Bool = false
    private(set) var citySavedCount: Int = 0

    var nextBoss: KaijuBoss? {
        KaijuBoss.allCases.first { !defeatedBosses.contains($0) }
    }

    var isOmegaQualified: Bool {
        defeatedBosses.count >= 3 || (defeatedBosses.count >= 2 && evacuationPlayed && mechaPlayed)
    }

    var isMechaQualified: Bool {
        mechaCharges >= mechaChargesNeeded && (!defeatedBosses.isEmpty || railgunFiredThisGame)
    }

    func reset() {
        defeatedBosses.removeAll()
        activeBoss = nil
        bossHP = 0
        bossTimeLeft = 0
        coreSummonHits = 0
        subwayLocks = 0
        towersCollapsedThisCycle = 0
        evacuationCount = 0
        mechaCharges = 0
        mechaCount = 0
        railgunFiredThisGame = false
        evacuationPlayed = false
        mechaPlayed = false
        activeMultiball = nil
        jackpotValue = 100_000
        litJackpots.removeAll()
        superJackpotLit = false
        omegaJackpotsCollected = 0
        omegaSniperLit = false
        citySavedCount = 0
    }

    func startNextBoss() -> KaijuBoss? {
        guard activeBoss == nil, activeMultiball != .omega, let next = nextBoss else { return nil }
        activeBoss = next
        bossHP = next.maxHP
        bossTimeLeft = Self.battleDuration
        coreSummonHits = 0
        return next
    }

    func registerCoreSummonHit() -> KaijuBoss? {
        guard activeBoss == nil, activeMultiball == nil else { return nil }
        coreSummonHits += 1
        if coreSummonHits >= 2 { return startNextBoss() }
        return nil
    }

    func hitActiveBoss(shot: String, isRailgunCrit: Bool) -> (hit: Bool, defeated: KaijuBoss?, damage: Int) {
        guard let boss = activeBoss, boss.litShots.contains(shot) else { return (false, nil, 0) }
        let dmg = (shot == "kaijuCore" && isRailgunCrit) ? 2 : 1
        bossHP = max(0, bossHP - dmg)
        if shot == "kaijuCore" {
            bossTimeLeft = min(Self.battleDuration, bossTimeLeft + Self.coreTimeBonus)
        }
        if bossHP == 0 {
            defeatedBosses.insert(boss)
            activeBoss = nil
            return (true, boss, dmg)
        }
        return (true, nil, dmg)
    }

    func tickBoss(dt: TimeInterval, paused: Bool) -> KaijuBoss? {
        guard let boss = activeBoss, !paused else { return nil }
        bossTimeLeft -= dt
        if bossTimeLeft <= 0 {
            activeBoss = nil
            bossHP = 0
            bossTimeLeft = 0
            return boss
        }
        return nil
    }

    func failBossOnDrain() -> KaijuBoss? {
        guard let boss = activeBoss else { return nil }
        activeBoss = nil
        bossHP = 0
        bossTimeLeft = 0
        return boss
    }

    func registerRailgunFire() {
        railgunFiredThisGame = true
    }

    func advanceEvacuation(fromTowerCollapse: Bool) -> Bool {
        guard activeMultiball == nil else { return false }
        if fromTowerCollapse { towersCollapsedThisCycle += 1 } else { subwayLocks += 1 }
        if subwayLocks >= subwayLocksNeeded || towersCollapsedThisCycle >= (2 + evacuationCount) {
            startEvacuationMultiball()
            return true
        }
        return false
    }

    func startEvacuationMultiball() {
        subwayLocks = 0
        towersCollapsedThisCycle = 0
        evacuationCount += 1
        evacuationPlayed = true
        activeMultiball = .evacuation
        jackpotValue = 100_000
        litJackpots = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit"]
        superJackpotLit = false
    }

    func advanceMechaCharge() -> Bool {
        guard activeMultiball == nil else { return false }
        mechaCharges += 1
        if isMechaQualified {
            startMechaDeployment()
            return true
        }
        return false
    }

    func startMechaDeployment() {
        mechaCharges = 0
        mechaCount += 1
        mechaPlayed = true
        activeMultiball = .mecha
        jackpotValue = 150_000
        litJackpots = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit", "kaijuCore"]
        superJackpotLit = true
    }

    func startOmegaProtocol() {
        activeBoss = nil
        activeMultiball = .omega
        jackpotValue = 200_000
        litJackpots = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit", "kaijuCore"]
        omegaJackpotsCollected = 0
        omegaSniperLit = false
    }

    enum MultiballAward {
        case none
        case jackpot(Int, label: String)
        case superJackpot(Int, label: String)
        case omegaSniperLit
        case citySaved(Int)
    }

    func scoreMultiballShot(_ shot: String, isRailgunShot: Bool) -> MultiballAward {
        guard let mb = activeMultiball else { return .none }
        switch mb {
        case .evacuation:
            if shot == "kaijuCore", superJackpotLit {
                superJackpotLit = false
                litJackpots = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit"]
                jackpotValue = min(jackpotValue + 25_000, 250_000)
                return .superJackpot(250_000, label: "EVACUATION SUPER JACKPOT!")
            }
            if litJackpots.contains(shot) {
                litJackpots.remove(shot)
                let pts = jackpotValue
                jackpotValue = min(jackpotValue + 25_000, 250_000)
                superJackpotLit = true
                if litJackpots.isEmpty {
                    litJackpots = ["harborOrbit", "subwayRamp", "mechaRamp", "airstrikeOrbit"]
                }
                return .jackpot(pts, label: "EVACUATION JACKPOT!")
            }
            return .none

        case .mecha:
            if isRailgunShot || shot == "railgunFire" {
                return .superJackpot(350_000, label: "MECHA RAILGUN SUPER!")
            }
            if litJackpots.contains(shot) {
                let pts = jackpotValue
                jackpotValue = min(jackpotValue + 25_000, 300_000)
                return .jackpot(pts, label: "MECHA JACKPOT!")
            }
            return .none

        case .omega:
            if omegaSniperLit, (shot == "kaijuCore" || shot == "railgunFire" || isRailgunShot) {
                citySavedCount += 1
                omegaSniperLit = false
                omegaJackpotsCollected = 0
                activeMultiball = nil
                defeatedBosses.removeAll()
                evacuationPlayed = false
                mechaPlayed = false
                return .citySaved(1_500_000)
            }
            if !omegaSniperLit, litJackpots.contains(shot) {
                omegaJackpotsCollected += 1
                if omegaJackpotsCollected >= 4 {
                    omegaSniperLit = true
                    return .omegaSniperLit
                }
                return .jackpot(jackpotValue, label: "OMEGA JACKPOT \(omegaJackpotsCollected)/4!")
            }
            return .none
        }
    }

    func endMultiball() {
        activeMultiball = nil
        superJackpotLit = false
        litJackpots.removeAll()
        omegaSniperLit = false
    }

    #if DEBUG
    /// Rules Lab: two Kaiju beaten and both multiballs played, the other way to Omega.
    func debugQualifyTwoKaiju() {
        defeatedBosses = [.tidebreaker, .voltjaw]
        evacuationPlayed = true
        mechaPlayed = true
        activeBoss = nil
        activeMultiball = nil
    }
    #endif
    func debugDefeatBosses(_ count: Int) {
        for boss in KaijuBoss.allCases.prefix(count) { defeatedBosses.insert(boss) }
    }

    func debugQualifyOmega() {
        defeatedBosses = Set(KaijuBoss.allCases)
        evacuationPlayed = true
        mechaPlayed = true
        activeBoss = nil
        activeMultiball = nil
    }
}
