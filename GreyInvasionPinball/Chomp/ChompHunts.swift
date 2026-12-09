// Pinball Lab Table 07 (CHOMP!), M6 v2: RIVAL SHARKS — the real table's Bounty Hunts, renamed (the plan: Mako-Moto,
// Thrash, Hank Hammerhead, Tiger; Kevin: The Contract, the Great White hunt, comes later).
// Pure rules: the scene feeds it switch names, reel turns, the boat and time; it returns Effects.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com) and Kineticist's tutorial (0.98):
// - spin the fishing reel or shoot the right ramp to light a hunt, then the right ramp starts it ("two shots up the
//   right ramp (or enough fishing reel spins) will light, then start"); the player picks the shark (flippers + action);
// - hunts run in the background of single-ball play, untimed, progress kept from ball to ball and paused in multiball;
// - tasks: Mako 80 spins, 3 ramps, 1 pop, 2 chum bucket; Thresher 6 ramps, 3 three-bank targets, 5 boat, 4 bucket;
//   Hammerhead 150 spins, 6 bank targets, 4 pops, 2 mini-lanes; Tiger 6 bank targets, 5 pops, 10 boat, 4 mini-lanes;
// - then shoot the fishing reel to start bounty hunt multiball (Mako 2-ball + 5 s save; the others 3-ball; Hammerhead
//   an add-a-ball at the chum bucket, Tiger two);
// - any green shot scores an award (raised by reel spins) and lights "Shark!"; the shark bash toy (our boat) weakens it:
//   100 % − 35 % a hit (Tiger 25 %), regaining 2 % steps after the first hit; a hit at 36 % or lower (Tiger 26 %) drops
//   it to 1 % and lights a final green shot — the reel (Mako: or the left loop); that, then the boat, captures it;
// - bounty = (10M + 1M × lit beachgoers + 2.5M × frenzy targets) + advance bounty shots, × sharks captured;
// - not captured in the multiball → revisit: half the shots, a lower bounty multiplier, no bonus reward; health below
//   30 % resets to 30 %;
// - rewards: Mako → upgraded reel (2x toward later hunts), longer flip-lock; Thresher → 2 tries per knot, 2x multiball
//   scoring while flip-locked; Hammerhead → fish finder choice, beach values held; Tiger → unlimited flip-lock; a
//   first-try capture also lights gear (Mako) or +1x machete (the others).
// M6 v3 — advance bounty (rulesheet): lit at the chum bucket by reel hits and at a mini-lane by shark tower targets;
// each lit shot lasts 10 s and raises the bounty by 2.5M (× sharks captured, with the rest of the bounty); here it runs
// while a hunt is on in single-ball play and resets when the shark is captured.
// M6 v4 — KEVIN: THE CONTRACT (the real Great White bounty, rulesheet): unlocks once all four sharks are captured
// (or all gear is sold to Quint — Beach Junk isn't built yet); once started, no other hunts that game; objectives 200
// spins, 12 three-bank targets, 12 boat, 12 chum bucket, each captured shark −50 spins / −4 of the others (all four
// caught: none, the multiball starts at the reel); 6 balls, 30 s save; three hits on the shark (our boat) light the
// harpoon lane for a bounty collect worth the total raised + 5M per ball in play, × sharks captured; completing the
// center captive ball's arrows adds balls below 6 (here: the Fish Phone bank, p); draining to one ball ends it.
// Not given (p): what raises the total (here each beach shot +2M); whether a collect ends it (here collects repeat).
// Not given (p): lighting by spins (30 turns), the multiball's ball save (15 s), the green award (1M + 100K a reel
// turn in the multiball), the regain rate (2 % a second), the revisit multiplier (one less). Not built yet: advance
// bounty, Feeding Frenzy targets, Thresher's / Hammerhead's rewards, Tiger's relight-after-five-shots.
import Foundation

@MainActor
final class ChompHunts {
    enum Shark: Int, CaseIterable {
        case mako, thrash, hank, tiger
        var title: String {
            switch self {
            case .mako: return "MAKO-MOTO"
            case .thrash: return "THRASH"
            case .hank: return "HANK HAMMERHEAD"
            case .tiger: return "TIGER"
            }
        }
        var gag: String {
            switch self {
            case .mako: return "Influencer shark, always filming himself"
            case .thrash: return "Heavy-metal shark with a tail-whip guitar"
            case .hank: return "HOA president handing out fines"
            case .tiger: return "Golfer who keeps yelling \"Fore!\""
            }
        }
        var balls: Int { self == .mako ? 2 : 3 }
        var hitDamage: Int { self == .tiger ? 25 : 35 }
        var finalAt: Int { self == .tiger ? 26 : 36 }
        var addBalls: Int { self == .hank ? 1 : self == .tiger ? 2 : 0 }
    }

    enum Task: String, CaseIterable {
        case spins, ramps, bank, pops, bucket, boat, miniLanes
        var label: String {
            switch self {
            case .spins: return "SPINS"
            case .ramps: return "RAMPS"
            case .bank: return "FISH PHONE"
            case .pops: return "BUMPER"
            case .bucket: return "BUCKET"
            case .boat: return "BOAT"
            case .miniLanes: return "MINI LANE"
            }
        }
    }

    static let tasks: [Shark: [Task: Int]] = [
        .mako: [.spins: 80, .ramps: 3, .pops: 1, .bucket: 2],
        .thrash: [.ramps: 6, .bank: 3, .boat: 5, .bucket: 4],
        .hank: [.spins: 150, .bank: 6, .pops: 4, .miniLanes: 2],
        .tiger: [.bank: 6, .pops: 5, .boat: 10, .miniLanes: 4],
    ]
    static let lightSpins = 30                                  // p
    static let saveSeconds: TimeInterval = 15                   // p (+5 s for Mako, rulesheet)
    static let greenBase = 1_000_000, greenPerTurn = 100_000    // p
    static let regainPerSecond = 2.0                            // p ("2 % increments over time")
    static let bountyBase = 10_000_000, bountyPerTourist = 1_000_000
    static let greenShots: [ChompShot] = [.leftLoop, .waveRamp, .centerRamp, .rightRamp]   // p (the reel is the final)
    static let advanceSeconds: TimeInterval = 10
    // M6 v4: Kevin: The Contract
    static let contractTitle = "KEVIN: THE CONTRACT"
    static let contractTasks: [Task: Int] = [.spins: 200, .bank: 12, .boat: 12, .bucket: 12]
    static let contractBalls = 6
    static let contractSave: TimeInterval = 30
    static let contractRaise = 2_000_000                        // p
    static let contractPerBall = 5_000_000
    static let advanceValue = 2_500_000

    enum Effect {
        case score(Int, String?)
        case note(String)
        case choose([Shark])
        case startMultiball(Int, save: TimeInterval)
        case addBall
        case captured(Shark, firstTry: Bool)
        case multiballOver
    }

    enum Stage { case idle, lit, hunting, reelIn, multiball }
    private(set) var stage: Stage = .idle
    private(set) var shark: Shark?
    private(set) var captured: Set<Shark> = []
    private(set) var capturedCount = 0
    private var need: [Task: Int] = [:]
    private var lightProgress = 0
    private var revisit: Set<Shark> = []
    private var health: [Shark: Double] = [:]
    // the multiball
    private var green: Set<ChompShot> = []
    private(set) var sharkLit = false
    private(set) var finalLit = false
    private(set) var hooked = false
    private var hitOnce = false
    private var mbTurns = 0
    private var addBallsLeft = 0
    // M6 v3: advance bounty
    private(set) var advanceTotal = 0
    private(set) var bucketAdvanceLeft: TimeInterval = 0
    private(set) var laneAdvanceLeft: TimeInterval = 0
    private var hunting: Bool { stage == .hunting || stage == .reelIn }
    // M6 v4: Kevin: The Contract
    private(set) var onContract = false
    private(set) var contractPlayed = false
    private(set) var contractHarpoonLit = false
    private var contractBoatHits = 0
    private var contractRaised = 0
    private var contractCollects = 0
    private var contractTotal = 0
    var contractMultiball: Bool { stage == .multiball && onContract }
    var contractAvailable: Bool { (remaining.isEmpty || gearSold) && !contractPlayed }   // M6 v5: or all Beach Junk sold
    /// M6 v5: Beach Junk — all six sold to Salty (qualifies the contract); Lawn Darts (asked when a hunt starts).
    var gearSold = false
    var takeDart: () -> Bool = { false }
    private var dartThisHunt = false
    private var huntsOpen: Bool { (!remaining.isEmpty && !contractPlayed) || contractAvailable }
    private var huntTitle: String { onContract ? Self.contractTitle : shark?.title ?? "" }

    var multiballActive: Bool { stage == .multiball }
    /// Rewards in force for the rest of the game.
    var reelUpgraded: Bool { captured.contains(.mako) }
    var longFlipLock: Bool { captured.contains(.mako) }
    var unlimitedFlipLock: Bool { captured.contains(.tiger) }      // M6 v15: relit after five major shots
    var twoKnotTries: Bool { captured.contains(.thrash) }
    var lockedDouble: Bool { captured.contains(.thrash) }
    var flipperPicksFish: Bool { captured.contains(.hank) }
    var holdsBeachValues: Bool { captured.contains(.hank) }

    func newGame() {
        stage = .idle; shark = nil; captured = []; capturedCount = 0; need = [:]; lightProgress = 0
        revisit = []; health = [:]; endMultiballState()
        advanceTotal = 0; bucketAdvanceLeft = 0; laneAdvanceLeft = 0
        onContract = false; contractPlayed = false; contractTotal = 0
        gearSold = false; dartThisHunt = false
    }

    private func endMultiballState() {
        green = []; sharkLit = false; finalLit = false; hooked = false; hitOnce = false; mbTurns = 0; addBallsLeft = 0
        contractHarpoonLit = false; contractBoatHits = 0; contractRaised = 0; contractCollects = 0
    }

    private var remaining: [Shark] { Shark.allCases.filter { !captured.contains($0) } }

    // MARK: single-ball play

    /// Reel turns (single-ball play): light a hunt, or count toward one.
    func reelTurns(_ n: Int) -> [Effect] {
        let k = n * (reelUpgraded ? 2 : 1)
        switch stage {
        case .idle:
            guard huntsOpen else { return [] }
            lightProgress += k
            if lightProgress >= Self.lightSpins { return lightHunt() }
        case .hunting:
            return count(.spins, k)
        default: break
        }
        return []
    }

    /// A switch in single-ball play.
    func event(_ name: String) -> [Effect] {
        let adv = advanceEvent(name)
        return adv + stageEvent(name)
    }

    /// M6 v3: advance bounty — a reel shot lights the chum bucket, a shark tower target the mini lane (10 s each).
    private func advanceEvent(_ name: String) -> [Effect] {
        guard hunting, !onContract else { return [] }          // v4: the contract pays its own way
        switch name {
        case "reel" where stage == .hunting:
            let fresh = bucketAdvanceLeft <= 0
            bucketAdvanceLeft = Self.advanceSeconds
            return fresh ? [.note("ADVANCE BOUNTY LIT · CHUM BUCKET")] : []
        case "sharkTower":
            let fresh = laneAdvanceLeft <= 0
            laneAdvanceLeft = Self.advanceSeconds
            return fresh ? [.note("ADVANCE BOUNTY LIT · MINI LANE")] : []
        case "chumBucket" where bucketAdvanceLeft > 0:
            bucketAdvanceLeft = 0
            return collectAdvance()
        case "miniLane" where laneAdvanceLeft > 0:
            laneAdvanceLeft = 0
            return collectAdvance()
        default:
            return []
        }
    }

    /// M6 v7: a flashing target hit in a Feeding Frenzy adds 2.5M to the bounty of the hunt in progress.
    func frenzyTargetHit() { if hunting, !onContract { advanceTotal += Self.advanceValue } }

    private func collectAdvance() -> [Effect] {
        advanceTotal += Self.advanceValue
        return [.score(0, "ADVANCE BOUNTY · +\(ChompCameos.millions(Self.advanceValue)) · TOTAL \(ChompCameos.millions(advanceTotal))")]
    }

    private func stageEvent(_ name: String) -> [Effect] {
        switch stage {
        case .idle:
            if name == "rightRamp", huntsOpen { return lightHunt() }
        case .lit:
            if name == "rightRamp" { return remaining.isEmpty ? startContractHunt() : [.choose(remaining)] }   // v5b: the card offers the contract too
        case .hunting:
            switch name {
            case "waveRamp", "centerRamp", "rightRamp": return count(.ramps, 1)
            case "fishPhone": return count(.bank, 1)
            case "bumper": return count(.pops, 1)
            case "chumBucket": return count(.bucket, 1)
            case "boat": return count(.boat, 1)
            case "miniLane": return count(.miniLanes, 1)
            default: break
            }
        case .reelIn:
            if name == "reel", onContract { return startContractMultiball() }
            if name == "reel", let s = shark { return startMultiball(s) }
        case .multiball: break
        }
        return []
    }

    /// M6 v12: Salty's Shack lights a hunt when none is lit or running.
    var canLight: Bool { stage == .idle && huntsOpen }
    func lightFromShack() -> [Effect] { canLight ? lightHunt() : [] }

    private func lightHunt() -> [Effect] {
        stage = .lit
        lightProgress = 0
        return [.score(0, contractAvailable ? "\(Self.contractTitle) LIT · RIGHT RAMP" : "RIVAL SHARK LIT · RIGHT RAMP")]
    }

    /// The player's pick (or the robot's).
    func choose(_ s: Shark) -> [Effect] {
        guard stage == .lit, !captured.contains(s) else { return [] }
        shark = s
        stage = .hunting
        dartThisHunt = dartThisHunt || takeDart()             // M6 v5: Lawn Darts
        var n = Self.tasks[s] ?? [:]
        if revisit.contains(s) { n = n.mapValues { max(1, ($0 + 1) / 2) } }
        need = n
        return [.score(0, "BOUNTY · \(s.title)" + (revisit.contains(s) ? " (AGAIN)" : "") + " · " + needText)]
    }

    private func count(_ t: Task, _ n: Int) -> [Effect] {
        guard let left = need[t], left > 0 else { return [] }
        need[t] = max(0, left - (dartThisHunt ? 2 * n : n))    // M6 v5: Lawn Darts — twice as fast
        if need.values.allSatisfy({ $0 == 0 }), shark != nil || onContract {
            stage = .reelIn
            return [.score(0, "\(huntTitle) FOUND · SHOOT THE REEL")]
        }
        if need[t] == 0 { return [.note("\(t.label) DONE · " + needText)] }
        return t == .spins ? [] : [.note("\(huntTitle) · " + needText)]
    }

    private var needText: String {
        Task.allCases.compactMap { t in
            guard let n = need[t], n > 0 else { return nil }
            return "\(t.label) \(n)"
        }.joined(separator: " · ")
    }

    // MARK: Kevin: The Contract (M6 v4)

    /// M6 v5b: the card's "Kevin: The Contract" (offered beside the rival sharks once the Beach Junk is sold).
    func chooseContract() -> [Effect] {
        guard stage == .lit, contractAvailable else { return [] }
        return startContractHunt()
    }

    private func startContractHunt() -> [Effect] {
        onContract = true
        contractPlayed = true
        shark = nil
        dartThisHunt = dartThisHunt || takeDart()             // M6 v5: Lawn Darts
        let c = capturedCount
        var n: [Task: Int] = [:]
        for (t, v) in Self.contractTasks {
            let left = t == .spins ? v - 50 * c : v - 4 * c
            if left > 0 { n[t] = left }
        }
        need = n
        if n.isEmpty {
            stage = .reelIn
            return [.score(0, "\(Self.contractTitle) · SHOOT THE REEL")]
        }
        stage = .hunting
        return [.score(0, "\(Self.contractTitle) · " + needText)]
    }

    private func startContractMultiball() -> [Effect] {
        stage = .multiball
        bucketAdvanceLeft = 0; laneAdvanceLeft = 0
        endMultiballState()
        return [.startMultiball(Self.contractBalls, save: Self.contractSave),
                .score(0, "\(Self.contractTitle) · \(Self.contractBalls)-BALL")]
    }

    private func contractEvent(_ name: String, ballsInPlay: Int) -> [Effect] {
        guard let shot = ChompShot(rawValue: name) else { return [] }
        if contractHarpoonLit, shot == .harpoonGate {
            let pay = (contractRaised + Self.contractPerBall * ballsInPlay) * (max(1, capturedCount) + (dartThisHunt ? 1 : 0))
            contractHarpoonLit = false
            contractBoatHits = 0
            contractCollects += 1
            contractTotal += pay
            return [.score(pay, "CONTRACT COLLECT · \(ChompCameos.millions(pay))")]
        }
        if ChompShot.beach.contains(shot) {
            contractRaised += Self.contractRaise
            return [.score(Self.contractRaise, "CONTRACT RAISED · \(ChompCameos.millions(contractRaised))")]
        }
        if shot == .boat, !contractHarpoonLit {
            contractBoatHits += 1
            if contractBoatHits >= 3 {
                contractHarpoonLit = true
                return [.score(0, "KEVIN 3/3 · HARPOON LANE LIT")]
            }
            return [.score(0, "KEVIN \(contractBoatHits)/3")]
        }
        return []
    }

    /// The Fish Phone bank completed: a ball back in, below six (stands in for the center captive ball's arrows).
    func contractBankComplete() -> [Effect] {
        contractMultiball ? [.addBall, .note("ADD-A-BALL")] : []
    }

    // MARK: the bounty multiball

    private func startMultiball(_ s: Shark) -> [Effect] {
        stage = .multiball
        bucketAdvanceLeft = 0; laneAdvanceLeft = 0
        endMultiballState()
        green = Set(Self.greenShots)
        addBallsLeft = s.addBalls
        if health[s] == nil { health[s] = 100 }
        hitOnce = (health[s] ?? 100) < 100
        let save = Self.saveSeconds + (s == .mako ? 5 : 0)
        return [.startMultiball(s.balls, save: save), .score(0, "REEL IN \(s.title)! · \(s.balls)-BALL")]
    }

    func multiballReelTurns(_ n: Int) { if stage == .multiball { mbTurns += n } }

    var greenValue: Int { Self.greenBase + Self.greenPerTurn * mbTurns }

    /// A switch during the bounty multiball.
    func multiballEvent(_ name: String, litTourists: Int, ballsInPlay: Int = 1) -> [Effect] {
        guard stage == .multiball else { return [] }
        if onContract { return contractEvent(name, ballsInPlay: ballsInPlay) }      // M6 v4
        guard let s = shark else { return [] }
        if name == "chumBucket", addBallsLeft > 0 {
            addBallsLeft -= 1
            return [.addBall, .note("ADD-A-BALL")]
        }
        guard let shot = ChompShot(rawValue: name) else { return [] }
        if hooked {
            return shot == .boat ? capture(s, litTourists: litTourists) : []
        }
        if finalLit {
            if shot == .reel || (s == .mako && shot == .leftLoop) {
                finalLit = false
                hooked = true
                return [.score(greenValue, "\(s.title) HOOKED · HIT THE BOAT")]
            }
            return []
        }
        if green.contains(shot) {
            let pay = greenValue
            green.remove(shot)
            if green.isEmpty { green = Set(Self.greenShots) }
            sharkLit = true
            return [.score(pay, "BOUNTY AWARD · \(ChompCameos.millions(pay)) · SHARK! LIT")]
        }
        if shot == .boat, sharkLit {
            sharkLit = false
            let h = health[s] ?? 100
            hitOnce = true
            if h <= Double(s.finalAt) {
                health[s] = 1
                finalLit = true
                return [.score(greenValue, "\(s.title) 1% · FINAL SHOT: THE REEL" + (s == .mako ? " OR LOOP" : ""))]
            }
            health[s] = max(1, h - Double(s.hitDamage))
            return [.score(greenValue, "\(s.title) \(Int(health[s] ?? 0))%")]
        }
        return []
    }

    private func capture(_ s: Shark, litTourists: Int) -> [Effect] {
        let first = !revisit.contains(s)
        let mult = (first ? capturedCount + 1 : max(1, capturedCount)) + (dartThisHunt ? 1 : 0)   // M6 v5: darts +1x
        dartThisHunt = false
        let bounty = (Self.bountyBase + Self.bountyPerTourist * litTourists + advanceTotal) * mult   // M6 v3: + advance bounty
        captured.insert(s)
        capturedCount += 1
        advanceTotal = 0
        stage = .idle                                       // the next hunt lights again (reel / right ramp)
        shark = nil
        need = [:]
        endMultiballState()
        // v2b: the celebration starts first, so the bounty's banner is the one left showing
        return [.captured(s, firstTry: first), .score(bounty, "\(s.title) CAPTURED · BOUNTY \(ChompCameos.millions(bounty))")]
    }

    func tick(dt: TimeInterval) {
        if bucketAdvanceLeft > 0 { bucketAdvanceLeft = max(0, bucketAdvanceLeft - dt) }   // M6 v3
        if laneAdvanceLeft > 0 { laneAdvanceLeft = max(0, laneAdvanceLeft - dt) }
        guard stage == .multiball, let s = shark, hitOnce, !finalLit, !hooked, let h = health[s], h < 100 else { return }
        health[s] = min(100, h + Self.regainPerSecond * dt)
    }

    /// The multiball drained down to one ball without a capture: the hunt can be revisited (half the shots).
    func multiballEnded() -> [Effect] {
        if stage == .multiball, onContract {                    // M6 v4: the contract is played once a game
            let collected = contractCollects > 0
            dartThisHunt = false
            endMultiballState()
            stage = .idle
            onContract = false
            return [.multiballOver, .score(0, collected ? "\(Self.contractTitle) · TOTAL \(ChompCameos.millions(contractTotal))"
                                                       : "KEVIN EVADES CAPTURE")]
        }
        guard stage == .multiball, let s = shark else { return [] }
        revisit.insert(s)
        health[s] = max(30, health[s] ?? 100)
        endMultiballState()
        stage = .lit                                        // the right ramp picks it (or another) again
        shark = nil
        return [.multiballOver, .score(0, "\(s.title) GOT AWAY · RIGHT RAMP TO HUNT AGAIN")]
    }

    // MARK: lamps and status

    enum Lamp { case off, start, green, shark, final }
    func lamp(_ shot: ChompShot) -> Lamp {
        switch stage {
        case .lit: return shot == .rightRamp ? .start : .off
        case .reelIn: return shot == .reel ? .start : .off
        case .multiball:
            if onContract {                                     // M6 v4: beach shots raise it, the boat, then the harpoon
                if contractHarpoonLit, shot == .harpoonGate { return .final }
                if shot == .boat, !contractHarpoonLit { return .shark }
                return ChompShot.beach.contains(shot) ? .green : .off
            }
            if hooked { return shot == .boat ? .final : .off }
            if finalLit { return shot == .reel || (shark == .mako && shot == .leftLoop) ? .final : .off }
            if shot == .boat, sharkLit { return .shark }
            return green.contains(shot) ? .green : .off
        default: return .off
        }
    }

    func statusText() -> String? {
        switch stage {
        case .idle: return nil
        case .lit: return contractAvailable ? "\(Self.contractTitle) LIT · RIGHT RAMP" : "RIVAL SHARK LIT · RIGHT RAMP"
        case .hunting: return (onContract ? "" : "BOUNTY · ") + "\(huntTitle) · " + needText + advanceText
        case .reelIn: return "\(huntTitle) " + (onContract ? "· " : "FOUND · ") + "SHOOT THE REEL" + advanceText
        case .multiball:
            if onContract {
                let next = contractHarpoonLit ? "HARPOON LANE" : "KEVIN \(contractBoatHits)/3 AT THE BOAT"
                return "\(Self.contractTitle) · RAISED \(ChompCameos.millions(contractRaised)) · " + next
            }
            guard let s = shark else { return nil }
            let h = Int((health[s] ?? 100).rounded())
            let next = hooked ? "HIT THE BOAT" : finalLit ? "FINAL SHOT" : sharkLit ? "SHARK! AT THE BOAT" : "GREEN SHOTS"
            return "REEL IN \(s.title) · \(h)% · \(next)"
        }
    }

    /// M6 v3: the lit advance-bounty shots and the total so far, for the HUD line.
    private var advanceText: String {
        var parts: [String] = []
        if bucketAdvanceLeft > 0 { parts.append("BUCKET \(Int(bucketAdvanceLeft.rounded(.up)))s") }
        if laneAdvanceLeft > 0 { parts.append("MINI LANE \(Int(laneAdvanceLeft.rounded(.up)))s") }
        if !parts.isEmpty { return " · ADVANCE: " + parts.joined(separator: " ") }
        return advanceTotal > 0 ? " · +\(ChompCameos.millions(advanceTotal))" : ""
    }

    #if DEBUG
    /// The Rules Lab / debug: finish the current hunt's spin count (the reel is slow to test).
    func debugFinishSpins() -> [Effect] { stage == .hunting ? count(.spins, 1000) : [] }
    /// M6 v4: all four rival sharks captured (the contract can light).
    func debugCapture(_ s: Shark) { if !captured.contains(s) { captured.insert(s); capturedCount += 1 } }
    func debugCaptureAll() { captured = Set(Shark.allCases); capturedCount = 4; stage = .idle; shark = nil; need = [:] }
    #endif
}
