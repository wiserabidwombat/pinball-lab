// Pinball Lab Table 10 (9 to Alive): the horde (T10 M3 v1, the rules milestone's first round).
// A zombie horde climbs the building from the basement, one floor at a time. It climbs faster the longer the ball stays
// on one floor; climbing to a higher floor resets that pace. It never comes onto the ball's floor: it waits one floor
// below (Aaron, Nov 24: "Waits below you"), so with the horde right underneath, every drain costs a ball. A drain into a
// floor the horde holds, or on the Lobby, costs a ball; the next ball comes up on the same floor and the horde is
// knocked back one floor (Aaron, Nov 24: "Same floor, horde back 1").
// The column (NtaColumn) wires it into Neon's shared engine: NlColumn.drainCostsBall, .ballLost and .tick. The HUD's
// horde meter (NtaTableView) reads it.
import Foundation
import CoreGraphics
import Observation

@MainActor
@Observable
final class NtaHorde {
    // MARK: Tuning (T10 M3 v1; the Play Lab will tell)
    /// Seconds per floor at the start of a stay on a floor (the first building).
    /// T10 B1 v2: 60 → 75 (Play Lab 12-24: advanced and expert robots climbed 2–3 of the 7 floors; 1 of 80 games reached
    /// the Roof).
    static let floorSeconds: Double = 75
    /// T10 Roof round 3 (Aaron 2026-12-03 "faster in each new building"): each building after the first takes this many
    /// seconds off a floor (75 → 65 → 55 …), down to `fastestFloorSeconds`.
    static let buildingSpeedUp: Double = 10
    static let fastestFloorSeconds: Double = 30
    /// The climb's speed goes up by its starting speed every this many seconds on the same floor (2× after 60 s,
    /// 3× after 120 s). From a fresh start the horde takes ~52 s to climb a floor (it was ~44 s at 60 s per floor).
    static let rampSeconds: Double = 60
    /// T10 M3 v4: a barricade (B·A·R on a floor) boards up the stairwell: the horde stops climbing, and the pace clock
    /// stops too, for this long. Another barricade adds the same again, up to `barricadeMaxSeconds`.
    static let barricadeSeconds: Double = 20
    static let barricadeMaxSeconds: Double = 40

    /// How many floors the building has (the meter's pips).
    let floorCount: Int
    /// The highest floor the horde holds; −1 is the basement.
    private(set) var level = -1
    /// How far it is up the stairs to the next floor, 0…1. Right under the ball it keeps climbing the stairs, but at 1
    /// it waits at the door; once the ball climbs higher it comes through.
    private(set) var progress: Double = 0
    /// The ball's floor (the meter's ball marker).
    private(set) var ballFloor = 0
    /// Seconds the ball has spent since it last climbed to a higher floor (or since its ball started).
    private(set) var secondsOnFloor: Double = 0
    /// T10 M3 v4: seconds of barricade left (0 = the horde is climbing).
    private(set) var stallLeft: Double = 0
    var isStalled: Bool { stallLeft > 0 }
    /// A banner for the scene to show on the next frame.
    private var pendingBanner: String?
    /// T10 Roof round 3: the building the run is in (0 = the first). Each one's horde climbs faster.
    private(set) var building = 0
    /// T10 Roof round 3: the escape multiball is on: the horde waits, and a drain never costs a ball.
    private(set) var isEscaping = false

    /// This building's seconds per floor at the start of a stay.
    var floorSecondsNow: Double {
        max(Self.fastestFloorSeconds, Self.floorSeconds - Self.buildingSpeedUp * Double(building))
    }

    init(floorCount: Int) {
        self.floorCount = floorCount
    }

    /// The horde is right under the ball: a drain now costs a ball.
    var isAtTheDoor: Bool { level >= ballFloor - 1 }

    /// A new game: the horde back in the basement.
    func reset() {
        level = -1
        progress = 0
        ballFloor = 0
        secondsOnFloor = 0
        stallLeft = 0
        pendingBanner = nil
        building = 0
        isEscaping = false
    }

    /// T10 Roof round 3: the escape multiball started (the horde waits until the next building).
    func escapeStarted() {
        isEscaping = true
    }

    /// T10 Roof round 3: the run goes on in building `n` (0 = the first): the horde back in the basement, faster.
    func startBuilding(_ n: Int) {
        reset()
        building = max(0, n)
    }

    /// T10 M3 v4: a barricade was built. Returns its banner.
    func barricade() -> String {
        stallLeft = min(stallLeft + Self.barricadeSeconds, Self.barricadeMaxSeconds)
        return "BARRICADE! HORDE STALLED \(Int(stallLeft.rounded()))s"
    }

    /// T10 Roof round 2 (Aaron 2026-12-03): a flare lit on the Roof stalls the horde this long (it adds to a barricade's
    /// stall, up to the same cap).
    static let flareSeconds: Double = 5

    /// T10 Roof round 2: a flare was lit.
    func flareStall() {
        stallLeft = min(stallLeft + Self.flareSeconds, Self.barricadeMaxSeconds)
    }

    /// Whether a drain on `floor` costs a ball: on the Lobby, or into a floor the horde holds.
    func drainCostsBall(_ floor: Int) -> Bool {
        if isEscaping && floor > 0 { return false }        // T10 Roof round 3: the escape multiball's last drains
        return floor == 0 || floor - 1 <= level
    }

    /// A drain on `floor` cost a ball: the horde is knocked back one floor, and the next ball comes up on the same floor.
    func ballLost(on floor: Int) -> Int {
        if level >= 0 {
            level -= 1
            pendingBanner = level < 0 ? "HORDE PUSHED BACK TO THE BASEMENT" : "HORDE PUSHED BACK TO FLOOR \(name(level))"
        }
        progress = 0
        secondsOnFloor = 0
        ballFloor = floor
        return floor
    }

    /// Every game frame, with the ball's floor. Returns a banner to show, or nil.
    func tick(_ dt: CGFloat, ballFloor floor: Int) -> String? {
        if floor > ballFloor { secondsOnFloor = 0 }        // a new floor up: the pace starts over
        ballFloor = floor
        if level >= ballFloor { level = ballFloor - 1; progress = 1 }   // never on the ball's floor (a ball served lower)
        if isEscaping {                                     // T10 Roof round 3: the horde waits out the escape
            let banner = pendingBanner
            pendingBanner = nil
            return banner
        }
        if stallLeft > 0 {                                  // T10 M3 v4: boarded up: no climb, and the pace clock waits
            stallLeft = max(0, stallLeft - Double(dt))
            if stallLeft == 0 { pendingBanner = "THE HORDE BROKE THROUGH THE BARRICADE!" }
            let banner = pendingBanner
            pendingBanner = nil
            return banner
        }
        secondsOnFloor += Double(dt)
        let speed = (1 + secondsOnFloor / Self.rampSeconds) / floorSecondsNow
        var banner = pendingBanner
        pendingBanner = nil
        progress += speed * Double(dt)
        if progress >= 1 {
            if level < ballFloor - 1 {
                level += 1
                progress = 0
                banner = isAtTheDoor ? "ZOMBIES AT THE DOOR! DON'T DRAIN!" : "THE HORDE REACHED FLOOR \(name(level))"
            } else {
                progress = 1                                // up the stairs to the ball's floor: it waits at the door
            }
        }
        return banner
    }

    /// A floor's short name on the meter: L for the Lobby, then 2, 3 …, R for the roof (the top floor).
    func name(_ floor: Int) -> String {
        floor == 0 ? "L" : floor == floorCount - 1 ? "R" : "\(floor + 1)"
    }

    #if DEBUG
    /// T10 B1 Rules Lab: put the horde on a floor (−1 = the basement), at the foot of the next flight.
    func rulesSet(level n: Int) {
        level = max(-1, n)
        progress = 0
    }
    /// T10 B1 Rules Lab: run the horde's clock this long with the ball on `floor`.
    func rulesRun(seconds: Double, ballFloor floor: Int) {
        var left = seconds
        while left > 0 {
            let dt = min(0.05, left)
            _ = tick(CGFloat(dt), ballFloor: floor)
            left -= dt
        }
    }
    #endif

    /// For the debug build tag.
    var tagText: String {
        "horde \(level < 0 ? "B" : name(level)) \(Int(progress * 100))% · \(Int(secondsOnFloor))s\(isStalled ? " · stall \(Int(stallLeft.rounded(.up)))s" : "")\(building > 0 ? " · bldg \(building + 1) \(Int(floorSecondsNow))s" : "")\(isEscaping ? " · escaping" : "")"
    }
}
