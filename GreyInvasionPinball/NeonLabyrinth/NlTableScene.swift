// Pinball Lab Table 08 (Neon Labyrinth): the table scene. Milestone 1 v1 = one cell standing on its own, in grey box:
// the shared cell kit (walls with bulges, outlanes, lane guides, inlanes, slings, CHOMP!'s real-scale flippers and
// flipper model, the centre drain) and the Switchyard room's floor parts (the ramp's solid low end, the SWITCH and
// RAILS targets on their blocks, the turntable's base, the top lane). The ramp's raised part, the turntable, the
// light-rail ring and the rails are drawn only; they work from the next round.
//
// Every way into a cell is here, so they can be played before the maze exists. With no grid yet a drain costs
// nothing: the ball comes back in by the next way in, in turn —
//   FROM BELOW  : rises up through the drain chute and the flipper gap, then pops onto a flipper (sides alternate);
//   FROM ABOVE  : falls in through the top port onto a return wire, rides it round to an inlane (sides alternate);
//   FROM LEFT / FROM RIGHT : through a side entry portal onto that side's return wire, down to its inlane.
// Geometry: NlCellLayout.swift (the kit, generated from tools/nl_kit.py; checked by nl_checks.py / nl_sim.py).
// M2 v1: the Switchyard works. A ramp shot rides up onto the turntable; SWITCH ◄ / ► turn the turntable (W N E,
// stepping), RAILS steps the light-rail ring's bridge (W → N → E → W). Lined up, the turntable fires the ball down that
// light-rail and out through the exit portal; not lined up, the ball derails to the floor. With no maze yet, a ball
// out of an exit comes straight back in as the cell next door would get it (out the left → in from the right, out the
// top → in from below), costing nothing.
// M2 round A: the scene is the shared CELL; the Switchyard is a room (NlRoom / NlSwitchyardRoom.swift) that adds its own
// parts, targets, drawn parts and exit puzzle. The cell draws only the room's exits (and those sides' entry portals),
// brings in only arrivals through open sides, and calls the room each frame, per ball, per target hit and at ride ends.
// M2 round B: the scene is a COLUMN of cells. Each floor (NlCellFloor) is a cell with its own kit, flippers and room,
// stacked up the world; the ball is a child of its floor, so a cell's logic stays in cell coordinates. A drain drops the
// ball one floor (it comes in FROM ABOVE on the floor below); out the top exit it climbs one floor (FROM BELOW on the
// floor above). The table's column (NlColumn) says which room is on each floor and when a drain costs a ball (Neon: a
// drain on the bottom floor). The camera pans to the ball's floor. Side exits still come back in on the same floor
// (no columns beside it yet), as does the top exit of the top floor.
// T8 M4 v1: the GRID. A column can be several cells wide (`width`; rooms row by row from the bottom-left), laid out
// across and up the world. Out a side exit the ball goes to the cell beside (FROM THE RIGHT / FROM THE LEFT there), out
// the top to the cell above; a drain drops it to the cell below in the same column. Maze walls (`isWalled`) close a
// cell's exits: a walled exit is drawn as a solid orange wall, never opens, and has no entry portal on that side. With
// no cell beside or above and no wall, the ball still comes back in on the same cell (9 to Alive's width-1 column).
// M1 v2: the Shot Lab and Play Lab hosts (CHOMP!'s pattern; `-shotlab neon`, `-playlab neon`). In the Play Lab the cell
// plays as a bottom-row cell: a drain costs a ball (the next ball still comes in by the next way in).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

/// T8 M2 round B: a table's column of cells — the room on each floor (bottom first), and the table's rule for when a drain
/// costs a ball. Other tables (9 to Alive) give their own.
@MainActor
struct NlColumn {
    /// Makes the rooms, bottom floor first (one per floor).
    let makeRooms: () -> [NlRoom]
    /// Whether a drain on this floor costs a ball (otherwise it drops the ball to the floor below).
    let drainCostsBall: (_ floor: Int) -> Bool
    /// The space between floors in the world (the camera pans across it).
    var floorGap: CGFloat = 120
    /// T8 M3 v1: the neon look (Neon Labyrinth's; NlNeon.swift). Off = the grey box (9 to Alive draws its own).
    var neon = false
    /// T8 M2 round D (for 9 to Alive): the table's name in the labs' reports and file names
    /// (shotlab-<name>-…, playlab-<name>-…). Neon's is "Neon".
    var labName = "Neon"
    /// T8 M4 v1: how many cells across (1 = a column). `makeRooms` gives width × rows rooms, row by row from the
    /// bottom-left; `drainCostsBall` gets the row.
    var width = 1
    /// T8 M4 v1: whether a maze wall closes this cell's exit (cell index, row by row from the bottom-left).
    var isWalled: (_ cell: Int, _ exit: NlExit) -> Bool = { _, _ in false }
    /// T10 M3 v1 (for 9 to Alive): a drain cost a ball on this cell; returns the cell the next ball comes up on (from
    /// below). Neon's: the bottom-left cell, as before.
    var ballLost: (_ cell: Int) -> Int = { _ in 0 }
    /// T10 M3 v1 (for 9 to Alive's horde): every game frame while a game is on, with the ball's cell; returns a banner
    /// to show, or nil. Neon has none.
    var tick: ((_ dt: CGFloat, _ ballCell: Int) -> String?)?
    /// T8 M4 v3: moving between cells pulls the camera back to the whole grid, then dives into the next cell
    /// (Neon's; off = the plain pan, as 9 to Alive has).
    var cellTransition = false
    /// T8 M5 v1: the Core, the maze's finish (nil = none, as 9 to Alive has). Reaching it scores the jackpot once a game.
    var finishCell: Int? = nil
    /// T8 M5 v2: the fog-of-war minimap (Neon's): visited cells only, dead ends orange, the Core magenta.
    var minimap = false
    /// T8 M7 v1 (Aaron 2026-12-02: "a new maze every game"): the column for the next game, built at each new game
    /// (nil = keep this one, as 9 to Alive does). Neon's: a freshly generated maze (NlMazeGen.swift).
    var nextMaze: (() -> NlColumn)? = nil
    /// T8 M7 v1: the generated maze's seed (shown in the build tag), nil for a hand-made column.
    var mazeSeed: UInt64? = nil
    /// T8 M7 v1 (DEBUG labs): one room of each type the table can have, for the robot's shots and the objectives
    /// (a generated maze may lack a type). nil = the column's own rooms.
    var labRooms: (() -> [NlRoom])? = nil
    /// T8 M9 (for 9 to Alive's art): each cell's floor fill and wall / post colour (nil = the grey-box colours; Neon's
    /// cells use the neon look), and art a table adds to a cell's floor once, after the fill and before the walls.
    var cellColors: ((_ cell: Int) -> (floor: SKColor, wall: SKColor))? = nil
    var cellDecor: ((_ cell: Int, _ floor: SKNode) -> Void)? = nil
    /// T8 M9 (for 9 to Alive's sounds): a table's own clips for the theme's events (MonSound names) and each one's gain.
    /// Set, the column plays its machine sounds from the shared kit (as Neon does) and these for the rest; nil = Monsoon's
    /// sounds (Neon uses its own table, NlTableScene.neonClips). `bedLoops`: looping layers played under a running game.
    var themeClips: [MonSound: (clip: String, gain: Float)]? = nil
    var bedLoops: [(clip: String, gain: Float)]? = nil

    #if DEBUG
    /// T8 M9 (for 9 to Alive's Rules Lab): a table on this engine brings its own Rules Lab scripts, cannons, actions,
    /// flags, values and start cell. Nil = Neon's own.
    var rulesHooks: NlRulesHooks? = nil
    #endif

    /// T8 M4 v1: a cell's name on the grid (column letter, row number from the bottom: A1 is the bottom-left).
    func cellName(_ i: Int) -> String {
        let col = i % width, row = i / width
        return "\(Character(UnicodeScalar(UInt8(65 + col))))\(row + 1)"
    }

    /// Neon Labyrinth's test maze (T8 M4 v1): 3 × 3 Switchyards. The ball starts in A1; the way through is
    /// A1 → B1 → up to B2 → A2 → up to A3 → B3 → C3. C1 and C2 are dead ends (C2's top is walled; C1 is reached only by
    /// draining from C2). The grid's edges are walls. A drain on the bottom row costs a ball.
    /// T8 M9 v1 (DEBUG): the Shot Lab measures another room in A1 when the app's defaults hold `nlShotRoom` (a room's
    /// short name, as SKIP TO shows it: Word, Bumper, Whack, GravityWell, PowerRing ...). Set it on the lab's own
    /// Simulator with `xcrun simctl spawn <udid> defaults write com.aarontilley.pinballlab nlShotRoom Word`, and delete
    /// it after. Release builds and an unset key keep the Vault.
    /// T8 M9 (DEBUG): How to Play captures. `-nlPose <Room>` (a launch argument) opens the hand-made test maze with that
    /// room in A1, starts a game, and NlTableView calls `debugPose()` (tools/nl_pose_shots.sh).
    static var poseRoom: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "nlPose")
        #else
        return nil
        #endif
    }

    @MainActor
    static func shotLabRoomOverride() -> NlRoom? {
        #if DEBUG
        // NL_ROOM (SIMCTL_CHILD_NL_ROOM on the launch) first: a `defaults write` can reach the app a launch late.
        // Set (even empty) it wins: empty = no override.
        let env = ProcessInfo.processInfo.environment["NL_ROOM"]
        guard let name = env.map({ $0.isEmpty ? nil : $0 }) ?? (poseRoom ?? UserDefaults.standard.string(forKey: "nlShotRoom"))
        else { return nil }
        let rooms: [NlRoom] = [NlVaultRoom(), NlSwitchyardRoom(), NlGravityWellRoom(), NlPowerRingRoom(), NlSentinelRoom(),
                               NlLockRoom(), NlBumperRoom(), NlWhackRoom(), NlWordRoom(), NlTollRoom(), NlStreamRoom(),
                               NlCoreRoom()]
        return rooms.first { NlTableScene.debugRoomName($0) == name }
        #else
        return nil
        #endif
    }

    static func neonTest() -> NlColumn {
        let w = 3
        // Open passages: (cell, exit). Everything else is walled; a side passage opens both cells' facing exits.
        let open: Set<[Int]> = [[0, NlExit.right.rawValue],        // A1 → B1
                                [1, NlExit.top.rawValue],          // B1 ↑ B2
                                [2, NlExit.top.rawValue],          // C1 ↑ C2
                                [3, NlExit.right.rawValue],        // A2 → B2
                                [4, NlExit.right.rawValue],        // B2 → C2
                                [3, NlExit.top.rawValue],          // A2 ↑ A3
                                [6, NlExit.right.rawValue],        // A3 → B3
                                [7, NlExit.right.rawValue]]        // B3 → C3
        // T8 M6 v1: Data Vaults on the corridors (A1, A2, A3, B3), Switchyards at the junctions and dead ends, the
        // Core at C3.
        var column = NlColumn(makeRooms: { [shotLabRoomOverride() ?? NlVaultRoom(), NlSwitchyardRoom(), NlSwitchyardRoom(),
                                            NlVaultRoom(), NlSwitchyardRoom(), NlSwitchyardRoom(),
                                            NlVaultRoom(), NlVaultRoom(), NlCoreRoom()] },
                              drainCostsBall: { $0 == 0 })
        column.neon = true
        column.cellTransition = true
        column.finishCell = 8                              // C3
        column.minimap = true
        column.width = w
        column.isWalled = { cell, exit in
            switch exit {
            case .top, .right: return !open.contains([cell, exit.rawValue])
            case .left: return cell % w == 0 || !open.contains([cell - 1, NlExit.right.rawValue])
            }
        }
        column.nextMaze = { NlColumn.neonMaze(NlMaze.generate(seed: UInt64.random(in: 1...999_999, using: &labRandom),
                                                            width: neonGridSize, height: neonGridSize)) }
        column.labRooms = { [NlVaultRoom(), NlSwitchyardRoom(), NlGravityWellRoom(), NlPowerRingRoom(), NlSentinelRoom(), NlLockRoom(),
                                 NlBumperRoom(), NlWhackRoom(), NlWordRoom(), NlTollRoom(), NlStreamRoom(), NlCoreRoom()] }
        return column
    }

    /// T8 M7 v1: Neon Labyrinth's column for a generated maze: its rooms, its walls (every passage not carved is a
    /// wall, the grid's edges too), the Core at its finish, and the next game's maze after it.
    static func neonMaze(_ maze: NlMaze) -> NlColumn {
        var corridorCount = 0
        let rooms = !neonNewRooms ? maze.rooms : maze.rooms.map { r -> NlMaze.Room in
            if NlMaze.corridors.contains(r) { corridorCount += 1; return corridorCount % 2 == 1 ? .word : .toll }
            return NlMaze.junctions.contains(r) ? .stream : r
        }
        var column = NlColumn(makeRooms: {
            rooms.map { kind -> NlRoom in
                switch kind {
                case .vault: return NlVaultRoom()
                case .switchyard: return NlSwitchyardRoom()
                case .well: return NlGravityWellRoom()
                case .ring: return NlPowerRingRoom()
                case .sentinel: return NlSentinelRoom()
                case .lock: return NlLockRoom()
                case .bumper: return NlBumperRoom()
                case .whack: return NlWhackRoom()
                case .word: return NlWordRoom()
                case .toll: return NlTollRoom()
                case .stream: return NlStreamRoom()
                case .core: return NlCoreRoom()
                }
            }
        }, drainCostsBall: { $0 == 0 })
        column.neon = true
        column.cellTransition = true
        column.finishCell = maze.finish
        column.minimap = true
        column.width = maze.width
        column.mazeSeed = maze.seed
        column.isWalled = { cell, exit in !maze.opens(cell).contains(exit) }
        column.nextMaze = { NlColumn.neonMaze(NlMaze.generate(seed: UInt64.random(in: 1...999_999, using: &labRandom),
                                                            width: neonGridSize, height: neonGridSize)) }
        column.labRooms = { [NlVaultRoom(), NlSwitchyardRoom(), NlGravityWellRoom(), NlPowerRingRoom(), NlSentinelRoom(), NlLockRoom(),
                                 NlBumperRoom(), NlWhackRoom(), NlWordRoom(), NlTollRoom(), NlStreamRoom(), NlCoreRoom()] }
        return column
    }

    /// T8 M7 v1: the first game's maze (built with the table, so pressing Play doesn't rebuild it).
    static func neonFirstMaze() -> NlColumn {
        neonMaze(NlMaze.generate(seed: UInt64.random(in: 1...999_999, using: &labRandom), width: neonGridSize, height: neonGridSize))
    }

    /// T8 M7 v3 (Aaron 2026-12-02: "For now it's 3x3. When they beat that, they unlock 4 x 4."): the size of the
    /// next generated maze, saved. 3 until a Core breach on a 3 × 3 maze unlocks 4 (`NlTableScene.coreBreached`).
    /// Read each time a maze is made, so an unlock (or the DEBUG switch) applies from the next maze built.
    static let neonGridSizeKey = "neon.gridSize"
    static var neonGridSize: Int { UserDefaults.standard.integer(forKey: neonGridSizeKey) == 4 ? 4 : 3 }
    static func setNeonGridSize(_ n: Int) { UserDefaults.standard.set(n == 4 ? 4 : 3, forKey: neonGridSizeKey) }
    /// T8 M9: 4 × 4 mazes are unlocked for good once the Core falls on a 3 × 3 (the menu then offers both sizes). A
    /// player who unlocked before this key existed has the size saved as 4.
    static let neonGrid4UnlockedKey = "neon.grid4Unlocked"
    static var neonGrid4Unlocked: Bool {
        UserDefaults.standard.bool(forKey: neonGrid4UnlockedKey) || UserDefaults.standard.integer(forKey: neonGridSizeKey) == 4
    }
    static func setNeonGrid4Unlocked(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: neonGrid4UnlockedKey)
        if !on { setNeonGridSize(3) }
    }
    /// T8 M8 v6 (DEBUG, saved): the next mazes use only the newest rooms, so they can be tested (Word and Toll Gate
    /// take turns in the Corridor cells, the Data Stream takes every Junction).
    static let neonNewRoomsKey = "neon.debugNewRooms"
    static var neonNewRooms: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: neonNewRoomsKey)
        #else
        return false
        #endif
    }
}

final class NlTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right }

    /// The ways a ball comes into a cell (the drain cycles through them in M1).
    enum Arrival: CaseIterable {
        case fromBelow, fromAbove, fromLeft, fromRight
        var banner: String {
            switch self {
            case .fromBelow: return "FROM BELOW"
            case .fromAbove: return "FROM ABOVE"
            case .fromLeft: return "FROM THE LEFT"
            case .fromRight: return "FROM THE RIGHT"
            }
        }
    }

    /// A ball being moved along a path by the scene (collisions and gravity off), then let go with a set velocity.
    private struct Ride {
        let ball: NlBall
        let path: [CGPoint]
        let cumulative: [CGFloat]
        var s: CGFloat = 0
        let speed: CGFloat
        let height: CGFloat
        let release: CGVector
        /// The lab event when the ride lets go (which arrival it was).
        var event: String? = nil
        /// M2 v1: the height at the end of the path (the height eases from `height` to this along the path).
        var heightEnd: CGFloat? = nil
        /// M2 v1: what happens at the end of the path.
        var end: NlRideEnd = .release
        /// M2 v1: seconds to wait at the end of the path before it ends.
        var hold: CGFloat = 0
        var total: CGFloat { cumulative.last ?? 0 }
    }

    private let game: NlGameState
    private let settings: GameSettings
    private let cameraRig = NlCameraRig()
    private let sound = MonSoundPlayer()
    /// T8 M9 (sound): Neon's own sounds, on the shared kit player: the machine's from the kit (KitSounds/), the theme's
    /// synthesized (NlSounds/nl_sfx_*.wav, tools/nl_make_sfx.py), and the synthwave bed (nl_loop_*.wav) that gains a
    /// layer with each row climbed. Only a neon column uses it; 9 to Alive keeps the Monsoon set.
    private lazy var kit = KitSoundPlayer()
    private var lastSpinnerSound: TimeInterval = -1
    /// The touch surface when the SKRenderer host draws the scene (devices); `view` is nil then.
    weak var hostView: UIView?
    private var buildTag: SKLabelNode?
    private var buildTagBack: SKShapeNode?
    private var buildTagAt: TimeInterval = 0
    private var fpsWindowStart: CFTimeInterval = 0
    private var fpsLastFrame: CFTimeInterval = 0
    private var fpsFrames = 0
    private var fpsWorstGap: CFTimeInterval = 0
    private var fpsShown = 0
    private var fpsWorstShown = 0
    private var fpsLow = 0
    /// T8 M4 v2: the game's worst frame so far, and where it happened (cell, game second, and "pan" if the camera was
    /// moving between cells), so a stutter can be traced from the build tag.
    private var fpsWorstEver = 0
    private var fpsWorstWhere = ""
    private var lastCameraOrigin = CGPoint.zero
    private var panUntil: TimeInterval = 0
    /// T8 M4 v3: the tracer ignores the first 2 s of a game (the build and first draw of every cell).
    private var tracerFrom: TimeInterval = 0
    /// T8 M4 v4: the last thing that happened (its sound, flippers aside) and when, so the worst frame can name it.
    private var lastHappening = ""
    private var lastHappeningAt: TimeInterval = -10
    /// T8 M4 v5: every frame slower than 25 ms (after the first 2 s), counted by what happened just before it.
    private var slowFrames: [String: Int] = [:]
    /// T8 M4 v5: the sling sparks, made once and reused round-robin (a new emitter per hit was the likely cause of
    /// Aaron's 33-34 ms frames "after s…" in A1).
    private var sparkPool: [SKEmitterNode] = []
    // T8 M5: the maze run. Cells visited this game, whether the Core's been reached, the cells on the shortest
    // climb/side route from the start to the Core (the others are dead ends), and the minimap.
    private var visited: Set<Int> = []
    private var coreReached = false
    /// T8 M8 v6: the Toll Gate's tokens: one for every exit taken this game (rooms can earn and spend them too).
    var tokens = 0
    /// T8 M9 (review): a tilt this ball. The nudge's tilt ends at the next sector, but the ball's bonus and its
    /// multiplier climbs stay forfeit until a new ball.
    private var tiltedThisBall = false
    /// T8 M9 (difficulty): a new ball's BALL SAVE. A drain that would cost the ball within this long of the ball coming
    /// up serves it again once (Play Lab 2026-12-24: beginners lost balls in 10–18 s, under the 20–40 s target).
    static let ballSaveSeconds: TimeInterval = 10
    private var ballSaveUntil: TimeInterval = -1
    #if DEBUG
    /// Rules Lab: `noBallSave` turns the save off until the next script (an arrival after the act would light it again).
    private var rulesNoBallSave = false
    #endif
    /// T8 M9 (rules, neon only): the highest row this ball has reached (a new row raises the multiplier) and the
    /// sectors breached (exits taken) this ball (the end-of-ball bonus).
    private var topRowThisBall = 0
    private var sectorsThisBall = 0
    /// The multiplier's banner, shown in place of the arrival's (climbed(to:) runs just before it).
    private var bannerAfterArrival: String?
    private var solutionPath: Set<Int> = []
    private var minimapNode: SKNode?
    private var minimapKey = ""
    private var nextSpark = 0
    /// T8 M4 v3: the transition's marks on the grid: where the ball was (white) and where it's going (magenta).
    private var moveMarks: [SKShapeNode] = []
    #if DEBUG
    /// T8 M4 v3: `-nlFlyTest` flies the camera to the next cell every 3 s (no ball moves), to check the transition.
    /// Test only: it moves the camera off the ball's cell and can hide it, so don't play with it on.
    private lazy var flyTest = ProcessInfo.processInfo.arguments.contains("-nlFlyTest")
    private var flyTestCell = 0
    private var flyTestNext: TimeInterval = 3
    #endif
    private var lastStep: CGFloat = 0
    /// T8 M4 v3: every frame's step, set before the Shot Lab and menu returns (the camera's clock).
    private var frameStep: CGFloat = 0
    /// The camera's step: the Shot Lab's own, else every frame's.
    private var cameraStep: CGFloat {
        #if DEBUG
        if shotLab != nil { return lastStep }
        #endif
        return frameStep
    }

    private var balls: [NlBall] = []
    private var rides: [Ride] = []
    private var isBuilt = false
    // M2 round B: the column — its floors (bottom first) and the floor the ball is on.
    private var column: NlColumn          // T8 M7 v1: a new one each game when the column has a next maze
    /// T8 M7 v1: the cells hold a maze not played yet (built when the last game ended, under the game-over card: the
    /// rebuild takes 65–90 ms in the Simulator, a stutter if it ran when Play is pressed).
    private var mazeReady = false
    /// T8 M7 v2: when to build the next maze (game seconds): 0.6 s after the game's last drain (after its shake, under
    /// the game-over card), or at once on going to the Menu with the maze played. Cleared by a new game.
    private var buildNextMazeAt: TimeInterval?
    /// T8 M7 v3: the 4 × 4 unlock banner, shown after the Core breach's own banner.
    private var unlockBannerAt: TimeInterval?
    private var floors: [NlCellFloor] = []
    private var activeFloor = 0
    /// The floor the ball is on (the one input and the camera follow).
    private var floor: NlCellFloor! { floors.isEmpty ? nil : floors[activeFloor] }
    /// The ball's floor's flippers (the only ones input drives).
    private var leftFlipper: NlFlipper! { floor?.leftFlipper }
    private var rightFlipper: NlFlipper! { floor?.rightFlipper }
    /// The ball's floor's room.
    private var room: NlRoom! { floor?.room }
    private let hitHaptic = Haptic(style: .medium)

    // The targets' short cooldown each (the targets themselves and their flashes are each floor's).
    private var targetLastHit: [String: TimeInterval] = [:]

    // Which side the alternating arrivals use next.
    private var nextBelowLeft = true
    private var nextAboveLeft = true
    private var drains = 0
    /// Drains that dropped the ball to the floor below (not counted in `drains`, which are balls lost).
    private var floorDrops = 0
    // The outlane saves (M1 v4) are each floor's own since M2 round C: NlCellFloor.kickbackLit / saveLit.
    #if DEBUG
    /// The lab events that count as Play Lab objectives: the room's and the cell's (built once).
    fileprivate lazy var cachedShotObjectives: Set<String> =
        labRooms.reduce(Set<String>()) { $0.union($1.playLabShotObjectives) }.union(["fromBelow", "fromAbove", "fromLeft", "fromRight",
                                          "kickback", "saveLit", "outlaneSave", "floorDown", "floorUp"])
            .union(column.width > 1 ? ["cellLeft", "cellRight"] : [])
            .union(column.finishCell != nil ? ["core", "deadEnd"] : [])
    #endif
    /// The next ball in: how it arrives and on which floor (set by a drain or an exit; a new ball is FROM BELOW on the
    /// bottom floor).
    private var pendingArrival: (arrival: Arrival, floor: Int)?
    /// T10 M3 v1: where a new ball comes up (from below) when there's no pending arrival: the column's choice after a
    /// lost ball (NlColumn.ballLost), the bottom-left cell at a new game.
    private var newBallCell = 0

    #if DEBUG
    /// T8 M6 v6: the robot's flip log (every press, release and nudge, with the ball), to find why its cradle shots
    /// leave later in play than in the Shot Lab. ShotLab/nl-fliplog.jsonl, rewritten every 25 entries.
    fileprivate var flipLog: [String] = []
    /// The last robot release per side (time), and the next trace time: the ball is logged every 50 ms for 1 s after it.
    fileprivate var flipTrace: [Int: (from: TimeInterval, next: TimeInterval)] = [:]

    /// M1 v2: the Shot Lab robot (shared ShotLab) and its own clock.
    fileprivate var shotLab: ShotLab?
    fileprivate var shotLabTime: TimeInterval = 0
    /// M1 v2: the Play Lab (shared PlayLab): the run, when its next game starts.
    private var playLab: PlayLab?
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    /// The Play Lab's watchdog: where each ball was last seen moving, and when.
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    #endif
    /// The Play Lab robot's buttons (always false outside it).
    private var robotLeft = false
    private var robotRight = false
    #if DEBUG
    private var rulesLab: RulesLab?
    private var rulesReleaseUntil: TimeInterval = -1
    private var rulesHold = false
    #endif

    // Input
    private var activeTouches: [UITouch: Control] = [:]
    private let nudge = Nudge()
    private var padLeft = false
    private var padRight = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?

    /// The menu: physics stopped, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls() }
            if isAttractMode, usesKit { kit.stopLoops() }    // T8 M9: the bed stops at the Menu
            // T8 M7 v2 (review): back at the Menu with this maze played: build the next one now, behind the Menu, so
            // Play doesn't rebuild it.
            if isAttractMode, !mazeReady, column.nextMaze != nil, !floors.isEmpty { buildNextMazeAt = gameTime }
            #if DEBUG
            if isAttractMode { shotLab = nil }                  // Menu stops the Shot Lab
            if isAttractMode { stopPlayLab(saving: true) }      // and the Play Lab (saving the games so far)
            #endif
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() }
            if usesKit { kit.holdLoops(isGamePaused) }       // T8 M9: the bed pauses where it is
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colours (the skill's): green walls on near-black, orange for anything that kicks or is one-way,
    // silver for wires and rails. The neon look replaces these in the art milestone.
    static let wallColor = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)
    static let floorColor = SKColor(red: 0.03, green: 0.05, blue: 0.07, alpha: 1)
    static let wireColor = SKColor(white: 0.78, alpha: 0.75)
    static let entryColor = SKColor(red: 0.25, green: 0.80, blue: 1.0, alpha: 1)
    static let exitColor = SKColor(red: 1.0, green: 0.30, blue: 0.85, alpha: 1)
    static let targetColor = SKColor(red: 1.0, green: 0.90, blue: 0.50, alpha: 1)
    static let buildTagText = "T8 M10 v2"

    /// `column`: the table's column of cells (nil = Neon's test column).
    init(game: NlGameState, settings: GameSettings, column: NlColumn? = nil) {
        self.game = game
        self.settings = settings
        let first = column ?? NlColumn.neonTest()
        self.column = first
        self.mazeReady = first.mazeSeed != nil               // T8 M7 v1: a generated first maze is unplayed
        super.init(size: NlTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.0, green: 0.0, blue: 0.02, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: NlTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        ArtDimming.install(in: self, z: -19.65)   // Settings: dim the table art
        addBuildTag()
        refreshCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    /// A cell is one screen: always the whole cell (Top-Down).
    private var effectiveCameraMode: CameraMode { .topDown }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        endCellTransition()                        // a snap ends any transition (even while paused)
        cullFloors()
        refreshMinimap()
        placeBuildTag()
    }

    /// T8 M4 v7: only the cells the camera can see are in the draw (Aaron's v6 reading: slow frames spread over drain,
    /// sling and upKick, i.e. the frame budget itself, not one event). Hidden cells keep their physics; SpriteKit
    /// otherwise walked all 9 cells' hundreds of nodes every frame to cull them.
    private func cullFloors() {
        let cam = cameraRig.node
        let w = size.width * cam.xScale, h = size.height * cam.yScale
        let view = CGRect(x: cam.position.x - w / 2, y: cam.position.y - h / 2, width: w, height: h).insetBy(dx: -40, dy: -40)
        for f in floors {
            let hide = !view.intersects(CGRect(origin: f.position, size: NlCellLayout.cellSize))
            if f.isHidden != hide { f.isHidden = hide }
        }
    }

    /// T8 M4 v3: the transition's marks go and every cell draws in full again.
    private func endCellTransition() {
        guard !moveMarks.isEmpty || floors.contains(where: { $0.inOverview }) else { return }
        moveMarks.forEach { $0.removeFromParent() }
        moveMarks = []
        floors.forEach { $0.setOverview(false) }
        if column.minimap { floors.forEach { if $0.alpha != 1 { $0.alpha = 1 } } }
    }

    // MARK: - Table

    /// Builds the column: one floor per room, bottom first, stacked up the world with a gap between floors.
    private func buildTable() {
        hitHaptic.prepare()
        for (i, room) in column.makeRooms().enumerated() {
            let f = NlCellFloor(index: i, room: room, column: self, neon: column.neon)
            let col = i % column.width, row = i / column.width
            f.position = CGPoint(x: CGFloat(col) * (NlCellLayout.cellSize.width + column.floorGap),
                                 y: CGFloat(row) * (NlCellLayout.cellSize.height + column.floorGap))
            floors.append(f)
        }
        // T8 M4 v1: the maze's walls (from either side), and a side whose cell beside has no way in on that side, close
        // the exit.
        assert(floors.count % column.width == 0, "NlColumn: the rooms must fill whole rows")
        for f in floors {
            let col = f.index % column.width
            f.walled = Set(NlExit.allCases.filter { exit in
                guard f.room.exits.contains(exit) else { return false }
                if column.isWalled(f.index, exit) { return true }
                switch exit {
                case .left: return col > 0 && (!floors[f.index - 1].room.exits.contains(.right)
                                               || column.isWalled(f.index - 1, .right))
                case .right: return col + 1 < column.width && f.index + 1 < floors.count
                    && (!floors[f.index + 1].room.exits.contains(.left) || column.isWalled(f.index + 1, .left))
                case .top: return false
                }
            })
            f.isCore = f.index == column.finishCell
            addChild(f)
            f.build()
        }
        computeRoutes()
        refreshKickLamps()
        // T8 M4 v2: every cell's baked glow goes to the GPU now, not the first time its cell comes on screen
        // (Aaron's 9-cell test: worst frame 34 ms, low 101 fps).
        let halos = floors.flatMap { f in ["neonHalos", "neonCores"].compactMap { (f.childNode(withName: $0) as? SKSpriteNode)?.texture } }
        if !halos.isEmpty { SKTexture.preload(halos) {} }
        if sparkPool.isEmpty { makeSparkPool() }           // T8 M7 v1: once (the table is rebuilt each game)
    }

    /// T8 M7 v1: the game is over: the next game's maze is built now, under the game-over card, and shown (A1, an
    /// empty minimap). The next new game plays it as it is.
    private func prepareNextMaze() {
        guard let next = column.nextMaze, game.isGameOver || isAttractMode else { return }   // never mid-game
        removeAllBalls()
        rebuildTable(with: next())
        mazeReady = true
        visited = []
        coreReached = false
        minimapKey = ""
        computeRoutes()
        cameraRig.origin = floor.position
        refreshCamera()
    }

    /// T8 M7 v1: swaps in a new column (the next game's maze): the old cells go, the new ones are built. The spark
    /// emitters are taken off the old cells first (they'd go with them).
    private func rebuildTable(with fresh: NlColumn) {
        sparkPool.forEach { $0.particleBirthRate = 0; $0.removeFromParent() }
        moveMarks.forEach { $0.removeFromParent() }
        moveMarks = []
        floors.forEach { $0.removeFromParent() }
        floors = []
        activeFloor = 0
        column = fresh
        #if DEBUG
        let t0 = CACurrentMediaTime()
        #endif
        buildTable()
        #if DEBUG
        // T8 M7 v1: how long a rebuild takes (ShotLab/nl-rebuild.txt), to check the start of a game doesn't hitch.
        let line = String(format: "maze %llu  %.1f ms\n", column.mazeSeed ?? 0, (CACurrentMediaTime() - t0) * 1000)
        let url = LabFiles.folder.appendingPathComponent("nl-rebuild.txt")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? FileManager.default.createDirectory(at: LabFiles.folder, withIntermediateDirectories: true)
               try? line.write(to: url, atomically: true, encoding: .utf8) }
        #endif
    }

    // MARK: - Sling sparks (T8 M4 v5)

    /// Four emitters set up like Effects.burst(count 8, speed 160, lifetime 0.25, size 0.22), idle until a hit. One
    /// fires now, under the first cell's floor (hidden, inside the ignored first 2 s), so the first real hit draws warm.
    private func makeSparkPool() {
        let spark = SKTexture(imageNamed: "orbit_star")
        let lifetime: CGFloat = 0.25, size: CGFloat = 0.22, speed: CGFloat = 160
        for _ in 0..<4 {
            let e = SKEmitterNode()
            e.particleTexture = spark
            e.zPosition = 20
            e.particleBirthRate = 0
            e.particleLifetime = lifetime
            e.particleLifetimeRange = lifetime * 0.4
            e.particleSpeed = speed
            e.particleSpeedRange = speed * 0.6
            e.emissionAngleRange = .pi * 2
            e.particleScale = size
            e.particleScaleRange = size * 0.5
            e.particleScaleSpeed = -size / lifetime
            e.particleAlpha = 1
            e.particleAlphaSpeed = -1 / lifetime
            e.particleColorBlendFactor = 1
            e.particleBlendMode = .add
            sparkPool.append(e)
        }
        guard let first = floors.first else { return }
        sparkBurst(in: first, at: CGPoint(x: NlCellLayout.centerX, y: 500), color: NlNeon.cyan)
        sparkPool[0].zPosition = -25                       // under the floor's fill
    }

    /// Fires the next pooled emitter: 8 sparks at `point` in `parent` (moved there if it was elsewhere).
    private func sparkBurst(in parent: SKNode, at point: CGPoint, color: SKColor) {
        guard !sparkPool.isEmpty else { return }
        let e = sparkPool[nextSpark]
        nextSpark = (nextSpark + 1) % sparkPool.count
        if e.parent !== parent {
            e.removeFromParent()
            parent.addChild(e)
        }
        e.zPosition = 20
        e.position = point
        e.particleColor = color
        e.numParticlesToEmit = 8
        e.particleBirthRate = 8 * 40                       // all out in ~1/40 s
        e.resetSimulation()
    }

    // MARK: - Services for the room (M2 round A)

    /// Whether the table is tilted (dead flippers until the next ball).
    var isTilted: Bool { nudge.tilted }

    /// Every point the table and its rooms pay (the multiplier applies); only the end-of-ball bonus, which has its own
    /// tilt check, goes round it. T8 M10 v2: on Neon a tilted ball scores nothing (NL-NEG-01; Aaron 2026-12-28), checked
    /// here so no room or target can miss it. 9 to Alive's rule only stops the floor's goals, so it still pays there.
    func score(_ points: Int) {
        if column.neon, isTilted { return }
        game.add(points)
    }

    func haptic(_ intensity: CGFloat) {
        hitHaptic.impactOccurred(intensity: intensity)
    }

    /// The ball has gone out through `exit` of `from`: it's removed, and comes in where that exit leads. Out the top it
    /// climbs to the floor above (FROM BELOW there); the top floor's top exit and the side exits have nowhere to go yet,
    /// so the ball comes back in on the same floor as the cell next door would get it (out the left → in from the right,
    /// out the top → in from below). Costs nothing.
    func leave(_ ball: NlBall, by exit: NlExit, from: NlCellFloor) {
        removeBall(ball)
        from.room.ballLeft(by: exit)
        labEvent(exit.labEvent)
        tokens += 1
        sectorsThisBall += 1
        // T8 M4 v1: to the cell that exit leads to (above, or beside), if there is one.
        let w = column.width, col = from.index % w
        var next: (arrival: Arrival, cell: Int, event: String)?
        switch exit {
        case .top where from.index + w < floors.count: next = (.fromBelow, from.index + w, "floorUp")
        case .left where col > 0: next = (.fromRight, from.index - 1, "cellLeft")
        case .right where col + 1 < w && from.index + 1 < floors.count: next = (.fromLeft, from.index + 1, "cellRight")
        default: break
        }
        if let next {
            pendingArrival = (next.arrival, next.cell)
            let delay = moveCamera(to: next.cell, from: from.index)    // the pan (or the transition) starts now
            labEvent(next.event)
            if balls.isEmpty, nextBallAt == nil { nextBallAt = gameTime + delay }
            return
        }
        let back: Arrival = [Arrival.fromRight, .fromBelow, .fromLeft][exit.rawValue]
        pendingArrival = (availableArrivals(on: from).contains(back) ? back : .fromBelow, from.index)
        if balls.isEmpty, nextBallAt == nil { nextBallAt = gameTime + 0.8 }
    }

    /// From a drain or a top exit to the next floor's arrival (the camera pans meanwhile).
    static let floorMoveDelay: TimeInterval = 0.3

    /// T8 M4 v3: points the camera at cell `to`. With the cell transition it pulls back to the whole grid (the cell the
    /// ball left outlined white, the one it's going to magenta), holds, and dives in. Returns how long until the ball
    /// comes in (it arrives as the dive settles).
    private func moveCamera(to cell: Int, from: Int) -> TimeInterval {
        cameraRig.origin = floors[cell].position
        guard column.cellTransition else { return Self.floorMoveDelay }
        let cols = column.width, rows = floors.count / column.width
        let cw = NlCellLayout.cellSize.width, ch = NlCellLayout.cellSize.height, gap = column.floorGap
        let grid = CGRect(x: 0, y: 0, width: CGFloat(cols) * cw + CGFloat(cols - 1) * gap,
                          height: CGFloat(rows) * ch + CGFloat(rows - 1) * gap)
            .insetBy(dx: -70, dy: -70)                     // room for the marks round the edge cells
        cameraRig.flyVia(gridBounds: grid, viewSize: size)
        guard cameraRig.isFlying else { return Self.floorMoveDelay }    // Reduce Motion: the plain pan
        // Every cell but the two the move is between draws as its baked stand-in while the camera is out.
        for f in floors { f.setOverview(f.index != cell && f.index != from) }
        if column.minimap {                                // T8 M5 v2: the fog: cells not visited yet stay dim
            for f in floors { f.alpha = !visited.contains(f.index) && f.index != cell ? 0.18 : 1 }
        }
        moveMarks.forEach { $0.removeFromParent() }
        moveMarks = []
        let px = cameraRig.overviewScale                    // world points per screen point at the grid framing
        for (i, color) in [(from, NlNeon.white), (cell, NlNeon.magenta)] {
            let rect = CGRect(origin: floors[i].position, size: NlCellLayout.cellSize).insetBy(dx: -8 * px, dy: -8 * px)
            let mark = SKShapeNode(rect: rect, cornerRadius: 6 * px)
            mark.fillColor = color.withAlphaComponent(i == cell ? 0.10 : 0.04)
            NlNeon.core(mark, color, width: (i == cell ? 3 : 2) * px)
            NlNeon.addHalo(to: mark, color, width: 12 * px, alpha: 0.35)
            mark.zPosition = 40
            mark.alpha = 0
            addChild(mark)
            moveMarks.append(mark)
        }
        return TimeInterval(NlCameraRig.flightTotal - 0.2)
    }

    /// The arrivals that can happen on a floor: below and above always, a side only if its room has that side.
    private func availableArrivals(on f: NlCellFloor) -> [Arrival] {
        Arrival.allCases.filter { a in
            switch a {
            case .fromLeft: return f.room.exits.contains(.left) && !f.walled.contains(.left)
            case .fromRight: return f.room.exits.contains(.right) && !f.walled.contains(.right)
            default: return true
            }
        }
    }


    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: Self.buildTagText)
        label.fontName = "Menlo-Bold"
        label.fontSize = 12
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .bottom
        label.numberOfLines = 0
        label.zPosition = 50
        cameraRig.node.addChild(label)
        let back = SKShapeNode()
        back.fillColor = SKColor(white: 0, alpha: 0.6)
        back.strokeColor = .clear
        back.zPosition = 49
        cameraRig.node.addChild(back)
        buildTagBack = back
        buildTag = label
        #endif
    }

    /// T8 M4 v5: "\nslow: sling 3 · standup 1 · - 2" (frames over 25 ms by the event before them), or "".
    private var slowText: String {
        guard !slowFrames.isEmpty else { return "" }
        let parts = slowFrames.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key) \($0.value)" }
        return "\nslow: " + parts.joined(separator: " · ")
    }

    /// Camera children use screen points, centred on the screen. Text changes at most 4 times a second.
    private func placeBuildTag() {
        guard let buildTag else { return }
        buildTag.position = CGPoint(x: -size.width / 2 + 10, y: -size.height / 2 + 10)
        let t = CACurrentMediaTime()
        let gap = t - fpsLastFrame
        fpsLastFrame = t
        if gap > 0.5 {
            fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
        } else {
            fpsFrames += 1
            fpsWorstGap = max(fpsWorstGap, gap)
            if gap > 0.025, gameTime >= tracerFrom {
                let key = gameTime - lastHappeningAt < 0.7 ? lastHappening : "-"
                slowFrames[key, default: 0] += 1
            }
            let window = t - fpsWindowStart
            if window >= 0.5 {
                fpsShown = Int((Double(fpsFrames) / window).rounded())
                fpsWorstShown = Int((fpsWorstGap * 1000).rounded())
                if gameTime >= tracerFrom, fpsLow == 0 || fpsShown < fpsLow { fpsLow = fpsShown }
                if fpsWorstShown > fpsWorstEver, gameTime >= tracerFrom {
                    fpsWorstEver = fpsWorstShown
                    let cell = column.width > 1 ? column.cellName(activeFloor) : "floor \(activeFloor + 1)"
                    let ago = gameTime - lastHappeningAt          // within this 0.5 s window (+ a little)
                    let what = ago < 0.7 ? " after \(lastHappening)" : ""
                    fpsWorstWhere = "\(cell) \(Int(gameTime))s\(gameTime < panUntil ? " pan" : "")\(what)"
                }
                fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
            }
        }
        guard gameTime - buildTagAt >= 0.25 else { return }
        buildTagAt = gameTime
        var speed = 0
        if let v = focusBall?.physicsBody?.velocity {
            speed = Int(hypot(v.dx, v.dy) / 10) * 10
        }
        let fps = fpsShown > 0 ? "\(fpsShown) fps · low \(fpsLow) · worst \(fpsWorstShown) ms\nmax \(fpsWorstEver) ms \(fpsWorstWhere)\(slowText)\n" : ""
        let maze = column.mazeSeed.map { " · maze \($0) \(column.width)×\(floors.count / max(1, column.width))" } ?? ""
        let text = "\(fps)\(Self.buildTagText)\(maze) · \(speed) · \(room.tagText) · \(column.width > 1 ? "cell \(column.cellName(activeFloor))" : "floor \(activeFloor + 1)/\(floors.count)") · drains \(drains)"
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls and arrivals

    /// The ball the camera follows: the lowest one in play.
    private var focusBall: NlBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    private func removeBall(_ ball: NlBall) {
        rides.removeAll(where: { $0.ball === ball })
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
    }

    private func removeAllBalls() {
        rides.removeAll()
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
    }

    /// Brings a ball onto floor `on` by `arrival` (that floor becomes the ball's; the camera pans to it). The alternating
    /// ones (below, above) take the next side.
    private func arrive(_ arrival: Arrival, on floorIndex: Int, newBall: Bool = false) {
        typealias C = NlCellLayout
        setActiveFloor(floorIndex)
        switch arrival {                           // T8 M6 v1: where it came in (the Data Vault's way on)
        case .fromBelow: floors[floorIndex].cameFrom = nil
        case .fromAbove: floors[floorIndex].cameFrom = nil   // a drain from above, not an entry by the top exit
        case .fromLeft: floors[floorIndex].cameFrom = .left
        case .fromRight: floors[floorIndex].cameFrom = .right
        }
        if newBall {                                // every ball starts with every floor's kickback lit
            floors.forEach { $0.kickbackLit = true }
            refreshKickLamps()
        }
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        if column.neon { climbed(to: floorIndex, newBall: newBall) }
        switch arrival {
        case .fromBelow:
            let left = nextBelowLeft
            nextBelowLeft.toggle()
            let start = CGPoint(x: C.centerX, y: C.upRiseStartY)
            startRide(from: start, path: [start, C.upRelease], speed: NlTableLayout.riseSpeed, height: 0,
                      release: left ? C.upPopLeft : C.upPopRight, event: "fromBelow")
        case .fromAbove:
            let left = nextAboveLeft
            nextAboveLeft.toggle()
            let wire = left ? C.returnWireLeft : C.returnWireRight
            let top = CGPoint(x: C.centerX, y: C.topY - 4)          // through the top port, down the top lane
            startRide(from: top, path: [top] + wire, speed: NlTableLayout.wireRideSpeed,
                      height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -C.wireReleaseSpeed), event: "fromAbove")
        case .fromLeft, .fromRight:
            let isLeft = arrival == .fromLeft
            let stub = isLeft ? C.entryStubLeft : C.entryStubRight
            let wire = isLeft ? C.returnWireLeft : C.returnWireRight
            let join = stub.last!
            let j = wire.indices.min(by: { hypot(wire[$0].x - join.x, wire[$0].y - join.y)
                                           < hypot(wire[$1].x - join.x, wire[$1].y - join.y) }) ?? 0
            let path = stub + wire[(j + 1)...]
            startRide(from: stub[0], path: path, speed: NlTableLayout.wireRideSpeed,
                      height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -C.wireReleaseSpeed),
                      event: isLeft ? "fromLeft" : "fromRight")
        }
        let multiplierBanner = bannerAfterArrival
        bannerAfterArrival = nil
        // T8 M9 (review): the Core's and a dead end's banner carry the new multiplier instead of hiding it.
        if let visit = markVisited(floorIndex) {
            showBanner(multiplierBanner == nil ? visit : "\(visit) · \(game.multiplier)X")
            sfx(arrival == .fromBelow ? .upKick : .launch)
            return
        }
        showBanner(multiplierBanner ?? (column.width > 1 ? "\(arrival.banner) · SECTOR \(column.cellName(floorIndex))"
                   : floors.count > 1 ? "\(arrival.banner) · FLOOR \(floorIndex + 1)" : arrival.banner))
        sfx(arrival == .fromBelow ? .upKick : .launch)
    }

    // MARK: - T8 M9: the rules (neon only)

    static let bonusPerSector = 2_500

    /// A new row this ball raises the multiplier (up to the game's max); a new ball starts the count on its row.
    private func climbed(to cell: Int, newBall: Bool) {
        let row = cell / max(1, column.width)
        if newBall {
            topRowThisBall = row
            sectorsThisBall = 0
            tiltedThisBall = false
            ballSaveUntil = gameTime + Self.ballSaveSeconds
            return
        }
        guard row > topRowThisBall else { return }
        topRowThisBall = row
        guard !isTilted, !tiltedThisBall, game.raiseMultiplier() else { return }
        labEvent("multiplier")
        bannerAfterArrival = "ROW \(row + 1) · \(game.multiplier)X MULTIPLIER"
    }

    /// The end-of-ball bonus: every sector breached this ball, at the ball's multiplier. A tilt forfeits it.
    @discardableResult private func awardBonus() -> Bool {
        defer { sectorsThisBall = 0 }
        guard sectorsThisBall > 0, !isTilted, !tiltedThisBall else { return false }
        let points = sectorsThisBall * Self.bonusPerSector
        let mult = game.multiplier
        game.add(points)
        labEvent("bonus")
        showBanner("BONUS \(sectorsThisBall) SECTOR\(sectorsThisBall == 1 ? "" : "S") · \((points * mult).formatted())")
        return true
    }

    /// T8 M6 v1: the balls in play (for a room's multiball).
    var ballsInPlayCount: Int { balls.count }
    /// T8 M8 v1: for the rooms (the Gravity Well's robot release).
    var isRobotGame: Bool { game.isRobot }

    /// T8 M6 v1: a second ball on the ball's cell (the Core's multiball): up from below, as a new ball comes in.
    func extraBall(on f: NlCellFloor) {
        guard f.index == activeFloor else { return }
        typealias C = NlCellLayout
        let left = nextBelowLeft
        nextBelowLeft.toggle()
        let start = CGPoint(x: C.centerX, y: C.upRiseStartY)
        startRide(from: start, path: [start, C.upRelease], speed: NlTableLayout.riseSpeed, height: 0,
                  release: left ? C.upPopLeft : C.upPopRight, event: "multiball")
        sfx(.upKick)
    }

    /// T10 Roof round 3 (for 9 to Alive; Aaron 2026-12-03 "Add it!"): the run starts over at the bottom of the column in
    /// the same game (score and balls kept): every ball off the table, every room back to its new-game state, the saves
    /// relit, and a new ball up from below on the bottom cell once the camera gets there. It overrides a drop or a new
    /// ball already on its way. The new ball waits at least `minDelay` s (for the room's banner). Neon doesn't use it.
    func restartColumn(minDelay: TimeInterval = 0) {
        guard !floors.isEmpty, !isAttractMode, !game.isGameOver else { return }
        removeAllBalls()
        targetLastHit = [:]
        for f in floors {
            f.kickbackLit = true
            f.saveLit = false
            f.targetsHitForSave = []
        }
        refreshKickLamps()
        floors.forEach { $0.room.newGame() }
        newBallCell = 0
        pendingArrival = (.fromBelow, 0)
        let delay = activeFloor == 0 ? Self.floorMoveDelay : moveCamera(to: 0, from: activeFloor)
        nextBallAt = gameTime + max(delay, minDelay)
        labEvent("restartColumn")
    }

    // MARK: - The maze run (T8 M5)

    /// A cell the ball has come into: the Core scores the jackpot (once a game); a dead end says so the first time.
    /// Returns the banner it has for the arrival (the caller shows it), or nil.
    private func markVisited(_ i: Int) -> String? {
        defer { refreshMinimap() }                         // T8 M9 v3: on every way out, once the cell is marked
        let first = visited.insert(i).inserted
        if i == column.finishCell, !coreReached {
            coreReached = true
            floors.forEach { $0.robotGoal = nil }          // the robot's run is done: it plays the rest freely
            score(NlPoints.core)
            let text = "CORE LOCATED · JACKPOT \(NlPoints.core.formatted())"
            sfx(.jackpot)
            haptic(1)
            cameraRig.shake(strength: 5, duration: 0.4)
            labEvent("core")
            return text
        } else if first, column.finishCell != nil, !solutionPath.contains(i) {
            labEvent("deadEnd")
            return "ACCESS DENIED · DEAD END"
        }
        return nil
    }

    /// The moves out of cell `i` that lead somewhere (open exit, a cell there): (exit, cell).
    private func moves(from i: Int) -> [(exit: NlExit, cell: Int)] {
        let w = column.width, col = i % w
        return NlExit.allCases.compactMap { e in
            guard floors[i].room.exits.contains(e), !floors[i].walled.contains(e) else { return nil }
            switch e {
            case .top: return i + w < floors.count ? (e, i + w) : nil
            case .left: return col > 0 ? (e, i - 1) : nil
            case .right: return col + 1 < w && i + 1 < floors.count ? (e, i + 1) : nil
            }
        }
    }

    /// The shortest climb/side routes to the Core (drains are setbacks, not moves): each cell's robot goal, and the
    /// cells on the start's route (the rest are dead ends).
    private func computeRoutes() {
        guard let finish = column.finishCell, floors.indices.contains(finish) else { return }
        var into: [Int: [Int]] = [:]
        for i in floors.indices { for m in moves(from: i) { into[m.cell, default: []].append(i) } }
        var dist = [finish: 0]
        var queue = [finish]
        while !queue.isEmpty {
            let j = queue.removeFirst()
            for i in into[j] ?? [] where dist[i] == nil {
                dist[i] = dist[j]! + 1
                queue.append(i)
            }
        }
        for f in floors {
            guard let d = dist[f.index], d > 0 else { f.robotGoal = nil; continue }
            f.robotGoal = moves(from: f.index).first(where: { dist[$0.cell] == d - 1 })?.exit
        }
        solutionPath = [finish]
        var c = 0
        while let d = dist[c], d > 0, let next = moves(from: c).first(where: { dist[$0.cell] == d - 1 }) {
            solutionPath.insert(c)
            c = next.cell
        }
    }

    /// The minimap, top right under the HUD (camera space, screen points): the cells visited this game (the ball's
    /// white, the Core magenta, dead ends orange, the rest cyan) with the walls found on their sides; unvisited cells
    /// are a faint dot. Rebuilt only when it changes (an arrival, a new game, a size change).
    private func refreshMinimap() {
        guard column.minimap, column.width > 1, !floors.isEmpty else { return }
        let top = ((view ?? hostView)?.safeAreaInsets.top ?? 47) + CameraTuning.hudHeight + 12
        let key = "\(activeFloor)|\(visited.sorted())|\(coreReached)|\(Int(size.width))x\(Int(size.height))|\(Int(top))"
        guard key != minimapKey else { return }
        minimapKey = key
        minimapNode?.removeFromParent()
        let w = column.width, rows = floors.count / w
        let cw: CGFloat = 14, ch: CGFloat = 23, gap: CGFloat = 5
        let mapW = CGFloat(w) * cw + CGFloat(w - 1) * gap, mapH = CGFloat(rows) * ch + CGFloat(rows - 1) * gap
        let root = SKNode()
        root.zPosition = 48
        root.position = CGPoint(x: size.width / 2 - 14 - mapW, y: size.height / 2 - top - mapH)
        let back = SKShapeNode(rect: CGRect(x: -6, y: -6, width: mapW + 12, height: mapH + 12), cornerRadius: 5)
        back.fillColor = SKColor(white: 0, alpha: 0.6)
        back.strokeColor = NlNeon.cyan.withAlphaComponent(0.35)
        back.lineWidth = 1
        root.addChild(back)
        for i in floors.indices {
            let r = CGRect(x: CGFloat(i % w) * (cw + gap), y: CGFloat(i / w) * (ch + gap), width: cw, height: ch)
            guard visited.contains(i) else {
                let dot = SKShapeNode(circleOfRadius: 1.5)
                dot.position = CGPoint(x: r.midX, y: r.midY)
                dot.fillColor = NlNeon.cyan.withAlphaComponent(0.3)
                dot.strokeColor = .clear
                root.addChild(dot)
                continue
            }
            let dead = column.finishCell != nil && !solutionPath.contains(i)
            let color = i == activeFloor ? NlNeon.white
                : i == column.finishCell ? NlNeon.magenta : dead ? NlNeon.orange : NlNeon.cyan
            let cell = SKShapeNode(rect: r, cornerRadius: 2)
            cell.strokeColor = color
            cell.fillColor = color.withAlphaComponent(i == activeFloor ? 0.4 : 0.14)
            cell.lineWidth = 1.5
            root.addChild(cell)
            let walls = CGMutablePath()
            for e in floors[i].walled {
                switch e {
                case .left: walls.move(to: CGPoint(x: r.minX, y: r.minY)); walls.addLine(to: CGPoint(x: r.minX, y: r.maxY))
                case .right: walls.move(to: CGPoint(x: r.maxX, y: r.minY)); walls.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                case .top: walls.move(to: CGPoint(x: r.minX, y: r.maxY)); walls.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                }
            }
            let wallNode = SKShapeNode(path: walls)
            wallNode.strokeColor = NlNeon.orange
            wallNode.lineWidth = 2.5
            root.addChild(wallNode)
        }
        cameraRig.node.addChild(root)
        minimapNode = root
    }

    /// Makes floor `i` the ball's floor: its flippers take the input (the old floor's drop), the camera pans to it.
    private func setActiveFloor(_ i: Int) {
        guard i != activeFloor, floors.indices.contains(i) else { return }
        floor.leftFlipper.isPressed = false
        floor.rightFlipper.isPressed = false
        activeFloor = i
        cameraRig.origin = floor.position
        updateFlippers()
    }

    private func startRide(from start: CGPoint, path: [CGPoint], speed: CGFloat, height: CGFloat, release: CGVector,
                           event: String? = nil) {
        let ball = NlBall(at: start)
        if column.neon { ball.applyNeon() }
        floor.addChild(ball)                       // the ball lives on its floor (the floor's coordinates)
        balls.append(ball)
        ride(ball, path: path, speed: speed, height: height, release: release, event: event)
    }

    /// Puts a ball (new or in play) on a ride along `path`.
    func ride(_ ball: NlBall, path: [CGPoint], speed: CGFloat, height: CGFloat, heightEnd: CGFloat? = nil,
              release: CGVector, event: String? = nil, end: NlRideEnd = .release, hold: CGFloat = 0) {
        rides.removeAll(where: { $0.ball === ball })
        ball.setLayer(.ride)
        ball.physicsBody?.velocity = .zero
        ball.flipperGhostSteps = 0
        var cumulative: [CGFloat] = [0]
        for i in 1..<max(path.count, 1) {
            cumulative.append(cumulative[i - 1] + hypot(path[i].x - path[i - 1].x, path[i].y - path[i - 1].y))
        }
        rides.append(Ride(ball: ball, path: path, cumulative: cumulative, speed: speed, height: height, release: release,
                          event: event, heightEnd: heightEnd, end: end, hold: hold))
    }

    /// Moves every riding ball along its path; at the end it drops to the floor with its release velocity.
    private func updateRides(_ dt: CGFloat) {
        var finished: [Int] = []
        for i in rides.indices {
            rides[i].s += rides[i].speed * dt
            let ride = rides[i]
            let s = min(ride.s, ride.total)
            var k = 1
            while k < ride.cumulative.count - 1 && ride.cumulative[k] < s { k += 1 }
            let a = ride.path[k - 1], b = ride.path[min(k, ride.path.count - 1)]
            let seg = max(ride.cumulative[min(k, ride.cumulative.count - 1)] - ride.cumulative[k - 1], 0.001)
            let f = min(max((s - ride.cumulative[k - 1]) / seg, 0), 1)
            ride.ball.position = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            ride.ball.physicsBody?.velocity = .zero
            if let h1 = ride.heightEnd, ride.total > 0 {
                ride.ball.rampHeight = ride.height + (h1 - ride.height) * s / ride.total
            } else {
                ride.ball.rampHeight = ride.heightEnd ?? ride.height
            }
            if ride.s >= ride.total {
                if ride.hold > 0 { rides[i].hold -= dt } else { finished.append(i) }
            }
        }
        for i in finished.reversed() {
            let ride = rides.remove(at: i)
            if let name = ride.event { labEvent(name) }
            if case .release = ride.end {
                ride.ball.setLayer(.floor)
                ride.ball.rampHeight = 0
                ride.ball.physicsBody?.velocity = ride.release
                ride.ball.previousPosition = ride.ball.position
            } else if case .room(let tag) = ride.end {
                (ride.ball.parent as? NlCellFloor)?.room.rideEnded(ride.ball, tag: tag)
            }
        }
    }

    func newGame() {
        guard !floors.isEmpty else { return }      // not built yet (the column builds in didMove)
        fpsLow = 0
        fpsWorstEver = 0
        fpsWorstWhere = ""
        tracerFrom = gameTime + 2
        slowFrames = [:]
        isAttractMode = false
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game stops the Shot Lab
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next game
        #endif
        removeAllBalls()
        if let next = column.nextMaze, !mazeReady { rebuildTable(with: next()) }   // T8 M7 v1: a new maze every game
        mazeReady = false
        buildNextMazeAt = nil
        nextBallAt = nil
        bannerClearAt = nil
        unlockBannerAt = nil
        targetLastHit = [:]
        for f in floors {
            f.kickbackLit = true
            f.saveLit = false
            f.targetsHitForSave = []
        }
        refreshKickLamps()
        pendingArrival = nil
        newBallCell = 0
        floors.forEach { $0.room.newGame() }
        drains = 0
        visited = []
        coreReached = false
        tokens = 0
        topRowThisBall = 0
        sectorsThisBall = 0
        tiltedThisBall = false
        ballSaveUntil = -1
        minimapKey = ""
        computeRoutes()                                    // the robot's goals again (cleared at the Core)
        floorDrops = 0
        nextBelowLeft = true
        nextAboveLeft = true
        game.reset()
        arrive(.fromBelow, on: 0, newBall: true)   // a new ball comes up from below on the bottom floor
        cameraRig.origin = floor.position
        refreshCamera()
        updateFlippers()                           // T8 M7 v2 (review): a button held across a rebuild acts on A1's flippers
    }

    func showBanner(_ text: String) {
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        labObjective(forBanner: text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + NlTableLayout.bannerSeconds
    }

    func sfx(_ s: MonSound) {
        if s != .flipper { lastHappening = s.rawValue; lastHappeningAt = gameTime }
        #if DEBUG
        if shotLab != nil { return }
        if playLab != nil, playLab?.isWatching != true { return }   // the robot plays silently unless watched
        #endif
        if usesKit { neonSfx(s); return }
        sound.play(s, volume: Float(settings.soundVolume))
    }

    // MARK: - T8 M9: Neon's sounds

    /// The theme's clips for the events the rooms and the cell call (MonSound names, so 9 to Alive's rooms are
    /// unchanged), and each one's gain. The machine's own sounds come from the kit (neonSfx).
    private static let neonClips: [MonSound: (clip: String, gain: Float)] = [
        .jackpot: ("nl_sfx_portal", 0.9), .lanesComplete: ("nl_sfx_breach", 0.9), .launch: ("nl_sfx_uplink", 0.75),
        .ramp: ("nl_sfx_ramp", 0.7), .scoopIn: ("nl_sfx_capture", 0.7), .diverter: ("nl_sfx_switch", 0.6),
        .lane: ("nl_sfx_blip", 0.5), .drain: ("nl_sfx_drain", 0.8), .orbit: ("nl_sfx_whoosh", 0.6),
        .superJackpot: ("nl_sfx_core", 1.0),
    ]
    private static let bedLoops = ["nl_loop_pad", "nl_loop_bass", "nl_loop_arp", "nl_loop_beat"]
    /// Each bed layer's level (× the sound slider): the bed sits under the table's sounds.
    private static let bedGain: [Float] = [0.30, 0.28, 0.24, 0.26]

    /// Neon, or a column with its own theme clips (NlColumn.themeClips): sounds through the shared kit.
    private var usesKit: Bool { column.neon || column.themeClips != nil || column.bedLoops != nil }
    private var themeClips: [MonSound: (clip: String, gain: Float)] { column.themeClips ?? Self.neonClips }

    private func neonSfx(_ s: MonSound) {
        let v = Float(settings.soundVolume)
        let clips = themeClips
        kit.preload(clips.values.map(\.clip))               // no-op once loaded
        switch s {
        case .flipper: kit.play(.flipper, volume: v * 0.32)
        case .sling: kit.play(.sling, volume: v * 0.6)
        case .bumper: kit.play(.bumper, volume: v * 0.65)
        case .standup, .captiveKnock: kit.play(.standup, volume: v * 0.6)
        case .spinner:                                     // one tick per 50 ms at most
            guard gameTime - lastSpinnerSound >= 0.05 else { return }
            lastSpinnerSound = gameTime
            kit.play(.spinner, volume: v * 0.5)
        case .kickback, .upKick, .scoopOut: kit.play(.kickout, volume: v * 0.7)
        case .gate: kit.play(.rollover, volume: v * 0.4)
        default:
            if let c = clips[s] { kit.play(clip: c.clip, volume: v * c.gain) }
        }
    }

    /// The bed: the pad always; the bass from the second row, the arpeggio from the third, the beat from the fourth
    /// (or in the Core's cell). Silent at game over and for a robot nobody watches.
    private func stepBed(_ dt: CGFloat) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { kit.stopLoops(); return }
        if rulesLab != nil { kit.stopLoops(); return }
        #endif
        if !column.neon {                                  // another table's bed: every layer while a game runs
            guard let layers = column.bedLoops, !layers.isEmpty else { return }
            kit.preloadLoops(layers.map(\.clip))
            let v = Float(settings.soundVolume)
            for l in layers { kit.setLoop(l.clip, target: game.isGameOver ? 0 : v * l.gain) }
            kit.stepLoops(dt: Float(dt))
            return
        }
        kit.preloadLoops(Self.bedLoops)                    // no-op once loaded
        let cell = pendingArrival?.floor ?? activeFloor
        let row = cell / max(1, column.width)
        let level = game.isGameOver ? -1 : row + (cell == column.finishCell ? 1 : 0)
        let v = Float(settings.soundVolume)
        for (i, name) in Self.bedLoops.enumerated() { kit.setLoop(name, target: i <= level ? v * Self.bedGain[i] : 0) }
        kit.stepLoops(dt: Float(dt))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        for touch in touches {
            let p = touch.location(in: view)   // screen points
            activeTouches[touch] = p.x < view.bounds.midX ? .left : .right
            nudge.swipeBegan(touch, at: p)
        }
        updateFlippers()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches where activeTouches[touch] != nil {
            // A quick flick of a flipper finger nudges the table.
            if let direction = nudge.swipeMoved(touch, to: touch.location(in: view)) { applyNudge(direction) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            nudge.swipeEnded(touch)
            activeTouches.removeValue(forKey: touch)
        }
        updateFlippers()
    }

    private func updateFlippers() {
        #if DEBUG
        if shotLab != nil { return }               // the robot has the flippers
        #endif
        var left = activeTouches.values.contains(.left) || padLeft || robotLeft
        var right = activeTouches.values.contains(.right) || padRight || robotRight
        #if DEBUG
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // tilted: dead flippers until the next ball
        if left && !leftFlipper.isPressed { sfx(.flipper) }
        if right && !rightFlipper.isPressed { sfx(.flipper) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
    }

    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { $0.isOnFloor }
        let outcome = nudge.nudge(direction, at: gameTime, balls: free.compactMap { $0.physicsBody })
        Nudge.haptic(for: outcome)
        switch outcome {
        case .ignored:
            return
        case .nudged:
            cameraRig.jolt(direction.unit, strength: Nudge.joltNudge)
        case .warning:
            cameraRig.jolt(direction.unit, strength: Nudge.joltWarning)
            cameraRig.shake(strength: 4, duration: 0.3)
            showBanner("TILT WARNING")
        case .tilt:
            cameraRig.jolt(direction.unit, strength: Nudge.joltTilt, duration: 0.35)
            cameraRig.shake(strength: 8, duration: 0.7)
            showBanner("TILT")
            tiltedThisBall = true
            updateFlippers()                                 // the flippers drop
        }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false
        padRight = false
        if leftFlipper != nil { updateFlippers() }
    }

    /// Pausing (Table 06's fix): a flipper finger still down stays held, so a cradled ball is still cradled after resume.
    private func releaseNonTouchControls() {
        padLeft = false
        padRight = false
        if leftFlipper != nil { updateFlippers() }
    }

    /// Game controller, every frame of play: shoulders/triggers flip; touches keep working alongside.
    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if let direction = pad.nudge { applyNudge(direction) }
        if pad.left != padLeft || pad.right != padRight {
            padLeft = pad.left
            padRight = pad.right
            updateFlippers()
        }
    }

    // MARK: - Game loop

    override func update(_ realTime: TimeInterval) {
        var step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        #if DEBUG
        if let lab = playLab { step *= Double(lab.physicsSpeed) }   // the Play Lab's pass (120 Hz steps)
        #endif
        lastRealTime = realTime
        gameTime += step
        frameStep = CGFloat(step)
        let now = gameTime
        #if DEBUG
        if shotLab != nil {                        // Shot Lab: the robot's frame instead of a game frame
            updateShotLab(CGFloat(step))
            return
        }
        #endif
        if let at = buildNextMazeAt, gameTime >= at { buildNextMazeAt = nil; prepareNextMaze() }   // T8 M7 v2
        if isAttractMode { return }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        #if DEBUG
        updatePlayLab(now)
        rulesLab?.update(now: now)
        #endif
        for f in floors {                        // every floor's flippers (an idle floor's fall back to rest)
            f.leftFlipper.step(dt: dt)
            f.rightFlipper.step(dt: dt)
        }
        updateRides(dt)
        floors.forEach { $0.room.update(dt) }
        if usesKit { stepBed(dt) }
        // T10 M3 v1: during a move between floors the ball's cell is the one it's going to.
        if let tick = column.tick, !game.isGameOver, let banner = tick(dt, pendingArrival?.floor ?? activeFloor) {
            showBanner(banner)
        }
        if game.status != room.status { game.status = room.status }   // the ball's room owns the HUD status line
        handBallsToSwingingFlippers()
        for f in floors { f.slingshots.forEach { $0.settle() } }
        governInlanes()                          // the inlane speed limit (InlaneGovernor, shared)

        for f in floors {
            for t in f.targets {
                if let until = f.targetFlashUntil[t.name], now >= until {
                    f.targetFlashUntil[t.name] = nil
                    f.setTargetFlash(t.face, false)
                }
            }
        }

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }
        if let at = unlockBannerAt, now >= at {           // T8 M7 v3
            unlockBannerAt = nil
            showBanner("GRID EXPANDED · 4 × 4 MAZES UNLOCKED")
        }

        // The drain: a floor ball across its floor's drain line drops to the floor below (FROM ABOVE there), unless the
        // table's column says a drain on that floor costs a ball (Neon: the bottom floor). A new ball comes up from below
        // on the bottom floor.
        let drained = balls.filter { $0.isOnFloor && $0.position.y < NlCellLayout.drainLineY }
        if !drained.isEmpty {
            let from = (drained.first?.parent as? NlCellFloor)?.index ?? activeFloor
            let row = from / column.width             // T8 M4 v1: down one row, same column
            drained.forEach { removeBall($0) }
            if balls.isEmpty, nextBallAt == nil {
                // The bottom floor has nowhere to drop to, so a drain there always costs a ball.
                var saveOn = now < ballSaveUntil
                #if DEBUG
                if rulesNoBallSave { saveOn = false }
                #endif
                if column.neon, column.drainCostsBall(row) || row == 0, saveOn, !tiltedThisBall, !game.isGameOver {
                    ballSaveUntil = -1                         // T8 M9: one save per ball
                    game.ballSaved()
                    showBanner("BALL SAVED")
                    sfx(.drain)
                    labEvent("ballSave")
                    pendingArrival = (.fromBelow, from)        // up again on the same cell, the same ball
                    nextBallAt = now + 0.8
                } else if column.drainCostsBall(row) || row == 0 {
                    drains += drained.count
                    cameraRig.shake(strength: 3, duration: 0.25)
                    sfx(.drain)
                    let bonusPaid = column.neon && awardBonus()   // T8 M9: before the multiplier resets
                    game.ballDrained()
                    if game.isGameOver, column.nextMaze != nil { buildNextMazeAt = now + 0.6 }   // T8 M7 v2
                    newBallCell = column.ballLost(from)    // T10 M3 v1: the column says where the next ball comes up
                    pendingArrival = nil            // a new ball (FROM BELOW on that cell; Neon's: the bottom floor)
                    // T8 M9 (review): the next ball's arrival banner waits until the BONUS banner has been read.
                    if !game.isGameOver { nextBallAt = now + (bonusPaid ? max(0.8, NlTableLayout.bannerSeconds) : 0.8) }
                } else {
                    pendingArrival = (.fromAbove, from - column.width)
                    floorDrops += 1
                    let delay = moveCamera(to: from - column.width, from: from)   // the pan (or transition) starts now
                    labEvent("floorDown")
                    sfx(.gate)
                    nextBallAt = now + delay
                }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            // No pending arrival = a new ball (after a lost ball or a watchdog rescue): up from below on the bottom floor.
            let isNewBall = pendingArrival == nil
            let next = pendingArrival ?? (.fromBelow, newBallCell)
            pendingArrival = nil
            arrive(next.arrival, on: next.floor, newBall: isNewBall)
        }
        #if DEBUG
        checkPlayLabGame(now)
        #endif
    }

    /// A floor ball within reach of a flipper swinging up this frame belongs to the flipper model for the physics step
    /// (ghosted from the flippers); NlFlipper.solveSwing works out the frame afterwards (CHOMP! M2 v10).
    private func handBallsToSwingingFlippers() {
        guard NlTableLayout.flipperModel else { return }
        let r = NlTableLayout.ballRadius
        for ball in balls where ball.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(ball.position, ballRadius: r) {
                ball.flipperGhostSteps = max(ball.flipperGhostSteps, 1)
            }
        }
    }

    /// Hot inlane feeds: a ball rolling down an inlane is held to InlaneGovernor.maxSpeed so a held flipper can trap it.
    private func governInlanes() {
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: NlTableLayout.governorGuide,
                                                 mirrorSum: NlTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    /// The solid blocks (closed outlines): a floor ball whose centre ends up inside one is put back just outside its
    /// nearest edge, with any velocity into that edge removed (CHOMP! M3 v13).

    private func keepOutOfSolids(_ ball: NlBall) {
        let p = ball.position
        for closed in floor.solidBlocks where closed.count > 3 {
            let poly = Array(closed.dropLast())                  // last point repeats the first
            var inside = false
            var j = poly.count - 1
            for i in 0..<poly.count {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            guard inside else { continue }
            var best = CGFloat.greatestFiniteMagnitude
            var q = p
            for i in 0..<poly.count {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                let dx = b.x - a.x, dy = b.y - a.y
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / max(dx * dx + dy * dy, 0.001)))
                let c = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
                let d = hypot(p.x - c.x, p.y - c.y)
                if d < best { best = d; q = c }
            }
            let len = max(best, 0.001)
            let n = CGVector(dx: (q.x - p.x) / len, dy: (q.y - p.y) / len)      // outward (inside → the edge)
            let r = NlTableLayout.ballRadius + 0.5
            ball.position = CGPoint(x: q.x + n.dx * r, y: q.y + n.dy * r)
            if let body = ball.physicsBody {
                let v = body.velocity
                let vn = v.dx * n.dx + v.dy * n.dy
                if vn < 0 { body.velocity = CGVector(dx: v.dx - vn * n.dx, dy: v.dy - vn * n.dy) }
            }
            return
        }
    }

    override func didSimulatePhysics() {
        let r = NlTableLayout.ballRadius
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if ball.flipperGhostSteps > 0 { ball.flipperGhostSteps -= 1 }
            if ball.isOnFloor {
                leftFlipper.solveSwing(ball, ballRadius: r)
                rightFlipper.solveSwing(ball, ballRadius: r)
                keepOutOfSolids(ball)
                checkOutlaneSave(ball)
            }
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            if speed > NlTableLayout.maxBallSpeed {
                let scale = NlTableLayout.maxBallSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            room.ballMoved(ball)                   // the room's line crossings (the Switchyard's ramp entry)
            ball.previousPosition = ball.position
            ball.previousVelocity = body.velocity
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        #if DEBUG
        if flyTest, !cameraRig.isFlying, gameTime >= flyTestNext, floors.count > 1 {
            let to = (flyTestCell + 1) % floors.count
            _ = moveCamera(to: to, from: flyTestCell)
            flyTestCell = to
            flyTestNext = gameTime + 3
        }
        #endif
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: cameraStep)
        if cameraRig.origin != lastCameraOrigin {          // a pan to another cell: count the next second as "pan"
            lastCameraOrigin = cameraRig.origin
            panUntil = gameTime + 1
        }
        if cameraRig.isFlying { panUntil = max(panUntil, gameTime + 0.3) }
        cullFloors()
        if !moveMarks.isEmpty {                            // T8 M4 v3: the marks show while the camera is pulled back
            let a = cameraRig.overviewAmount
            moveMarks.forEach { $0.alpha = a }
            if !cameraRig.isFlying { endCellTransition() }
        }
        placeBuildTag()
    }

    // MARK: - Outlane saves

    /// A lit save fires when a floor ball crosses the trigger height going down in its outlane: the ball is put at the
    /// outlane's centre and kicked out through the mouth, across to the far flipper (NlTableLayout.kick…).
    private func checkOutlaneSave(_ ball: NlBall) {
        let p0 = ball.previousPosition, p = ball.position
        let y = NlTableLayout.outlaneTriggerY
        guard p0.y >= y, p.y < y else { return }
        let left = p.x < NlTableLayout.outlaneMaxX
        let right = p.x > NlTableLayout.mirrorSum - NlTableLayout.outlaneMaxX
        guard let f = ball.parent as? NlCellFloor ?? floor,
              (left && f.kickbackLit) || (right && f.saveLit), let body = ball.physicsBody else { return }
        let a = NlTableLayout.kickAngle, k = NlTableLayout.kickSpeed
        let from = NlTableLayout.kickFromLeft
        if left {
            f.kickbackLit = false
            ball.position = from
            body.velocity = CGVector(dx: k * cos(a), dy: k * sin(a))
            showBanner("KICKBACK")
            labEvent("kickback")
        } else {
            f.saveLit = false
            ball.position = CGPoint(x: NlTableLayout.mirrorSum - from.x, y: from.y)
            body.velocity = CGVector(dx: -k * cos(a), dy: k * sin(a))
            showBanner("OUTLANE SAVE")
            labEvent("outlaneSave")
        }
        ball.previousPosition = ball.position
        f.refreshKickLamps()
        sfx(.kickback)
        hitHaptic.impactOccurred(intensity: 0.9)
        cameraRig.shake(strength: 3, duration: 0.2)
    }

    /// Every floor's save lamps (each shows its own floor's saves).
    private func refreshKickLamps() {
        floors.forEach { $0.refreshKickLamps() }
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        let ballish = NlPhysicsCategory.ball | NlPhysicsCategory.ghostBall
        if a.categoryBitMask & ballish != 0 {
            ballBody = a; other = b
        } else if b.categoryBitMask & ballish != 0 {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? NlBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case NlPhysicsCategory.slingshot:
            // The kicking face is a child of the slingshot node.
            if let sling = node.parent as? NlSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                labEvent("sling")
                score(NlPoints.slingshot)
                hitHaptic.impactOccurred(intensity: 0.6)
                sparkBurst(in: ballNode.parent ?? self, at: ballNode.position,
                           color: column.neon ? NlNeon.cyan : cellColors((ballNode.parent as? NlCellFloor)?.index ?? 0).wall)
                sfx(.sling)
            }
        case NlPhysicsCategory.target:
            // The room's targets: the cell scores and flashes them and counts them for the outlane save; the room says what
            // they do (the Switchyard: turn the turntable or step the bridge) and what the banner reads.
            guard let tf = floors.first(where: { f in f.targets.contains(where: { $0.body === node }) }),
                  let t = tf.targets.first(where: { $0.body === node }) else { break }
            if let last = targetLastHit[t.name], gameTime - last < 0.15 { break }
            targetLastHit[t.name] = gameTime
            if !tf.saveLit, !tf.isCore {                    // T8 M6 v1: the Core's one target doesn't light a save
                tf.targetsHitForSave.insert(t.name)
                if tf.targetsHitForSave.count == tf.targets.count {   // all this floor's targets: light its outlane save
                    tf.saveLit = true
                    tf.targetsHitForSave = []
                    tf.refreshKickLamps()
                    showBanner("OUTLANE SAVE LIT")
                    labEvent("saveLit")
                }
            }
            labEvent(tf.room.targetEvents[t.name] ?? "target")
            score(NlPoints.target)
            showBanner(tf.room.targetHit(t.name))
            sfx(.standup)
            hitHaptic.impactOccurred(intensity: 0.7)
            tf.setTargetFlash(t.face, true)                 // back to its colour in update()
            tf.targetFlashUntil[t.name] = gameTime + 0.12
        default:
            break
        }
    }
}

extension NlTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

private extension SKShapeNode {
    /// Configure a freshly made shape inline.
    func then(_ configure: (SKShapeNode) -> Void) -> SKShapeNode {
        configure(self)
        return self
    }
}

extension NlTableScene {
    /// T8 M7 v3: a Core breach (from NlCoreRoom). On a generated 3 × 3 maze, in a player's game, the first one unlocks
    /// 4 × 4 mazes (saved; from the next maze built) and says so after the breach banner. Robot games and the hand-made
    /// test maze (Shot Lab) never unlock.
    /// T8 M9: the menu changed the maze size: the maze built behind the Menu is the old size, so Play builds a new one.
    /// T8 M9: a cell's colours and art (NlColumn.cellColors / cellDecor), for its floor (NlCellFloor).
    func cellColors(_ cell: Int) -> (floor: SKColor, wall: SKColor) {
        column.cellColors?(cell) ?? (Self.floorColor, Self.wallColor)
    }
    func decorateCell(_ cell: Int, floor: SKNode) { column.cellDecor?(cell, floor) }

    func mazeSizeChanged() {
        mazeReady = false
        buildNextMazeAt = nil
    }

    func coreBreached() {
        guard column.mazeSeed != nil, column.width == 3, !game.isRobot, !NlColumn.neonGrid4Unlocked else { return }
        NlColumn.setNeonGrid4Unlocked(true)
        NlColumn.setNeonGridSize(4)
        unlockBannerAt = gameTime + NlTableLayout.bannerSeconds
        labEvent("gridUnlock")
    }

    /// A shot event for the labs (a no-op in play and in Release builds).
    func labEvent(_ name: String) {
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        if playLabShotObjectives.contains(name) { playLab?.objective(name, now: gameTime) }
        #endif
    }
}

#if DEBUG
// MARK: - M1 v2: the Shot Lab host (CHOMP!'s pattern). The robot sweeps flip timings from both flippers and records
// the first shot each flip makes. Run in the Simulator: tools/shotlab_run.sh neon
extension NlTableScene: ShotLabHost {
    var shotLabTableName: String { column.labName }

    /// The room's shots end a trial; slings are noted only.
    var shotLabMajorEvents: Set<String> { room.shotLabMajorEvents }

    /// CHOMP!'s gravity (−6.0) rolls a cradled ball slowly; its sweep runs to 0.85 s, so this one does too.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...1.00 }   // T10 M3 v2: from the new cradle the roll is longer

    /// T10 M3 v2: the kit's angled feeds (T11 port, 2026-11-24) bring an inlane ball to the flipper ~0.9 s after the
    /// release (it was ~0.6 s with the r 120 bend), past the default 0.30–0.90 sweep.
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.30...1.30 }

    /// Cradled as on CHOMP! (same flipper: 80 long, 30° rest, 51° stroke, 30 pt ball): dropped 40 pt out, above the raised
    /// flipper by the ball's radius + 5. The inlane start is the inlane's centre line under the guide post.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = NlTableLayout.flipperTravel - NlTableLayout.flipperRestAngle
        // T10 M3 v2: with the angled feeds a held ball rests in the V between the guide's 20° slant and the raised
        // flipper, (203, 229) on the left (12 along, 26 above). Dropped at the old spot (40 out) it rolled into the V and
        // was still rocking at ~60 pt/s at the 1.2 s check, so every cradle trial was invalid.
        let along: CGFloat = 12, above: CGFloat = NlTableLayout.ballRadius + 11
        let l = NlCellLayout.pivotLeft
        // T8 M6 v6: dropped there, the ball settled at (203.5, 230.2); a ball that rolls into the cradle in play rests 1 pt
        // further out, at (204.5, 230.6) (the flip log, every robot drop), and after the drop it starts rolling 50 ms
        // sooner. So the cradle shots were measured 50 ms late for play. The Shot Lab now drops it where play rests.
        _ = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let left = CGPoint(x: 204.5, y: 230.6)
        let right = CGPoint(x: NlTableLayout.mirrorSum - left.x, y: left.y)
        let ix = (NlCellLayout.laneGuidePostLeft.x + NlCellLayout.slingLeft[0].x) / 2
        let iy = NlCellLayout.laneGuidePostLeft.y + 10
        let r = NlCellLayout.pivotRight
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true,
                                                                inlaneX: NlTableLayout.mirrorSum - ix, inlaneTopY: iy))]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        let was = index == 0 ? leftFlipper.isPressed : rightFlipper.isPressed      // T8 M6 v6: the flip log
        if was != pressed {
            logFlip(pressed ? "slpress" : "slrelease", side: index, aim: nil, now: shotLabTime)
            if !pressed, shotLabBall.map({ hypot($0.velocity.dx, $0.velocity.dy) < 40 }) == true {
                flipTrace[index] = (shotLabTime, shotLabTime + 0.05)
            }
        }
        if index == 0 { leftFlipper.isPressed = pressed } else { rightFlipper.isPressed = pressed }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = NlBall(at: point)
        if column.neon { ball.applyNeon() }
        floor.addChild(ball)
        balls.append(ball)
    }

    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    /// Every ball gone, nothing riding, no ball due.
    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        for f in floors {                           // the robot measures the bare table: no saves
            f.kickbackLit = false
            f.saveLit = false
        }
        refreshKickLamps()
        floors.forEach { $0.room.shotLabReset() }   // and the rooms as a new game has them
    }

    /// The room's probes (the Switchyard: the shot line and the RAILS target's height).
    var shotLabProbes: [ShotLab.Probe] { room.shotLabProbes }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }

    /// T8 M6 v2: `-nlShotCell N` (DEBUG launch argument) sweeps cell N instead of A1, so the Shot Lab can measure any
    /// room (8 = C3, the Core). Out of range or missing = 0.
    static let shotLabCell: Int = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-nlShotCell"), i + 1 < a.count, let n = Int(a[i + 1]) else { return 0 }
        return n
    }()

    /// T8 M6 v3 (Aaron 2026-11-29: "a debug to skip to C1"): the cells as the pause card's Skip-to grid lays them out,
    /// top row first (name, index).
    var debugCellRows: [[(name: String, index: Int, room: String)]] {
        let w = column.width, rows = floors.count / max(1, w)
        return (0..<rows).reversed().map { r in (0..<w).map { c in
            (column.cellName(r * w + c), r * w + c, Self.debugRoomName(floors[r * w + c].room)) } }
    }

    /// T8 M8 v6: the room's short name under its SKIP TO cell (NlWordRoom → Word), so a room can be found to test.
    static func debugRoomName(_ room: NlRoom) -> String {
        var s = String(describing: type(of: room))
        for p in ["Nta", "Nl"] where s.hasPrefix(p) { s.removeFirst(p.count); break }
        if s.hasSuffix("Room") { s.removeLast(4) }
        return s
    }

    /// Takes the ball off the table and brings it up from below on cell `i`, as a move to that cell would (the
    /// camera flies there). No ball is lost; the cell counts as visited (a dead end says so, the Core pays).
    func debugSkip(to i: Int) {
        guard floors.indices.contains(i), !isAttractMode, !game.isGameOver, shotLab == nil else { return }
        removeAllBalls()
        pendingArrival = (.fromBelow, i)
        let delay = i == activeFloor ? Self.floorMoveDelay : moveCamera(to: i, from: activeFloor)
        nextBallAt = gameTime + delay
        labEvent("debugSkip")
    }

    /// T8 M9: the How to Play pose: no build tag or minimap, one ball resting on the left flipper, the room in its
    /// pose state (NlRoom.debugPose), the scene paused. Prints the floor → screen mapping (points) for the picture script.
    /// `floor`: the floor (cell row) to pose on; 9 to Alive poses its rooms on floors 1–11 of the Rules Lab column.
    func debugPose(floor poseFloor: Int = 0) {
        guard floors.indices.contains(poseFloor) else { return }
        buildTag?.isHidden = true
        buildTagBack?.isHidden = true
        minimapNode?.isHidden = true
        removeAllBalls()
        nextBallAt = nil
        pendingArrival = nil
        setActiveFloor(poseFloor)
        if let cradle = shotLabFlippers.first?.cradle { shotLabPlaceBall(at: cradle) }
        room.debugPose()
        game.banner = nil
        game.status = nil
        refreshCamera()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.isGamePaused = true
            let a = self.poseScreen(.zero), b = self.poseScreen(CGPoint(x: 600, y: 1060))
            print("NLPOSE \(Self.debugRoomName(self.room)) map \(a.x),\(a.y) \(b.x),\(b.y) view \((self.view ?? self.hostView)?.bounds.size ?? .zero)")
        }
    }

    /// A point on the active floor → screen points (the camera has no rotation).
    private func poseScreen(_ p: CGPoint) -> CGPoint {
        let sp = floor.convert(p, to: self)
        guard let cam = camera, let v = view ?? hostView else { return .zero }
        let s = cam.xScale
        return CGPoint(x: v.bounds.midX + (sp.x - cam.position.x) / s, y: v.bounds.midY - (sp.y - cam.position.y) / s)
    }

    func debugStartShotLab() {
        kit.stopLoops()                            // T8 M9 (review): the lab returns before the bed steps
        stopPlayLab(saving: true)                  // a Shot Lab started mid Play Lab ends that run first
        isAttractMode = false
        labUseTestMaze()
        removeAllBalls()
        setActiveFloor(floors.indices.contains(Self.shotLabCell) ? Self.shotLabCell : 0)           // the robot plays the bottom floor (or `-nlShotCell N`)
        cameraRig.origin = floor.position
        shotLabTime = 0
        for f in floors {
            f.kickbackLit = false
            f.saveLit = false
        }
        refreshKickLamps()
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

    /// T8 M10 v1: the lab's balls all belong to A1, in the whole grid's coordinates, and nothing drains them. One that
    /// went down an upper cell's chute landed on the roof of the cell below and counted as stuck there ((995, 2236), 22
    /// of 80 drops). In a game it is taken at the drain line, so the lab takes it there too.
    private func labDrainUpperCells() {
        typealias C = NlCellLayout
        guard floor.index == 0 else { return }
        let across = C.cellSize.width + column.floorGap, up = C.cellSize.height + column.floorGap
        let chute = C.outerWall[0].x...C.outerWall[C.outerWall.count - 1].x
        for ball in balls {
            let p = ball.position
            let x = p.x - (p.x / across).rounded(.down) * across
            // From the roof below (one gap under the cell) up to the cell's drain line.
            let y = p.y - ((p.y + column.floorGap) / up).rounded(.down) * up
            if p.y > C.cellSize.height, chute.contains(x), y < C.drainLineY { removeBall(ball) }
        }
    }

    /// The robot's frame: only what the physics and shot detection need (no arrivals, drains or banners).
    fileprivate func updateShotLab(_ realDt: CGFloat) {
        guard let lab = shotLab else { return }
        let speed = CGFloat(lab.physicsSpeed)
        physicsWorld.speed = speed
        let dt = realDt * speed
        shotLabTime += TimeInterval(dt)
        let now = shotLabTime
        lastStep = dt
        // T8 M10 v1: every cell's flippers, as in a game. The others hung loose from their pivots, and one that had swung
        // right round held a ball up on the inlane's slant (the Sling Lab's stopped balls, here and on 9 to Alive).
        for f in floors {
            f.leftFlipper.step(dt: dt)
            f.rightFlipper.step(dt: dt)
        }
        handBallsToSwingingFlippers()
        floors.forEach { f in f.slingshots.forEach { $0.settle() } }
        governInlanes()
        traceFlips(now)
        labDrainUpperCells()
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()          // launched by tools/shotlab_run.sh neon → quit
        }
    }
}

// MARK: - M1 v2: the Play Lab host (CHOMP!'s pattern). Robot players at four skills play whole games of the cell as a
// bottom-row cell; the report shows drains, stuck balls and which shots get made. tools/playlab_run.sh neon
extension NlTableScene: PlayLabHost {
    var playLabTableName: String { column.labName }
    var playLabBallRadius: CGFloat { NlTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    /// Shot events that count as objectives the first time each game (labEvent reports them): the cell's and the room's.
    var playLabShotObjectives: Set<String> { cachedShotObjectives }

    /// The room's objectives, then the cell's (the ways in, the saves, tilt).
    var playLabObjectives: [PlayObjective] {
        labUnique(labRooms.flatMap(\.playLabObjectives)) { $0.name } +
        [PlayObjective(name: "fromBelow", text: "A ball comes in from below"),
         PlayObjective(name: "fromAbove", text: "A ball comes in from above"),
         PlayObjective(name: "fromLeft", text: "A ball comes in from the left"),
         PlayObjective(name: "fromRight", text: "A ball comes in from the right"),
         PlayObjective(name: "kickback", text: "The kickback saves a ball"),
         PlayObjective(name: "saveLit", text: "Light the outlane save (all the room's targets)"),
         PlayObjective(name: "outlaneSave", text: "The outlane save saves a ball"),
         PlayObjective(name: "floorDown", text: "A drain drops the ball to the floor below"),
         PlayObjective(name: "floorUp", text: "Out the top exit to the floor above"),
         PlayObjective(name: "tilt", text: "Tilt")] +
        (column.finishCell != nil ? [PlayObjective(name: "core", text: "Reach the Core (the maze's finish)"),
                                     PlayObjective(name: "deadEnd", text: "Find a dead end")] : []) +
        (column.width > 1 ? [PlayObjective(name: "cellLeft", text: "Out the left exit to the cell beside"),
                             PlayObjective(name: "cellRight", text: "Out the right exit to the cell beside")] : [])
    }

    /// Where a 30 pt ball rests on the raised flipper: CHOMP!'s measured spot (M4 v2) moved with the pivot — the same
    /// flipper. Flip delays: the middle of each Shot Lab window, 120 Hz (filled in from this table's own Shot Lab).
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = NlTableLayout.flipperRestAngle
        let rightRest = CGPoint(x: NlCellLayout.pivotRight.x - 7, y: NlCellLayout.pivotRight.y + 32)
        let leftRest = CGPoint(x: NlTableLayout.mirrorSum - rightRest.x, y: rightRest.y)
        var flippers = [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: NlTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: leftRest, rightButton: false, upper: false,
                                 shots: labUnique(labRooms.flatMap(\.leftShots)),
                                 shots60: labUnique(labRooms.flatMap(\.leftShots60)),
                                 inlane: labUnique(labRooms.flatMap(\.leftInlane)),
                                 inlane60: labUnique(labRooms.flatMap(\.leftInlane60)),
                                 feedCatchSpeed: 300,
                                 cradleStillSpeed: Self.labCradleStill,
                                 tipLead: 0.05,
                                 passDelay: PlayLabWindows.passDelay(table: column.labName, flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: column.labName, flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: NlTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: rightRest, rightButton: true, upper: false,
                                 shots: labUnique(labRooms.flatMap(\.rightShots)),
                                 shots60: labUnique(labRooms.flatMap(\.rightShots60)),
                                 inlane: labUnique(labRooms.flatMap(\.rightInlane)),
                                 inlane60: labUnique(labRooms.flatMap(\.rightInlane60)),
                                 feedCatchSpeed: 300,
                                 cradleStillSpeed: Self.labCradleStill,
                                 tipLead: 0.05,
                                 passDelay: PlayLabWindows.passDelay(table: column.labName, flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: column.labName, flipper: "right", sixty: true))]
        // T8 M9 v2: a raised feed rocks between the guide and the flipper for a while before it settles under
        // labCradleStill; the robot's 2.5 s default gave up on about a third of them (lab thread, 12-24). With 6 s
        // the experts caught 16 of 28 raised feeds (playlab-neon-2026-12-24T23-52-40Z, override run).
        for i in flippers.indices { flippers[i].catchSeconds = 6 }
        return flippers
    }

    // The robot's shot delays and inlane bands are the rooms' (each from its own Shot Lab). T8 M6 v4: the flippers are
    // built once per run, so they carry EVERY room type's shots (their names differ: block1, ramp, coreHit …) and the
    // room the ball is in picks by name through `robotWanted`. Since M6 v1 put a Vault in A1 they carried only the
    // Vault's, so the robot never aimed a Switchyard shot.

    /// T8 M6 v5 (Aaron 2026-11-29: "Do 1."): the robot shoots from the cradle only once the ball is under 15 pt/s
    /// (the shared default is 60). The angled-feed V rocks a held ball, so at 60 every drop started differently.
    /// Play Lab, 8 games each: 60 → 2 climbs to B2, 1.31 balls lost/min; 15 → 18 climbs, 0.68/min (cross SWITCH
    /// flips 52–72 pt along, was 39–100); 30 → 9 climbs, 0.62/min, the Core reached twice.
    static let labCradleStill: CGFloat = 15

    /// One room of each type, in cell order (the labs' shots and objectives).
    fileprivate var labRooms: [NlRoom] {
        if let make = column.labRooms { return make() }              // T8 M7 v1: one of each type the maze can have
        var seen = Set<ObjectIdentifier>()
        return floors.map(\.room).filter { seen.insert(ObjectIdentifier(type(of: $0))).inserted }
    }

    /// The first entry of each name.
    private func labUnique<T>(_ items: [T], name: (T) -> String) -> [T] {
        var seen = Set<String>()
        return items.filter { seen.insert(name($0)).inserted }
    }
    private func labUnique(_ items: [(name: String, delay: Double)]) -> [(name: String, delay: Double)] {
        labUnique(items) { $0.name }
    }
    private func labUnique(_ items: [(name: String, lo: CGFloat, hi: CGFloat)]) -> [(name: String, lo: CGFloat, hi: CGFloat)] {
        labUnique(items) { $0.name }
    }

    func playLabStartGame(variant: Int) -> String {
        game.isRobot = true
        playLabStarting = true
        newGame()
        playLabStarting = false
        physicsWorld.speed = playLab?.physicsSpeed ?? 1
        return column.mazeSeed.map { "maze \($0)" } ?? ""     // T8 M7 v2: each lab game's maze, in the report
    }

    func playLabEndGame() -> [String: Int] {
        if !game.isGameOver {
            removeAllBalls()
            nextBallAt = nil
        }
        return ["drains": drains, "floorDrops": floorDrops]
    }

    func playLabStop() {
        game.isRobot = false
    }

    /// Starts the Play Lab (robot players at four skills, 120 Hz, or as the launch arguments say). Menu or a new game
    /// stops it, saving the games played so far.
    func debugStartPlayLab() {
        shotLab = nil
        stopPlayLab(saving: true)
        isAttractMode = false
        let lab = PlayLab(host: self)
        playLab = lab
        lab.beginGame(now: gameTime)
    }

    /// Everything the robot needs to know this frame, and its buttons applied. Riding balls count as held.
    fileprivate func updatePlayLab(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if game.isGameOver || playLabNextAt != nil {
            if robotLeft || robotRight { robotLeft = false; robotRight = false; updateFlippers() }
            return
        }
        let view = PlayRobotView(now: now, balls: balls.map { b in
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: !b.isOnFloor,
                               isHeld: !b.isOnFloor, onPlunger: false, id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted())
        runWatchdog(now, lab)
        traceFlips(now)
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge {
            logFlip("nudge", side: -1, aim: "\(direction)", now: now)
            applyNudge(direction)
        }
        if cmd.left != robotLeft || cmd.right != robotRight {
            if cmd.left != robotLeft { logFlip(cmd.left ? "press" : "release", side: 0, aim: cmd.aimedFrom == 0 ? cmd.aimedAt : nil, now: now) }
            if cmd.right != robotRight { logFlip(cmd.right ? "press" : "release", side: 1, aim: cmd.aimedFrom == 1 ? cmd.aimedAt : nil, now: now) }
            if robotLeft, !cmd.left { flipTrace[0] = (now, now + 0.05) }
            if robotRight, !cmd.right { flipTrace[1] = (now, now + 0.05) }
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
    }

    /// T8 M6 v6: the ball every 50 ms for 1 s after a release (play or Shot Lab).
    fileprivate func traceFlips(_ now: TimeInterval) {
        for (side, tr) in flipTrace {
            if now - tr.from > 1.0 { flipTrace[side] = nil }
            else if now >= tr.next {
                logFlip("trace", side: side, aim: String(format: "%.3f", now - tr.from), now: now)
                flipTrace[side] = (tr.from, tr.next + 0.05)
            }
        }
    }

    /// T8 M6 v6: one line of the flip log: the ball nearest that flipper's pivot (position, velocity, distance from
    /// the pivot), the cell, and the shot aimed at (on an aimed press).
    fileprivate func logFlip(_ kind: String, side: Int, aim: String?, now: TimeInterval) {
        let pivot = side == 1 ? NlCellLayout.pivotRight : NlCellLayout.pivotLeft
        let b = balls.filter { $0.isOnFloor && $0.parent === floor }
            .min { hypot($0.position.x - pivot.x, $0.position.y - pivot.y) < hypot($1.position.x - pivot.x, $1.position.y - pivot.y) }
        let p = b?.position ?? .zero, v = b?.physicsBody?.velocity ?? .zero
        func r(_ x: CGFloat) -> String { String(format: "%.1f", x) }
        flipLog.append("{\"t\":\(String(format: "%.4f", now)),\"k\":\"\(kind)\",\"s\":\(side),\"cell\":\(activeFloor),"
            + "\"aim\":\"\(aim ?? "")\",\"x\":\(r(p.x)),\"y\":\(r(p.y)),\"vx\":\(r(v.dx)),\"vy\":\(r(v.dy)),"
            + "\"along\":\(r(hypot(p.x - pivot.x, p.y - pivot.y))),\"ball\":\(b == nil ? 0 : 1),"
            + "\"w\":\(r(b?.physicsBody?.angularVelocity ?? 0)),\"rot\":\(String(format: "%.4f", (side == 1 ? rightFlipper : leftFlipper).zRotation)),"
            + "\"up\":\((side == 1 ? rightFlipper : leftFlipper).isPressed ? 1 : 0)}")
        if flipLog.count % 25 == 0 {
            try? FileManager.default.createDirectory(at: LabFiles.folder, withIntermediateDirectories: true)
            try? flipLog.joined(separator: "\n").write(to: LabFiles.folder.appendingPathComponent("nl-fliplog.jsonl"),
                                                       atomically: true, encoding: .utf8)
        }
    }

    /// A ball off the table, or one that hasn't moved 4 pt in 5 s while not riding or cradled, is recorded as an
    /// incident and served again (no ball lost).
    private func runWatchdog(_ now: TimeInterval, _ lab: PlayLab) {
        let w = NlTableLayout.worldSize
        for ball in balls {
            let id = ObjectIdentifier(ball)
            let p = ball.position
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > w.width + 30 || p.y > w.height + 30 {
                watchdogRescue("offTable", ball, now, lab)
                continue
            }
            if !ball.isOnFloor || isCradled(ball) || p.y < NlCellLayout.drainLineY {
                watchSpots[id] = (p, now)
                continue
            }
            if let spot = watchSpots[id], hypot(p.x - spot.0.x, p.y - spot.0.y) < 4 {
                if now - spot.1 > 5 { watchdogRescue("stuck", ball, now, lab) }
            } else {
                watchSpots[id] = (p, now)
            }
        }
    }

    /// A ball resting on a raised flipper is being held on purpose.
    private func isCradled(_ ball: NlBall) -> Bool {
        let flippers = playLabFlippers
        for (i, pressed) in [leftFlipper.isPressed, rightFlipper.isPressed].enumerated() where pressed {
            let c = flippers[i].cradle
            if hypot(ball.position.x - c.x, ball.position.y - c.y) < 30 { return true }
        }
        return false
    }

    private func watchdogRescue(_ kind: String, _ ball: NlBall, _ now: TimeInterval, _ lab: PlayLab) {
        let p = ball.position
        let x = p.x.isFinite ? Double(p.x) : -1, y = p.y.isFinite ? Double(p.y) : -1
        lab.incident(PlayIncident(kind: kind, x: x.rounded(), y: y.rounded(), upper: !ball.isOnFloor,
                                  time: lab.elapsed(now: now).rounded()))
        watchSpots[ObjectIdentifier(ball)] = nil
        removeBall(ball)
        if balls.isEmpty, nextBallAt == nil { nextBallAt = now + 0.5 }      // served again, no ball lost
        showBanner("WATCHDOG · \(kind == "stuck" ? "STUCK BALL" : "BALL OFF THE TABLE") AT \(Int(x)), \(Int(y))")
    }

    var playLabGoals: [PlayGoal]? {
        let need = floor.targets.map(\.name).filter { !floor.targetsHitForSave.contains($0) }.compactMap { room.targetEvents[$0] }
        let g = room.robotGoals(saveNeeds: floor.saveLit ? [] : need)
        return g.isEmpty ? nil : g
    }

    /// The shots the table wants, most wanted first: the room decides, given the targets still needed for the save.
    private func robotWanted() -> [String] {
        let need = floor.targets.map(\.name).filter { !floor.targetsHitForSave.contains($0) }.compactMap { room.targetEvents[$0] }
        let saveNeeds = floor.saveLit ? [] : need
        playLabLit = room.robotLit(saveNeeds: saveNeeds)
        return room.robotWanted(saveNeeds: saveNeeds)
    }

    /// Banners that double as objectives.
    fileprivate func labObjective(forBanner text: String) {
        guard let lab = playLab else { return }
        if text == "TILT" { lab.objective("tilt", now: gameTime) }
    }

    /// At game over (or after the cap) the game is recorded; the next one starts 2 s later.
    fileprivate func checkPlayLabGame(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if let due = playLabNextAt {
            if now >= due {
                playLabNextAt = nil
                if lab.isDone { finishPlayLab() } else { lab.beginGame(now: now) }
            }
            return
        }
        guard lab.current != nil, game.isGameOver || lab.isTimeUp(now: now) else { return }
        let over = game.isGameOver
        lab.endGame(score: game.score, ballsPlayed: NlGameState.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
                    endedBy: over ? "gameOver" : "time", now: now)
        physicsWorld.speed = lab.physicsSpeed
        playLabNextAt = now + 2
    }

    private func finishPlayLab() {
        guard let lab = playLab else { return }
        let saved = lab.save()
        let count = lab.games.count
        stopPlayLab(saving: false)
        newGame()
        game.banner = "PLAY LAB DONE · \(count) GAMES · \(saved)"
        bannerClearAt = nil
        PlayLab.quitIfLaunchedForLab()
    }

    fileprivate func stopPlayLab(saving: Bool) {
        guard let lab = playLab else { return }
        playLab = nil
        lab.stop(saving: saving)
        playLabNextAt = nil
        watchSpots.removeAll()
        robotLeft = false
        robotRight = false
        if leftFlipper != nil { updateFlippers() }
        physicsWorld.speed = isAttractMode ? 0 : 1
    }
}

/// T8 M9: another table's Rules Lab on Neon's engine (NlColumn.rulesHooks). Each closure gets the scene; the scene's
/// `rulesLabGo(toCell:)` brings a ball up from below on a cell.
@MainActor
struct NlRulesHooks {
    var scripts: [String: [RulesStep]]
    var cannon: (_ name: String, _ scene: NlTableScene) -> (CGPoint, CGVector)?
    var act: (_ name: String, _ scene: NlTableScene) -> Void
    var flags: (_ scene: NlTableScene) -> Set<String> = { _ in [] }
    var value: (_ key: String, _ scene: NlTableScene) -> Int? = { _, _ in nil }
    /// The cell each script starts on (the scene has already reset the game and every room).
    var startCell: (_ scene: NlTableScene) -> Int = { _ in 0 }
}

extension NlTableScene: RulesLabHost {
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("block1", "block1"), ("block2", "block2"),
            ("block3", "block3"), ("block4", "block4"),
            ("uplink", "uplink")
        ]
        var s: [String: [RulesStep]] = [
            "calibrate": cal.flatMap { [.wait(0.5), .shot($0.0), .expect("event:" + $0.1)] },
            "breach": [.markScore, .shot("block1"), .shot("block2"), .shot("block3"), .shot("block4"),
                       .expect("event:breach"), .shot("uplink"), .expect("event:uplink"),
                       .assertScoreExact(4 * 500 + 10_000, besides: [10])],
            "switchyard": [.act("goSwitchyard"), .wait(0.6),
                           .shot("switchLeft"), .expect("event:switchLeft"),
                           .shot("ramp"), .expect("event:ramp")],
            "core": [.act("goCore"), .expect("event:core"), .wait(0.6), .markScore,
                     .shot("core"), .expect("event:coreHit"),
                     .shot("core"), .expect("event:coreHit"),
                     .shot("core"), .expect("event:coreBreach"),
                     .wait(0.8), .assertBalls(2...4), .assertFlag("multiball", true),
                     .assertScoreExact(2 * (3 * (25_000 + 500) + 500_000))],   // at 2X
            "kickback": [.wait(0.6), .assertFlag("kickbackLit", true),
                         .shot("leftOutlane"), .expect("event:kickback"),
                         .assertFlag("kickbackLit", false)],
            "multiplierAndSave": [.wait(0.6), .assertMultiplier(1),
                                  .act("raiseMult"), .assertMultiplier(2),
                                  .act("ballSaved"), .assertMultiplier(2),
                                  .act("goBottom"), .act("noBallSave"), .drain, .wait(1.0), .assertMultiplier(1)],
            "floorsAndPortals": [.wait(0.6), .expect("event:fromBelow"), .assertBalls(1...1),
                                 .act("testExitTop"), .expect("event:exitTop"), .expect("event:floorUp"),
                                 .wait(2.4), .drain, .expect("event:floorDown")],
            "tiltAndDrain": [.wait(0.6), .shot("block1"), .expect("event:block1"),
                             .nudge(.left), .nudge(.right), .nudge(.up),
                             .expect("TILT"), .assertFlag("tilted", true)],
            // T8 M9 rules: a new row raises the multiplier; a lost ball pays the sectors breached and resets it.
            "climbMultiplier": [.wait(0.6), .assertMultiplier(1),
                                .act("testExitTop"), .expect("event:multiplier"), .wait(2.4), .assertMultiplier(2),
                                .act("goBottom"), .act("goA1"), .wait(1.0), .act("noBallSave"), .markScore, .drain,
                                .expect("event:bonus"), .assertScoreExact(2 * NlTableScene.bonusPerSector),
                                .wait(1.0), .assertMultiplier(1)],
            "tiltForfeitsBonus": [.wait(0.6), .act("testExitTop"), .wait(2.4), .act("goA1"), .wait(1.0),
                                  .nudge(.left), .nudge(.right), .nudge(.up), .expect("TILT"),
                                  .drain, .forbid("event:bonus", 1.5)],
            // (review) a tilt above the bottom row ends at the next sector, but the ball's bonus stays forfeit.
            "tiltOnRow2ForfeitsBonus": [.wait(0.6), .act("testExitTop"), .wait(2.4),
                                        .nudge(.left), .nudge(.right), .nudge(.up), .expect("TILT"),
                                        .act("goA1"), .wait(1.0), .assertFlag("tilted", false), .act("noBallSave"),
                                        .drain, .forbid("event:bonus", 1.5)],
            // T8 M9: a new ball's BALL SAVE serves one drain again in its first seconds, then is gone.
            "ballSave": [.wait(0.6), .drain, .expect("event:ballSave"), .expect("BALL SAVED"),
                         .expect("event:fromBelow"), .wait(1.0), .drain, .forbid("event:ballSave", 1.0)],
            // T8 M9: the rooms from M8 (run each with the room in A1: build/nl_rules_room.sh <Room> <script>).
            "word": [.act("goA1"), .wait(1.2), .markScore,
                     .shot("lane1"), .expect("event:letter"), .shot("lane2"), .expect("event:letter"),
                     .shot("lane3"), .expect("event:letter"), .shot("lane4"), .expect("event:hack"),
                     .assertScoreExact(4 * (NlWordRoom.rolloverPoints + NlWordRoom.letterPoints) + NlWordRoom.wordPoints, besides: [10]),
                     .shot("lane2"), .expect("event:exitRight")],
            // (a passing expect parks the ball, so a shot's LAST event is expected first, then the earlier ones from the log)
            "toll": [.act("goA1"), .wait(1.2), .shot("booth"), .expect("event:short"), .expect("event:booth"),
                     .shot("switchLeft"), .expect("event:token"), .wait(0.3),
                     .shot("switchLeft"), .expect("event:token"), .wait(0.3),
                     .shot("switchLeft"), .expect("event:token"), .assertValue("tokens", 3...3),
                     .shot("booth"), .expect("event:exitRight"), .expect("event:paid"),
                     .assertValue("tokens", 1...1)],     // 3 paid, then 1 earned for the exit
            "stream": [.act("goA1"), .wait(1.2), .shot("switchLeft"), .expect("event:flowRight"),
                       .shot("ramp"), .expect("event:exitRight"), .expect("event:ramp")],
            "bumper": [.act("goA1"), .wait(1.2)]
                + Array(repeating: [RulesStep.shot("bumper"), .expect("event:bumper"), .wait(0.25)], count: NlBumperRoom.popsToOverload).flatMap { $0 }
                + [.expect("event:overload"), .shot("bumper"), .expect("event:exitRight")],
            "lock": [.act("goA1"), .wait(1.2), .shot("switchLeft"), .expect("event:lockRight"),
                     .shot("ramp"), .expect("event:exitRight"), .expect("event:ramp")],
        ]
        // NL-SKL-01, NL-SAV-02
        s["newBallFull"] = [
            .act("popLeftNext"), .wait(7.5), .drain, .expect("BALL SAVED"), .expect("event:fromBelow"),
            .assertValue("ballsLeft", 3...3), .wait(1.5), .assertValue("ballSide", 0...0), .drain, .forbid("BALL SAVED", 0.6), .assertValue("ballsLeft", 2...2),
            .wait(3), .assertValue("ballSide", 1...1), .nudge(.left), .nudge(.right), .nudge(.up), .expect("TILT"), .drain, .forbid("BALL SAVED", 0.6), .assertValue("ballsLeft", 1...1),
        ]                                                                       // (never to game over: that builds another maze, and the next scripts play in it)
        s["saveTooLate"] = [
            .wait(12), .drain, .forbid("BALL SAVED", 0.6), .assertValue("ballsLeft", 2...2),
        ]
        // NL-PRG-01, NL-PRG-03
        s["vaultFull"] = [
            .wait(0.6), .assertFlag("vault 0/4", true), .shot("uplink"), .forbid("event:uplink", 1), .markScore, .shot("block1"), .expect("DATA BLOCK 1/4"), .assertScoreExact(500, besides: [10]),
            .shot("block2"), .expect("DATA BLOCK 2/4"), .shot("block3"), .expect("DATA BLOCK 3/4"), .markScore, .shot("block4"), .expect("SECTOR BREACHED"), .assertScoreExact(500 + 10_000, besides: [10]),
            .markScore, .shot("uplink"), .expect("event:cellRight"), .expect("event:uplink"), .expect("EXIT ►"), .assertScoreExact(5_000, besides: [10]), .expect("event:fromLeft"), .assertValue("cell", 1...1),
        ]
        s["wayOnFull"] = [                                                      // top first; never back the way it came
            .wait(0.6), .act("goA2"), .wait(1.2), .shot("block1"), .shot("block2"), .shot("block3"), .shot("block4"), .shot("uplink"), .expect("event:floorUp"), .expect("EXIT ▲"),
            .wait(3), .act("goB3fromLeft"), .wait(2.5), .shot("block1"), .shot("block2"), .shot("block3"), .shot("block4"), .shot("uplink"), .expect("event:cellRight"), .expect("EXIT ►"),
        ]
        // NL-PRG-02
        s["switchyardFull"] = [
            .act("goSwitchyard"), .wait(1.2), .assertFlag("▲≠◄", true), .markScore, .shot("ramp"), .expect("DERAIL"), .expect("event:ramp"), .assertScoreExact(1_000, besides: [10]), .assertValue("cell", 1...1),
            .shot("rails"), .expect("ROUTE OPEN ▲"), .assertFlag("▲=▲", true), .shot("switchRight"), .expect("TURNTABLE ►"), .shot("switchLeft"), .expect("ROUTE OPEN ▲"),
            .shot("ramp"), .expect("event:exitTop"), .expect("event:floorUp"),
        ]
        // NL-PRG-04
        s["dropFull"] = [
            .wait(0.6), .shot("block1"), .expect("DATA BLOCK 1/4"), .act("goA2"), .wait(1.2), .drain, .expect("FROM ABOVE"), .expect("event:floorDown"), .assertValue("cell", 0...0), .assertValue("ballsLeft", 3...3),
            .assertFlag("vault 1/4", true),
        ]
        // NL-PRG-05
        s["wordFull"] = [
            .act("goA1"), .wait(1.2), .markScore, .shot("lane1"), .expect("event:letter"), .assertScoreExact(500 + 1_000, besides: [10]), .markScore, .shot("lane1"), .expect("event:lane"), .assertScoreExact(500, besides: [10]),
            .shot("lane2"), .expect("event:letter"), .shot("lane3"), .expect("event:letter"), .markScore, .shot("lane4"), .expect("event:hack"), .assertScoreExact(500 + 1_000 + 10_000, besides: [10]),
            .shot("lane1"), .expect("event:exitRight"), .expect("ACCESS GRANTED"),
        ]
        s["wordShift"] = [
            .act("goA1"), .wait(1.2), .shot("lane2"), .expect("event:letter"), .assertFlag("word ·A··", true), .act("flipLeft"), .wait(0.8), .assertFlag("word H···", true),
            .act("flipRight"), .wait(0.8), .assertFlag("word ·A··", true), .act("flipRight"), .wait(0.8), .assertFlag("word ··C·", true),
        ]
        // NL-PRG-06
        s["tollFull"] = [
            .act("goA1"), .wait(1.2), .markScore, .shot("switchLeft"), .expect("event:token"), .assertScoreExact(500 + 1_000, besides: [10]), .shot("switchRight"), .expect("event:token"), .assertValue("tokens", 2...2),
            .shot("booth"), .expect("TOLL 3 · YOU HAVE 2"), .assertValue("tokens", 2...2), .assertValue("cell", 0...0), .shot("switchRight"), .expect("event:token"), .assertValue("tokens", 3...3),
            .markScore, .shot("booth"), .expect("event:exitRight"), .expect("TOLL PAID"), .assertScoreExact(5_000 + 5_000, besides: [10]), .assertValue("tokens", 1...1),
        ]
        // NL-PRG-07: A1 has one way out, so its current can't turn there; the maze's own Switchyards sit where two are open
        s["streamFull"] = [
            .act("goA1"), .wait(1.2), .assertFlag("flow ►", true), .markScore, .shot("switchLeft"), .expect("FLOW ►"), .assertScoreExact(500 + 1_000, besides: [10]),
            .markScore, .shot("ramp"), .expect("event:exitRight"), .expect("STREAM ►"), .assertScoreExact(1_000 + 5_000, besides: [10]),
        ]
        // NL-PRG-08
        s["bumperFull"] = [.act("goA1"), .wait(1.2), .markScore]
            + Array(repeating: [RulesStep.shot("bumper"), .expect("event:bumper"), .wait(0.25)], count: 24).flatMap { $0 }
            + [.assertFlag("pops 25/25", false), .shot("bumper"), .expect("CLUSTER OVERLOAD"), .shot("bumper"), .expect("event:exitRight"), .expect("OVERLOAD · EXIT ►")]
        // NL-PRG-09
        s["lockFull"] = [
            .act("goA1"), .wait(1.2), .assertFlag("lock -", true), .shot("ramp"), .expect("NOT LOCKED"), .assertValue("cell", 0...0), .wait(1.5), .markScore, .shot("switchRight"), .expect("LOCKED ►"),
            .assertScoreExact(500 + 2_000, besides: [10]), .shot("ramp"), .expect("event:exitRight"),
        ]
        // NL-PRG-10
        s["wellFull"] = [
            .act("goA1"), .wait(1.2), .shot("well"), .forbid("event:wellCatch", 1), .markScore, .shot("coilL"), .expect("COIL 1/3"), .assertScoreExact(500, besides: [10]), .shot("coilL"), .expect("COIL 1/3"),
            .shot("coilR"), .expect("COIL 2/3"), .markScore, .shot("coilB"), .expect("GRAVITY WELL CHARGED"), .assertScoreExact(500 + 10_000, besides: [10]),
            .markScore, .shot("well"), .assertFlag("well 3/3 on held", true), .act("flip"), .expect("event:exitRight"), .expect("FLING ►"), .assertScoreExact(5_000 + 5_000, besides: [10]),
        ]
        s["wellByItself"] = [
            .act("goA1"), .wait(1.2), .shot("coilL"), .shot("coilR"), .shot("coilB"), .expect("GRAVITY WELL CHARGED"), .wait(1.7), .act("rollIntoWell"), .assertFlag("well 3/3 on held", true), .forbid("FLING", 5), .expect("FLING ►"),
        ]
        // NL-PRG-11
        s["ringFull"] = [
            .act("goA1"), .wait(1.2), .markScore, .shot("laneL"), .expect("event:laneL"), .assertFlag("ring 8/40", true), .wait(1), .assertFlag("ring 8/40", true), .assertScoreExact(0, besides: [10, 100, 200]),
            .wait(2.5), .assertFlag("ring 7/40", true), .act("ringNearlyFull"), .assertFlag("ring 36/40", true), .markScore, .shot("laneR"), .expect("RING CHARGED"), .assertScoreExact(10_000 + 100, besides: [10, 100, 200]),
            .shot("laneL"), .expect("event:exitRight"), .expect("POWER RING · EXIT ►"),
        ]
        // NL-PRG-12
        s["sentinelFull"] = [
            .act("goA1"), .wait(1.2), .act("sentinelFromTheMiddle"), .assertValue("sentinelX", 395...430), .wait(0.6), .assertValue("sentinelX", 170...205), .act("dodgeSentinel"), .markScore, .shot("ramp"), .expect("MISSED"), .assertScoreExact(1_000, besides: [10]),
            .act("aimSentinel"), .markScore, .shot("ramp"), .expect("SENTINEL HIT 1/3"), .assertScoreExact(1_000 + 5_000, besides: [10]), .shot("ramp"), .expect("SENTINEL HIT 2/3"),
            .markScore, .shot("ramp"), .expect("SENTINEL DOWN"), .assertScoreExact(1_000 + 5_000 + 10_000, besides: [10]), .shot("ramp"), .expect("event:exitRight"),
        ]
        // NL-PRG-13
        s["whackFull"] = [
            .act("goA1"), .wait(1.2), .assertValue("moleUp", 1...5), .markScore, .shot("mole"), .expect("WHACK 1/5"), .assertScoreExact(500 + 2_500, besides: [10]),
            .wait(0.6), .shot("mole"), .expect("WHACK 2/5"), .wait(0.6), .shot("mole"), .expect("WHACK 3/5"), .wait(0.6), .shot("mole"), .expect("WHACK 4/5"),
            .wait(0.6), .markScore, .shot("mole"), .expect("SECTOR CLEAR"), .assertScoreExact(500 + 2_500 + 10_000, besides: [10]), .shot("well"), .expect("event:exitRight"), .expect("event:uplink"),
        ]
        s["whackPurge"] = [
            .act("goA1"), .act("noBallSave"), .wait(4.2), .assertValue("moleUp", 1...5), .shot("mole"), .expect("WHACK 1/5"), .forbid("TIME OUT", 58), .expect("TIME OUT · PURGE"), .wait(1.5), .assertValue("ballsLeft", 2...2),
        ]
        // NL-MB-01, NL-WIZ-01
        s["coreFull"] = [
            .markScore, .act("goCore"), .expect("CORE LOCATED"), .assertScoreExact(2 * 250_000, besides: [10, 20]), .act("goCore"), .forbid("CORE LOCATED", 1), .assertFlag("core 0/3 ×0 1r", true), .shot("fromBehind"), .forbid("event:coreHit", 0.35),
            .wait(1.5), .markScore, .shot("core"), .expect("CORE HIT 1/3"), .assertScoreExact(2 * 25_500, besides: [20]), .shot("core"), .expect("CORE HIT 2/3"), .assertBalls(1...1),
            .markScore, .shot("core"), .expect("CORE BREACHED"), .assertScoreExact(2 * 525_500, besides: [20]), .assertBalls(2...2), .act("loseOneBall"), .expect("NEW FIREWALL"), .assertFlag("core 0/3 ×1 2r", true),
            .shot("core"), .expect("CORE HIT 1/3"), .shot("core"), .expect("CORE HIT 2/3"), .shot("core"), .expect("CORE BREACHED"), .assertBalls(2...2), .act("loseOneBall"), .expect("FIREWALLS FASTER"),
        ]
        // NL-SAV-01
        s["outlanesFull"] = [
            .wait(0.6), .act("noBallSave"), .assertFlag("allKickbacksLit", true), .assertFlag("saveLit", false), .shot("leftOutlane"), .expect("KICKBACK"), .assertFlag("kickbackLit", false),
            .shot("block1"), .shot("block2"), .shot("block3"), .assertFlag("saveLit", false), .shot("block4"), .expect("OUTLANE SAVE LIT"), .assertFlag("saveLit", true),
            .shot("rightOutlane"), .expect("OUTLANE SAVE"), .assertFlag("saveLit", false), .shot("leftOutlane"), .forbid("KICKBACK", 1.4), .drain, .wait(2.2), .assertFlag("allKickbacksLit", true),
        ]
        // NL-BON-01, NL-BON-02
        s["bonusFull"] = [
            .wait(0.6), .act("testExitTop"), .expect("event:multiplier"), .assertMultiplier(2), .act("goA1"), .act("goA2"), .wait(1), .assertMultiplier(2),           // the same row again: no more
            .act("raiseMult"), .act("raiseMult"), .act("raiseMult"), .act("raiseMult"), .act("raiseMult"), .assertMultiplier(6), .act("goA1"), .wait(1), .act("testExitTop"), .wait(2.4), .assertValue("sectors", 2...2),
            .act("goA1"), .wait(1), .act("noBallSave"), .markScore, .drain, .expect("BONUS 2 SECTORS · 30,000"), .assertScoreExact(30_000), .wait(2), .assertMultiplier(1), .assertValue("sectors", 0...0),
        ]
        // NL-NEG-01
        s["tiltFull"] = [
            .wait(0.6), .assertFlag("flippersUp", true), .nudge(.left), .nudge(.right), .expect("TILT WARNING"), .assertFlag("tilted", false), .nudge(.up), .assertFlag("tilted", true), .assertFlag("flippersUp", false),
            .markScore, .shot("block1"), .expect("DATA BLOCK 1/4"), .assertScoreExact(0), .act("testExitTop"), .wait(2.4), .assertFlag("tilted", false), .assertMultiplier(1),
            .act("goA1"), .wait(1), .drain, .forbid("event:bonus", 1.5),
        ]
        // T8 M10 v2: a whole sector breached, and the Core breached, on a tilted ball: nothing. The flippers are dead, so the ball
        // would drain in the 1.5 s a .shot takes, and the next one ends the tilt: "fire" shoots again at once.
        s["tiltVault"] = [
            .wait(0.6), .act("noBallSave"), .nudge(.left), .nudge(.right), .nudge(.up), .assertFlag("tilted", true), .markScore,
            .act("fire block1"), .expect("DATA BLOCK 1/4"), .act("fire block2"), .expect("DATA BLOCK 2/4"), .act("fire block3"), .expect("DATA BLOCK 3/4"),
            .act("fire block4"), .expect("event:breach"), .assertFlag("tilted", true), .assertScoreExact(0),
            .act("fire uplink"), .expect("event:uplink"), .assertFlag("tilted", true), .assertScoreExact(0), .assertValue("ballsLeft", 3...3),
        ]
        s["tiltCore"] = [
            .act("goCore"), .wait(1.5), .nudge(.left), .nudge(.right), .nudge(.up), .assertFlag("tilted", true), .markScore,
            .act("fire core"), .expect("CORE HIT 1/3"), .wait(0.2), .act("fire core"), .expect("CORE HIT 2/3"), .wait(0.2),
            .act("fire core"), .expect("CORE BREACHED"), .assertFlag("tilted", true), .assertScoreExact(0),
        ]
        return s
    }()

    /// T8 M9: the labs measure Neon's hand-made test maze (its room in A1). At launch the Menu builds a generated maze
    /// behind itself (attract mode), so a lab that started a moment later ran on a random maze.
    func labUseTestMaze() {
        buildNextMazeAt = nil
        guard column.neon, column.rulesHooks == nil, column.mazeSeed != nil else { return }
        removeAllBalls()
        rebuildTable(with: NlColumn.neonTest())
        mazeReady = true
        cameraRig.origin = floor.position
    }

    func debugStartRulesLab(_ script: String) {
        isAttractMode = false
        labUseTestMaze()
        guard let lab = RulesLab.make(host: self, scripts: column.rulesHooks?.scripts ?? Self.rulesScripts,
                                      requested: script) else { exit(1) }
        rulesLab = lab
        rulesLabResetForNextScript()
    }

    var rulesLabBallCount: Int { balls.count }
    var rulesLabScore: Int { game.score }
    var rulesLabMultiplier: Int { game.multiplier }
    var rulesLabFlags: Set<String> {
        var f: Set<String> = []
        if balls.count > 1 { f.insert("multiball") }
        if floor?.kickbackLit == true { f.insert("kickbackLit") }
        if nudge.tilted { f.insert("tilted") }
        if game.isGameOver { f.insert("gameOver") }
        if let h = column.rulesHooks { f.formUnion(h.flags(self)) }
        if let f0 = floor { f.insert(f0.room.tagText) }                 // the room's own count: "vault 2/4", "ring 8/40", "sentinel 1/3"
        if floor?.saveLit == true { f.insert("saveLit") }
        if floors.allSatisfy({ $0.kickbackLit }) { f.insert("allKickbacksLit") }
        if leftFlipper.isPressed || rightFlipper.isPressed { f.insert("flippersUp") }
        return f
    }
    func rulesLabValue(_ key: String) -> Int? {
        if let h = column.rulesHooks, let v = h.value(key, self) { return v }   // nil: the scene's own keys
        switch key {
        case "tokens": return tokens
        case "ballsLeft": return game.ballsLeft
        case "cell": return activeFloor
        case "sectors": return sectorsThisBall
        case "ballSide": return balls.first.map { $0.position.x < 300 ? 0 : 1 }          // 0 left flipper, 1 right
        case "sentinelX": return (room as? NlSentinelRoom).map { Int($0.sentinelX) }
        case "moleUp": return (room as? NlWhackRoom)?.rulesUp.map { $0 + 1 } ?? 0
        default: return nil
        }
    }
    /// T8 M9: takes every ball off and brings one up from below on `cell` (for Rules Lab actions, Neon's and hooks').
    func rulesLabGo(toCell cell: Int) {
        guard floors.indices.contains(cell) else { return }
        removeAllBalls()
        arrive(.fromBelow, on: cell, newBall: false)
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: !$0.isOnFloor, isHeld: !$0.isOnFloor,
                               onPlunger: false, id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabDrain() {
        for b in balls {
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 300, y: NlCellLayout.drainLineY - 20)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    /// Reset in place and move to a guaranteed NlVaultRoom cell regardless of random maze layout.
    func rulesLabResetForNextScript() {
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        targetLastHit = [:]
        for f in floors {
            f.kickbackLit = true
            f.saveLit = false
            f.targetsHitForSave = []
            f.room.newGame()
        }
        refreshKickLamps()
        pendingArrival = nil
        let vaultCell = floors.firstIndex(where: { $0.room is NlVaultRoom }) ?? 0
        newBallCell = vaultCell
        drains = 0
        floorDrops = 0
        visited = []
        coreReached = false
        tokens = 0
        game.reset()
        rulesNoBallSave = false
        var start = column.rulesHooks?.startCell(self) ?? vaultCell
        if !floors.indices.contains(start) { start = 0 }
        newBallCell = start
        arrive(.fromBelow, on: start, newBall: true)
    }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        if let h = column.rulesHooks { return h.cannon(name, self) }
        switch name {
        case "lane1", "lane2", "lane3", "lane4":           // T8 M9: dropped down through a Word lane
            let i = Int(String(name.last!))! - 1
            return (CGPoint(x: (NlWordRoom.guides[i] + NlWordRoom.guides[i + 1]) / 2, y: NlWordRoom.laneTop + 30),
                    CGVector(dx: 0, dy: -250))
        case "booth":                                      // up the centre into the Toll booth
            return (CGPoint(x: 300, y: 665), CGVector(dx: 0, dy: 700))
        case "bumper":                                     // up into the left bumper
            let b = NlBumperRoom.bumpers[0]
            return (CGPoint(x: b.x, y: b.y - 70), CGVector(dx: 0, dy: 700))
        case "block1", "block2", "block3", "block4":
            let i = Int(String(name.last!))! - 1
            return (CGPoint(x: NlVaultRoom.blockXs[i], y: NlVaultRoom.blockFaceY - 62),
                    CGVector(dx: 0, dy: 1400))
        case "uplink":
            let c = NlVaultRoom.uplink
            return (CGPoint(x: c.x, y: c.y - 60), CGVector(dx: 0, dy: 700))
        case "switchLeft":
            return (CGPoint(x: 214, y: 540), CGVector(dx: 0, dy: 1400))
        case "ramp":
            return (CGPoint(x: 300, y: 520), CGVector(dx: 0, dy: 1600))
        case "core":
            return (CGPoint(x: 300, y: 728), CGVector(dx: 0, dy: 1200))
        case "leftOutlane":
            return (CGPoint(x: NlTableLayout.kickFromLeft.x, y: NlTableLayout.outlaneTriggerY + 30),
                    CGVector(dx: 0, dy: -600))
        case "switchRight": return (CGPoint(x: 386, y: 540), CGVector(dx: 0, dy: 1400))
        case "rightOutlane":
            return (CGPoint(x: NlTableLayout.mirrorSum - NlTableLayout.kickFromLeft.x, y: NlTableLayout.outlaneTriggerY + 30), CGVector(dx: 0, dy: -600))
        case "rails":
            let a = NlSwitchyardLayout.railsFace.0, b = NlSwitchyardLayout.railsFace.1, n = NlSwitchyardLayout.railsNormal
            return (CGPoint(x: (a.x + b.x) / 2 + n.dx * 60, y: (a.y + b.y) / 2 + n.dy * 60), CGVector(dx: -n.dx * 1100, dy: -n.dy * 1100))
        case "coilL", "coilB", "coilR":
            guard let c = NlGravityWellRoom.coils.first(where: { "coil" + $0.name == name }) else { return nil }
            return (CGPoint(x: c.x, y: c.y - 55), CGVector(dx: 0, dy: 1200))
        case "well": return (CGPoint(x: 300, y: 735), CGVector(dx: 0, dy: 450))
        case "laneL": return (CGPoint(x: 182.8, y: 627.8), CGVector(dx: -524, dy: 1298))
        case "laneR": return (CGPoint(x: 417.2, y: 627.8), CGVector(dx: 524, dy: 1298))
        case "mole":
            guard let i = (room as? NlWhackRoom)?.rulesUp else { return nil }
            let p = NlWhackRoom.pillars[i]
            return (CGPoint(x: p.x, y: p.y - 55), CGVector(dx: 0, dy: 1200))
        case "fromBehind": return (CGPoint(x: 300, y: 925), CGVector(dx: 0, dy: -900))   // at the Core's firewall, away from its gap
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        if let old = balls.first { removeBall(old) }
        shotLabPlaceBall(at: point, velocity: velocity)
        return true
    }

    func rulesLabParkBalls() {
        let spots = shotLabFlippers.prefix(2).map(\.cradle)
        for (i, b) in balls.enumerated() {
            if i < spots.count {
                removeBall(b)
                shotLabPlaceBall(at: spots[i])
            } else {
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: NlTableLayout.worldSize.height - 20)
                b.physicsBody?.velocity = .zero
                b.physicsBody?.isDynamic = false
            }
        }
    }

    func rulesLabSetHold(_ hold: Bool) {
        let hold = hold && gameTime >= rulesReleaseUntil                    // an act lets the flippers go for one press
        if rulesHold != hold { rulesHold = hold; updateFlippers() }
    }

    func rulesLabAct(_ action: String) {
        if let h = column.rulesHooks { h.act(action, self); return }
        switch action {
        case "noBallSave":
            ballSaveUntil = -1
            rulesNoBallSave = true
        case "goA1":
            rulesLabGo(toCell: 0)
        case "goSwitchyard":
            if let idx = floors.firstIndex(where: { $0.room is NlSwitchyardRoom }) {
                removeAllBalls()
                arrive(.fromBelow, on: idx, newBall: false)
            }
        case "goCore":
            if let idx = floors.firstIndex(where: { $0.room is NlCoreRoom }) {
                removeAllBalls()
                arrive(.fromBelow, on: idx, newBall: false)
            }
        case "testExitTop":
            setActiveFloor(0)
            if let b = balls.first { leave(b, by: .top, from: floor) }
        case "raiseMult":
            _ = game.raiseMultiplier()
        case "ballSaved":
            game.ballSaved()
        case "goBottom":
            setActiveFloor(0)
        case "flip", "flipLeft", "flipRight":                  // let go, then one fresh press (the lab holds both flippers up)
            rulesReleaseUntil = gameTime + 0.6
            updateFlippers()
            run(.sequence([.wait(forDuration: 0.2),
                           .run { [weak self] in self?.robotLeft = action != "flipRight"; self?.robotRight = action == "flipRight"; self?.updateFlippers() },
                           .wait(forDuration: 0.2),
                           .run { [weak self] in self?.robotLeft = false; self?.robotRight = false; self?.updateFlippers() }]))
        case "goA2": rulesLabGo(toCell: 3)
        case "goB3fromLeft": removeAllBalls(); arrive(.fromLeft, on: 7)
        case "rollIntoWell":                                    // no .shot: the lab parks a shot ball after 1.5 s, and the well holds it for 6
            if let (p, v) = rulesLabCannon("well") { _ = rulesLabFireShot(at: p, velocity: v) }
        case "popLeftNext": nextBelowLeft = true
        case "sentinelFromTheMiddle": floor?.room.newGame()
        case "aimSentinel": (room as? NlSentinelRoom)?.rulesX = 300
        case "dodgeSentinel": (room as? NlSentinelRoom)?.rulesX = 400
        case "loseOneBall": if balls.count > 1, let b = balls.last { removeBall(b) }
        case "ringNearlyFull": (room as? NlPowerRingRoom)?.rulesCharge(36)
        case _ where action.hasPrefix("fire "):                 // a shot with no wait before it and no parking after
            if let (p, v) = rulesLabCannon(String(action.dropFirst(5))) { _ = rulesLabFireShot(at: p, velocity: v) }
        default:
            print("RULES unknown act \(action)")
        }
    }
}
#endif
