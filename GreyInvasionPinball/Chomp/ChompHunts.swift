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

    var multiballActive: Bool { stage == .multiball }
    /// Rewards in force for the rest of the game.
    var reelUpgraded: Bool { captured.contains(.mako) }
    var longFlipLock: Bool { captured.contains(.mako) }
    var unlimitedFlipLock: Bool { captured.contains(.tiger) }

    func newGame() {
        stage = .idle; shark = nil; captured = []; capturedCount = 0; need = [:]; lightProgress = 0
        revisit = []; health = [:]; endMultiballState()
    }

    private func endMultiballState() { green = []; sharkLit = false; finalLit = false; hooked = false; hitOnce = false; mbTurns = 0; addBallsLeft = 0 }

    private var remaining: [Shark] { Shark.allCases.filter { !captured.contains($0) } }

    // MARK: single-ball play

    /// Reel turns (single-ball play): light a hunt, or count toward one.
    func reelTurns(_ n: Int) -> [Effect] {
        let k = n * (reelUpgraded ? 2 : 1)
        switch stage {
        case .idle:
            guard !remaining.isEmpty else { return [] }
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
        switch stage {
        case .idle:
            if name == "rightRamp", !remaining.isEmpty { return lightHunt() }
        case .lit:
            if name == "rightRamp" { return [.choose(remaining)] }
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
            if name == "reel", let s = shark { return startMultiball(s) }
        case .multiball: break
        }
        return []
    }

    private func lightHunt() -> [Effect] {
        stage = .lit
        lightProgress = 0
        return [.score(0, "RIVAL SHARK LIT · RIGHT RAMP")]
    }

    /// The player's pick (or the robot's).
    func choose(_ s: Shark) -> [Effect] {
        guard stage == .lit, !captured.contains(s) else { return [] }
        shark = s
        stage = .hunting
        var n = Self.tasks[s] ?? [:]
        if revisit.contains(s) { n = n.mapValues { max(1, ($0 + 1) / 2) } }
        need = n
        return [.score(0, "BOUNTY · \(s.title)" + (revisit.contains(s) ? " (AGAIN)" : "") + " · " + needText)]
    }

    private func count(_ t: Task, _ n: Int) -> [Effect] {
        guard let left = need[t], left > 0 else { return [] }
        need[t] = max(0, left - n)
        if need.values.allSatisfy({ $0 == 0 }), let s = shark {
            stage = .reelIn
            return [.score(0, "\(s.title) FOUND · SHOOT THE REEL")]
        }
        if need[t] == 0 { return [.note("\(t.label) DONE · " + needText)] }
        return t == .spins ? [] : [.note("\(shark?.title ?? "") · " + needText)]
    }

    private var needText: String {
        Task.allCases.compactMap { t in
            guard let n = need[t], n > 0 else { return nil }
            return "\(t.label) \(n)"
        }.joined(separator: " · ")
    }

    // MARK: the bounty multiball

    private func startMultiball(_ s: Shark) -> [Effect] {
        stage = .multiball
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
    func multiballEvent(_ name: String, litTourists: Int) -> [Effect] {
        guard stage == .multiball, let s = shark else { return [] }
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
        let mult = first ? capturedCount + 1 : max(1, capturedCount)
        let bounty = (Self.bountyBase + Self.bountyPerTourist * litTourists) * mult
        captured.insert(s)
        capturedCount += 1
        stage = .idle                                       // the next hunt lights again (reel / right ramp)
        shark = nil
        need = [:]
        endMultiballState()
        // v2b: the celebration starts first, so the bounty's banner is the one left showing
        return [.captured(s, firstTry: first), .score(bounty, "\(s.title) CAPTURED · BOUNTY \(ChompCameos.millions(bounty))")]
    }

    func tick(dt: TimeInterval) {
        guard stage == .multiball, let s = shark, hitOnce, !finalLit, !hooked, let h = health[s], h < 100 else { return }
        health[s] = min(100, h + Self.regainPerSecond * dt)
    }

    /// The multiball drained down to one ball without a capture: the hunt can be revisited (half the shots).
    func multiballEnded() -> [Effect] {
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
        case .lit: return "RIVAL SHARK LIT · RIGHT RAMP"
        case .hunting: return "BOUNTY · \(shark?.title ?? "") · " + needText
        case .reelIn: return "\(shark?.title ?? "") FOUND · SHOOT THE REEL"
        case .multiball:
            guard let s = shark else { return nil }
            let h = Int((health[s] ?? 100).rounded())
            let next = hooked ? "HIT THE BOAT" : finalLit ? "FINAL SHOT" : sharkLit ? "SHARK! AT THE BOAT" : "GREEN SHOTS"
            return "REEL IN \(s.title) · \(h)% · \(next)"
        }
    }

    #if DEBUG
    /// The Rules Lab / debug: finish the current hunt's spin count (the reel is slow to test).
    func debugFinishSpins() -> [Effect] { stage == .hunting ? count(.spins, 1000) : [] }
    #endif
}
