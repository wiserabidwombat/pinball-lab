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
// Multiballs, modes, the wizard (Omega Protocol), Protocol 2, bonus and tilt rules come next (they are in the rulesheet).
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

    static let ballSaveSeconds: TimeInterval = 14
    static let surgeSpins = 20
    static let stompEvery: TimeInterval = 18

    private let game: KcGameState
    private unowned let upper: KcUpperTable
    var onBanner: (String) -> Void = { _ in }
    var onFlash: (KcFlashers.Flasher, SKColor, CGFloat) -> Void = { _, _, _ in }
    var onSound: (MonSound) -> Void = { _ in }
    var onShake: (CGFloat) -> Void = { _ in }
    /// Every event, for the Rules Lab ("event:<name>").
    var onEventLog: (String) -> Void = { _ in }

    // the fight
    private(set) var boss: Boss?               // the Kaiju being fought
    private(set) var bossHP = 0
    private(set) var defeated = 0              // Kaiju beaten so far (the next is Boss(rawValue: defeated))
    private(set) var surge = 0                 // Voltjaw: spins toward the Power Surge
    private(set) var stompAt: TimeInterval = 0 // Apex Rex: the next stomp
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
        #if DEBUG
        labSpins = 0
        labSpinPoints = 0
        #endif
    }

    // MARK: - What the table shows

    var exposed: Bool { boss != nil && upper.towersDown > 0 }
    var surgeReady: Bool { boss == .voltjaw && surge >= Self.surgeSpins }
    var ballSaveOn: Bool {
        guard let t = launchedAt, !saveUsed else { return false }
        return now - t < Self.ballSaveSeconds
    }

    var mood: KcFlashers.Mood {
        if upper.railgunLoaded { return .blackout }
        return exposed ? .alert : .normal
    }

    var statusLine: String {
        let save = ballSaveOn ? " · BALL SAVE" : ""
        if omegaLit { return "ALL KAIJU DOWN · OMEGA PROTOCOL LIT" + save }
        guard let boss else {
            let next = Boss(rawValue: defeated)!
            return "TOPPLE A TOWER TO DRAW OUT \(next.name)" + save
        }
        let pips = String(repeating: "●", count: bossHP) + String(repeating: "○", count: boss.hp - bossHP)
        var goal = exposed ? "HIT THE JAW" : "TOPPLE A TOWER"
        if boss == .voltjaw { goal += surgeReady ? " · SURGE READY" : " · SPIN FOR SURGE \(surge)/\(Self.surgeSpins)" }
        if boss == .apexRex, upper.footUp { goal = "MECHA BANK: KNOCK THE FOOT DOWN" }
        return "\(boss.name) \(pips) · \(goal)" + save
    }

    // MARK: - Ball save

    /// The ball left the plunger lane: the save's clock starts (once per ball).
    func ballLaunched(at t: TimeInterval) {
        if launchedAt == nil { launchedAt = t }
    }

    /// A new ball on the plunger: a fresh save.
    func newBall() {
        launchedAt = nil
        saveUsed = false
        upper.railgunAtJaw = boss != nil
    }

    /// The last ball drained: true if the ball save takes it (the ball comes back on the plunger and costs nothing).
    func saveDrain(at t: TimeInterval) -> Bool {
        guard let l = launchedAt, !saveUsed, t - l < Self.ballSaveSeconds else { return false }
        saveUsed = true
        launchedAt = nil
        onBanner("BALL SAVED")
        onEventLog("BALL SAVED")
        return true
    }

    #if DEBUG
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
        case .sling: game.add(KcScore.sling)
        case .bumper: game.add(KcScore.bumper)
        case .lane: game.add(KcScore.lane)
        case .lanesComplete:
            game.add(KcScore.lanesComplete)
            say("D-E-F COMPLETE")
        case .orbit(let left):
            game.add(KcScore.orbit)
            say(left ? "HARBOR ORBIT" : "AIRSTRIKE ORBIT")
        case .skyline: game.add(KcScore.skyline)
        case .spinner(let spins):
            #if DEBUG
            labSpins += spins
            labSpinPoints += (boss == .voltjaw ? KcScore.surgeSpin : KcScore.spin) * spins
            #endif
            if boss == .voltjaw {
                game.add(KcScore.surgeSpin * spins)
                let was = surge
                surge = min(Self.surgeSpins, surge + spins)
                if was < Self.surgeSpins, surge >= Self.surgeSpins {
                    say("POWER SURGE READY · HIT VOLTJAW")
                    onFlash(.railgun, Boss.voltjaw.color, 0.8)
                    onFlash(.rightRamp, Boss.voltjaw.color, 0.8)
                    onSound(.lanesComplete)
                }
            } else {
                game.add(KcScore.spin * spins)
            }
        case .scoop:
            game.add(KcScore.scoop)
            say("EVAC LOCK")
        case .grid: game.add(KcScore.target)
        case .gridComplete:
            game.add(KcScore.bankComplete)
            say("POWER GRID · HEX SHIELD UP")
        case .mecha: game.add(KcScore.target)
        case .mechaComplete:
            game.add(KcScore.bankComplete)
            if boss == .apexRex, upper.footUp {
                upper.setFoot(false)
                game.add(KcScore.footDown)
                say("FOOT KNOCKED DOWN!")
                onFlash(.rightRamp, Boss.apexRex.color, 1)
                stompAt = now + Self.stompEvery
            } else {
                say("MECHA BANK")
            }
        case .hexSave:
            say("ZAP! HEX SHIELD SAVE")
        case .ramp(let left, let toRailgun):
            game.add(KcScore.ramp)
            onFlash(left ? .leftRamp : .rightRamp, left ? KcInserts.Hue.subway : KcInserts.Hue.mecha, 1)
            if left {
                say(toRailgun ? "SUBWAY RAMP → RAILGUN" : "SUBWAY RAMP \(upper.subwayRampsTowardRailgun)/3")
            } else {
                say("MECHA RAMP")
            }
        case .railgunLoaded:
            say(boss != nil ? "RAILGUN LOCKED ON \(boss!.name)" : "RAILGUN CHARGING")
        case .railgunFired:
            game.add(KcScore.railgunFire)
            onFlash(.railgun, KcInserts.Hue.railgun, 1)
            onFlash(.skyline, KcInserts.Hue.railgun, 0.6)
        case .towerHit:
            game.add(KcScore.towerHit)
        case .towerFall(let i, _):
            game.add(KcScore.towerFall)
            onFlash(.skyline, SKColor(red: 1, green: 0.55, blue: 0.18, alpha: 1), 1)
            let name = ["L", "C", "R"][i]
            if boss == nil, !omegaLit {
                let b = Boss(rawValue: defeated)!
                boss = b
                bossHP = b.hp
                surge = 0
                stompAt = now + 6
                upper.railgunAtJaw = true
                say("\(b.name) SURFACES!")
                onFlash(.leftRamp, b.color, 1)
                onFlash(.rightRamp, b.color, 1)
                onShake(6)
            } else {
                say("TOWER \(name) DOWN · CHANNEL OPEN")
            }
        case .jaw(let railgun):
            jawHit(railgun: railgun)
        }
    }

    private func say(_ text: String) { onBanner(text) }

    private func jawHit(railgun: Bool) {
        guard let b = boss else {
            game.add(KcScore.core)
            say(omegaLit ? "KAIJU CORE · OMEGA PROTOCOL COMES NEXT" : "KAIJU CORE")
            return
        }
        // the shield: only through a fallen tower's channel, or the railgun
        guard railgun || upper.towersDown > 0 else {
            say("SHIELDED")
            return
        }
        var damage = railgun ? 2 : 1
        var how = railgun ? "RAILGUN CRIT" : "\(b.name) HIT"
        if surgeReady {
            damage += 1
            surge = 0
            how = "SURGE " + how
        }
        damage = min(damage, bossHP)
        bossHP -= damage
        game.add(KcScore.bossHitPerHP * damage)
        onFlash(.skyline, b.color, 1)
        onFlash(.leftRamp, KcInserts.Hue.jaw, 0.8)
        onFlash(.rightRamp, KcInserts.Hue.jaw, 0.8)
        if bossHP <= 0 {
            defeated += 1
            boss = nil
            game.add(b.award)
            upper.setFoot(false)
            upper.raiseTowers()
            upper.railgunAtJaw = false
            say("\(b.name) DEFEATED! +\(b.award.formatted())")
            onEventLog("BOSS DEFEATED \(b.name)")
            for f in KcFlashers.Flasher.allCases { onFlash(f, b.color, 1) }
            onShake(9)
            if omegaLit {
                upper.railgunAtJaw = true
                say("ALL KAIJU DEFEATED · OMEGA PROTOCOL LIT")
            }
        } else {
            say("\(how) · \(bossHP) TO GO")
            if b == .tidebreaker { upper.raiseTowers() }     // the tide: the rubble rises again after every hit
        }
    }

    // MARK: - Each frame

    func update(now t: TimeInterval, balls: [KcBall]) {
        now = t
        if boss == .apexRex, !upper.footUp, !upper.footPending, t >= stompAt {
            upper.setFoot(true)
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
        ins.setShot(0, .lit, H.orbit)
        ins.setShot(1, upper.scoopHolding ? .flash(6) : .lit, H.evac)
        if upper.railgunLoaded {
            ins.setShot(2, .flash(6), H.railgun)
        } else if upper.subwayRampsTowardRailgun == 2 {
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
        ins.setShot(4, .lit, H.mecha)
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
}
