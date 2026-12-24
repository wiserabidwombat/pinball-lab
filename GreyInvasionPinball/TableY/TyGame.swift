// Table Y: the rules and the score. No SpriteKit in here: the scene reports what every ball did, and when (yours, and
// the balls you played before), and draws what the rules say through TyStage.
//
// The night: one thief, one museum, one stolen watch that can take back a minute. You play a minute; the watch rewinds;
// the ball you just played does it all again beside you. A night is a list of jobs that no single minute is long enough
// for, and some that one thief can't do at all. Finish the list inside one minute and the vault opens.
import Foundation
import Observation

/// The seven rooms, left to right.
enum TyShot: Int, CaseIterable {
    case loopL, rampL, alleyL, vault, alleyR, rampR, loopR

    var room: String {
        switch self {
        case .loopL: return "Sundial"
        case .rampL: return "Pendulum"
        case .alleyL: return "Cuckoo"
        case .vault: return "Vault"
        case .alleyR: return "Hourglass"
        case .rampR: return "Metronome"
        case .loopR: return "Water Clock"
        }
    }
    var place: String {
        switch self {
        case .loopL: return "left loop"
        case .rampL: return "left ramp"
        case .alleyL: return "left alley"
        case .vault: return "middle door"
        case .alleyR: return "right alley"
        case .rampR: return "right ramp"
        case .loopR: return "right loop"
        }
    }
}

/// What a job asks for, all of it inside one minute.
enum TyTask: Equatable {
    /// So many shots, by anyone.
    case take(TyShot, Int)
    /// So many shots, by anyone, between two times on the clock.
    case timed(TyShot, Int, from: Double, to: Double)
    /// Two rooms within so many seconds of each other, by two different thieves.
    case locks(TyShot, TyShot, within: Double)
    /// The same room by so many different thieves.
    case hands(TyShot, Int)

    var rooms: [TyShot] {
        switch self {
        case .take(let s, _), .timed(let s, _, _, _), .hands(let s, _): return [s]
        case .locks(let a, let b, _): return [a, b]
        }
    }
    var need: Int {
        switch self {
        case .take(_, let n), .timed(_, let n, _, _), .hands(_, let n): return n
        case .locks: return 2
        }
    }
}

struct TyJob: Identifiable {
    let id: Int
    let task: TyTask
    var progress = 0
    var doneAt: Double?
    var who: Set<Int> = []
    /// Locks: who turned each key last, and when.
    var keys: [TyShot: (who: Int, at: Double)] = [:]
    var isDone: Bool { doneAt != nil }

    /// One line for the plan.
    var line: String {
        switch task {
        case .take(let s, let n): return n == 1 ? "\(s.room), once" : "\(s.room), \(n) times"
        case .timed(let s, let n, let a, let b):
            let when = a <= 0 ? "in the first \(Int(b)) seconds" : "in the last \(60 - Int(a)) seconds"
            return "\(s.room), \(n == 1 ? "once" : "\(n) times"), \(when)"
        case .locks(let a, let b, let w): return "\(a.room) and \(b.room), two of you, within \(Int(w)) seconds"
        case .hands(let s, let n): return "\(s.room), by \(n) of you"
        }
    }
}

struct TyNight {
    let title: String
    let tasks: [TyTask]
    /// The watchman's rounds: which room he stands in, each for the same share of the minute. nil = in the corridor.
    let rounds: [TyShot?]

    static func plan(night: Int, year: Int) -> TyNight {
        let w = max(5.0, 10 - Double(year - 1) * 1.5), more = min(2, year - 1)
        switch night {
        case 1:
            return TyNight(title: "Opening Night", tasks: [
                .take(.rampL, 2 + more), .take(.rampR, 2 + more), .locks(.loopL, .loopR, within: w)],
                rounds: year == 1 ? [] : [nil, .rampL, nil, .rampR, nil, .loopL, nil, .loopR])
        case 2:
            return TyNight(title: "The Watchman", tasks: [
                .take(.alleyL, 1 + more), .timed(.alleyR, 1 + more, from: 30, to: 60), .hands(.loopL, 2), .locks(.rampL, .rampR, within: w)],
                rounds: [nil, .alleyL, nil, .rampR, nil, .alleyR, nil, .loopL])
        default:
            return TyNight(title: "Every Clock in the House", tasks: [
                .timed(.loopR, 1 + more, from: 0, to: 30), .take(.rampL, 3 + more), .hands(.rampR, 3), .take(.loopL, 1 + more),
                .locks(.alleyL, .alleyR, within: w)],
                rounds: [.rampL, .alleyR, .rampR, nil, .loopL, .alleyL, .rampR, nil, .rampL, nil])
        }
    }
}

enum TyPoints {
    static let sling = 110, bumper = 500, lane = 1_000, spin = 200, shot = 5_000
    static let job = 50_000, locks = 100_000, vault = 500_000, second = 10_000
    static let handshake = 10_000, strike = 100_000, thirteen = 3_000_000
}

enum TyPhase { case heist, thirteenth }

/// What came of a shot.
enum TyOutcome: Equatable { case nothing, counted(Int), jobDone(Int), halfLock(TyShot), sameHands, watched, wrongTime, locked, stolen, strike(Int), resting }

@MainActor
@Observable
final class TyGame {
    static let minute = 60.0
    static let highKey = "tableY.high", playedKey = "tableY.played", bestKey = "tableY.nights"
    static let startTries = 6, nightTries = 4

    private(set) var score = 0
    private(set) var highScore = UserDefaults.standard.integer(forKey: TyGame.highKey)
    private(set) var isNewHighScore = false
    private(set) var night = 1
    private(set) var year = 1
    private(set) var title = ""
    /// Minutes left on the watch, counting the one being played.
    private(set) var tries = TyGame.startTries
    private(set) var jobs: [TyJob] = []
    private(set) var rounds: [TyShot?] = []
    /// Thieves already in the building: the minutes played tonight.
    private(set) var crew = 0
    private(set) var phase: TyPhase = .heist
    private(set) var strikes = 0
    private(set) var nightsDone = 0
    private(set) var minutesPlayed = 0
    private(set) var stolen = false
    private(set) var handshakes = 0
    var isGameOver = false
    var clock = 0.0
    /// The whole seconds, for the HUD (changes once a second).
    private(set) var second = 0
    var banner: String?
    var ballOnPlunger = false
    var takeBackOn = false
    var isRobot = false
    private(set) var lanes = [false, false, false]
    private(set) var gotExtraTry = false
    private var rested: [TyShot] = []
    /// While the noise lasts the watchman is up with the gears.
    private(set) var noiseUntil = -1.0
    private var noises: [Double] = []

    var multiplier: Int { night * year }
    var allJobsDone: Bool { !jobs.isEmpty && jobs.allSatisfy(\.isDone) }
    var vaultOpen: Bool { phase == .heist && allJobsDone && !stolen }

    // MARK: Starting things

    func reset() {
        score = 0; night = 1; year = 1; tries = Self.startTries; crew = 0; isGameOver = false; isNewHighScore = false
        phase = .heist; strikes = 0; nightsDone = 0; minutesPlayed = 0; banner = nil
        setNight()
    }
    private func setNight() {
        let p = TyNight.plan(night: night, year: year)
        title = p.title
        rounds = p.rounds
        jobs = p.tasks.enumerated().map { TyJob(id: $0.offset, task: $0.element) }
        gotExtraTry = false
        startMinute()
    }
    /// Everything in the museum is back where it was. Only the score, the tries and the crew are kept.
    func startMinute() {
        for i in jobs.indices { jobs[i].progress = 0; jobs[i].doneAt = nil; jobs[i].who = []; jobs[i].keys = [:] }
        lanes = [false, false, false]
        noiseUntil = -1; noises = []
        stolen = false; clock = 0; second = 0; handshakes = 0
    }
    func setClock(_ t: Double) {
        clock = t
        let s = min(60, Int(t))
        if s != second { second = s }
        for i in jobs.indices {                                  // a key that waited too long turns back
            if case .locks(_, _, let w) = jobs[i].task, !jobs[i].isDone, !jobs[i].keys.isEmpty {
                jobs[i].keys = jobs[i].keys.filter { t - $0.value.at <= w }
                let n = min(1, jobs[i].keys.count)
                if jobs[i].progress != n { jobs[i].progress = n }
            }
        }
    }
    func add(_ n: Int) {
        score += n
        if score > highScore { highScore = score; isNewHighScore = true; if !isRobot { UserDefaults.standard.set(score, forKey: Self.highKey) } }
    }

    // MARK: The watchman

    func watchman(at t: Double) -> TyShot? {
        guard phase == .heist, !rounds.isEmpty, t >= noiseUntil else { return nil }
        return rounds[min(rounds.count - 1, max(0, Int(t / Self.minute * Double(rounds.count))))]
    }
    var isDistracted: Bool { clock < noiseUntil }
    /// A gear struck: three within four seconds and he goes up to look.
    func noise(at t: Double) -> Bool {
        guard phase == .heist, !rounds.isEmpty else { return false }
        noises = noises.filter { t - $0 < 4 } + [t]
        guard noises.count >= 3, t >= noiseUntil else { return false }
        noiseUntil = t + 9; noises = []
        return true
    }

    // MARK: Shots

    /// A shot by thief number `who` (yours is `crew`) at time `t`.
    func shot(_ s: TyShot, who: Int, live: Bool, at t: Double, inStep: Bool) -> TyOutcome {
        if phase == .thirteenth { return strikeShot(s, live: live) }
        add(TyPoints.shot * multiplier * (inStep ? 2 : 1))
        if s == .vault {
            guard vaultOpen else { return .locked }
            guard live else { return .nothing }                  // the last job is yours
            stolen = true
            add(TyPoints.vault * multiplier + max(0, Int(Self.minute - t)) * TyPoints.second)
            return .stolen
        }
        var out = TyOutcome.nothing
        for i in jobs.indices where !jobs[i].isDone && jobs[i].task.rooms.contains(s) {
            if watchman(at: t) == s { return .watched }
            var done = false
            switch jobs[i].task {
            case .take(_, let n):
                jobs[i].progress += 1; done = jobs[i].progress >= n; out = .counted(i)
            case .timed(_, let n, let a, let b):
                guard t >= a, t <= b else { out = .wrongTime; continue }
                jobs[i].progress += 1; done = jobs[i].progress >= n; out = .counted(i)
            case .hands(_, let n):
                guard jobs[i].who.insert(who).inserted else { out = .sameHands; continue }
                jobs[i].progress += 1; done = jobs[i].progress >= n; out = .counted(i)
            case .locks(let a, let b, let w):
                let other = s == a ? b : a
                if let k = jobs[i].keys[other], t - k.at <= w, k.who != who { jobs[i].progress = 2; done = true }
                else if let k = jobs[i].keys[other], t - k.at <= w, k.who == who { jobs[i].keys[s] = (who, t); out = .sameHands }
                else { jobs[i].keys[s] = (who, t); jobs[i].progress = 1; out = .halfLock(other) }
            }
            if done {
                jobs[i].doneAt = t
                var pay = TyPoints.job
                if case .locks = jobs[i].task { pay = TyPoints.locks }
                add(pay * multiplier)
                out = .jobDone(i)
            }
        }
        return out
    }

    enum Lamp { case off, lit, urgent, soon, watched, vault }
    /// What a room's lamp shows you. `soon`: one of the crew is about to turn the other key.
    func lamp(_ s: TyShot, soon: Set<TyShot>) -> Lamp {
        if isGameOver { return .off }
        if phase == .thirteenth { return rested.contains(s) ? .off : .urgent }
        if s == .vault { return vaultOpen ? .vault : .off }
        for j in jobs where !j.isDone && j.task.rooms.contains(s) {
            if watchman(at: clock) == s { return .watched }
            switch j.task {
            case .take: return .lit
            case .timed(_, _, let a, let b): return clock >= a && clock <= b ? .urgent : .off
            case .hands: return j.who.contains(crew) ? .off : .lit
            case .locks(let a, let b, let w):
                let other = s == a ? b : a
                if let k = j.keys[other], k.who != crew, clock - k.at <= w { return .urgent }
                if let k = j.keys[s], k.who == crew, clock - k.at <= w { return .off }
                return soon.contains(s) ? .soon : .lit
            }
        }
        return .off
    }
    /// How much of the partner's lock is left, 1…0, for the room that has to be hit now.
    func lockLeft(_ s: TyShot) -> Double {
        for j in jobs where !j.isDone {
            if case .locks(let a, let b, let w) = j.task, s == a || s == b, let k = j.keys[s == a ? b : a], k.who != crew { return max(0, 1 - (clock - k.at) / w) }
        }
        return 0
    }
    /// Pips under a room's lamp: how many it still needs and how many are in.
    func pips(_ s: TyShot) -> (need: Int, have: Int) {
        guard phase == .heist, let j = jobs.first(where: { $0.task.rooms.contains(s) }) else { return (0, 0) }
        if case .locks = j.task { return (1, j.isDone || j.keys[s] != nil ? 1 : 0) }
        return (j.task.need, j.isDone ? j.task.need : j.progress)
    }

    func lane(_ i: Int) -> Bool {
        guard !lanes[i] else { return false }
        lanes[i] = true
        guard lanes.allSatisfy({ $0 }), !gotExtraTry, phase == .heist else { return false }
        gotExtraTry = true
        tries += 1
        return true
    }
    func shake() { handshakes += 1; add(TyPoints.handshake * handshakes * multiplier) }

    // MARK: The end of a minute

    enum MinuteEnd { case again, lastOne, over }
    /// The minute is up, or the ball is gone. The take is kept.
    func minuteOver() -> MinuteEnd {
        crew += 1; minutesPlayed += 1
        tries -= 1
        if tries <= 0 { isGameOver = true; return .over }
        return tries == 1 ? .lastOne : .again
    }
    /// The vault is empty and you're out. True when the thirteenth hour is next.
    func nightOver() -> Bool {
        minutesPlayed += 1; nightsDone += 1
        crew = 0
        if !isRobot, nightsDone > UserDefaults.standard.integer(forKey: Self.bestKey) { UserDefaults.standard.set(nightsDone, forKey: Self.bestKey) }
        if night >= 3 {
            phase = .thirteenth; strikes = 0; rested = []; jobs = []; rounds = []; title = "The Thirteenth Hour"; startMinute()
            return true
        }
        night += 1
        tries += Self.nightTries - 1                             // the minute that did it is spent
        setNight()
        return false
    }
    private func strikeShot(_ s: TyShot, live: Bool) -> TyOutcome {
        guard live else { add(TyPoints.shot * multiplier); return .nothing }
        guard strikes < 13, !rested.contains(s) else { add(TyPoints.shot * multiplier); return .resting }
        strikes += 1
        rested = Array(([s] + rested).prefix(2))
        add(TyPoints.strike * strikes * year)
        if strikes == 13 { add(TyPoints.thirteen * year) }
        return .strike(strikes)
    }
    func thirteenthOver() {
        year += 1; night = 1; phase = .heist
        tries += Self.nightTries
        crew = 0
        setNight()
    }

    #if DEBUG
    func labState(night n: Int, year y: Int = 1, tries t: Int = 4, crew c: Int, score s: Int) { reset(); isRobot = true; night = n; year = y; setNight(); tries = t; crew = c; score = s }
    func labThirteenth(_ n: Int) { phase = .thirteenth; strikes = n; jobs = []; rounds = []; title = "The Thirteenth Hour" }
    #endif
}
