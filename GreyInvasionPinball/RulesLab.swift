// Pinball Lab: the Rules Lab (debug builds), shared across tables.
// A shot cannon fires a fresh ball straight at a named shot, a script checks that the expected banners, switch
// events, or state assertions follow, and between shots the ball is parked on a raised flipper so it can't drain
// while rule timers keep running. Supports single scripts, comma-separated lists, or `"all"` in a single Simulator
// launch (resetting the table between scripts). Prints `RULES PASS|FAIL …`, `RULES SCRIPT …`, and `RULES DONE …`,
// then quits.
#if DEBUG
import Foundation
import CoreGraphics

enum RulesStep {
    case shot(String)                   // fire the cannon at a shot
    case expect(String)                 // a banner (or "event:<switch>") containing this, within the timeout
    case act(String)                    // a host-specific debug action (lightWizard, taxi, kmb1…)
    case wait(TimeInterval)
    case markScore                      // snapshot host.rulesLabScore for a later .assertScoreDelta
    case assertScoreDelta(Int)          // verify score increased by at least N since .markScore (or script start)
    case assertBalls(ClosedRange<Int>)  // verify active ball count is within range (allows brief multiball spawn)
    case assert(String, () -> Bool)     // custom state assertion with a readable label
}

@MainActor
protocol RulesLabHost: AnyObject {
    var rulesLabBallCount: Int { get }
    var rulesLabScore: Int { get }
    var rulesLabIsFinUp: Bool { get }
    var rulesLabFinDebugInfo: String { get }
    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)?
    func rulesLabShouldSkipShot(_ name: String) -> Bool
    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool
    func rulesLabParkBalls()
    func rulesLabAct(_ action: String)
    func rulesLabSetHold(_ hold: Bool)
    /// Resets the table cleanly between scripts when running a multi-script suite (`-ruleslab-script all`).
    func rulesLabResetForNextScript()
}

extension RulesLabHost {
    var rulesLabScore: Int { 0 }
    var rulesLabIsFinUp: Bool { false }
    var rulesLabFinDebugInfo: String { "" }
    func rulesLabShouldSkipShot(_ name: String) -> Bool { false }
    func rulesLabResetForNextScript() {}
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
    private var markedScore = 0
    private var scriptPass = 0
    private var scriptFail = 0
    private var totalPass = 0
    private var totalFail = 0
    private var doneAt: TimeInterval?

    /// Resolves `"all"`, a comma-separated list (`"calibrate,monsoon"`), or a single script name into a `RulesLab`.
    static func make(host: RulesLabHost, scripts: [String: [RulesStep]], requested: String) -> RulesLab? {
        let trimmed = requested.trimmingCharacters(in: .whitespacesAndNewlines)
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

    func log(_ entry: String) {
        logLines.append(entry)
    }

    func update(now: TimeInterval) {
        host.rulesLabSetHold(true)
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
                host.rulesLabResetForNextScript()
                markedScore = host.rulesLabScore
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
        case .markScore:
            markedScore = host.rulesLabScore
            index += 1
        case .assertScoreDelta(let minDelta):
            let delta = host.rulesLabScore - markedScore
            if delta >= minDelta {
                print("RULES PASS \(tag): score +\(delta) >= +\(minDelta)")
                scriptPass += 1; totalPass += 1
            } else {
                print("RULES FAIL \(tag): score +\(delta) < +\(minDelta)")
                scriptFail += 1; totalFail += 1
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
                    print("RULES FAIL \(tag): balls \(count) not in \(range.lowerBound)...\(range.upperBound)")
                    scriptFail += 1; totalFail += 1
                    expectStart = nil
                    index += 1
                }
            }
        case .assert(let label, let predicate):
            if predicate() {
                print("RULES PASS \(tag): assert(\(label))")
                scriptPass += 1; totalPass += 1
            } else {
                print("RULES FAIL \(tag): assert(\(label))")
                scriptFail += 1; totalFail += 1
            }
            index += 1
        case .shot(let shotName):
            if let pk = parkAt, now < pk { return }
            if now - lastShotAt < 1.6 { return }
            if shotName == "fin", !host.rulesLabIsFinUp {
                if expectStart == nil { expectStart = now }
                if now - expectStart! < 8 { return }
                print("RULES FAIL \(tag): the fin never came up — \(host.rulesLabFinDebugInfo)")
                scriptFail += 1; totalFail += 1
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
                print("RULES FAIL \(tag): no cannon for \(shotName)")
                scriptFail += 1; totalFail += 1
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
                print("RULES FAIL \(tag): \(lastShot ?? "-") → \"\(text)\" — saw: \(seen)")
                scriptFail += 1; totalFail += 1
            } else {
                return
            }
            expectStart = nil
            index += 1
        }
    }
}
#endif
