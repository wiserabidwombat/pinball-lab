// Pinball Lab Table 08 (Neon Labyrinth): the MAZE GENERATOR (T8 M7 v1; Aaron 2026-12-02: "a new maze every game",
// 3 × 3 for now, 4 × 4 once 3 × 3 is beaten). The Swift twin of tools/nl_maze_gen.py: the same seeded random numbers
// (SplitMix64) and the same steps, so a seed gives the same maze in both (the Python checks thousands of seeds).
//
// Grid: width × height cells, index = row × width + col, row 0 at the bottom; the ball starts in A1 (cell 0). The moves
// a player chooses are up (an open top passage) and sideways (an open side passage); a drain only drops a row.
//  1. A random spanning tree, carved depth-first from A1: every cell reachable, one way between any two.
//  2. The Core: the top-row cell farthest from A1 by climb/side moves (one reachable that way, or carve again).
//  3. The route: the shortest climb/side path from A1 to the Core (as NlTableScene.computeRoutes finds it).
//  4. Rooms. A Data Vault's uplink takes its first open exit in the order top, right, left, skipping the side the ball
//     came in by, so a Vault only goes where that rule sends the ball the right way from every way in (on the route:
//     the route's exit; off it: a cell with at most one exit). Where one fits, a Vault 60 % of the time; everywhere
//     else a Switchyard or (T8 M8 v1, half the time) a Gravity Well: both let the player pick the heading. The Core at the finish.
import Foundation

/// SplitMix64: small, fast, and the same numbers in Swift and Python.
struct NlSplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0 ..< n (n > 0).
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

struct NlMaze {
    enum Room { case vault, switchyard, well, ring, sentinel, lock, bumper, whack, word, toll, stream, core }
    let seed: UInt64
    let width: Int
    let height: Int
    /// Side passages: cell c is open to c + 1.
    let horizontal: Set<Int>
    /// Climbs: cell c is open to c + width.
    let vertical: Set<Int>
    let finish: Int
    let rooms: [Room]
    let route: [Int]

    static let vaultChancePercent = 60
    /// T8 M8 v5: where no Corridor goes, one of the three Junction rooms (the player picks the heading), evenly.
    static let junctions: [Room] = [.switchyard, .well, .lock, .stream]   // T8 M8 v6: + Data Stream
    /// T8 M8 v4: where a Corridor goes (the Vault's rule), one of the three Corridor rooms, evenly.
    static let corridors: [Room] = [.vault, .ring, .sentinel, .bumper, .whack, .word, .toll]   // T8 M8 v5: + Bumper, Whack; v6: + Word, Toll

    /// The cell's open exits (left / top / right) in this maze.
    func opens(_ c: Int) -> Set<NlExit> {
        let col = c % width
        var o: Set<NlExit> = []
        if col > 0, horizontal.contains(c - 1) { o.insert(.left) }
        if col + 1 < width, horizontal.contains(c) { o.insert(.right) }
        if vertical.contains(c), c + width < width * height { o.insert(.top) }
        return o
    }

    static func generate(seed: UInt64, width: Int, height: Int) -> NlMaze {
        var rng = NlSplitMix64(seed: seed)
        let n = width * height
        for _ in 0..<64 {
            // 1. Depth-first carve from A1.
            var horizontal: Set<Int> = [], vertical: Set<Int> = []
            var seen: Set<Int> = [0]
            var stack = [0]
            while let c = stack.last {
                let col = c % width, row = c / width
                var nb: [Int] = []
                if col > 0, !seen.contains(c - 1) { nb.append(c - 1) }
                if row + 1 < height, !seen.contains(c + width) { nb.append(c + width) }
                if col + 1 < width, !seen.contains(c + 1) { nb.append(c + 1) }
                if row > 0, !seen.contains(c - width) { nb.append(c - width) }
                if nb.isEmpty { stack.removeLast(); continue }
                let d = nb[rng.below(nb.count)]
                if d == c - 1 { horizontal.insert(d) } else if d == c + 1 { horizontal.insert(c) }
                else if d == c + width { vertical.insert(c) } else { vertical.insert(d) }
                seen.insert(d)
                stack.append(d)
            }
            let draft = NlMaze(seed: seed, width: width, height: height, horizontal: horizontal, vertical: vertical,
                               finish: 0, rooms: [], route: [])
            func moves(_ c: Int) -> [(exit: NlExit, cell: Int)] {
                let o = draft.opens(c)
                return NlExit.allCases.compactMap { e in
                    guard o.contains(e) else { return nil }
                    switch e {
                    case .left: return (e, c - 1)
                    case .top: return (e, c + width)
                    case .right: return (e, c + 1)
                    }
                }
            }
            // 2. The Core: the farthest top-row cell from A1 by climb/side moves.
            var dist = [0: 0]
            var queue = [0]
            while !queue.isEmpty {
                let c = queue.removeFirst()
                for m in moves(c) where dist[m.cell] == nil {
                    dist[m.cell] = dist[c]! + 1
                    queue.append(m.cell)
                }
            }
            let tops = ((height - 1) * width..<n).filter { dist[$0] != nil }
            guard let best = tops.map({ dist[$0]! }).max() else { continue }
            let candidates = tops.filter { dist[$0] == best }
            let finish = candidates[rng.below(candidates.count)]
            // 3. The route: BFS back from the Core; each cell's goal is its first move (exit order) one step closer.
            var into: [Int: [Int]] = [:]
            for c in 0..<n { for m in moves(c) { into[m.cell, default: []].append(c) } }
            var back = [finish: 0]
            queue = [finish]
            while !queue.isEmpty {
                let j = queue.removeFirst()
                for i in into[j] ?? [] where back[i] == nil {
                    back[i] = back[j]! + 1
                    queue.append(i)
                }
            }
            var goal: [Int: NlExit] = [:]
            for c in 0..<n {
                guard let b = back[c], b > 0 else { continue }
                goal[c] = moves(c).first(where: { back[$0.cell] == b - 1 })?.exit
            }
            var route = [0]
            var c = 0
            while c != finish, let e = goal[c] {
                c = e == .left ? c - 1 : e == .top ? c + width : c + 1
                route.append(c)
            }
            // 4. Rooms.
            func wayOn(_ c: Int, came: NlExit?) -> NlExit? {
                let o = [NlExit.top, .right, .left].filter { draft.opens(c).contains($0) }
                return o.first(where: { $0 != came }) ?? o.first
            }
            var rooms: [Room] = []
            for c in 0..<n {
                if c == finish { rooms.append(.core); continue }
                let o = draft.opens(c)
                let fits: Bool
                if route.contains(c), let need = goal[c] {
                    let arrivals: [NlExit?] = [nil] + [NlExit.left, .right].filter { o.contains($0) && $0 != need }
                    fits = arrivals.allSatisfy { wayOn(c, came: $0) == need }
                } else {
                    fits = o.count <= 1
                }
                let vault = fits && rng.below(100) < vaultChancePercent
                if vault {
                    rooms.append(corridors[rng.below(corridors.count)])
                } else {
                    rooms.append(junctions[rng.below(junctions.count)])
                }
            }
            return NlMaze(seed: seed, width: width, height: height, horizontal: horizontal, vertical: vertical,
                          finish: finish, rooms: rooms, route: route)
        }
        // Never seen in 5,000 seeds at 3 × 3 or 4 × 4; the hand-made test maze's shape as a fallback.
        return NlMaze(seed: seed, width: 3, height: 3, horizontal: [0, 3, 4, 6, 7], vertical: [1, 2, 3], finish: 8,
                      rooms: [.vault, .switchyard, .switchyard, .vault, .switchyard, .switchyard, .vault, .vault, .core],
                      route: [0, 1, 4, 3, 6, 7, 8])
    }
}
