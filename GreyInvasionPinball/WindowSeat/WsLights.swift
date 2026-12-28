// Window Seat: the lighting. Every lamp in the machine has a colour and a strength here, sixty times a second or more;
// WsRenderer adds up the pictures. What the rules know is what the lamps show.
import Foundation
import simd

@MainActor
final class WsLights {
    typealias C = SIMD3<Float>
    static let hue: [C] = [C(1.0, 0.58, 0.16), C(1.0, 0.34, 0.36), C(0.52, 0.30, 1.0), C(0.42, 0.90, 0.26), C(0.18, 0.70, 1.0), C(1.0, 0.22, 0.12)]
    static let warm = C(1.0, 0.66, 0.34), night = C(0.60, 0.62, 0.70), white = C(1.0, 0.85, 0.62)
    static let red = C(1.0, 0.13, 0.08), amber = C(1.0, 0.52, 0.12), green = C(0.35, 1.0, 0.35), ice = C(0.40, 0.70, 1.0), mint = C(0.30, 1.0, 0.80)

    var picture = WsPicture()
    private var now: [String: C] = [:]
    private var kick: [String: C] = [:]                      // flashes, fading
    private var t: Double = 0
    private var shown = 0.0
    private var bolt = 0.0, nextBolt = 0.0, boltSeed = 0
    private var beat = [Double](repeating: 0, count: 6), dying: [Int: Double] = [:]
    private var said: (String, String) = ("", ""), saidUntil = -1.0
    /// One frame's worth of what the table looks like.
    struct Table { var game: WsGame; var attract: Bool; var ballSave: Bool; var waiting: Bool; var skillLane: Int?; var ballAt: SIMD2<Float>?; var phoneBusy: Bool; var bonus: (String, String)? }

    func say(_ a: String, _ b: String, _ s: Double) { said = (a, b); saidUntil = t + s }
    func hush() { saidUntil = -1 }
    func flash(_ n: String, _ c: C) { let c = LessFlashing.on ? c * 0.25 : c; kick[n, default: .zero] = simd_max(kick[n] ?? .zero, c) }
    func flashAll(_ c: C) { for n in ["gi", "gi2", "desk"] { flash(n, c) } }
    func thunder() { bolt = 1; boltSeed += 1 }
    /// A window going dark: the bulb flickers first.
    func goodnight(_ i: Int) { dying[i] = t }
    func reset() { dying = [:]; kick = [:]; bolt = 0; saidUntil = -1 }
    func jumpScore(_ n: Int) { shown = Double(n) }
    /// Pictures: everything at its final brightness at once.
    func settle(_ s: Table) { for _ in 0..<90 { step(1.0 / 30, s) }; bolt = 0 }

    private func blink(_ hz: Double, _ duty: Double = 0.5) -> Bool { (t * (LessFlashing.on ? min(hz / 2, 2.5) : hz)).truncatingRemainder(dividingBy: 1) < duty }
    private func breathe(_ hz: Double, _ low: Float = 0.45) -> Float { low + (1 - low) * Float(0.5 + 0.5 * sin(t * hz * 2 * .pi)) }

    func step(_ dt: Double, _ s: Table) {
        t += dt
        let g = s.game
        var want: [String: C] = [:]
        var room = C(repeating: 0.6), torch: Float = 0
        let visitor = g.mode == .visitor && !s.attract
        // the room
        want["amb"] = Self.night; want["gi"] = Self.warm * 1.5; want["gi2"] = Self.warm * 1.5
        want["desk"] = C(0.50, 0.37, 0.24); want["sign"] = C(1.0, 0.12, 0.10); want["reel"] = C(1.0, 0.80, 0.55)
        for i in 0..<3 { want["b\(i)"] = C(1.0, 0.50, 0.20) * (0.55 + 0.45 * Float(g.heat) / Float(WsGame.hitsPerBar * WsGame.bars)) }
        want["ph"] = C(1.0, 0.85, 0.60) * 0.5
        if s.attract { attract(&want) } else {
            // who's still up
            for i in 0..<6 {
                let on = g.suspects.contains(i)
                var c = on ? Self.hue[i] : Self.hue[i] * 0.02
                if on, g.blind == i { c = Self.hue[i] * 0.14 }
                if let at = dying[i] { let u = t - at; if u < 0.9 { c = Self.hue[i] * (blink(9 + 6 * u, 0.55 - 0.3 * u) ? 1.2 : 0.1) } else { dying[i] = nil } }
                if visitor { c *= 0.35 }
                if g.mode == .arrest { c = i == g.culprit ? Self.red * (blink(3) ? 1.6 : 0.5) : c * 0.5 + Self.hue[i] * 0.25 }
                if g.mode == .block { c = Self.hue[i] * (g.lit.contains(i) ? 1.1 : 0.04) }
                want["w\(i)"] = c
                let arrow = "arrow\(i < 3 ? i : i + 1)", ring = "ring\(i < 3 ? i : i + 1)"
                switch g.mode {
                case .watching: if on, g.blind != i { want[arrow] = Self.hue[i] * breathe(0.9); want[ring] = Self.white * 0.5 }
                case .naming: if on { want[arrow] = blink(3.2) ? Self.hue[i] * 1.5 : .zero; want[ring] = Self.white * (blink(3.2) ? 1 : 0.2) }
                case .visitor: if g.lit.contains(i) { want[arrow] = Self.white * (blink(2.6) ? 1.5 : 0.25) }
                case .arrest: if g.lit.contains(i) { want[arrow] = blink(4, 0.6) ? Self.amber * 1.4 : .zero; want[ring] = Self.amber * 0.8 }
                case .storm: want[arrow] = (on ? Self.hue[i] * 1.2 : Self.ice * 0.6) * (blink(3.4, 0.6) ? 1 : 0.15)
                case .block: if g.lit.contains(i) { want[arrow] = Self.hue[i] * (blink(3.6, 0.6) ? 1.5 : 0.2); want[ring] = Self.hue[i] }
                }
            }
            // the telephone
            if g.superReady { want["arrow3"] = Self.white * (blink(5) ? 1.8 : 0.1); want["ring3"] = Self.amber; want["ph"] = Self.white * (blink(5) ? 4 : 0.5) }
            else if g.canCall { want["arrow3"] = Self.white * (blink(2.4, 0.6) ? 1.4 : 0.1); want["ring3"] = Self.amber; want["ph"] = Self.white * (blink(2.4, 0.6) ? 3 : 0.8) }
            else if g.operatorReady || g.extraLit { want["ring3"] = g.extraLit ? Self.red * (blink(3) ? 1.4 : 0.3) : Self.amber * 0.9 }
            if s.phoneBusy { want["ph"] = Self.white * (blink(7) ? 5 : 1) }
            // footsteps: how much they've noticed; or someone on their way up
            for k in 0..<8 {
                if visitor { let near = Int((1 - g.timeLeft / 32) * 8); want["step\(k)"] = k <= near ? Self.red * (k == near ? (blink(4) ? 2 : 0.3) : 0.9) : .zero }
                else if k < g.suspicion { want["step\(k)"] = Self.red * (g.suspicion >= 6 && !blink(2.2, 0.6) ? 0.35 : 1.1) }
            }
            for i in 0..<3 {
                want["shh\(i)"] = g.shushed[i] ? Self.mint : (g.suspicion >= 3 || visitor) && blink(1.6) ? Self.mint * 0.7 : .zero
                want["eye\(i)"] = s.skillLane == i ? Self.amber * (blink(4) ? 1.5 : 0.1) : g.eyes[i] ? Self.amber : .zero
                want["case\(i)"] = i < g.solvedThisRound ? Self.amber : i == g.solvedThisRound && g.canCall && blink(1.2) ? Self.amber * 0.5 : .zero
            }
            for k in 0..<4 where g.multiplier >= k + 2 { want["mult\(k)"] = Self.ice }
            let bar = g.heat / WsGame.hitsPerBar
            for k in 0..<5 {
                let c = simd_mix(Self.amber, Self.red, C(repeating: Float(k) / 4))
                want["heat\(k)"] = g.mode == .storm ? Self.ice * (blink(3 + Double(k)) ? 1 : 0.1) : k < bar || g.stormReady ? c : k == bar && blink(1.5) ? c * 0.5 : .zero
            }
            if g.kicks[0] { want["kick"] = Self.green }
            if g.kicks[1] { want["kickR"] = Self.green }
            if s.ballSave { want["again"] = Self.red * (blink(3.2) ? 1.2 : 0.15) } else if g.extraBalls > 0 { want["again"] = Self.red }
            // the mood
            switch g.mode {
            case .watching: if g.canCall { want["gi"]! *= 0.8 }
            case .naming:
                for n in ["gi", "gi2"] { want[n]! *= 0.35 }
                want["desk"]! *= 0.3; room *= 0.6
            case .visitor:
                // every light's out but the torch in your hand
                for n in ["gi", "gi2", "desk", "reel"] { want[n] = .zero }
                want["reel"] = C(1, 0.8, 0.55) * 0.12; want["sign"] = C(1, 0.12, 0.1) * 0.15
                want["amb"] = C(0.10, 0.12, 0.17); for i in 0..<3 { want["b\(i)"] = .zero }
                if g.visitorDone > 0 { want["gi2"] = Self.warm * 0.25 * Float(g.visitorDone) }
                torch = 20; room *= 0.25
            case .arrest:
                let on = blink(2.4)
                want["fl"] = Self.red * (on ? 2.6 : 0.1); want["fr"] = C(0.1, 0.25, 1.0) * (on ? 0.1 : 2.8)
                for n in ["gi", "gi2"] { want[n]! *= 0.45 }
                want["desk"]! *= 0.6
            case .storm:
                want["amb"] = C(0.34, 0.42, 0.62)
                for n in ["gi", "gi2"] { want[n]! *= 0.35 }
                want["desk"]! *= 0.25; room = C(0.35, 0.45, 0.7)
                if t > nextBolt { nextBolt = t + 1.6 + Double((boltSeed * 7919) % 37) / 8; thunder() }
            case .block:
                let k = Int(t * LessFlashing.blink(5, calm: 1.2))
                for n in ["gi", "gi2"] { want[n] = simd_mix(Self.warm * 1.5, Self.hue[(k + (n == "gi" ? 0 : 3)) % 6] * 1.8, C(repeating: 0.6)) }
                want["fl"] = Self.red * (blink(3) ? 2 : 0.1); want["fr"] = C(0.1, 0.25, 1.0) * (blink(3) ? 0.1 : 2)
            }
            if s.bonus != nil { for n in ["gi", "gi2"] { want[n]! *= 0.4 } }
        }
        // bulbs warm up fast and cool a little slower
        for n in Set(now.keys).union(want.keys) {
            let a = now[n] ?? .zero, b = want[n] ?? .zero
            let k = Float(1 - exp(-dt / (simd_length(b) > simd_length(a) ? 0.035 : 0.075)))
            now[n] = simd_length(b - a) < 0.004 ? b : a + (b - a) * k
        }
        for (n, v) in kick { let w = v * Float(exp(-dt / 0.13)); kick[n] = simd_reduce_max(w) < 0.02 ? nil : w }
        bolt = max(0, bolt - dt / 0.9)
        let strike: Float = LessFlashing.on ? 0.15 * Float(sin(bolt * .pi)) : bolt > 0 ? Float(pow(bolt, 1.5)) * (bolt > 0.86 || (bolt > 0.62 && bolt < 0.74) ? 1 : 0.35) : 0
        var out = now
        for (n, v) in kick { out[n, default: .zero] += v }
        if strike > 0.01 { out["lt"] = C(0.75, 0.86, 1.15) * strike * 2.4 }
        picture.lamps = out
        picture.flash = C(0.75, 0.86, 1.1) * strike
        picture.room = room
        picture.torch = SIMD4(s.ballAt?.x ?? 300, s.ballAt?.y ?? 400, 150, picture.torch.w + (torch - picture.torch.w) * Float(1 - exp(-dt / 0.25)))
        picture.time = Float(t.truncatingRemainder(dividingBy: 64))
        people(dt, s)
        drums(dt, s)
        words(s)
    }

    private func attract(_ want: inout [String: C]) {
        let k = Int(t * 1.1) % 6, sweep = Int(t * 9)
        for i in 0..<6 {
            want["w\(i)"] = Self.hue[i] * (i == k ? 1.25 : 0.8)
            want["arrow\(i < 3 ? i : i + 1)"] = Self.hue[i] * (i == k ? 1.3 : 0.12)
        }
        for j in 0..<8 { want["step\(j)"] = Self.red * (j == Int(t * 2.4) % 12 || j == Int(t * 2.4) % 12 - 1 ? 1.2 : 0) }
        for j in 0..<5 { want["heat\(j)"] = j <= sweep / 3 % 8 ? simd_mix(Self.amber, Self.red, C(repeating: Float(j) / 4)) : .zero }
        for j in 0..<4 { want["mult\(j)"] = sweep / 4 % 6 == j ? Self.ice : .zero }
        for j in 0..<3 { want["case\(j)"] = sweep / 6 % 4 == j ? Self.amber : .zero; want["eye\(j)"] = sweep / 5 % 5 == j ? Self.amber : .zero; want["shh\(j)"] = sweep / 5 % 6 == j ? Self.mint : .zero }
        want["ring3"] = Self.amber * breathe(0.5, 0.1); want["kick"] = Self.green * breathe(0.4, 0.1); want["kickR"] = Self.green * breathe(0.4, 0.1)
    }

    /// Everyone goes about their evening, eight drawings a second; now and then someone looks up.
    private func people(_ dt: Double, _ s: Table) {
        let g = s.game
        for i in 0..<6 {
            beat[i] += dt * [6.0, 5.0, 5.5, 5.0, 3.6, 8.0][i]
            var f = Int(beat[i]) % 8
            if !s.attract {
                let staring = g.mode == .naming || g.mode == .visitor || (g.suspicion >= 6 && g.mode == .watching) || (g.mode == .arrest && i == g.culprit)
                if staring || (g.suspicion >= 3 && g.mode == .watching && (Int(t / 2.5) + i * 5) % 7 == 0) { f = 8 }
            }
            picture.people[i] = (f, 1)
        }
    }
    private func drums(_ dt: Double, _ s: Table) {
        let target = Double(s.attract ? s.game.high : s.game.score)
        if target < shown { shown = target }
        shown += (target - shown) * (1 - exp(-dt * 5))
        if target - shown < 0.6 { shown = target }
        let v = shown.truncatingRemainder(dividingBy: 100_000_000)
        for i in 0..<8 {
            let p = pow(10.0, Double(7 - i)), x = v / p, d = x.rounded(.down)
            let below = i == 7 ? x - d : max(0, (v.truncatingRemainder(dividingBy: p) / p * 10 - 9))   // turns with the last digit of the one to its right
            picture.drums[i] = Float(d.truncatingRemainder(dividingBy: 10) + (shown == target ? 0 : below))
        }
    }
    private func words(_ s: Table) {
        let g = s.game
        var w = ("", "")
        if t < saidUntil { w = said }
        else if let b = s.bonus { w = b }
        else if s.attract { w = Int(t / 4) % 2 == 0 ? ("WINDOW SEAT", "ONE OF THEM DID IT") : ("BEST NIGHT", g.high.formatted()) }
        else if g.isGameOver { w = ("GAME OVER", "\(g.casesSolved) \(g.casesSolved == 1 ? "CASE" : "CASES") CLOSED") }
        else if s.waiting { w = ("BALL \(g.ball)", "PULL DOWN TO LAUNCH") }
        else {
            let n = Int(g.timeLeft.rounded(.up))
            switch g.mode {
            case .watching:
                let left = ["", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX"][g.suspects.count]
                let hint = g.canCall ? "CALL IT IN" : "WATCH A LIT WINDOW"
                w = Int(t / 3.5) % 3 < 2 || g.clues.isEmpty ? (hint, g.suspects.count == 1 ? "IT WAS \(WsNeighbour.all[g.culprit].short)" : "CASE \(g.caseNumber).  \(left) IT COULD BE") : (g.clues[Int(t / 10.5) % g.clues.count], "FROM YOUR NOTES")
            case .naming: w = ("WHO WAS IT?   \(n)", "SHOOT THEIR WINDOW")
            case .visitor: w = ("ON THE STAIRS   \(n)", "SHOOT THE LIT ARROWS")
            case .arrest: w = g.superReady ? ("SUPER JACKPOT", "AT THE PHONE") : ("SHOOT THE LIT WINDOWS", "JACKPOTS")
            case .storm: w = ("WATCH ALL YOU LIKE", "NOBODY CAN SEE OUT")
            case .block: w = g.superReady ? ("CALL IT IN", "ALL SIX OF THEM") : ("THE WHOLE BLOCK", "ARREST EVERYBODY")
            }
        }
        picture.words = w
        picture.wordsLight = 1
    }
}
