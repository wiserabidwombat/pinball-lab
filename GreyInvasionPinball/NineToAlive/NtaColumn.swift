// Pinball Lab Table 10 (9 to Alive): the table's column of floors on Neon Labyrinth's shared cell engine (NlColumn).
// T10 M1 v1 (grey box): a test column of Lobbies, so climbing the stairs and dropping back down can be played before
// more floors exist.
// T10 M3 v1: eight Lobbies (a run's height: the Lobby, six middle floors, the Roof), and the horde's rules (NtaHorde):
// a drain on the Lobby or into a floor the horde holds costs a ball, and the next ball comes up on the same floor with
// the horde knocked back one. Above the horde a drain drops the ball one floor.
// The run's real column (Lobby, six shuffled floors, Roof) comes as the floors are built.
import CoreGraphics

@MainActor
enum NtaColumn {
    /// How many floors a run has.
    static let floorCount = 8

    static func test(horde: NtaHorde) -> NlColumn {
        var column = NlColumn(makeRooms: {
                                  (0..<floorCount).map { _ in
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
