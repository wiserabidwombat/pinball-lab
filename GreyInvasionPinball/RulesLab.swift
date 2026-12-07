// Pinball Lab: the Rules Lab (debug builds), shared across tables.
// A shot cannon fires a fresh ball straight at a named shot, a script checks that the expected banners or switch
// events follow, and between shots the ball is parked on a raised flipper so it can't drain while rule timers keep
// running. Prints `RULES PASS|FAIL …` lines and a summary, then quits.
#if DEBUG
import Foundation
import CoreGraphics

enum RulesStep {
    case shot(String)          // fire the cannon at a shot
    case expect(String)        // a banner (or "event:<switch>") containing this, within the timeout
    case act(String)           // a host-specific debug action (lightWizard, taxi, kmb1…)
    case wait(TimeInterval)
}

@MainActor
protocol RulesLabHost: AnyObject {
    var rulesLabBallCount: Int { get }
    var rulesLabIsFinUp: Bool { get }
    var rulesLabFinDebugInfo: String { get }
    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)?
    func rulesLabShouldSkipShot(_ name: String) -> Bool
    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool
    func rulesLabParkBalls()
    func rulesLabAct(_ action: String)
    func rulesLabSetHold(_ hold: Bool)
}

extension RulesLabHost {
    var rulesLabIsFinUp: Bool { false }
    var rulesLabFinDebugInfo: String { "" }
    func rulesLabShouldSkipShot(_ name: String) -> Bool { false }
}

@MainActor
final class RulesLab {
    let name: String
    let steps: [RulesStep]
    private unowned let host: RulesLabHost

    private var index = 0
    private var logLines: [String] = []
    private var logStart = 0
    private var lastShot: String?
    private var lastShotAt: TimeInterval = -10
    private var waitUntil: TimeInterval = 0
    private var expectStart: TimeInterval?
    private var parkAt: TimeInterval?
    private var pass = 0
    private var fail = 0
    private var doneAt: TimeInterval?

    init(host: RulesLabHost, name: String, steps: [RulesStep]) {
        self.host = host
        self.name = name
        self.steps = steps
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
        guard index < steps.count else {
            if doneAt == nil {
                doneAt = now
                print("RULES DONE \(name): pass \(pass) fail \(fail)")
            } else if now - doneAt! > 1 {
                exit(fail == 0 ? 0 : 2)
            }
            return
        }
        let step = steps[index]
        var expectMet = false
        if case .expect(let t) = step {
            expectMet = logLines[logStart...].contains { $0.contains(t) }
        }
        if now < waitUntil && !expectMet { return }

        switch step {
        case .wait(let t):
            waitUntil = now + t
            index += 1
        case .act(let a):
            logStart = logLines.count
            host.rulesLabAct(a)
            index += 1
        case .shot(let shotName):
            if let pk = parkAt, now < pk { return }
            if now - lastShotAt < 1.6 { return }
            if shotName == "fin", !host.rulesLabIsFinUp {
                if expectStart == nil { expectStart = now }
                if now - expectStart! < 8 { return }
                print("RULES FAIL step \(index): the fin never came up — \(host.rulesLabFinDebugInfo)")
                fail += 1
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
                print("RULES FAIL step \(index): no cannon for \(shotName)")
                fail += 1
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
                print("RULES PASS step \(index): \(lastShot ?? "-") → \"\(text)\"")
                pass += 1
                if parkAt != nil {
                    parkAt = nil
                    host.rulesLabParkBalls()
                }
            } else if now - expectStart! > 4 {
                let seen = logLines[logStart...].suffix(6).joined(separator: " | ")
                print("RULES FAIL step \(index): \(lastShot ?? "-") → \"\(text)\" — saw: \(seen)")
                fail += 1
            } else {
                return
            }
            expectStart = nil
            index += 1
        }
    }
}
#endif
