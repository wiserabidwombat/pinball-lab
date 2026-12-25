// Window Seat: the rules and the score. No SpriteKit in here: the scene reports what the ball did, and the lights and
// sounds follow what the rules say.
//
// A heat wave, a broken leg, and a view across the courtyard. Somebody over there did it. Every lit window is someone who
// still might have. Watch a window and you learn something, and whoever it can't have been turns their light out. But a
// window works both ways: they can see you too.
import Foundation
import Observation

/// The seven shots, left to right. Six are neighbours' windows; the middle one is the telephone.
enum WsShot: Int, CaseIterable {
    case loopL, rampL, alleyL, phone, alleyR, rampR, loopR
    /// Which neighbour the shot looks in on.
    var window: Int? { self == .phone ? nil : rawValue < 3 ? rawValue : rawValue - 1 }
    static func of(window i: Int) -> WsShot { WsShot(rawValue: i < 3 ? i : i + 1)! }
}

struct WsNeighbour {
    let name: String, short: String, job: String
    static let all = [
        WsNeighbour(name: "Satch Delaney", short: "SATCH", job: "plays the trumpet, mostly after midnight"),
        WsNeighbour(name: "Miss Tully", short: "MISS TULLY", job: "makes dresses for people she never sees"),
        WsNeighbour(name: "The Great Zoltan", short: "ZOLTAN", job: "retired from magic. The rabbit didn't"),
        WsNeighbour(name: "Mrs Plum", short: "MRS PLUM", job: "keeps a parrot who repeats everything"),
        WsNeighbour(name: "Professor Voss", short: "VOSS", job: "plays chess by post, eleven games at once"),
        WsNeighbour(name: "Kid Costello", short: "THE KID", job: "is training for a fight nobody has booked"),
    ]
}

/// Something you can find out about whoever did it, and which neighbours it fits.
struct WsClue {
    let line: String, fits: Set<Int>
    static let all: [WsClue] = [
        WsClue(line: "THEY LIVE UPSTAIRS", fits: [0, 2, 5]), WsClue(line: "THEY LIVE DOWNSTAIRS", fits: [1, 3, 4]),
        WsClue(line: "THEY LIVE ALONE", fits: [0, 1, 4, 5]), WsClue(line: "THEY KEEP AN ANIMAL", fits: [2, 3]),
        WsClue(line: "THEY NEVER GO OUT", fits: [1, 3, 4]), WsClue(line: "THEY WERE OUT LATE", fits: [0, 2, 5]),
        WsClue(line: "THEY OWN SCISSORS", fits: [1, 2, 3, 5]), WsClue(line: "THEY OWN GLOVES", fits: [1, 2, 4, 5]),
        WsClue(line: "THEY WEAR A HAT", fits: [0, 2]), WsClue(line: "NO HAT", fits: [1, 3, 4, 5]),
        WsClue(line: "THEY GET A LOT OF POST", fits: [1, 2, 3, 4]), WsClue(line: "THEY OWE THE LANDLORD", fits: [0, 2, 4, 5]),
        WsClue(line: "THEY'RE LEFT-HANDED", fits: [0, 3, 4]), WsClue(line: "THEY'RE RIGHT-HANDED", fits: [1, 2, 5]),
        WsClue(line: "THEY SLEEP ALL MORNING", fits: [0, 2, 3, 5]), WsClue(line: "THEY'RE UP AT SIX", fits: [1, 4]),
        WsClue(line: "THEY MAKE A RACKET", fits: [0, 3, 5]), WsClue(line: "THEY'RE QUIET AS A CAT", fits: [1, 2, 4]),
        WsClue(line: "THEY'VE BEEN ON A STAGE", fits: [0, 2, 5]), WsClue(line: "STRONG ENOUGH TO LIFT A TRUNK", fits: [0, 1, 2, 5]),
    ]
}

enum WsPoints {
    static let sling = 110, bumper = 300, spin = 500, lane = 1_000, target = 2_500, shot = 5_000
    static let clue = 25_000, lanesDone = 15_000, shush = 20_000, skill = 40_000
    static let solve = 250_000, jackpot = 75_000, superJackpot = 300_000
    static let visitorLight = 30_000, visitor = 200_000
    static let stormWatch = 40_000
    static let blockWindow = 150_000, block = 2_500_000
    static let bonusClue = 5_000, bonusCase = 50_000
}

@MainActor
@Observable
final class WsGame {
    static let bestKey = "windowSeat.best", playedKey = "windowSeat.played"
    enum Mode: Equatable { case watching, naming, visitor, arrest, storm, block }
    enum Cue { case clue, dark, blind, seen, shush, phone, wrong, solved, jackpot, superJackpot, visitor, step, relight, safe, caught, storm, thunder, lanes, target, block, extra, combo, skill, save }

    private(set) var score = 0
    private(set) var high = 0
    private(set) var isNewHigh = false
    private(set) var ball = 1
    private(set) var extraBalls = 0
    private(set) var isGameOver = true
    private(set) var mode: Mode = .watching
    // The case
    private(set) var culprit = 0
    private(set) var caseNumber = 1
    private(set) var solvedThisRound = 0
    private(set) var round = 1
    private(set) var casesSolved = 0
    /// Lit windows: everyone it could still be.
    private(set) var suspects: Set<Int> = Set(0..<6)
    private(set) var clues: [String] = []
    /// Whose blind is down: the window you watched last.
    private(set) var blind: Int?
    private(set) var suspicion = 0
    static let suspicionFull = 8
    private(set) var timeLeft = 0.0
    // Side business
    private(set) var shushed = [false, false, false]
    private(set) var eyes = [false, false, false]
    private(set) var multiplier = 1
    private(set) var heat = 0
    private(set) var stormReady = false
    static let hitsPerBar = 7, bars = 5
    private(set) var operatorReady = true
    private(set) var extraLit = false
    private var watchedSinceOperator = 0
    private(set) var kicks = [true, true]
    /// Lights to turn back on while someone is in the room; jackpots still to collect.
    private(set) var lit: Set<Int> = []
    private(set) var visitorDone = 0
    private(set) var jackpots = 0
    private(set) var superReady = false
    private(set) var blockDone = 0
    private(set) var cluesThisBall = 0
    private(set) var ballsLocked = 0
    private var combo: (shot: WsShot, at: Double, n: Int)?
    private var clock = 0.0
    private var extraGiven = 0
    private(set) var stats = (clues: 0, visitors: 0, caught: 0, storms: 0, blocks: 0)

    /// What the glass in the apron says: a line, a smaller line, and for how long.
    @ObservationIgnored var say: (String, String, Double) -> Void = { _, _, _ in }
    @ObservationIgnored var cue: (Cue, Int) -> Void = { _, _ in }
    @ObservationIgnored var addBalls: (Int, Double) -> Void = { _, _ in }
    @ObservationIgnored var log: ((String) -> Void)?
    @ObservationIgnored var isRobot = false

    init() { high = UserDefaults.standard.integer(forKey: Self.bestKey) }

    // MARK: - Starting

    func reset() {
        score = 0; isNewHigh = false; ball = 1; extraBalls = 0; isGameOver = false
        round = 1; caseNumber = 1; solvedThisRound = 0; casesSolved = 0; multiplier = 1
        heat = 0; stormReady = false; kicks = [true, true]; shushed = [false, false, false]; eyes = [false, false, false]
        operatorReady = true; watchedSinceOperator = 0; extraLit = false; extraGiven = 0; clock = 0; combo = nil
        cluesThisBall = 0; stats = (0, 0, 0, 0, 0); suspicion = 0
        openCase()
    }
    private func openCase() {
        mode = .watching
        culprit = Int.random(in: 0..<6, using: &labRandom)
        suspects = Set(0..<6); clues = []; blind = nil; timeLeft = 0; lit = []; superReady = false; jackpots = 0
        suspicion = min(suspicion, 2)
        log?("case \(caseNumber) open")
    }
    var isMultiball: Bool { mode == .arrest || mode == .storm || mode == .block }
    /// Few enough left to pick up the phone.
    var canCall: Bool { mode == .watching && suspects.count <= 3 }

    func add(_ n: Int) { score += n }
    /// Every case pays more than the last, up to the fifth.
    private var worth: Int { min(caseNumber, 5) }

    // MARK: - Time

    func step(_ dt: Double, ballInPlay: Bool) {
        guard !isGameOver, ballInPlay else { return }
        clock += dt
        guard mode == .visitor || mode == .naming else { return }
        let was = timeLeft
        timeLeft = max(0, timeLeft - dt)
        if mode == .visitor, Int(was / footstep) != Int(timeLeft / footstep) { cue(.step, 0) }
        guard timeLeft == 0 else { return }
        if mode == .visitor { visitorOver(false) } else {
            mode = .watching
            say("THE LINE WENT DEAD", "CALL AGAIN", 2.5)
            cue(.wrong, 0)
        }
    }
    private var footstep: Double { timeLeft > 15 ? 1.1 : timeLeft > 7 ? 0.8 : 0.5 }

    // MARK: - Shots

    func shot(_ s: WsShot) {
        guard !isGameOver else { return }
        if let c = combo, c.shot != s, clock - c.at < 4.5 {
            let n = c.n + 1
            combo = (s, clock, n)
            add(WsPoints.shot * n)
            cue(.combo, n)
        } else { combo = (s, clock, 1); add(WsPoints.shot) }
        guard let w = s.window else { return phone() }
        switch mode {
        case .watching: if suspects.contains(w), w != blind { watch(w, free: false) } else { quiet(w) }
        case .naming: if suspects.contains(w) { accuse(w) } else { say("NOT THEM", "ONLY A LIT WINDOW", 1.6) }
        case .visitor: if lit.contains(w) { lightUp(w) }
        case .storm: if suspects.contains(w) { add(WsPoints.stormWatch * round); watch(w, free: true) } else { add(WsPoints.stormWatch * round / 2) }
        case .arrest: jackpot(w)
        case .block: blockShot(w)
        }
    }
    private func quiet(_ w: Int) {
        if w == blind { say("THE BLIND IS DOWN", "TRY ANOTHER WINDOW", 1.8) }
        else { say("NOBODY HOME", "\(WsNeighbour.all[w].short) IS IN THE CLEAR", 1.6) }
    }

    /// Look in on somebody. You learn one thing; anyone it doesn't fit goes to bed.
    private func watch(_ w: Int, free: Bool) {
        stats.clues += 1; cluesThisBall += 1; watchedSinceOperator += 1
        if watchedSinceOperator >= 3, !operatorReady { operatorReady = true; watchedSinceOperator = 0 }
        add(WsPoints.clue * worth)
        cue(.clue, w)
        learn(from: w)
        blind = suspects.count > 1 ? w : nil
        if !free { seen(w == culprit ? 3 : 2) }
    }
    private func learn(from w: Int?) {
        let others = suspects.subtracting([culprit])
        guard !others.isEmpty else {
            say(suspects.first.map { "IT WAS \(WsNeighbour.all[$0].short)" } ?? "", "PICK UP THE PHONE", 2.6)
            return
        }
        // a fact that fits whoever did it, and rules out one or two (later rounds: one) of the rest
        let most = round == 1 && suspects.count > 3 ? 2 : 1
        let good = WsClue.all.filter { c in c.fits.contains(culprit) && !clues.contains(c.line) && (1...most).contains(others.subtracting(c.fits).count) }
        let c = good.randomElement(using: &labRandom)
        let out = c.map { others.subtracting($0.fits) } ?? [others.sorted().randomElement(using: &labRandom)!]
        clues.append(c?.line ?? "\(WsNeighbour.all[out.first!].short) HAS AN ALIBI")
        for o in out { suspects.remove(o); cue(.dark, o) }
        log?("clue \(clues.count), \(suspects.count) left")
        let n = suspects.count
        let left = n == 1 ? "IT HAS TO BE \(WsNeighbour.all[culprit].short). CALL IT IN" : n <= 3 ? "\(n == 2 ? "TWO" : "THREE") LEFT. CALL IT IN, OR KEEP WATCHING" : "\(["", "", "", "", "FOUR", "FIVE", "SIX"][n]) IT COULD BE"
        say(clues.last!, left, 3.2)
    }
    private func seen(_ n: Int) {
        guard mode == .watching else { return }
        let step = n + (round > 1 ? 1 : 0)
        suspicion = min(Self.suspicionFull, suspicion + step)
        cue(.seen, step)
        if suspicion >= Self.suspicionFull { startVisitor() }
    }

    // MARK: The telephone

    /// How long the ball stays on the line.
    var phoneHold: Double { mode == .visitor ? 0.5 : 1.3 }
    private func phone() {
        switch mode {
        case .watching:
            if canCall {
                mode = .naming
                timeLeft = 25
                cue(.phone, 0)
                say("WHO WAS IT?", suspects.count == 1 ? "SHOOT \(WsNeighbour.all[culprit].short)'S WINDOW" : "SHOOT ONE LIT WINDOW", 4)
                log?("called with \(suspects.count)")
            } else { gossip() }
        case .naming:
            say("STILL HERE", "SHOOT A LIT WINDOW", 1.8)
        case .visitor:
            timeLeft += 4
            say("NO ANSWER", "FOUR SECONDS MORE", 1.4); cue(.phone, 0)
        case .arrest:
            if superReady {
                superReady = false; jackpots = 0; lit = Set(0..<6)
                let v = WsPoints.superJackpot * worth
                add(v); say("SUPER JACKPOT", v.formatted(), 2.6); cue(.superJackpot, 0); log?("super")
            } else { say("SUPER JACKPOT", "AFTER \(3 - jackpots) MORE \(jackpots == 2 ? "WINDOW" : "WINDOWS")", 1.6) }
        case .storm: gossip()
        case .block:
            if superReady {
                add(WsPoints.block * round); stats.blocks += 1
                say("THE WHOLE BLOCK", (WsPoints.block * round).formatted(), 4); cue(.block, 1); log?("block done")
                superReady = false; blockDone = 0; lit = Set(0..<6)
            }
        }
    }
    /// The operator, when there's nobody to report yet.
    private func gossip() {
        guard operatorReady || extraLit else { say("THE LINE IS BUSY", "WATCH THREE WINDOWS FIRST", 1.8); cue(.phone, 1); return }
        cue(.phone, 0)
        if extraLit { extraLit = false; extraBalls += 1; say("EXTRA BALL", "ON THE HOUSE", 3); cue(.extra, 0); log?("extra ball"); return }
        operatorReady = false; watchedSinceOperator = 0
        var gifts = [0, 1, 1]
        if suspicion >= 3 { gifts += [2, 2, 2] }
        if kicks.contains(false) { gifts += [3, 3] }
        if multiplier < 5 { gifts.append(4) }
        if mode == .watching, suspects.count > 3 { gifts += [5] }
        switch gifts.randomElement(using: &labRandom)! {
        case 0: heat = min(Self.hitsPerBar * Self.bars - 1, heat + Self.hitsPerBar); say("NO RAIN YET", "IT'S GETTING HOTTER", 2.4)
        case 2: suspicion = max(0, suspicion - 3); say("NOBODY SAW YOU", "SUSPICION DOWN", 2.4); cue(.shush, 1)
        case 3: kicks = [true, true]; say("BOTH WAYS OUT ARE OPEN", "FIRE ESCAPE AND BACK STAIRS", 2.4)
        case 4: multiplier += 1; say("BONUS \(multiplier)X", "THE OPERATOR LIKES YOU", 2.4)
        case 5: say("A LITTLE BIRD SAYS", "", 1); learn(from: nil)
        default: let v = 20_000 * Int.random(in: 1...5, using: &labRandom) * worth; add(v); say("REVERSED CHARGES", v.formatted(), 2.4)
        }
    }

    private func accuse(_ w: Int) {
        guard w == culprit else {
            suspects.remove(w); blind = nil
            mode = .watching
            cue(.wrong, w); cue(.dark, w)
            say("WRONG WINDOW", "\(WsNeighbour.all[w].short) IS FURIOUS", 3)
            log?("wrong")
            seen(3)
            return
        }
        let k = suspects.count, v = WsPoints.solve * worth * k
        add(v)
        casesSolved += 1; solvedThisRound += 1
        for o in suspects where o != w { cue(.dark, o) }
        suspects = [w]
        mode = .arrest
        suspicion = 0
        lit = Set(0..<6); jackpots = 0; superReady = false; blind = nil; timeLeft = 0
        cue(.solved, w)
        say("IT WAS \(WsNeighbour.all[w].short)", "\(v.formatted())\(k > 1 ? "  GOOD HUNCH" : "")", 3.6)
        log?("solved case \(caseNumber) with \(k) left")
        if casesSolved == 2, extraGiven == 0 { extraGiven = 1; extraLit = true }
        addBalls(2, 14)
    }
    private func jackpot(_ w: Int) {
        guard lit.contains(w) else { say("THAT ONE'S TAKEN", "A LIT WINDOW", 1.2); return }
        lit.remove(w); jackpots += 1
        let v = WsPoints.jackpot * worth * min(jackpots, 6)
        add(v); cue(.jackpot, w); log?("jackpot")
        if jackpots >= 3 { superReady = true }
        if lit.isEmpty { lit = Set(0..<6) }
        say("JACKPOT  \(v.formatted())", superReady ? "SUPER JACKPOT AT THE PHONE" : "", 1.8)
    }

    // MARK: The visitor

    private var visitorNeed: Int { round == 1 ? 3 : 4 }
    private func startVisitor() {
        mode = .visitor
        stats.visitors += 1
        timeLeft = round == 1 ? 32 : 27
        visitorDone = 0
        lit = [1, 4, 2, 3, 0, 5]
        cue(.visitor, 0)
        say("THEY SAW YOU", "SOMEONE'S ON THE STAIRS. LIGHTS, QUICK", 4)
        log?("visitor")
    }
    private func lightUp(_ w: Int) {
        lit.remove(w); visitorDone += 1
        add(WsPoints.visitorLight * visitorDone * worth)
        cue(.relight, visitorDone)
        if visitorDone >= visitorNeed { visitorOver(true) } else { let n = visitorNeed - visitorDone; say("A LIGHT", "\(n == 1 ? "ONE" : n == 2 ? "TWO" : "THREE") MORE", 1.6); timeLeft = max(timeLeft, 10) }
    }
    private func visitorOver(_ safe: Bool) {
        mode = .watching
        timeLeft = 0; lit = []; suspicion = 0; blind = nil
        if safe {
            add(WsPoints.visitor * worth)
            cue(.safe, 0)
            log?("visitor gone")
            say("GONE", "\((WsPoints.visitor * worth).formatted()) AND A DROPPED CLUE", 2)
            learn(from: nil)
        } else {
            stats.caught += 1
            cue(.caught, 0)
            log?("caught")
            clues.removeAll()
            let gone = Set(0..<6).subtracting(suspects)
            suspects.formUnion(gone.sorted().shuffled(using: &labRandom).prefix(2))
            say("YOUR NOTES ARE GONE", "\(suspects.count == 6 ? "START AGAIN" : "TWO MORE IT COULD BE")", 3.4)
        }
    }

    // MARK: The rest of the block

    private func blockShot(_ w: Int) {
        guard lit.contains(w) else { return }
        lit.remove(w); blockDone += 1
        let v = WsPoints.blockWindow * round * blockDone
        add(v); cue(.jackpot, w)
        if lit.isEmpty { superReady = true; say("ALL SIX OF THEM", "NOW CALL IT IN", 3) } else { say("\(WsNeighbour.all[w].short) DID IT TOO", v.formatted(), 1.8) }
    }
    private func startBlock() {
        mode = .block
        suspects = Set(0..<6); lit = suspects; blockDone = 0; superReady = false; blind = nil; suspicion = 0
        cue(.block, 0)
        say("THE WHOLE BLOCK", "THEY WERE ALL IN ON IT", 5)
        log?("block")
        addBalls(3, 20)
    }

    // MARK: Small parts

    func bumper() {
        add(WsPoints.bumper)
        guard !stormReady, mode != .storm else { return }
        let was = heat / Self.hitsPerBar
        heat += 1
        if heat / Self.hitsPerBar > was, heat < Self.hitsPerBar * Self.bars { say("\(80 + 4 * (heat / Self.hitsPerBar)) IN THE SHADE", "", 1.3) }
        if heat >= Self.hitsPerBar * Self.bars { stormReady = true }
    }
    /// The weather breaks at the next quiet moment.
    func stormCheck() { if stormReady, mode == .watching { startStorm() } }
    private func startStorm() {
        stormReady = false; heat = 0; stats.storms += 1
        mode = .storm
        blind = nil
        cue(.storm, 0)
        say("THE STORM BREAKS", "WATCH ALL YOU LIKE. NOBODY CAN SEE OUT", 4)
        log?("storm")
        addBalls(1, 12)
    }
    func spin() { add(WsPoints.spin * (mode == .storm ? 4 : 1)) }
    func sling() { add(WsPoints.sling) }
    func target(_ i: Int) {
        add(WsPoints.target)
        guard !shushed[i] else { cue(.target, 0); return }
        shushed[i] = true
        cue(.target, 1)
        guard shushed.allSatisfy({ $0 }) else { return }
        shushed = [false, false, false]
        add(WsPoints.shush * worth)
        kicks = [true, true]
        let had = suspicion
        suspicion = max(0, suspicion - 4)
        cue(.shush, 0)
        log?("shh from \(had)")
        if mode == .visitor { timeLeft += 6; say("HOLD YOUR BREATH", "SIX SECONDS MORE", 2) }
        else { say("BLINDS DOWN", had > 0 ? "THEY'VE STOPPED LOOKING" : "BOTH WAYS OUT ARE OPEN", 2.2) }
    }
    /// The three lanes over the bumpers.
    func lane(_ i: Int, skill: Bool) {
        add(WsPoints.lane)
        if skill { add(WsPoints.skill); cue(.skill, i); say("SHARP EYES", WsPoints.skill.formatted(), 2) }
        eyes[i] = true
        guard eyes.allSatisfy({ $0 }) else { return }
        eyes = [false, false, false]
        add(WsPoints.lanesDone)
        if multiplier < 5 { multiplier += 1; say("BONUS \(multiplier)X", "", 1.8) } else { add(100_000); say("100,000", "NOTHING GETS PAST YOU", 1.8) }
        cue(.lanes, 0)
    }
    func turnEyes(right: Bool) { eyes = right ? [eyes[2], eyes[0], eyes[1]] : [eyes[1], eyes[2], eyes[0]] }
    /// The kickback in an outlane: true if it was ready.
    func useKick(_ side: Int) -> Bool {
        guard kicks[side], !isGameOver else { return false }
        if !isMultiball { kicks[side] = false }
        return true
    }

    /// One ball left on the table.
    func multiballOver() {
        switch mode {
        case .arrest:
            if solvedThisRound >= 3 { solvedThisRound = 0; startBlock(); return }
            caseNumber += 1
            openCase()
            say("CASE \(caseNumber)", "SIX WINDOWS. ONE OF THEM DID IT", 3.5)
        case .storm:
            mode = .watching
            say("RAIN'S STOPPED", suspects.count <= 3 ? "CALL IT IN" : "THEY'RE LOOKING OUT AGAIN", 2.4)
        case .block:
            round += 1; caseNumber += 1
            openCase()
            say("A QUIET NIGHT", "NEW NEIGHBOURS. SHARPER EYES", 4)
        default: break
        }
    }

    // MARK: Ends

    var bonus: Int { (cluesThisBall * WsPoints.bonusClue + casesSolved * WsPoints.bonusCase + WsPoints.shot) * multiplier }
    /// The last ball is gone. Returns true if there's another to play.
    func ballOver(tilted: Bool) -> Bool {
        if !tilted { add(bonus) }
        if mode == .visitor { visitorOver(false) }
        if mode == .naming { mode = .watching; timeLeft = 0 }
        cluesThisBall = 0; multiplier = 1; combo = nil
        if extraBalls > 0 { extraBalls -= 1; return true }
        ball += 1
        guard ball > 3 else { return true }
        ball = 3
        isGameOver = true
        if score > high, !isRobot { high = score; isNewHigh = true; UserDefaults.standard.set(high, forKey: Self.bestKey) }
        return false
    }
    func relightKicks() { kicks = [true, true] }

    #if DEBUG
    /// Pictures and tests: put the rules in some state.
    func labState(suspects s: Set<Int>? = nil, culprit c: Int? = nil, blind b: Int? = nil, suspicion u: Int = 0, mode m: Mode = .watching, score n: Int = 0, heat h: Int = 0, lit l: Set<Int> = [],
                  shushed sh: [Bool]? = nil, eyes e: [Bool]? = nil, multiplier x: Int = 1, solved: Int = 0, superReady sr: Bool = false, time: Double = 0) {
        if let s { suspects = s }; if let c { culprit = c }
        blind = b; suspicion = u; mode = m; score = n; heat = h; lit = l; multiplier = x; solvedThisRound = solved; superReady = sr; timeLeft = time
        if let sh { shushed = sh }; if let e { eyes = e }
    }
    func labStorm() { stormReady = true }
    func labVisitor() { startVisitor() }
    #endif
}
