// Table X: the rules and the score. No SpriteKit in here: the scene reports what the ball did (shots, hits, holds, time)
// and draws what the rules say through TxStage.
//
// The night: six neighbours are awake behind dark windows. Wake one with their shot and they record a part made of what
// the ball does; finish their take and they join the song for the rest of the night. Two and four neighbours light a Jam
// (2-ball). With all six playing, the fuse goes: find it in the dark. Then the man in the middle window turns out to have
// a violin, and they play until sunrise.
import Foundation
import Observation

/// The shots the rules know.
enum TxShot: Int, CaseIterable {
    case leftOrbit, ramp, cans, gale, alley, scoop, rightOrbit

    var place: String {
        switch self {
        case .leftOrbit: return "left loop"
        case .ramp: return "fire escape"
        case .cans: return "trash cans"
        case .gale: return "middle window"
        case .alley: return "alley"
        case .scoop: return "dumbwaiter"
        case .rightOrbit: return "right loop"
        }
    }
}

struct TxNeighbour {
    let part: TxPart
    let name: String
    let flat: String
    let plays: String
    let shot: TxShot
    let goal: Int
    let hint: String

    static let all: [TxNeighbour] = [
        TxNeighbour(part: .drums, name: "Theo", flat: "2A", plays: "pots and pans", shot: .cans, goal: 12, hint: "Everything the ball hits is a drum"),
        TxNeighbour(part: .bass, name: "Mr. Okafor", flat: "3A", plays: "double bass", shot: .ramp, goal: 3, hint: "Walk the bass: fire escape or loops"),
        TxNeighbour(part: .piano, name: "Ines", flat: "2C", plays: "piano", shot: .rightOrbit, goal: 24, hint: "Spin the fan for runs on the keys"),
        TxNeighbour(part: .cello, name: "Vera", flat: "3C", plays: "cello", shot: .scoop, goal: 3, hint: "Long notes: hold the ball still on a flipper"),
        TxNeighbour(part: .horn, name: "Lou", flat: "2B", plays: "trumpet", shot: .leftOrbit, goal: 3, hint: "Call and answer: shoot what he plays"),
        TxNeighbour(part: .bottles, name: "Ada and Bo", flat: "the attic", plays: "milk bottles", shot: .alley, goal: 12, hint: "Up on the roof: chimneys and lanes"),
        TxNeighbour(part: .violin, name: "Mr. Gale", flat: "3B", plays: "violin", shot: .gale, goal: 3, hint: "Knock three times"),
    ]
}

enum TxNeighbourState { case asleep, recording, joined }
enum TxPhase { case evening, blackout, knocking, sunrise }

enum TxPoints {
    static let sling = 110, bumper = 750, lane = 1_000, can = 1_500, bank = 10_000, spin = 200, orbit = 5_000, ramp = 7_500
    static let scoop = 5_000, gale = 2_500, alley = 2_500
    static let wake = 15_000, join = 75_000, joinQuick = 50_000
    static let jackpot = 50_000, jackpotPerNeighbour = 10_000
    static let fuse = 100_000, lightsOn = 300_000, sunShot = 150_000, sunrise = 2_000_000
    static let note = 150
}

/// What the rules ask the table to do.
@MainActor
protocol TxStage: AnyObject {
    func play(_ part: TxPart, solo: Bool)
    func neighbourWoke(_ part: TxPart)
    func neighbourJoined(_ part: TxPart)
    func neighbourPaused(_ part: TxPart)
    func startJam()
    func jamEnded()
    func lightsOut()
    func fuseFound(_ n: Int, at shot: TxShot)
    func lightsOn()
    func knocked(_ n: Int)
    func startSunrise()
    func sunMoved(_ progress: Double, shot: TxShot)
    func sunrisePaused()
    func morning()
    func big(_ text: String, _ sub: String?)
}

@MainActor
@Observable
final class TxGame {
    static let ballsPerGame = 3
    static let sunShots = 10
    private static let highKey = "tableX.highScore"
    static let playedKey = "tableX.played"
    static let morningKey = "tableX.mornings"

    // HUD
    var score = 0
    var ball = 1
    var ballsLeft = TxGame.ballsPerGame
    var ballOnPlunger = false
    var banner: String?
    var status: String = ""
    var multiplier = 1
    var isGameOver = false
    var isNewHighScore = false
    var highScore = UserDefaults.standard.integer(forKey: TxGame.highKey)
    var ballSaveOn = false
    var bonusLine: String?
    var pocket = false

    // The night
    private(set) var night = 1
    private(set) var phase: TxPhase = .evening
    private(set) var states: [TxNeighbourState] = Array(repeating: .asleep, count: 7)
    private(set) var recording: TxPart?
    private(set) var count = 0
    /// Lou's phrase: the three shots, in order.
    private(set) var call: [TxShot] = []
    private(set) var jamLit = false
    private(set) var jamOn = false
    private var jamsPlayed = 0
    private(set) var fuses: [TxShot] = []
    private(set) var fusesFound = 0
    private(set) var knocks = 0
    private(set) var sunProgress = 0
    private var sunResting: [TxShot] = []
    private(set) var lanes = [false, false, false]
    private var takeAge: TimeInterval = 0
    /// This ball's notes, for the bonus.
    private(set) var notes = 0
    var nightNotes = 0
    var mornings = 0
    var isRobot = false
    @ObservationIgnored weak var stage: TxStage?

    var joinedCount: Int { states.prefix(6).filter { $0 == .joined }.count }
    var joinedParts: [Int] { states.indices.filter { states[$0] == .joined } }
    var anyone: Bool { states.contains(.joined) }

    // MARK: Score

    /// Every award: × the house multiplier, × 2 if the flip behind it was on the beat, × the night for the big ones.
    @discardableResult
    func add(_ points: Int, inPocket: Bool = false) -> Int {
        let p = points * multiplier * (inPocket ? 2 : 1)
        score += p
        return p
    }

    func noteBonus() -> Int { notes * TxPoints.note * max(1, joinedCount) }

    func reset() {
        score = 0; ball = 1; ballsLeft = Self.ballsPerGame
        ballOnPlunger = false; banner = nil; bonusLine = nil; multiplier = 1
        isGameOver = false; isNewHighScore = false
        night = 1; mornings = 0; nightNotes = 0
        startNight()
    }

    private func startNight() {
        phase = .evening
        states = Array(repeating: .asleep, count: 7)
        recording = nil; count = 0; call = []
        jamLit = false; jamOn = false; jamsPlayed = 0
        fuses = []; fusesFound = 0; knocks = 0; sunProgress = 0; sunResting = []
        lanes = [false, false, false]
        notes = 0
        updateStatus()
    }

    // MARK: What the ball did

    /// Any hit that makes a sound. Returns the part it plays and whether it's recorded.
    func hit(roof: Bool, spin: Bool = false) -> (part: TxPart, record: Bool)? {
        notes += 1; nightNotes += 1
        if phase == .blackout { return nil }
        guard let r = recording else {
            if spin, states[TxPart.piano.rawValue] == .joined { return (.piano, false) }
            return (.bottles, false)                            // nobody recording: someone's window glass rings
        }
        switch r {
        case .drums: progress(); return (.drums, true)
        case .piano: progress(spin ? 1 : takeAge > 70 ? 2 : 0); return (.piano, spin || takeAge > 70)
        case .bottles: progress(roof ? 1 : takeAge > 70 ? 1 : 0); return (.bottles, roof || takeAge > 70)
        case .cello: return (.piano, false)
        case .bass, .horn, .violin: return (.bottles, false)
        }
    }

    func shot(_ s: TxShot, inPocket: Bool) {
        let base: Int
        switch s {
        case .leftOrbit, .rightOrbit: base = TxPoints.orbit
        case .ramp: base = TxPoints.ramp
        case .scoop: base = TxPoints.scoop
        case .gale: base = TxPoints.gale
        case .alley: base = TxPoints.alley
        case .cans: base = TxPoints.can
        }
        add(base, inPocket: inPocket)

        switch phase {
        case .blackout: blackoutShot(s, inPocket); return
        case .knocking: if s == .gale { knock(inPocket) }; return
        case .sunrise: sunShot(s, inPocket); return
        case .evening: break
        }

        if jamOn, let n = TxNeighbour.all.first(where: { $0.shot == s }), states[n.part.rawValue] == .joined {
            let p = add((TxPoints.jackpot + TxPoints.jackpotPerNeighbour * joinedCount) * night, inPocket: inPocket)
            stage?.play(n.part, solo: true)
            say("\(n.name.uppercased()) SOLO  \(p.formatted())")
        }

        if let r = recording {
            takeShot(r, s, inPocket)
        } else if let n = TxNeighbour.all.prefix(6).first(where: { $0.shot == s }), states[n.part.rawValue] == .asleep {
            wake(n, inPocket)
        }
        if s == .scoop, jamLit, !jamOn {
            jamLit = false; jamOn = true; jamsPlayed += 1
            stage?.big("JAM SESSION", "Shoot the lit windows for solos")
            stage?.startJam()
        }
        updateStatus()
    }

    private func wake(_ n: TxNeighbour, _ inPocket: Bool) {
        add(TxPoints.wake * night, inPocket: inPocket)
        states[n.part.rawValue] = .recording
        recording = n.part
        count = 0
        takeAge = 0
        if n.part == .horn {
            call = [TxShot.ramp, .gale, .scoop, .rightOrbit, .cans, .alley].shuffled(using: &labRandom).prefix(3).map { $0 }
        }
        stage?.neighbourWoke(n.part)
        stage?.big("\(n.name) is awake", n.hint)
        updateStatus()
    }

    private func takeShot(_ r: TxPart, _ s: TxShot, _ inPocket: Bool) {
        switch r {
        case .bass:
            if [.ramp, .leftOrbit, .rightOrbit].contains(s) || takeAge > 70 { stage?.play(.bass, solo: false); progress() }
        case .horn:
            if count < call.count, call[count] == s { stage?.play(.horn, solo: false); progress() }
        case .bottles:
            if s == .alley || s == .scoop || s == .leftOrbit { stage?.play(.bottles, solo: false); progress(2) }
        case .piano:
            if s == .rightOrbit { progress(3) }
        case .cello:                                            // the lift creaks up slowly: that's a long note too
            if s == .scoop { stage?.play(.cello, solo: false); progress() }
        default: break
        }
    }

    /// A ball held still on a raised flipper for a whole note.
    func heldNote() {
        guard phase == .evening, recording == .cello else { return }
        progress()
    }

    private func progress(_ n: Int = 1) {
        guard n > 0, let r = recording else { return }
        count += n
        let who = TxNeighbour.all[r.rawValue]
        if count >= who.goal { join(who) } else { updateStatus() }
    }

    private func join(_ n: TxNeighbour) {
        states[n.part.rawValue] = .joined
        recording = nil
        let quick = max(0, 1 - takeAge / 60)
        let p = add((TxPoints.join + Int(Double(TxPoints.joinQuick) * quick / 1000) * 1000) * night)
        stage?.neighbourJoined(n.part)
        stage?.big("\(n.name) joins in", "\(n.plays) · \(p.formatted())")
        if (joinedCount == 2 && jamsPlayed == 0) || (joinedCount == 4 && jamsPlayed <= 1) { jamLit = true }
        updateStatus()
    }

    // MARK: The lights go out

    private func startBlackout() {
        phase = .blackout
        jamLit = false
        fusesFound = 0
        fuses = [TxShot.leftOrbit, .ramp, .scoop, .rightOrbit, .gale].shuffled(using: &labRandom).prefix(3).map { $0 }
        stage?.lightsOut()
        stage?.big("The fuse blew", "Follow the sparks")
        updateStatus()
    }

    private func blackoutShot(_ s: TxShot, _ inPocket: Bool) {
        guard fusesFound < fuses.count, fuses[fusesFound] == s else { return }
        fusesFound += 1
        let p = add(TxPoints.fuse * night, inPocket: inPocket)
        stage?.fuseFound(fusesFound, at: s)
        if fusesFound == fuses.count {
            phase = .knocking
            knocks = 0
            add(TxPoints.lightsOn * night)
            stage?.lightsOn()
            stage?.big("There's someone at the middle window", "He's holding a violin. Knock.")
        } else {
            say("FUSE \(fusesFound) OF 3  \(p.formatted())")
        }
        updateStatus()
    }

    // MARK: Mr. Gale

    private func knock(_ inPocket: Bool) {
        knocks += 1
        add(TxPoints.fuse / 2 * night, inPocket: inPocket)
        stage?.knocked(knocks)
        if knocks >= 3 {
            states[TxPart.violin.rawValue] = .joined
            phase = .sunrise
            sunResting = []
            stage?.neighbourJoined(.violin)
            stage?.startSunrise()
            stage?.big("Play until sunrise", "Every lit shot brings the morning")
        } else {
            say(knocks == 1 ? "KNOCK" : "KNOCK KNOCK")
        }
        updateStatus()
    }

    /// Lit in the finale: every shot but the last two made.
    func sunLit(_ s: TxShot) -> Bool { phase == .sunrise && s != .cans && s != .alley && !sunResting.contains(s) }

    private func sunShot(_ s: TxShot, _ inPocket: Bool) {
        guard sunLit(s) else { return }
        sunResting.append(s)
        if sunResting.count > 2 { sunResting.removeFirst() }
        sunProgress += 1
        let p = add(TxPoints.sunShot * night, inPocket: inPocket)
        stage?.sunMoved(Double(sunProgress) / Double(Self.sunShots), shot: s)
        if let n = TxNeighbour.all.first(where: { $0.shot == s }) { stage?.play(n.part, solo: true) }
        if sunProgress >= Self.sunShots {
            mornings += 1
            let award = add(TxPoints.sunrise * night)
            stage?.big("Good morning", "\(award.formatted())")
            stage?.morning()
        } else {
            say("\(sunProgress) OF \(Self.sunShots)  \(p.formatted())")
            updateStatus()
        }
    }

    /// The scene has saved the song; a new night in a new key.
    func nextNight() {
        night += 1
        nightNotes = 0
        startNight()
    }

    // MARK: Lanes

    /// Returns true when all three are lit.
    func lane(_ i: Int) -> Bool {
        lanes[i] = true
        guard lanes.allSatisfy({ $0 }) else { return false }
        lanes = [false, false, false]
        if multiplier < 5 { multiplier += 1 }
        add(10_000)
        say("\(multiplier)X")
        return true
    }
    func rotateLanes(right: Bool) {
        guard lanes.contains(true) else { return }
        lanes = right ? [lanes[2], lanes[0], lanes[1]] : [lanes[1], lanes[2], lanes[0]]
    }

    // MARK: Time and balls

    func tick(_ dt: TimeInterval, ballsInPlay: Int, live: Bool) {
        guard live else { return }
        if recording != nil { takeAge += dt }
        if jamOn, ballsInPlay == 1 { jamOn = false; stage?.jamEnded(); updateStatus() }
        if phase == .sunrise, ballsInPlay == 1, sunProgress < Self.sunShots {
            phase = .knocking
            knocks = 1
            stage?.sunrisePaused()
            say("STILL DARK. KNOCK AGAIN")
            updateStatus()
        }
        if phase == .evening, joinedCount == 6, !jamOn, ballsInPlay == 1 { startBlackout() }
    }

    func ballLost() {
        if let r = recording, count > 0 { _ = r }               // a take waits for the next ball
        ballsLeft -= 1
        multiplier = 1
        notes = 0
        if ballsLeft <= 0 {
            isGameOver = true
            if !isRobot, score > highScore {
                highScore = score; isNewHighScore = true
                UserDefaults.standard.set(score, forKey: Self.highKey)
            }
            if !isRobot { UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.morningKey) + mornings, forKey: Self.morningKey) }
        } else {
            ball += 1
        }
        updateStatus()
    }

    // MARK: Lamps and words

    /// 0 off, 1 lit (it does something), 2 the thing to shoot now.
    func lamp(_ s: TxShot) -> Int {
        switch phase {
        case .blackout: return fusesFound < fuses.count && fuses[fusesFound] == s ? 2 : 0
        case .knocking: return s == .gale ? 2 : 0
        case .sunrise: return sunLit(s) ? 2 : 0
        case .evening: break
        }
        if s == .scoop, jamLit { return 2 }
        if let r = recording {
            switch r {
            case .bass: if [.ramp, .leftOrbit, .rightOrbit].contains(s) { return 2 }
            case .horn: if count < call.count, call[count] == s { return 2 }
            case .piano: if s == .rightOrbit { return 2 }
            case .bottles: if s == .alley || s == .scoop { return 2 }
            case .cello: if s == .scoop { return 2 }
            default: break
            }
            if jamOn, let n = TxNeighbour.all.first(where: { $0.shot == s }), states[n.part.rawValue] == .joined { return 2 }
            return 0
        }
        if let n = TxNeighbour.all.first(where: { $0.shot == s }) {
            let st = states[n.part.rawValue]
            if n.part != .violin, st == .asleep { return 1 }
            if jamOn, st == .joined { return 2 }
        }
        return 0
    }

    private func say(_ t: String) { banner = t }

    func updateStatus() {
        switch phase {
        case .blackout: status = "FIND THE FUSES \(fusesFound)/3"
        case .knocking: status = "KNOCK AT 3B  \(knocks)/3"
        case .sunrise: status = "UNTIL SUNRISE  \(sunProgress)/\(Self.sunShots)"
        case .evening:
            if let r = recording {
                let n = TxNeighbour.all[r.rawValue]
                if r == .horn, count < call.count {
                    status = "LOU  \(count)/3  \(call[count].place.uppercased())"
                } else {
                    status = "\(n.name.uppercased())  \(min(count, n.goal))/\(n.goal)  \(Self.short[r.rawValue])"
                }
            } else if jamLit {
                status = "JAM SESSION AT THE DUMBWAITER"
            } else if jamOn {
                status = "JAM: SHOOT THE LIT WINDOWS"
            } else if joinedCount == 0 {
                status = "SHOOT A LAMP TO WAKE SOMEONE"
            } else {
                status = "WAKE ANOTHER NEIGHBOUR  \(joinedCount)/6"
            }
        }
    }
    private static let short = ["HIT ANYTHING", "ESCAPE OR LOOPS", "SPIN THE FAN", "HOLD THE BALL", "", "UP ON THE ROOF", ""]

    #if DEBUG
    /// Puts the night in a given state, for pictures and checks.
    func labPose(joined: [TxPart], recording r: TxPart? = nil, count n: Int = 0, phase p: TxPhase = .evening, jam: Bool = false, jamReady: Bool = false,
                 done: Int = 0, score s: Int = 0) {
        for j in joined { states[j.rawValue] = .joined }
        if let r { states[r.rawValue] = .recording; recording = r; count = n }
        if r == .horn { call = [.ramp, .scoop, .rightOrbit] }
        phase = p; jamOn = jam; jamLit = jamReady; score = s
        fuses = [.leftOrbit, .scoop, .rightOrbit]
        if p == .blackout { fusesFound = done } else if p == .knocking { knocks = done } else if p == .sunrise { sunProgress = done }
        updateStatus()
    }
    #endif

    // MARK: Song titles

    static func title(parts: [Int], seed: Int) -> String {
        let a = ["Radiator", "Third Floor", "Kitchen Tap", "Stairwell", "Fire Escape", "Lamplit", "Borrowed Sugar", "Thin Wall", "Laundry Line",
                 "Two A.M.", "Loose Floorboard", "Spare Key", "Cold Tea", "Window Box", "Bus Stop", "Rooftop"]
        let b = ["Waltz", "Blues", "Lullaby", "Shuffle", "Serenade", "Stomp", "Nocturne", "Rag", "Ballad", "Two-Step", "Reprise", "Bounce"]
        let s = abs(seed)
        return "\(a[s % a.count]) \(b[(s / a.count + parts.count) % b.count])"
    }
}
