// Pinball Lab Table 10 (9 to Alive): the table's column of floors on Neon Labyrinth's shared cell engine (NlColumn).
// T10 M1 v1 (grey box): a test column of Lobbies, so climbing the stairs and dropping back down can be played before
// more floors exist.
// T10 M3 v1: eight Lobbies (a run's height: the Lobby, six middle floors, the Roof), and the horde's rules (NtaHorde):
// a drain on the Lobby or into a floor the horde holds costs a ball, and the next ball comes up on the same floor with
// the horde knocked back one. Above the horde a drain drops the ball one floor.
// The run's real column (Lobby, six shuffled floors, Roof) comes as the floors are built.
// T10 Roof round 2: the top floor is the Roof (NtaRoofRoom); the floors under it are still Lobbies.
import CoreGraphics
import Foundation

@MainActor
enum NtaColumn {
    /// How many floors a run has.
    static let floorCount = 8

    /// T10 Roof round 2 (DEBUG labs): `-ntaRoofOnly` plays a column of just the Roof, so the Play Lab robot can play
    /// HELP, the helicopter and the ladder without climbing seven floors. Always false in release builds.
    #if DEBUG
    static let roofOnly = ProcessInfo.processInfo.arguments.contains("-ntaRoofOnly")
    #else
    static let roofOnly = false
    #endif

    static func test(horde: NtaHorde) -> NlColumn {
        var column = NlColumn(makeRooms: {
                                  // T10 Roof round 2: the top floor is the Roof.
                                  (0..<(roofOnly ? 1 : floorCount)).map { i -> NlRoom in
                                      if roofOnly || i == floorCount - 1 {
                                          let roof = NtaRoofRoom()
                                          roof.horde = horde
                                          return roof
                                      }
                                      let room = NtaLobbyRoom()
                                      room.horde = horde
                                      return room
                                  }
                              },
                              drainCostsBall: { horde.drainCostsBall($0) },
                              labName: "Alive")             // T10 M1 v2: labs save as shotlab-alive-… / playlab-alive-…
        column.ballLost = { horde.ballLost(on: $0) }
        column.tick = { horde.tick($0, ballFloor: $1) }
        return column
    }
}
