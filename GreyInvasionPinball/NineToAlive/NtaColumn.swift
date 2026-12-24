// Pinball Lab Table 10 (9 to Alive): the table's column of floors on Neon Labyrinth's shared cell engine (NlColumn).
// T10 M1 v1 (grey box): a test column of Lobbies, so climbing the stairs and dropping back down can be played before
// more floors exist.
// T10 M3 v1: eight Lobbies (a run's height: the Lobby, six middle floors, the Roof), and the horde's rules (NtaHorde):
// a drain on the Lobby or into a floor the horde holds costs a ball, and the next ball comes up on the same floor with
// the horde knocked back one. Above the horde a drain drops the ball one floor.
// T10 Roof round 2: the top floor is the Roof (NtaRoofRoom).
// T10 Cubicle farm round 2 / Floors round 1: the first middle floors, in a fixed test order.
// T10 Floors round 2 (Aaron 2026-12-22: "let's keep going on 9 to Alive for the rest of the floors"): THE SHUFFLE, as the
// Notion floor list says: Lobby first, Roof last, six middle floors picked from the pool and shuffled from a seed each
// game (the seed shows in the build tag, so a run can be shared); the Executive suite, when picked, always sits just
// below the Roof. T10 Floors round 3: all ten are built (Mailroom, Cafeteria and Gym joined).
import CoreGraphics
import Foundation

/// The middle floors (Notion's pool of ten, as they're built).
enum NtaFloor: String, CaseIterable {
    case cubicle, server, conference, breakRoom = "break", copy, hr, mail, cafeteria, gym, exec
}

@MainActor
enum NtaColumn {
    /// How many floors a run has.
    static let floorCount = 8
    /// The middle floors a run picks.
    static let middleCount = floorCount - 2

    /// T10 Roof round 2 (DEBUG labs): `-ntaRoofOnly` plays a column of just the Roof, so the Play Lab robot can play
    /// HELP, the helicopter and the ladder without climbing seven floors. Always false in release builds.
    #if DEBUG
    static let roofOnly = ProcessInfo.processInfo.arguments.contains("-ntaRoofOnly")
    /// Floors round 2 (DEBUG labs): `-ntaOrder server,copy,…` fixes the middle floors (bottom up; Lobbies fill the
    /// rest), so the Shot Lab's `-nlShotCell N` finds the floor it measures. No shuffle then.
    static let fixedOrder: [NtaFloor]? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-ntaOrder"), i + 1 < args.count else { return nil }
        let names = args[i + 1].split(separator: ",").map(String.init)
        let floors = names.compactMap { NtaFloor(rawValue: $0) }
        guard !floors.isEmpty, floors.count == names.count else {     // review: a typo shuffles instead of 6 Lobbies
            print("-ntaOrder: unknown floor in \(names); names are \(NtaFloor.allCases.map(\.rawValue))")
            return nil
        }
        return floors
    }()
    #else
    static let roofOnly = false
    static let fixedOrder: [NtaFloor]? = nil
    #endif

    /// Floors round 2: a run's middle floors, bottom up (nil = a Lobby), from `seed`.
    static func middleFloors(seed: UInt64) -> [NtaFloor?] {
        if let fixed = fixedOrder {
            return (0..<middleCount).map { $0 < fixed.count ? fixed[$0] : nil }
        }
        var rng = NlSplitMix64(seed: seed)
        var pool = NtaFloor.allCases
        for i in stride(from: pool.count - 1, to: 0, by: -1) { pool.swapAt(i, rng.below(i + 1)) }   // Fisher–Yates
        var picked = Array(pool.prefix(middleCount))
        var floors: [NtaFloor?] = picked.map { Optional($0) }
        while floors.count < middleCount { floors.append(nil) }
        // The Executive suite, when picked, always sits just below the Roof.
        if let e = picked.firstIndex(of: .exec) {
            picked.remove(at: e)
            floors = picked.map { Optional($0) }
            while floors.count < middleCount - 1 { floors.append(nil) }
            floors.append(.exec)
        }
        return floors
    }

    private static func room(_ f: NtaFloor?, horde: NtaHorde) -> NlRoom {
        switch f {
        case .cubicle: let r = NtaCubicleRoom(); r.horde = horde; return r
        case .server: let r = NtaServerRoom(); r.horde = horde; return r
        case .conference: let r = NtaConferenceRoom(); r.horde = horde; return r
        case .breakRoom: let r = NtaBreakRoom(); r.horde = horde; return r
        case .copy: let r = NtaCopyRoom(); r.horde = horde; return r
        case .hr: let r = NtaHrRoom(); r.horde = horde; return r
        case .mail: let r = NtaMailroomRoom(); r.horde = horde; return r
        case .cafeteria: let r = NtaCafeteriaRoom(); r.horde = horde; return r
        case .gym: let r = NtaGymRoom(); r.horde = horde; return r
        case .exec: let r = NtaExecRoom(); r.horde = horde; return r
        case nil: let r = NtaLobbyRoom(); r.horde = horde; return r
        }
    }

    /// A run's column: the Lobby, six shuffled middle floors, the Roof. A new shuffle every game.
    static func test(horde: NtaHorde) -> NlColumn {
        let seed = UInt64.random(in: 1...999_999)
        #if DEBUG
        // T10 B1: a Rules Lab launch plays one tall column with every floor in a fixed order (NtaRules).
        let rules: NtaRulesBox? = NtaRules.usesTallColumn ? NtaRulesBox(horde: horde) : nil   // T10 H1: How to Play too
        let middle = rules != nil ? NtaRules.middle : middleFloors(seed: seed)
        #else
        let middle = middleFloors(seed: seed)
        #endif
        var column = NlColumn(makeRooms: {
                                  if roofOnly { let roof = NtaRoofRoom(); roof.horde = horde; return [roof] }
                                  var rooms: [NlRoom] = [room(nil, horde: horde)]                  // the Lobby
                                  rooms += middle.map { room($0, horde: horde) }
                                  let roof = NtaRoofRoom()
                                  roof.horde = horde
                                  #if DEBUG
                                  rules?.rooms = rooms + [roof]
                                  #endif
                                  return rooms + [roof]
                              },
                              drainCostsBall: { horde.drainCostsBall($0) },
                              labName: "Alive")             // T10 M1 v2: labs save as shotlab-alive-… / playlab-alive-…
        column.ballLost = { horde.ballLost(on: $0) }
        column.tick = { horde.tick($0, ballFloor: $1) }
        column.nextMaze = { test(horde: horde) }            // Floors round 2: a new shuffle every game
        // T10 A1: each floor's palette and floor pattern (NtaArt), through Neon's cell colour / decor hooks.
        let kinds = NtaArt.kinds(middle: middle, roofOnly: roofOnly)
        column.cellColors = { i in
            let look = NtaArt.look(kinds[min(max(i, 0), kinds.count - 1)])
            return (look.floor, look.wall)
        }
        column.cellDecor = { i, cell in NtaArt.decorate(kinds[min(max(i, 0), kinds.count - 1)], on: cell) }
        // T10 S1: the theme's sounds (tools/nta_make_sfx.py; Aaron OK'd them 12-24) on the engine's kit branch. The
        // machine's sounds (flippers, slings, bumpers, targets, spinner, kickouts, rollovers) come from the shared kit.
        column.themeClips = [.lanesComplete: ("nta_sfx_stairs", 0.85), .saguaros: ("nta_sfx_groan", 0.8),
                             .jackpot: ("nta_sfx_jackpot", 0.85), .ramp: ("nta_sfx_upstairs", 0.7),
                             .orbit: ("nta_sfx_whoosh", 0.6), .drain: ("nta_sfx_drain", 0.8),
                             .dustDevil: ("nta_sfx_rotor", 0.75)]
        column.bedLoops = [("nta_loop_bed", 0.3)]
        column.mazeSeed = fixedOrder == nil && !roofOnly ? seed : nil
        #if DEBUG
        if let rules {
            column.rulesHooks = NtaRules.hooks(rules)
            NtaRules.poseBox = rules
            column.mazeSeed = nil
        }
        #endif
        return column
    }
}
