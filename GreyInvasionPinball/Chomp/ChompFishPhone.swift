// Pinball Lab Table 07 (CHOMP!), M6 v6: FISH PHONE awards — the real table's Fish Finder, renamed (the plan: Super
// Buoys, Super Inner Tube, Cast 'n' Catch, Light Video Mode, Night Search 2-ball).
// Pure rules: the scene feeds it every switch name, time and the end of its multiball; it returns Effects.
// Rules from the Jaws rulesheet (code 1.01, pinballrulesheets.com), Pro: left target bank stand-up hits in single-ball
// play qualify it (the first award 3 hits, each later one 1 more; hits don't count while it's lit); roll the lane above
// the mini flipper to activate, then shoot a flashing left-bank target to collect; another switch cancels the
// flashing until the lane is rolled again; bumper hits change the lit award. Awards: Super Buoys — slings pay more,
// from 100K, with a multiplier for consecutive sling hits; Super Life Ring — each life ring target (our buoy) shot
// scores 10M + 5M per shot and adds time; Cast 'n Catch — count-ups at the center and right ramps from 1M to 30M,
// then back to 1M; Light Video Mode — the harpoon video mode; Night Search — 2-ball, eight jackpots enable a 10 s shark
// super jackpot round, four jackpots light gear, victory combos follow. Collecting all five lights Super Cast 'n Catch.
// Not given (p): the timers (Super Buoys 30 s, Super Inner Tube 20 s + 5 s a shot, Cast 'n' Catch 40 s), the count-up
// speed (1M a second), which switches cancel the flashing (here the major shots and targets — the lanes, slings and
// spinner a ball meets on its way down from the mini lane don't), Night Search's jackpot shots / values (the beach
// shots, 2M + 250K a jackpot), its super (10M at the boat) and ball save (15 s), Super Cast 'n Catch (to 60M). The
// video mode isn't built: its award pays 10M for now.
import Foundation

@MainActor
final class ChompFishPhone {
    enum Award: Int, CaseIterable {
        case superBuoys, superTube, castCatch, video, nightSearch
        var title: String {
            switch self {
            case .superBuoys: return "SUPER BUOYS"
            case .superTube: return "SUPER INNER TUBE"
            case .castCatch: return "CAST 'N' CATCH"
            case .video: return "REVENGE OF KEVIN"
            case .nightSearch: return "NIGHT SEARCH"
            }
        }
    }

    enum Effect {
        case score(Int, String?)
        case note(String)
        case startMultiball(Int, save: TimeInterval)
        case lightJunk
        case victoryCombos
        case multiballOver
        case smackPlus
        case startVideo                                           // M6 v16
    }

    static let buoysSeconds: TimeInterval = 30, tubeSeconds: TimeInterval = 20, tubeAdd: TimeInterval = 5
    static let castSeconds: TimeInterval = 40, castMax = 30_000_000, superCastMax = 60_000_000, castStep = 1_000_000
    static let slingBase = 100_000, slingChainMax = 5
    static let tubeBase = 10_000_000, tubeStep = 5_000_000
    static let videoAward = 10_000_000
    static let nightBalls = 2, nightSave: TimeInterval = 15
    static let nightJackpot = 2_000_000, nightStep = 250_000, nightSuper = 10_000_000, nightSuperSeconds: TimeInterval = 10
    /// Switches that don't cancel the flashing (the ball's way down from the mini lane, and the bumper that picks).
    static let passSwitches: Set<String> = ["lane", "sling", "spinner", "miniLane", "fishPhone", "bumper", "buoy"]   // v6b: + the buoy (p)
    static let hitDebounce: TimeInterval = 0.3                  // v6b: one target, one hit

    private(set) var hits = 0
    private var clock: TimeInterval = 0
    private var lastBankHitAt: TimeInterval = -10
    private(set) var lit = false
    private(set) var armed = false
    private(set) var award: Award = .superBuoys
    private(set) var collected: Set<Award> = []
    private var superCastLit = false
    // timed awards
    private(set) var buoysLeft: TimeInterval = 0
    private var slingChain = 0
    private(set) var tubeLeft: TimeInterval = 0
    private var tubeShots = 0
    private(set) var castLeft: TimeInterval = 0
    private var castMax = ChompFishPhone.castMax
    private var castValue: [ChompShot: Double] = [:]
    // Night Search
    private(set) var nightActive = false
    private var nightJackpots = 0
    private(set) var nightSuperLeft: TimeInterval = 0
    private var nightLit: Set<ChompShot> = []

    var needed: Int { 3 + collected.count }

    func newGame() {
        hits = 0; lit = false; armed = false; award = .superBuoys; collected = []; superCastLit = false
        endTimed(); nightActive = false; nightJackpots = 0; nightSuperLeft = 0; nightLit = []
    }

    private func endTimed() { buoysLeft = 0; slingChain = 0; tubeLeft = 0; tubeShots = 0; castLeft = 0; castValue = [:] }

    /// The ball was lost: the timed awards end with it (p); a lit Fish Phone stays lit.
    func ballLost() { endTimed(); armed = false }

    private var choices: [Award] { superCastLit ? [.castCatch] : Award.allCases.filter { !collected.contains($0) } }

    private func settleAward() {
        if !choices.contains(award), let first = choices.first { award = first }
    }

    /// M6 v12: Salty's Shack — "activate fish finder" (lit without the bank hits).
    func lightFromShack() -> Bool {
        guard !lit, !armed, !nightActive else { return false }
        lit = true
        settleAward()
        return true
    }

    /// M6 v15: Hank Hammerhead's reward — the left flipper changes the award instead of the bumper.
    var flipperPicks = false
    func flipperPick() -> [Effect] {
        guard flipperPicks, lit, !armed, choices.count > 1, let i = choices.firstIndex(of: award) else { return [] }
        award = choices[(i + 1) % choices.count]
        return [.note("FISH PHONE · \(award.title)")]
    }

    // MARK: switches

    /// Any switch; `singleBall` = no multiball running (qualifying and collecting are single-ball only).
    func event(_ name: String, singleBall: Bool) -> [Effect] {
        var fx: [Effect] = []
        // the timed awards pay in any play
        if name == "sling", buoysLeft > 0 {
            slingChain = min(Self.slingChainMax, slingChain + 1)
            let pay = Self.slingBase * slingChain
            fx.append(.score(pay, slingChain > 1 ? "SUPER BUOYS · \(slingChain)X · \(ChompCameos.millions(pay))" : nil))
        } else if name != "lane", name != "spinner" {
            slingChain = 0                                        // "consecutive" sling hits
        }
        if name == "buoy", tubeLeft > 0 {
            let pay = Self.tubeBase + Self.tubeStep * tubeShots
            tubeShots += 1
            tubeLeft += Self.tubeAdd
            fx.append(.score(pay, "SUPER INNER TUBE · \(ChompCameos.millions(pay)) · +\(Int(Self.tubeAdd))s"))
        }
        if castLeft > 0, let shot = ChompShot(rawValue: name), let v = castValue[shot] {
            let pay = Int(v.rounded()) / 100_000 * 100_000
            castValue[shot] = nil
            if castValue.isEmpty { castLeft = 0 }
            fx.append(.score(pay, "CAST 'N' CATCH · \(shot.label) · \(ChompCameos.millions(pay))"))
        }
        guard singleBall else { return fx }
        switch name {
        case "fishPhone":
            guard clock - lastBankHitAt > Self.hitDebounce else { return fx }     // v6b: a double contact is one hit
            lastBankHitAt = clock
            if armed { return fx + collect() }
            if !lit {
                hits += 1
                if hits >= needed {
                    lit = true
                    settleAward()
                    fx.append(.score(0, "FISH PHONE LIT · ROLL THE MINI LANE · \(award.title)"))
                } else {
                    fx.append(.note("FISH PHONE \(hits)/\(needed)"))
                }
            }
        case "miniLane":
            if lit, !armed {
                armed = true
                settleAward()
                fx.append(.score(0, "FISH PHONE · HIT A FLASHING TARGET · \(award.title)"))
            }
        case "bumper":
            if lit, !armed, !flipperPicks, choices.count > 1, let i = choices.firstIndex(of: award) {
                award = choices[(i + 1) % choices.count]
                fx.append(.note("FISH PHONE · \(award.title)"))
            }
        default:
            if armed, !Self.passSwitches.contains(name) {
                armed = false
                fx.append(.note("FISH PHONE CANCELLED · ROLL THE MINI LANE"))
            }
        }
        return fx
    }

    private func collect() -> [Effect] {
        settleAward()
        let a = award
        armed = false
        lit = false
        hits = 0
        var fx: [Effect]
        switch a {
        case .superBuoys:
            buoysLeft = Self.buoysSeconds
            slingChain = 0
            fx = [.score(0, "SUPER BUOYS · SLINGS FROM 100K · \(Int(Self.buoysSeconds))s")]
        case .superTube:
            tubeLeft = Self.tubeSeconds
            tubeShots = 0
            fx = [.score(0, "SUPER INNER TUBE · THE BUOY 10M+ · \(Int(Self.tubeSeconds))s")]
        case .castCatch:
            let isSuper = superCastLit
            castMax = isSuper ? Self.superCastMax : Self.castMax
            castLeft = Self.castSeconds
            castValue = [.centerRamp: Double(Self.castStep), .rightRamp: Double(Self.castStep)]
            superCastLit = false
            fx = [.score(0, (isSuper ? "SUPER " : "") + "CAST 'N' CATCH · CENTER & RIGHT RAMPS COUNT UP")]
        case .video:
            fx = [.startVideo]                                    // M6 v16: Revenge of Kevin
        case .nightSearch:
            nightActive = true
            nightJackpots = 0
            nightSuperLeft = 0
            nightLit = Set(ChompShot.beach)
            fx = [.startMultiball(Self.nightBalls, save: Self.nightSave),
                  .score(0, "NIGHT SEARCH · \(Self.nightBalls)-BALL · BEACH SHOTS FOR JACKPOTS")]
        }
        fx.insert(.note("FISH PHONE COLLECTED · \(a.title)"), at: 0)    // v6b: shown first, the award's banner holds after
        if a != .castCatch || castMax == Self.castMax { collected.insert(a) }
        if Award.allCases.allSatisfy({ collected.contains($0) }) {
            collected = []
            superCastLit = true
            award = .castCatch
            fx.append(.note("ALL FIVE · SUPER CAST 'N' CATCH LIT"))
        } else {
            settleAward()
        }
        return fx
    }

    // MARK: Night Search

    func nightEvent(_ name: String) -> [Effect] {
        guard nightActive, let shot = ChompShot(rawValue: name) else { return [] }
        if shot == .boat, nightSuperLeft > 0 {
            return [.score(Self.nightSuper, "NIGHT SEARCH SUPER JACKPOT · \(ChompCameos.millions(Self.nightSuper))")]
        }
        guard nightLit.contains(shot) else { return [] }
        let pay = Self.nightJackpot + Self.nightStep * nightJackpots
        nightJackpots += 1
        nightLit.remove(shot)
        if nightLit.isEmpty { nightLit = Set(ChompShot.beach) }
        var fx: [Effect] = [.score(pay, "NIGHT SEARCH JACKPOT \(nightJackpots) · \(ChompCameos.millions(pay))")]
        if nightJackpots == 4 { fx += [.lightJunk, .note("BEACH JUNK LIT")] }
        if nightJackpots == 8 {
            fx.append(.smackPlus)                                 // M6 v10: completing Night Search: +1x Flip-Flop Smack
            nightSuperLeft = Self.nightSuperSeconds
            fx.append(.note("SHARK SUPER JACKPOTS · THE BOAT · \(Int(Self.nightSuperSeconds))s"))
        }
        return fx
    }

    func nightEnded() -> [Effect] {
        guard nightActive else { return [] }
        nightActive = false
        nightSuperLeft = 0
        nightLit = []
        return [.multiballOver, .score(0, "NIGHT SEARCH OVER · \(nightJackpots) JACKPOTS"), .victoryCombos]
    }

    func tick(dt: TimeInterval) {
        clock += dt
        if buoysLeft > 0 { buoysLeft = max(0, buoysLeft - dt) }
        if tubeLeft > 0 { tubeLeft = max(0, tubeLeft - dt) }
        if nightSuperLeft > 0 { nightSuperLeft = max(0, nightSuperLeft - dt) }
        if castLeft > 0 {
            castLeft = max(0, castLeft - dt)
            for (k, v) in castValue {
                var n = v + Double(Self.castStep) * dt * (castMax == Self.superCastMax ? 2 : 1)   // v7b: the super reaches 60M
                if n > Double(castMax) { n = Double(Self.castStep) }        // "then reset to 1M"
                castValue[k] = n
            }
            if castLeft == 0 { castValue = [:] }
        }
    }

    // MARK: lamps and status

    enum Lamp { case off, cast, night, nightSuper }
    func lamp(_ shot: ChompShot) -> Lamp {
        if nightActive {
            if shot == .boat, nightSuperLeft > 0 { return .nightSuper }
            return nightLit.contains(shot) ? .night : .off
        }
        return castValue[shot] != nil ? .cast : .off
    }

    func statusText() -> String? {
        if nightActive {
            let sup = nightSuperLeft > 0 ? " · SUPER AT THE BOAT \(Int(nightSuperLeft.rounded(.up)))s" : ""
            return "NIGHT SEARCH · \(nightJackpots) JACKPOTS" + sup
        }
        var parts: [String] = []
        if buoysLeft > 0 { parts.append("SUPER BUOYS \(Int(buoysLeft.rounded(.up)))s") }
        if tubeLeft > 0 { parts.append("SUPER INNER TUBE \(Int(tubeLeft.rounded(.up)))s") }
        if castLeft > 0 {
            let vals = [ChompShot.centerRamp, .rightRamp].compactMap { s in
                castValue[s].map { "\(s.label) \(ChompCameos.millions(Int($0) / 100_000 * 100_000))" }
            }
            parts.append("CAST: " + vals.joined(separator: " · "))
        }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        if armed { return "FISH PHONE · HIT A FLASHING TARGET · \(award.title)" }
        if lit { return "FISH PHONE LIT · MINI LANE · \(award.title) · BUMPER CHANGES" }
        return nil
    }

    #if DEBUG
    func debugPick(_ a: Award) { collected.remove(a); award = a }
    func debugCollectAllBut(_ a: Award) { collected = Set(Award.allCases.filter { $0 != a }); award = a }   // M6 v22
    func debugStartNight() -> [Effect] { lit = true; armed = true; award = .nightSearch; return collect() }
    #endif
}
