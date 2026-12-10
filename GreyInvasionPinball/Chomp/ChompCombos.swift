// ChompCombos.swift — Table 07 CHOMP! M6 v20: the seven CHARACTER COMBOS (the real Jaws character combos).
//
// Rulesheet (Jaws 1.01, Pro shots): seven shot sequences, each named for a character; single-ball play only. Each
// combo collected pays more than the last (5M, then +5M per combo collected); each combo collected the first time
// adds +250K to the start of every later Mayor Meltdown and to the boost its closed beach gives. Our names come from
// the plan (the Chief, Finch, Salty, the Mayor, Biscuit, Grandma, the Goat); the sequences are the real ones.
// Placeholders (p): 5 s between one step and the next (the rulesheet gives no window), progress lost with the ball.

import Foundation

final class ChompCombos {
    struct Combo {
        let name: String
        let steps: [String]            // lab event names
    }

    static let all: [Combo] = [
        Combo(name: "GRANDMA'S MIDNIGHT DIP", steps: ["leftLoop", "rightRamp", "centerRamp"]),          // Chrissie
        Combo(name: "BISCUIT'S BIG ESCAPE", steps: ["waveRamp", "harpoonGate"]),                       // Pipit
        Combo(name: "FINCH ON A RAFT", steps: ["rightRamp", "centerRamp", "reel", "harpoonGate"]),       // Alex Kintner
        Combo(name: "THE CHIEF'S FLOATIES", steps: ["centerRamp", "rightRamp", "leftLoop"]),            // Ben Gardner
        Combo(name: "THE MAYOR'S PHOTO OP", steps: ["reel", "harpoonGate", "buoy"]),                    // Scout Leader
        Combo(name: "SALTY'S TALL TALE", steps: ["reel", "harpoonGate", "boat"]),                       // Quint
        Combo(name: "THE GOAT", steps: ["centerRamp", "rightRamp", "chumBucket"]),                     // the goat
    ]
    static let stepSeconds: TimeInterval = 5          // p
    static let firstValue = 5_000_000
    static let valueStep = 5_000_000
    static let beachBonusPerCombo = 250_000

    private var progress = [Int](repeating: 0, count: ChompCombos.all.count)
    private var lastStepAt = [TimeInterval](repeating: -100, count: ChompCombos.all.count)
    private(set) var collected = 0                    // combos collected this game (sets the value)
    private(set) var unique: Set<Int> = []            // which ones (each first time: +250K to the beaches)

    var nextValue: Int { Self.firstValue + Self.valueStep * collected }

    /// The combo awards a step pays: (points, banner, first time?) per combo finished by this shot.
    struct Award { let points: Int; let banner: String; let firstTime: Bool }

    /// A major shot in single-ball play. Every combo whose next step this is moves on (in time); one that wanted a
    /// different shot starts over (from this shot if it's its first step).
    func shot(_ name: String, now: TimeInterval) -> [Award] {
        guard Self.all.contains(where: { $0.steps.contains(name) }) else { return [] }   // not a combo shot: no effect
        var awards: [Award] = []
        for (i, c) in Self.all.enumerated() {
            let p = progress[i]
            let inTime = p == 0 || now - lastStepAt[i] <= Self.stepSeconds
            if p > 0, inTime, c.steps[p] == name {
                progress[i] = p + 1
                lastStepAt[i] = now
                if progress[i] == c.steps.count {
                    progress[i] = 0
                    let value = nextValue
                    collected += 1
                    let first = unique.insert(i).inserted
                    awards.append(Award(points: value, banner: "\(c.name) · \(ChompCameos.millions(value))", firstTime: first))
                }
            } else if c.steps[0] == name {
                progress[i] = 1
                lastStepAt[i] = now
            } else {
                progress[i] = 0
            }
        }
        return awards
    }

    /// The next step of the combo furthest along (for the status line / the robot), nil if none is in progress.
    func furthest(now: TimeInterval) -> (combo: Combo, next: String, left: TimeInterval)? {
        var best: (Int, Int)? = nil
        for (i, p) in progress.enumerated() where p > 0 && now - lastStepAt[i] <= Self.stepSeconds {
            if best == nil || p > best!.1 { best = (i, p) }
        }
        guard let (i, p) = best else { return nil }
        return (Self.all[i], Self.all[i].steps[p], Self.stepSeconds - (now - lastStepAt[i]))
    }

    var debugProgress: String { progress.map(String.init).joined(separator: ",") }

    func ballEnded() { progress = progress.map { _ in 0 } }

    func newGame() { ballEnded(); collected = 0; unique = [] }
}
