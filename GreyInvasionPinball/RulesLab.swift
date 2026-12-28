// Pinball Lab: the Rules Lab (debug builds), shared across tables.
// A shot cannon fires a fresh ball straight at a named shot, or drives real physical inputs (plunge, drain,
// nudge, action button), while scripts verify expected banners, forbidden events, table state flags, score
// ranges, multipliers, and ball counts. Supports single scripts, comma-separated lists, or `"all"` in a single
// Simulator launch (resetting cleanly between scripts). Auto-dumps a 5-second 120 Hz FlightRecorder JSON on any
// failure so broken rule steps open straight in `tools/lab_replay.py --html`.
#if DEBUG
import Foundation
import CoreGraphics

enum RulesStep {
    case shot(String)                   // fire the cannon at a shot
    case expect(String)                 // a banner (or "event:<switch>") containing this, within the timeout
    case forbid(String, TimeInterval)   // wait `duration` s and fail if any banner/event since logStart contains this
    case act(String)                    // a host-specific debug action (lightWizard, taxi, kmb1…)
    case wait(TimeInterval)
    case plunge(CGFloat)                // pull & release plunger at power (0...1)
    case drain                          // drop active ball(s) below the drain line (tests saves, bonus, game over)
    case action                         // press the table's Action button (e.g. CHOMP! Inner Tube / Flip-Lock)
    case nudge(Nudge.Direction)         // apply a nudge (repeat to test tilt warning + TILT)
    case markScore                      // snapshot host.rulesLabScore for a later .assertScoreDelta / .assertScoreRange
    case assertScoreDelta(Int)          // verify score increased by at least N since .markScore (or script start)
    /// Exactly this much came in since .markScore: one award, or several that add up to it. Anything else the ball hit on the
    /// way must be one of the small amounts named in `besides` (slings, bumpers, switches); any other points fail it.
    case assertScoreExact(Int, besides: Set<Int> = [])
    case assertScoreRange(ClosedRange<Int>) // verify score delta is within [lo...hi]
    case assertMultiplier(Int)          // verify host.rulesLabMultiplier == expected
    case assertBalls(ClosedRange<Int>)  // verify active ball count is within range (allows brief multiball spawn)
    case assertFlag(String, Bool)       // verify host.rulesLabFlags.contains(flag) == expected
    case assertValue(String, ClosedRange<Int>) // verify host.rulesLabValue(key) (ballsLeft, timers, counters…) is in range
    case assert(String, () -> Bool)     // custom state assertion with a readable label
    /// The table's chance rules draw from this seed from here on (0: the system generator; each script starts from the run's `-lab-seed`, or 0 without one).
    /// Set it right before the shot that draws, so nothing else uses up its numbers.
    case seed(UInt64)
    /// Runs `host.rulesLabTrial(name)` (the table's own rule code) this many times from `seed` and checks each outcome's
    /// share against the documented chance, within 4 standard deviations. An outcome that isn't listed fails, and a
    /// chance of 1 allows no exception. The seed makes the counts the same every run.
    case assertRate(String, seed: UInt64, trials: Int, chances: [String: Double])
}

@MainActor
protocol RulesLabHost: AnyObject {
    var rulesLabBallCount: Int { get }
    var rulesLabScore: Int { get }
    var rulesLabMultiplier: Int { get }
    var rulesLabFlags: Set<String> { get }
    /// Named table state for `.assertValue` (ballsLeft, a mode's seconds left, counters…); nil = unknown key.
    func rulesLabValue(_ key: String) -> Int?
    /// One go at a chance rule for `.assertRate`: sets the state up, runs the rule's own code, names what came out
    /// (nil = unknown trial). It may leave the state changed, so a script does its trials last or resets after them.
    func rulesLabTrial(_ name: String) -> String?
    var rulesLabTableName: String { get }
    var rulesLabBallRadius: CGFloat { get }
    var rulesLabFlippers: [PlayRobotFlipper] { get }
    var rulesLabBalls: [PlayRobotView.Ball] { get }
    var rulesLabIsFinUp: Bool { get }
    var rulesLabFinDebugInfo: String { get }
    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)?
    func rulesLabShouldSkipShot(_ name: String) -> Bool
    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool
    func rulesLabParkBalls()
    func rulesLabAct(_ action: String)
    func rulesLabSetHold(_ hold: Bool)
    func rulesLabPlunge(power: CGFloat) -> Bool
    func rulesLabDrain()
    func rulesLabAction()
    func rulesLabNudge(_ direction: Nudge.Direction)
    /// Resets the table cleanly between scripts when running a multi-script suite (`-ruleslab-script all`).
    func rulesLabResetForNextScript()
}

extension RulesLabHost {
    var rulesLabScore: Int { 0 }
    var rulesLabMultiplier: Int { 1 }
    var rulesLabFlags: Set<String> { [] }
    func rulesLabValue(_ key: String) -> Int? { nil }
    func rulesLabTrial(_ name: String) -> String? { nil }
    var rulesLabTableName: String { "Table" }
    var rulesLabBallRadius: CGFloat { 15 }
    var rulesLabFlippers: [PlayRobotFlipper] { [] }
    var rulesLabBalls: [PlayRobotView.Ball] { [] }
    var rulesLabIsFinUp: Bool { false }
    var rulesLabFinDebugInfo: String { "" }
    func rulesLabShouldSkipShot(_ name: String) -> Bool { false }
    func rulesLabPlunge(power: CGFloat) -> Bool { false }
    func rulesLabDrain() {}
    func rulesLabAction() {}
    func rulesLabNudge(_ direction: Nudge.Direction) {}
    func rulesLabResetForNextScript() {}
}

extension RulesLabHost where Self: PlayLabHost {
    var rulesLabTableName: String { playLabTableName }
    var rulesLabBallRadius: CGFloat { playLabBallRadius }
    var rulesLabFlippers: [PlayRobotFlipper] { playLabFlippers }
}

@MainActor
final class RulesLab {
    let name: String
    let suite: [(name: String, steps: [RulesStep])]
    private unowned let host: RulesLabHost

    private var scriptIndex = 0
    private var index = 0
    private var logLines: [String] = []
    private var logStart = 0
    private var lastShot: String?
    private var lastShotAt: TimeInterval = -10
    private var waitUntil: TimeInterval = 0
    private var expectStart: TimeInterval?
    private var parkAt: TimeInterval?
    private var holdSuspendedUntil: TimeInterval = 0
    private var markedScore = 0
    private var lastScore = 0
    private var watchesScore = false                   // mixes: the score may never fall
    private var awards: [Int] = []                     // every change of the score since .markScore, one a frame
    private var scriptPass = 0
    private var scriptFail = 0
    private var totalPass = 0
    private var totalFail = 0
    private var doneAt: TimeInterval?

    // 5-second 120 Hz flight recorder for auto-dumping failures.
    private let flight = FlightRecorder()
    private let stamp = ISO8601DateFormatter().string(from: Date())
    private var scriptStart: TimeInterval = 0
    private var lastNow: TimeInterval = 0
    private var flightDumpCount = 0

    /// Resolves `"all"`, a comma-separated list (`"calibrate,monsoon"`), or a single script name into a `RulesLab`.
    static func make(host: RulesLabHost, scripts: [String: [RulesStep]], requested: String) -> RulesLab? {
        let trimmed = requested.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("mix") {
            let parts = trimmed.split(separator: ":")
            let suite = mixes(host: host, scripts: scripts, seed: parts.count > 1 ? UInt64(parts[1]) ?? 1 : 1, count: parts.count > 2 ? Int(parts[2]) ?? 12 : 12)
            print("RULES start \(trimmed) (\(suite.count) scripts, \(suite.reduce(0) { $0 + $1.steps.count }) steps)")
            let lab = RulesLab(host: host, name: trimmed, suite: suite)
            lab.watchesScore = true
            return lab
        }
        let names: [String]
        if trimmed.lowercased() == "all" {
            var ordered: [String] = []
            if scripts["calibrate"] != nil { ordered.append("calibrate") }
            ordered += scripts.keys.filter { $0 != "calibrate" }.sorted()
            names = ordered
        } else {
            names = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        guard !names.isEmpty else { return nil }
        var pairs: [(name: String, steps: [RulesStep])] = []
        for n in names {
            guard let steps = scripts[n] else {
                print("RULES no script \(n) (available: \(scripts.keys.sorted().joined(separator: ", ")))")
                return nil
            }
            pairs.append((n, steps))
        }
        let lab = RulesLab(host: host, name: trimmed, suite: pairs)
        let totalSteps = pairs.reduce(0) { $0 + $1.steps.count }
        print("RULES start \(trimmed) (\(pairs.count) script\(pairs.count == 1 ? "" : "s"), \(totalSteps) steps)")
        return lab
    }

    /// Awkward combinations (`-ruleslab-script mix`, `mix:<seed>` or `mix:<seed>:<how many>`): the inputs of two scripts run into each
    /// other, a few of one and then a few of the other, so modes start on top of modes in ways no script was written for. None of
    /// the scripts' own checks hold there, only what must always hold: the score never falls, a ball is in play
    /// or on its way unless the game is over. After each mix comes a new game and an ordinary script with all its checks,
    /// which finds what a messy game leaves behind. The same seed gives the same mixes.
    static func mixes(host: RulesLabHost, scripts: [String: [RulesStep]], seed: UInt64, count: Int) -> [(name: String, steps: [RulesStep])] {
        var rng = LabRNG(seed: seed)
        func inputs(_ steps: [RulesStep]) -> [RulesStep] {
            steps.compactMap { step in
                switch step {
                case .shot(let s): return host.rulesLabCannon(s) == nil ? nil : step      // some are only there in their own mode
                case .action: return step                                                 // no plunges: they need a ball waiting
                case .act(let a): return a.hasPrefix("check:") ? nil : step
                case .wait(let t): return .wait(min(t, 2))
                default: return nil
                }
            }
        }
        // Neon's room scripts ("goA1") run only when the app was started in their room.
        let names = scripts.keys.filter { name in
            name != "calibrate" && !scripts[name]!.contains { if case .act("goA1") = $0 { return true } else { return false } }
        }.sorted()
        let useful = names.filter { inputs(scripts[$0]!).count >= 3 }
        guard useful.count > 1 else { return [] }
        var suite: [(name: String, steps: [RulesStep])] = []
        for i in 0..<count {
            let a = useful.randomElement(using: &rng)!
            let b = useful.filter { $0 != a }.randomElement(using: &rng)!
            var left = [inputs(scripts[a]!), inputs(scripts[b]!)]
            var steps: [RulesStep] = []
            var turn = 0
            while steps.count < 60, !(left[0].isEmpty && left[1].isEmpty) {
                let n = min(left[turn].count, Int.random(in: 2...6, using: &rng))
                steps += left[turn].prefix(n)
                left[turn].removeFirst(n)
                turn = 1 - turn
            }
            steps.append(.wait(12))
            steps.append(.assert("a ball is in play, or the game is over") { [unowned host] in
                if host.rulesLabBallCount > 0 || host.rulesLabFlags.contains("gameOver") { return true }
                print("RULES NOTE no ball; flags: \(host.rulesLabFlags.sorted().joined(separator: ", ")); balls left: \(host.rulesLabValue("ballsLeft").map(String.init) ?? "?")")
                return false
            })
            suite.append(("mix\(i + 1)(\(a)+\(b))", steps))
            let after = names[(i + Int(seed % 1_000)) % names.count]
            suite.append(("after-mix\(i + 1):\(after)", scripts[after]!))
        }
        return suite
    }

    /// Every group of `size` of these ("a+b", sorted), each as likely as the others: for `.assertRate`.
    static func evenGroups(_ names: [String], of size: Int) -> [String: Double] {
        var groups: [[String]] = [[]]
        for n in names.sorted() { groups += groups.filter { $0.count < size }.map { $0 + [n] } }
        let full = groups.filter { $0.count == size }
        return Dictionary(uniqueKeysWithValues: full.map { ($0.joined(separator: "+"), 1 / Double(full.count)) })
    }
    static func evenPairs(_ names: [String]) -> [String: Double] { evenGroups(names, of: 2) }

    init(host: RulesLabHost, name: String, steps: [RulesStep]) {
        self.host = host
        self.name = name
        self.suite = [(name, steps)]
        self.markedScore = host.rulesLabScore
    }

    init(host: RulesLabHost, name: String, suite: [(name: String, steps: [RulesStep])]) {
        self.host = host
        self.name = name
        self.suite = suite
        self.markedScore = host.rulesLabScore
    }

    private var currentScriptName: String {
        scriptIndex < suite.count ? suite[scriptIndex].name : name
    }

    /// The awards left over when some of them add up to exactly `points`; nil if none do, or if one left over isn't `allowed`
    /// (nil: anything may be left over). Prefers the fewest left over.
    static func rest(of awards: [Int], besides points: Int, allowed: Set<Int>? = nil) -> [Int]? {
        let must = awards.filter { !(allowed?.contains($0) ?? true) }, may = awards.filter { allowed?.contains($0) ?? true }
        let need = points - must.reduce(0, +)
        if need == 0, allowed != nil || awards.isEmpty { return may }
        var ways: [Int: [Int]] = [0: []]                   // a sum → the places of the awards that make it
        for (i, a) in may.enumerated() {
            for (sum, used) in ways where ways[sum + a].map({ $0.count < used.count + 1 }) ?? true && ways.count < 20_000 {
                ways[sum + a] = used + [i]
            }
        }
        guard let used = ways[need] else { return nil }
        return may.indices.filter { !used.contains($0) }.map { may[$0] }
    }

    /// "5000, 10 ×3"
    static func list(_ awards: [Int]) -> String {
        Dictionary(grouping: awards, by: { $0 }).sorted { $0.key > $1.key }.map { $1.count > 1 ? "\($0) ×\($1.count)" : "\($0)" }.joined(separator: ", ")
    }

    func log(_ entry: String) {
        logLines.append(entry)
        let kind = entry.hasPrefix("event:") ? "shot" : "banner"
        let text = entry.hasPrefix("event:") ? String(entry.dropFirst(6)) : entry
        flight.recordEvent(t: max(0, lastNow - scriptStart), kind: kind, text: text)
    }

    private func recordFail(_ message: String, now: TimeInterval) {
        print("RULES FAIL \(message)")
        scriptFail += 1
        totalFail += 1
        dumpFailureFlight(stepIndex: index, now: now)
    }

    private func dumpFailureFlight(stepIndex: Int, now: TimeInterval) {
        guard flightDumpCount < 8, !flight.frames.isEmpty else { return }
        flightDumpCount += 1
        let elapsed = max(0, now - scriptStart)
        let reason = "rules-\(currentScriptName)-step\(stepIndex)"
        flight.recordEvent(t: elapsed, kind: "incident", text: reason)
        let fls = host.rulesLabFlippers.map {
            FlightFlipper(name: $0.name, pivot: [Double($0.pivot.x), Double($0.pivot.y)],
                          length: Double($0.length), restAngle: Double($0.restAngle),
                          pointsLeft: $0.pointsLeft, rightButton: $0.rightButton, upper: $0.upper)
        }
        let dump = FlightDump(table: host.rulesLabTableName, date: stamp, skill: "ruleslab", pass: "hz120",
                              gameIndex: scriptIndex + 1, reason: reason, at: (elapsed * 100).rounded() / 100,
                              ballRadius: Double(host.rulesLabBallRadius), flippers: fls,
                              frames: flight.frames, events: flight.events)
        let safeReason = String(reason.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" })
        let stem = LabFiles.fileStem(prefix: "flight", table: host.rulesLabTableName, stamp: stamp)
        let fileName = "\(stem)-\(safeReason)-\(flightDumpCount).json"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(dump) else { return }
        do {
            try FileManager.default.createDirectory(at: LabFiles.folder, withIntermediateDirectories: true)
            let url = LabFiles.folder.appendingPathComponent(fileName)
            try data.write(to: url)
            print("RULES FLIGHT \(url.path)")
        } catch {
            print("RULES FLIGHT save failed: \(error)")
        }
    }

    func update(now: TimeInterval) {
        if scriptStart == 0 { scriptStart = now; LabRandom.seedRules(LabRNG.launchSeed) }
        lastNow = now
        let score = host.rulesLabScore
        if score != lastScore {
            if watchesScore, score < lastScore, scriptIndex < suite.count, suite[scriptIndex].name.hasPrefix("mix") {
                recordFail("[\(currentScriptName)] step \(index): the score fell from \(lastScore) to \(score)", now: now)
            }
            awards.append(score - lastScore)
            lastScore = score
        }
        let holdFlippers = now >= holdSuspendedUntil
        host.rulesLabSetHold(holdFlippers)

        let balls = host.rulesLabBalls
        if !balls.isEmpty {
            flight.recordFrame(t: max(0, now - scriptStart), buttons: holdFlippers ? 3 : 0,
                               mode: "rules:\(currentScriptName)", balls: balls)
        }

        if let park = parkAt, now >= park {
            parkAt = nil
            host.rulesLabParkBalls()
        }
        guard scriptIndex < suite.count else {
            if doneAt == nil {
                doneAt = now
                print("RULES DONE \(name): pass \(totalPass) fail \(totalFail) (\(suite.count) scripts)")
            } else if now - doneAt! > 1 {
                exit(totalFail == 0 ? 0 : 2)
            }
            return
        }
        let current = suite[scriptIndex]
        if index >= current.steps.count {
            if suite.count > 1 {
                print("RULES SCRIPT \(current.name): pass \(scriptPass) fail \(scriptFail)")
            }
            scriptIndex += 1
            if scriptIndex < suite.count {
                // Clean reset for the next script in the suite.
                index = 0
                scriptPass = 0
                scriptFail = 0
                logLines.removeAll()
                logStart = 0
                lastShot = nil
                lastShotAt = now - 10
                expectStart = nil
                parkAt = nil
                holdSuspendedUntil = 0
                scriptStart = now
                flight.reset()
                LabRandom.seedRules(LabRNG.launchSeed)
                host.rulesLabResetForNextScript()
                markedScore = host.rulesLabScore
                lastScore = markedScore
                awards.removeAll()
                waitUntil = now + 0.6
            }
            return
        }

        let step = current.steps[index]
        var expectMet = false
        if case .expect(let t) = step {
            expectMet = logLines[logStart...].contains { $0.contains(t) }
        }
        if now < waitUntil && !expectMet { return }

        let tag = suite.count > 1 ? "[\(current.name)] step \(index)" : "step \(index)"
        switch step {
        case .wait(let t):
            waitUntil = now + t
            index += 1
        case .act(let a):
            logStart = logLines.count
            host.rulesLabAct(a)
            index += 1
        case .plunge(let power):
            logStart = logLines.count
            if host.rulesLabPlunge(power: power) {
                lastShot = String(format: "plunge(%.2f)", Double(power))
                lastShotAt = now
                waitUntil = now + 0.4
                parkAt = now + 2.5
                index += 1
            } else {
                recordFail("\(tag): plunge(\(power)) — no ball on plunger", now: now)
                index += 1
            }
        case .drain:
            logStart = logLines.count
            parkAt = nil
            holdSuspendedUntil = now + 0.4
            host.rulesLabSetHold(false)
            host.rulesLabDrain()
            lastShot = "drain"
            lastShotAt = now
            waitUntil = now + 0.3
            index += 1
        case .action:
            host.rulesLabAction()
            index += 1
        case .nudge(let dir):
            host.rulesLabNudge(dir)
            waitUntil = now + 0.15
            index += 1
        case .markScore:
            markedScore = host.rulesLabScore
            lastScore = markedScore
            awards.removeAll()
            index += 1
        case .assertScoreDelta(let minDelta):
            let delta = host.rulesLabScore - markedScore
            if delta >= minDelta {
                // What else came in, for turning this into .assertScoreExact.
                let rest = Self.rest(of: awards, besides: minDelta).map { $0.isEmpty ? "exact" : "besides: \(Self.list($0))" }
                print("RULES PASS \(tag): score +\(delta) >= +\(minDelta) (\(rest ?? "no awards add up to it: \(Self.list(awards))"))")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): score +\(delta) < +\(minDelta)", now: now)
            }
            index += 1
        case .assertScoreExact(let points, let besides):
            let rest = Self.rest(of: awards, besides: points, allowed: besides)
            if let rest {
                print("RULES PASS \(tag): score exactly +\(points)\(rest.isEmpty ? "" : " (and small change: \(Self.list(rest)))")")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): score not exactly +\(points): got \(Self.list(awards))", now: now)
            }
            index += 1
        case .assertScoreRange(let range):
            let delta = host.rulesLabScore - markedScore
            if range.contains(delta) {
                print("RULES PASS \(tag): score +\(delta) in \(range.lowerBound)...\(range.upperBound)")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): score +\(delta) not in \(range.lowerBound)...\(range.upperBound)", now: now)
            }
            index += 1
        case .assertMultiplier(let expected):
            let actual = host.rulesLabMultiplier
            if actual == expected {
                print("RULES PASS \(tag): multiplier \(actual)x")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): multiplier \(actual)x != expected \(expected)x", now: now)
            }
            index += 1
        case .assertBalls(let range):
            let count = host.rulesLabBallCount
            if range.contains(count) {
                print("RULES PASS \(tag): balls \(count) in \(range.lowerBound)...\(range.upperBound)")
                scriptPass += 1; totalPass += 1
                expectStart = nil
                index += 1
            } else {
                if expectStart == nil { expectStart = now }
                if now - expectStart! > 2.5 {
                    recordFail("\(tag): balls \(count) not in \(range.lowerBound)...\(range.upperBound)", now: now)
                    expectStart = nil
                    index += 1
                }
            }
        case .assertFlag(let flag, let expected):
            let actual = host.rulesLabFlags.contains(flag)
            if actual == expected {
                print("RULES PASS \(tag): flag \(flag) == \(expected)")
                scriptPass += 1; totalPass += 1
                expectStart = nil
                index += 1
            } else {
                if expectStart == nil { expectStart = now }
                if now - expectStart! > 1.0 {
                    let active = host.rulesLabFlags.sorted().joined(separator: ", ")
                    recordFail("\(tag): flag \(flag) was \(actual), expected \(expected) (flags: [\(active)])", now: now)
                    expectStart = nil
                    index += 1
                }
            }
        case .assertValue(let key, let range):
            if let value = host.rulesLabValue(key), range.contains(value) {
                print("RULES PASS \(tag): \(key) \(value) in \(range.lowerBound)...\(range.upperBound)")
                scriptPass += 1; totalPass += 1
                expectStart = nil
                index += 1
            } else {
                if expectStart == nil { expectStart = now }
                if now - expectStart! > 1.0 {
                    let shown = host.rulesLabValue(key).map(String.init) ?? "nil (unknown key)"
                    recordFail("\(tag): \(key) \(shown) not in \(range.lowerBound)...\(range.upperBound)", now: now)
                    expectStart = nil
                    index += 1
                }
            }
        case .assert(let label, let predicate):
            if predicate() {
                print("RULES PASS \(tag): assert(\(label))")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): assert(\(label))", now: now)
            }
            index += 1
        case .seed(let seed):
            LabRandom.seedRules(seed == 0 ? nil : seed)
            index += 1
        case .assertRate(let name, let seed, let trials, let chances):
            var seen: [String: Int] = [:]
            LabRandom.seeded(seed) {
                for _ in 0..<trials { seen[host.rulesLabTrial(name) ?? "nil (unknown trial)", default: 0] += 1 }
            }
            var wrong = seen.keys.filter { chances[$0] == nil }.sorted().map { "\($0) ×\(seen[$0]!) not expected" }
            var shown: [String] = []
            for (outcome, chance) in chances.sorted(by: { $0.key < $1.key }) {
                let share = Double(seen[outcome] ?? 0) / Double(trials)
                let slack = 4 * (chance * (1 - chance) / Double(trials)).squareRoot()
                shown.append(String(format: "%@ %.1f%% (%.1f%%)", outcome, share * 100, chance * 100))
                if abs(share - chance) > slack + 1e-9 {
                    wrong.append(String(format: "%@ %.2f%%, expected %.2f ± %.2f%%", outcome, share * 100, chance * 100, slack * 100))
                }
            }
            if wrong.isEmpty {
                print("RULES PASS \(tag): \(name) ×\(trials): \(shown.joined(separator: ", "))")
                scriptPass += 1; totalPass += 1
            } else {
                recordFail("\(tag): \(name) ×\(trials): \(wrong.joined(separator: "; "))", now: now)
            }
            index += 1
        case .forbid(let text, let duration):
            if expectStart == nil { expectStart = now }
            if logLines[logStart...].contains(where: { $0.contains(text) }) {
                let seen = logLines[logStart...].suffix(6).joined(separator: " | ")
                recordFail("\(tag): forbade \"\(text)\" — saw: \(seen)", now: now)
                expectStart = nil
                index += 1
            } else if now - expectStart! >= duration {
                print("RULES PASS \(tag): forbade \"\(text)\" (\(String(format: "%.1f", duration))s clean)")
                scriptPass += 1; totalPass += 1
                expectStart = nil
                index += 1
            }
        case .shot(let shotName):
            if let pk = parkAt, now < pk { return }
            if now - lastShotAt < 1.6 { return }
            let mixed = watchesScore && current.name.hasPrefix("mix")      // a mix may ask for a shot that isn't there just now
            if mixed, host.rulesLabCannon(shotName) == nil || (shotName == "fin" && !host.rulesLabIsFinUp) {
                index += 1
                return
            }
            if shotName == "fin", !host.rulesLabIsFinUp {
                if expectStart == nil { expectStart = now }
                if now - expectStart! < 8 { return }
                recordFail("\(tag): the fin never came up — \(host.rulesLabFinDebugInfo)", now: now)
                expectStart = nil
                index += 1
                return
            }
            expectStart = nil
            if host.rulesLabShouldSkipShot(shotName) {
                index += 1
                return
            }
            guard let cannon = host.rulesLabCannon(shotName) else {
                recordFail("\(tag): no cannon for \(shotName)", now: now)
                index += 1
                return
            }
            if host.rulesLabBallCount > 3 { host.rulesLabParkBalls() }
            guard host.rulesLabFireShot(at: cannon.0, velocity: cannon.1) else { return }
            logStart = logLines.count
            waitUntil = now + 0.4
            lastShot = shotName
            lastShotAt = now
            parkAt = now + 1.5
            index += 1
        case .expect(let text):
            if expectStart == nil { expectStart = now }
            if logLines[logStart...].contains(where: { $0.contains(text) }) {
                print("RULES PASS \(tag): \(lastShot ?? "-") → \"\(text)\"")
                scriptPass += 1; totalPass += 1
                if parkAt != nil {
                    parkAt = nil
                    host.rulesLabParkBalls()
                }
            } else if now - expectStart! > 4 {
                let seen = logLines[logStart...].suffix(6).joined(separator: " | ")
                recordFail("\(tag): \(lastShot ?? "-") → \"\(text)\" — saw: \(seen)", now: now)
            } else {
                return
            }
            expectStart = nil
            index += 1
        }
    }
}
#endif
