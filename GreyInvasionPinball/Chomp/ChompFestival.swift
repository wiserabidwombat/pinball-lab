// Pinball Lab Table 07 (CHOMP!), M6 v13: SANDCASTLE FESTIVAL FIREWORKS — the real table's 4th of July mini-wizard mode,
// renamed (the plan). Pure rules: the scene feeds it switches and time; it plays alone (single ball).
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com): play all five shark encounters (our cameos), then
// shoot the center ramp; "Keep all five beaches open before it's too late!" — each of the five encounter-start shots
// runs on a timer shown by the inserts in front of it; once its beach-closed insert lights, that shot can't be made;
// shooting a lit shot collects a firework and moves that shot's inserts back by 1; each firework adds 150K to SUPER
// CELEBRATION's jackpots; at 25 fireworks the boat lights a super jackpot that reopens one closed beach, its multiplier
// rising with the open beaches; repeated shots (after the third in a row) deactivate that beach until another shot or
// the boat is made; the harpoon lane resets all beach timers; Fish Finder (Fish Phone) targets add fireworks without
// moving inserts; it ends when all five beaches are closed. Not given (p): the timer (an insert every 8 s, 4 inserts to
// close), the points (1M a firework, the super 10M × open beaches), a super every 25 fireworks, once per game, ends
// with the ball; the encounter challenges that follow come next round.
import Foundation

@MainActor
final class ChompFestival {
    enum Effect {
        case score(Int, String?)
        case note(String)
        case started
        case ended(fireworks: Int)
    }

    static let title = "SANDCASTLE FESTIVAL FIREWORKS"
    static let stepSeconds: TimeInterval = 8
    static let closeAt = 4
    static let fireworkValue = 1_000_000
    static let superEvery = 25
    static let superBase = 10_000_000

    private(set) var active = false
    private(set) var played = false
    private(set) var fireworks = 0
    private(set) var level: [ChompShot: Int] = [:]          // inserts lit toward closing (closeAt = closed)
    private var clock: [ChompShot: TimeInterval] = [:]
    private(set) var superLit = false
    private var nextSuperAt = superEvery
    private var lastShot: ChompShot?
    private var repeatCount = 0
    private(set) var stuck: ChompShot?
    #if DEBUG
    var debugQualified = false
    #endif

    func newGame() {
        active = false; played = false; fireworks = 0; level = [:]; clock = [:]; superLit = false
        nextSuperAt = Self.superEvery; lastShot = nil; repeatCount = 0; stuck = nil
        #if DEBUG
        debugQualified = false                       // the Rules Lab's flag is per game
        #endif
    }

    private func isOpen(_ s: ChompShot) -> Bool { (level[s] ?? Self.closeAt) < Self.closeAt }
    var openCount: Int { ChompShot.beach.filter(isOpen).count }

    func start() -> [Effect] {
        guard !active, !played else { return [] }
        active = true
        played = true
        for s in ChompShot.beach { level[s] = 0; clock[s] = Self.stepSeconds }
        superLit = false
        lastShot = nil; repeatCount = 0; stuck = nil
        return [.started, .score(0, "\(Self.title) · KEEP THE BEACHES OPEN!")]
    }

    private func firework(moveBack shot: ChompShot?) -> [Effect] {
        fireworks += 1
        if let s = shot { level[s] = max(0, (level[s] ?? 0) - 1); clock[s] = Self.stepSeconds }
        var fx: [Effect] = [.score(Self.fireworkValue, "FIREWORK \(fireworks)")]
        if fireworks >= nextSuperAt, !superLit {
            superLit = true
            nextSuperAt += Self.superEvery
            fx.append(.note("FESTIVAL SUPER JACKPOT LIT · THE BOAT"))
        }
        return fx
    }

    func event(_ name: String) -> [Effect] {
        guard active else { return [] }
        if name == "fishPhone" { return firework(moveBack: nil) }
        if name == "harpoonGate" {
            for s in ChompShot.beach where isOpen(s) { clock[s] = Self.stepSeconds }
            return [.note("FESTIVAL TIMERS RESET")]
        }
        guard let shot = ChompShot(rawValue: name) else { return [] }
        if shot == .boat {
            stuck = nil; lastShot = nil; repeatCount = 0
            guard superLit else { return [] }
            superLit = false
            let open = openCount
            let pay = Self.superBase * max(1, open)
            var fx: [Effect] = [.score(pay, "FESTIVAL SUPER JACKPOT · \(ChompCameos.millions(pay))")]
            if let closed = ChompShot.beach.first(where: { !isOpen($0) }) {
                level[closed] = 0
                clock[closed] = Self.stepSeconds
                fx.append(.note("\(closed.label) REOPENED"))
            }
            return fx
        }
        guard ChompShot.beach.contains(shot) else { return [] }
        if shot == lastShot { repeatCount += 1 } else { lastShot = shot; repeatCount = 1; stuck = nil }
        if repeatCount > 3 {                                     // "after the third in a row"
            stuck = shot
            return [.note("\(shot.label) WORN OUT · SHOOT ANOTHER BEACH")]
        }
        guard isOpen(shot) else { return [] }
        return firework(moveBack: shot)
    }

    func tick(dt: TimeInterval) -> [Effect] {
        guard active else { return [] }
        var fx: [Effect] = []
        for s in ChompShot.beach where isOpen(s) {
            clock[s, default: Self.stepSeconds] -= dt
            if (clock[s] ?? 0) <= 0 {
                clock[s] = Self.stepSeconds
                level[s, default: 0] += 1
                if !isOpen(s) { fx.append(.note("\(s.label) CLOSED")) }
            }
        }
        if openCount == 0 { fx += end() }
        return fx
    }

    func end() -> [Effect] {
        guard active else { return [] }
        active = false
        superLit = false
        return [.score(0, "FESTIVAL OVER · \(fireworks) FIREWORKS"), .ended(fireworks: fireworks)]
    }

    enum Lamp { case off, safe, warn, danger, superJackpot }
    func lamp(_ s: ChompShot) -> Lamp {
        guard active else { return .off }
        if s == .boat { return superLit ? .superJackpot : .off }
        guard ChompShot.beach.contains(s), isOpen(s) else { return .off }
        switch level[s] ?? 0 {
        case 0, 1: return .safe
        case 2: return .warn
        default: return .danger
        }
    }

    func statusText() -> String? {
        guard active else { return nil }
        let sj = superLit ? " · SUPER AT THE BOAT" : " · SUPER AT \(nextSuperAt)"
        return "FESTIVAL · \(fireworks) FIREWORKS · \(openCount) BEACHES OPEN" + sj
    }

    #if DEBUG
    func debugFireworks(_ n: Int) { fireworks = n }
    #endif
}
