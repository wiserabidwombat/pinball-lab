// Pinball Lab Table 07 (CHOMP!), M5 v13: SAY CHEESE, KEVIN! — the real table's final wizard mode, renamed (the plan:
// three phases, Salty's Bad Day, Clash on the Crow's Nest, the Photo Op, then the 6-ball Super Celebration — next round).
// Pure rules: the scene feeds it shots, the Fish Phone bank, the shark tower targets, time and a lost ball.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): lit at the center ramp once the third Jaws (our
// Kevin) Multiball has been played, only when no other mode runs; each phase's timer starts at 60 s, and the hurry-up
// that ends a phase adds 40 s to phase 2 / 30 s to phase 3; phase 1: center ramp, shark, right ramp, shark, wave ramp,
// shark, then the right ramp for the hurry-up; phase 2: complete the 3-bank to light the center ramp, which brings up
// the shark; bash the shark three times to light the left loop, center ramp and right ramp for the hurry-up; phase 3:
// alternate the fin and a lit shark tower target (never the same one twice running); after four fin hits, the shark
// once more; each hurry-up = 1M × the seconds left; failing a phase (time or drain) relights it once the chum line is
// completed again. Not given (placeholders, p): the shark is our boat; 2M for each phase 1 step and phase 2 bash;
// 10 s ball save at the start. The real "keep chumming" choice at the start isn't built.
import Foundation

@MainActor
final class ChompWizard {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case started(saveSeconds: TimeInterval)
        case completed
    }

    static let title = "SAY CHEESE, KEVIN!"
    static let phaseNames = ["SALTY'S BAD DAY", "CLASH ON THE CROW'S NEST", "THE PHOTO OP"]
    static let phaseSeconds: TimeInterval = 60
    static let hurryAddsTime: [TimeInterval] = [40, 30]     // added to phase 2 / phase 3
    static let stepValue = 2_000_000                         // p
    static let hurryPerSecond = 1_000_000
    static let saveSeconds: TimeInterval = 10               // p
    static let phase1: [ChompShot] = [.centerRamp, .boat, .rightRamp, .boat, .waveRamp, .boat]
    static let phase2Hurry: Set<ChompShot> = [.leftLoop, .centerRamp, .rightRamp]
    static let finHitsNeeded = 4
    static let bashesNeeded = 3

    private(set) var lit = false                 // qualified: center ramp starts it
    private(set) var failed = false              // waits for the chum line to relight it
    private(set) var active = false
    private(set) var phase = 0                   // 0…2
    private var step = 0
    private var hurry = false                    // the phase's hurry-up shot(s) lit
    private var timeLeft: TimeInterval = 0
    private var bankDone = false
    private var sharkUp = false
    private var bashes = 0
    private var wantFin = true
    private(set) var towerLit: Int?
    private var lastTower: Int?
    private var finHits = 0
    private var finalShark = false
    private(set) var completedCount = 0
    private(set) var total = 0

    func newGame() {
        lit = false; failed = false; active = false; phase = 0; total = 0; completedCount = 0; towerLit = nil
    }

    /// The third Kevin Multiball has been played.
    func qualify() -> [Effect] {
        guard !lit, !active else { return [] }
        lit = true; failed = false
        return [.score(0, "\(Self.title) LIT · CENTER RAMP")]
    }

    /// The chum line completed again after a failed attempt.
    func relight() -> [Effect] {
        guard failed, !active else { return [] }
        failed = false; lit = true
        return [.score(0, "\(Self.title) RELIT · CENTER RAMP")]
    }

    /// M5 v16: the player chose "keep chumming" at the lit center ramp (the real table's option): it goes out and
    /// relights the next time the chum line is completed.
    func keepChumming() -> [Effect] {
        guard lit, !active else { return [] }
        lit = false; failed = true
        return [.score(0, "KEEP CHUMMING · THE STINK LINE RELIGHTS IT")]
    }

    /// The fin is wanted up in phase 3 when it's the fin's turn; nil otherwise.
    /// v13b: held down on the tower target's turn.
    var finWanted: Bool? {
        guard active, phase == 2, !hurry else { return nil }
        return wantFin && finHits < Self.finHitsNeeded
    }

    /// `canStart`: no other mode running (the scene decides).
    func shot(_ s: ChompShot, canStart: Bool) -> [Effect] {
        if !active {
            guard lit, canStart, s == .centerRamp else { return [] }
            return start()
        }
        if hurry { return collectHurry(s) }
        switch phase {
        case 0:
            guard step < Self.phase1.count, s == Self.phase1[step] else { return [] }
            step += 1
            total += Self.stepValue
            if step == Self.phase1.count {
                hurry = true
                return [.score(Self.stepValue, "HURRY-UP · RIGHT RAMP")]
            }
            return [.score(Self.stepValue, "\(Self.phaseNames[0]) \(step)/\(Self.phase1.count)")]
        case 1:
            if bankDone, !sharkUp, s == .centerRamp {
                sharkUp = true
                return [.score(0, "KEVIN'S UP · BASH HIM AT THE BOAT")]
            }
            guard sharkUp, s == .boat else { return [] }
            bashes += 1
            total += Self.stepValue
            if bashes >= Self.bashesNeeded {
                hurry = true
                return [.score(Self.stepValue, "HURRY-UP · LOOP, CENTER OR RIGHT RAMP")]
            }
            return [.score(Self.stepValue, "BASH \(bashes)/\(Self.bashesNeeded)")]
        default:
            if s == .fin, wantFin, finHits < Self.finHitsNeeded {
                finHits += 1
                if finHits >= Self.finHitsNeeded {
                    finalShark = true
                    towerLit = nil
                    return [.score(Self.stepValue, "SAY CHEESE! · FINISH HIM AT THE BOAT")]
                }
                wantFin = false
                lightTower()
                return [.score(Self.stepValue, "SNAP \(finHits)/\(Self.finHitsNeeded) · LIT TOWER TARGET")]
            }
            if finalShark, s == .boat {
                let pay = Self.hurryPerSecond * max(1, Int(timeLeft.rounded(.up)))
                total += pay
                active = false; lit = false; failed = false
                completedCount += 1
                return [.score(pay, "KEVIN SAID CHEESE! · \(ChompCameos.millions(pay))"), .completed]
            }
            return []
        }
    }

    private func start() -> [Effect] {
        active = true; lit = false
        total = 0
        beginPhase(0, extra: 0)
        return [.started(saveSeconds: Self.saveSeconds), .score(0, "\(Self.title) · \(Self.phaseNames[0])")]
    }

    private func beginPhase(_ p: Int, extra: TimeInterval) {
        phase = p; step = 0; hurry = false
        timeLeft = Self.phaseSeconds + extra
        bankDone = false; sharkUp = false; bashes = 0
        wantFin = true; towerLit = nil; finHits = 0; finalShark = false
    }

    private func collectHurry(_ s: ChompShot) -> [Effect] {
        let wanted: Bool = phase == 0 ? s == .rightRamp : Self.phase2Hurry.contains(s)
        guard wanted else { return [] }
        let pay = Self.hurryPerSecond * max(1, Int(timeLeft.rounded(.up)))
        total += pay
        let next = phase + 1
        beginPhase(next, extra: Self.hurryAddsTime[phase])
        return [.score(pay, "HURRY-UP \(ChompCameos.millions(pay)) · \(Self.phaseNames[next])")]
    }

    private func lightTower() {
        let choices: [Int] = [0, 1, 2].filter { $0 != lastTower }
        towerLit = choices.randomElement()
    }

    /// Phase 2: the Fish Phone 3-bank completed lights the center ramp.
    func bankComplete() -> [Effect] {
        guard active, phase == 1, !bankDone, !hurry else { return [] }
        bankDone = true
        return [.note("CENTER RAMP LIT · BRING UP KEVIN")]
    }

    /// Phase 3: a shark tower target hit; only the lit one counts, and it hands the turn back to the fin.
    func towerHit(_ i: Int) -> [Effect] {
        guard active, phase == 2, !wantFin, let t = towerLit, t == i else { return [] }
        lastTower = i
        towerLit = nil
        wantFin = true
        total += Self.stepValue
        return [.score(Self.stepValue, "TOWER · HIT THE FIN")]
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard active else { return [] }
        timeLeft -= dt
        guard timeLeft <= 0 else { return [] }
        return fail("KEVIN GOT AWAY · COMPLETE THE STINK LINE")
    }

    func ballLost() -> [Effect] {
        guard active else { return [] }
        return fail("\(Self.title) LOST · COMPLETE THE STINK LINE")
    }

    private func fail(_ text: String) -> [Effect] {
        active = false; failed = true; lit = false; towerLit = nil
        return [.score(0, text)]
    }

    /// Lamps: lit = center ramp orange / blue; the next shot gold; hurry-ups blue fast.
    func lamp(_ s: ChompShot) -> ChompCameos.Lamp {
        if !active { return lit && s == .centerRamp ? .final : .off }
        if hurry { return (phase == 0 ? s == .rightRamp : Self.phase2Hurry.contains(s)) ? .blueFast : .off }
        switch phase {
        case 0: return step < Self.phase1.count && s == Self.phase1[step] ? .jackpot : .off
        case 1:
            if bankDone, !sharkUp { return s == .centerRamp ? .jackpot : .off }
            if sharkUp { return s == .boat ? .jackpot : .off }
            return s == .fishPhone ? .white : .off
        default:
            if finalShark { return s == .boat ? .jackpot : .off }
            if wantFin { return s == .fin ? .jackpot : .off }
            return .off
        }
    }

    func statusText() -> String? {
        if !active { return lit ? "\(Self.title) LIT · CENTER RAMP" : nil }
        let t = " · \(max(0, Int(timeLeft.rounded(.up))))s"
        if hurry { return "HURRY-UP \(ChompCameos.millions(Self.hurryPerSecond * max(1, Int(timeLeft.rounded(.up)))))" + t }
        switch phase {
        case 0: return "\(Self.phaseNames[0]) \(step)/\(Self.phase1.count)" + t
        case 1:
            let goal = sharkUp ? "BASH \(bashes)/\(Self.bashesNeeded)" : bankDone ? "CENTER RAMP" : "FISH PHONE BANK"
            return "\(Self.phaseNames[1]) · \(goal)" + t
        default:
            let goal = finalShark ? "THE BOAT" : wantFin ? "THE FIN \(finHits)/\(Self.finHitsNeeded)" : "LIT TOWER TARGET"
            return "\(Self.phaseNames[2]) · \(goal)" + t
        }
    }
}
