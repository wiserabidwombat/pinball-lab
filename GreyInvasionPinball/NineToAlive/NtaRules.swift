// Pinball Lab Table 10 (9 to Alive): the Rules Lab (T10 B1). One script per rule in docs/rules/alive.md, run by
// `tools/shotlab_run.sh alive ruleslab` (or `python3 tools/lab_health.py alive --only rules`). It plugs into Neon
// Labyrinth's shared Rules Lab host through NlColumn.rulesHooks (Neon T8 M9), so NlTableScene isn't touched.
//
// For a Rules Lab launch, NtaColumn builds one tall column with every floor in a fixed order (the Lobby, the nine
// middle floors, the Executive suite, the Roof), so a script can go to any floor ("go:server"). Each room adds a few
// test actions, values and flags in its own file (NtaRulesRoom, DEBUG only); a cannon fires a ball at a named target
// from 50 pt in front of its face, or at a lane, the stairs or an outlane.
#if DEBUG
import SpriteKit
import CoreGraphics

/// A floor's Rules Lab hooks (each room's file, DEBUG only).
@MainActor
protocol NtaRulesRoom: AnyObject {
    var rulesCell: NlCellFloor? { get }
    /// A test action ("room:<name>" in a script); true if the room knows it.
    func rulesAct(_ name: String) -> Bool
    func rulesValue(_ key: String) -> Int?
    func rulesFlags() -> Set<String>
    /// A cannon the room aims itself (a moving target, a bumper); nil for the generic target cannon.
    func rulesCannon(_ name: String) -> (CGPoint, CGVector)?
}

extension NtaRulesRoom {
    func rulesAct(_ name: String) -> Bool { false }
    func rulesValue(_ key: String) -> Int? { nil }
    func rulesFlags() -> Set<String> { [] }
    func rulesCannon(_ name: String) -> (CGPoint, CGVector)? { nil }
}

/// The Rules Lab column's rooms and horde.
@MainActor
final class NtaRulesBox {
    let horde: NtaHorde
    var rooms: [NlRoom] = []
    /// The floor last sent to (used while no ball is on any floor).
    var current = 0
    /// Test actions that didn't apply (an unknown floor or room action); every script asserts none.
    var failures = 0
    init(horde: NtaHorde) { self.horde = horde }

    /// The floor a ball is on now.
    var active: Int {
        func hasBall(_ r: NlRoom) -> Bool {
            (r as? NtaRulesRoom)?.rulesCell?.children.contains(where: { $0 is NlBall }) == true
        }
        if rooms.indices.contains(current), hasBall(rooms[current]) { return current }   // review: the floor sent to first
        if let i = rooms.firstIndex(where: { r in
            (r as? NtaRulesRoom)?.rulesCell?.children.contains(where: { $0 is NlBall }) == true
        }) { current = i }
        return current
    }
    var room: NtaRulesRoom? { rooms.indices.contains(active) ? rooms[active] as? NtaRulesRoom : nil }
}

@MainActor
enum NtaRules {
    /// A Rules Lab launch for this table (`-shotlab alive -shotlab-scenario ruleslab`).
    static var isLaunched: Bool { ShotLab.launchTable == "alive" && ShotLab.launchScenario == "ruleslab" }

    /// T10 H1: a How to Play capture (`-ntaPose <goal>`, tools/nta_pose_shots.sh). It plays the Rules Lab's tall column
    /// too; NtaTableView takes a ball to the goal's floor, sets the room's acts, then poses the scene (NlTableScene.debugPose).
    static var poseGoal: String? { UserDefaults.standard.string(forKey: "ntaPose") }
    static var usesTallColumn: Bool { isLaunched || poseGoal != nil }
    /// The capture's box (NtaColumn keeps it here for NtaTableView).
    static weak var poseBox: NtaRulesBox?
    /// Each How to Play picture: its floor and the room acts ("room:<act>") that show its goal.
    static let poses: [String: (floor: String, acts: [String])] = [
        "map": ("lobby", ["spins=12"]), "zombies": ("lobby", ["zombieOut"]),
        "cubicle": ("cubicle", ["congaOn"]), "server": ("server", ["laserOn"]), "conference": ("conference", []),
        "break": ("break", []), "copy": ("copy", []), "hr": ("hr", []), "mail": ("mail", ["package=L"]),
        "cafeteria": ("cafeteria", []), "gym": ("gym", ["beltOn"]), "exec": ("exec", ["combo=143"]),
        "roof": ("roof", ["helpLit"]), "escape": ("roof", ["ladder"]),
    ]

    /// The Rules Lab column's middle floors: all nine, the Executive suite last (as in a run).
    static let middle: [NtaFloor?] = NtaFloor.allCases.filter { $0 != .exec }.map { Optional($0) } + [.exec]

    static func name(_ r: NlRoom) -> String {
        switch r {
        case is NtaLobbyRoom: return "lobby"
        case is NtaCubicleRoom: return "cubicle"
        case is NtaServerRoom: return "server"
        case is NtaConferenceRoom: return "conference"
        case is NtaBreakRoom: return "break"
        case is NtaCopyRoom: return "copy"
        case is NtaHrRoom: return "hr"
        case is NtaMailroomRoom: return "mail"
        case is NtaCafeteriaRoom: return "cafeteria"
        case is NtaGymRoom: return "gym"
        case is NtaExecRoom: return "exec"
        case is NtaRoofRoom: return "roof"
        default: return "?"
        }
    }

    static func hooks(_ box: NtaRulesBox) -> NlRulesHooks {
        NlRulesHooks(scripts: rulesScripts,
                     cannon: { name, _ in cannon(name, box) },
                     act: { name, scene in act(name, box, scene) },
                     flags: { _ in flags(box) },
                     value: { key, _ in value(key, box) },
                     startCell: { _ in box.current = 0; box.failures = 0; return 0 })
    }

    // MARK: Actions

    static func act(_ a: String, _ box: NtaRulesBox, _ scene: NlTableScene) {
        let parts = a.split(separator: ":", maxSplits: 1).map(String.init)
        let arg = parts.count == 2 ? parts[1] : ""
        switch parts[0] {
        case "go":                                  // a ball up from below on that floor
            guard let i = box.rooms.firstIndex(where: { name($0) == arg }) else {
                print("RULES unknown floor \(arg)"); box.failures += 1; return
            }
            box.current = i
            scene.rulesLabGo(toCell: i)
        case "horde":                               // the horde to that floor (−1 = the basement)
            guard let n = Int(arg) else { box.failures += 1; return }
            box.horde.rulesSet(level: n)
        case "hordeTime":                           // run the horde's clock this many seconds on the ball's floor
            guard let s = Double(arg) else { box.failures += 1; return }
            box.horde.rulesRun(seconds: s, ballFloor: box.active)
        case "building":                            // the run goes on in building n (0 = the first)
            guard let n = Int(arg) else { box.failures += 1; return }
            box.horde.startBuilding(n)
        case "room":
            if box.room?.rulesAct(arg) != true { box.failures += 1; print("RULES unknown room act \(arg) on \(box.rooms.indices.contains(box.active) ? name(box.rooms[box.active]) : "?")") }
        default:
            box.failures += 1
            print("RULES unknown act \(a)")
        }
    }

    static func flags(_ box: NtaRulesBox) -> Set<String> {
        var f = box.room?.rulesFlags() ?? []
        if box.failures > 0 { f.insert("rulesActFailed") }
        if box.horde.isEscaping { f.insert("escaping") }
        if box.horde.isStalled { f.insert("hordeStalled") }
        if box.horde.isAtTheDoor { f.insert("hordeAtDoor") }
        return f
    }

    static func value(_ key: String, _ box: NtaRulesBox) -> Int? {
        switch key {
        case "floor": return box.active
        case "hordeLevel": return box.horde.level
        case "ballFloor": return box.horde.ballFloor
        case "stall": return Int(box.horde.stallLeft.rounded())
        case "building": return box.horde.building
        case "hordeFloorSeconds": return Int(box.horde.floorSecondsNow.rounded())
        default: return box.room?.rulesValue(key)
        }
    }

    // MARK: Cannons

    static func cannon(_ n: String, _ box: NtaRulesBox) -> (CGPoint, CGVector)? {
        switch n {
        case "stairs":                              // straight up the middle into the stairs' mouth
            return (CGPoint(x: 300, y: 470), CGVector(dx: 0, dy: 1100))
        case "lane", "laneL":                       // up the Lobby's door lane (the copier, cool-down and left chute)
            return lane(mirrored: false)
        case "laneR":                               // the Mailroom's mirrored lane (the right chute)
            return lane(mirrored: true)
        case "leftOutlane":
            return (CGPoint(x: NlTableLayout.kickFromLeft.x, y: NlTableLayout.outlaneTriggerY + 30), CGVector(dx: 0, dy: -600))
        case "rightOutlane":
            return (CGPoint(x: 2 * NlCellLayout.centerX - NlTableLayout.kickFromLeft.x, y: NlTableLayout.outlaneTriggerY + 30),
                    CGVector(dx: 0, dy: -600))
        default:
            break
        }
        if let c = box.room?.rulesCannon(n) { return c }
        guard let cell = box.room?.rulesCell, let face = cell.targets.first(where: { $0.name == n })?.face else {
            return nil
        }
        return target(face, in: cell)
    }

    /// 50 pt in front of a target's face, straight at it (the face's normal toward the lower middle of the table).
    /// The face's points come from its node (the Lobby's zombie faces are re-centred on their homes).
    static func target(_ face: SKShapeNode, in cell: NlCellFloor) -> (CGPoint, CGVector)? {
        guard let path = face.path else { return nil }
        var pts: [CGPoint] = []
        path.applyWithBlock { el in
            let e = el.pointee
            if e.type == .moveToPoint || e.type == .addLineToPoint { pts.append(face.convert(e.points[0], to: cell)) }
        }
        guard let a = pts.first, let b = pts.last, a != b else { return nil }
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let len = hypot(b.x - a.x, b.y - a.y)
        var n = CGVector(dx: -(b.y - a.y) / len, dy: (b.x - a.x) / len)
        if n.dx * (300 - mid.x) + n.dy * (300 - mid.y) < 0 { n = CGVector(dx: -n.dx, dy: -n.dy) }
        return (CGPoint(x: mid.x + n.dx * 50, y: mid.y + n.dy * 50), CGVector(dx: -n.dx * 900, dy: -n.dy * 900))
    }

    /// From the door lane's mouth up its axis (through the spinner and the trigger).
    static func lane(mirrored: Bool) -> (CGPoint, CGVector) {
        let Y = NtaLobbyLayout.self
        let s = CGPoint(x: (Y.doorSpinner.0.x + Y.doorSpinner.1.x) / 2, y: (Y.doorSpinner.0.y + Y.doorSpinner.1.y) / 2)
        var p = CGPoint(x: s.x - Y.doorAxis.dx * 60, y: s.y - Y.doorAxis.dy * 60)
        var v = CGVector(dx: Y.doorAxis.dx * 1100, dy: Y.doorAxis.dy * 1100)
        if mirrored { p.x = 2 * NlCellLayout.centerX - p.x; v.dx = -v.dx }
        return (p, v)
    }

    // MARK: Scripts (one per rule in docs/rules/alive.md; the rule's `covers:` names them)

    /// A shot at a target, then its switch event (which also parks the ball on a flipper for the next shot).
    private static func hit(_ shot: String, _ event: String) -> [RulesStep] { [.shot(shot), .expect("event:" + event)] }
    /// B · A · R on a floor (`prefix` "" for B/A/R, "C" for the Cafeteria's cabinets), then the barricade.
    private static func bar(_ events: String, prefix: String = "") -> [RulesStep] {
        hit(prefix + "B", events + "B") + hit(prefix + "A", events + "A") + hit(prefix + "R", events + "R")
            + [.expect("event:barricade")]
    }

    static let rulesScripts: [String: [RulesStep]] = {
        let s: [String: [RulesStep]] = [
        // ---- The Lobby and the stairs
        "lobbyLocked": [.wait(0.6), .shot("stairs"), .expect("STAIRS LOCKED"), .assertFlag("stairsOpen", false)],
        "lobbyDoor": [.wait(0.6), .shot("lane"), .expect("event:door"), .wait(1.0), .assertValue("spins", 1...20),
                      .assertFlag("stairsOpen", false),
                      .act("room:spins=39"), .shot("lane"), .expect("event:stairsOpen"), .expect("STAIRS OPEN!"),
                      .assertFlag("stairsOpen", true)],
        "upstairs": [.wait(0.6), .act("room:open"), .markScore, .shot("stairs"), .expect("event:exitTop"),
                     .expect("UPSTAIRS!"), .wait(1.5), .assertValue("floor", 1...1), .assertValue("ballFloor", 1...1),
                     .assertScoreDelta(5000)],
        "barricade": [.wait(0.6)] + hit("B", "deskB") + hit("A", "deskA") + [.markScore] + hit("R", "deskR")
            + [.expect("event:barricade"), .expect("BARRICADE! HORDE STALLED"), .assertValue("stall", 19...20),
               .assertScoreDelta(10_000), .assertFlag("hordeStalled", true)]
            + bar("desk") + [.assertValue("stall", 34...40)],
        "zombies": [.wait(0.6), .markScore] + hit("GARY", "zombieGary") + [.expect("BONK! GARY"), .assertScoreDelta(2500),
                    .markScore] + hit("PAM", "zombiePam") + [.expect("BONK! PAM"), .assertScoreDelta(2500)],
        "zombiesBlock": [.wait(0.6), .wait(21), .forbid("BLOCKS THE", 0.1), .act("building:1"), .wait(30),
                         .expect("GARY BLOCKS THE DOOR!"), .markScore] + hit("GARY", "garyCleared")
            + [.expect("BONK! DOOR CLEAR"), .assertScoreDelta(7500)],
        // ---- The horde
        "lobbyDrain": [.wait(0.6), .drain, .wait(1.5), .assertValue("ballsLeft", 2...2), .assertValue("floor", 0...0)],
        "floorDrop": [.act("go:server"), .wait(0.8), .drain, .expect("event:floorDown"), .wait(2.5),
                      .assertValue("ballsLeft", 3...3), .assertValue("floor", 1...1)],
        "hordeAtDoor": [.act("go:server"), .act("horde:1"), .wait(0.8), .assertFlag("hordeAtDoor", true), .drain,
                        .wait(1.5), .assertValue("ballsLeft", 2...2), .assertValue("hordeLevel", 0...0),
                        .assertValue("floor", 2...2)],
        "hordeClimb": [.act("go:server"), .wait(0.8), .assertValue("hordeLevel", -1 ... -1),
                       .act("hordeTime:48"), .assertValue("hordeLevel", -1 ... -1),
                       .act("hordeTime:6"), .assertValue("hordeLevel", 0...0), .assertValue("hordeFloorSeconds", 75...75)],
        // ---- The floors
        "cubicleWalls": [.act("go:cubicle"), .act("room:congaOff"), .wait(0.8)]
            + hit("W1", "wall1") + hit("W2", "wall2") + hit("W3", "wall3")
            + [.expect("event:stairsOpen"), .wait(0.3), .assertValue("wallsDown", 3...3), .shot("stairs"), .expect("event:exitTop")],
        "cubicleConga": [.act("go:cubicle"), .act("room:congaOff"), .wait(0.8)] + hit("W1", "wall1")
            + [.wait(0.3), .assertValue("wallsDown", 1...1),
               .act("room:congaOn"), .wait(13), .expect("event:congaCross"), .expect("SOMEONE PUT A CUBICLE BACK!"),
               .assertValue("wallsDown", 0...0), .markScore,
               .shot("conga"), .expect("BONK! THE CONGA LINE SCATTERS"),
               .assertScoreDelta(2500)],
        "cubicleAlarm": [.act("go:cubicle"), .act("room:congaOff"), .wait(0.8)] + hit("ALARM", "alarm")
            + [.expect("FIRE ALARM! SPRINKLERS ON"), .wait(0.3), .assertValue("wallsDown", 3...3),
               .assertFlag("stairsOpen", true)],
        "serverLock": [.act("go:server"), .wait(0.8), .act("room:laserOn"), .shot("LOCK"), .expect("ZAP! WAIT FOR THE LASER"),
                       .assertValue("lockHits", 0...0), .act("room:laserOff"),
                       .shot("LOCK"), .expect("DOOR LOCK 1 OF 3"), .shot("LOCK"), .expect("DOOR LOCK 2 OF 3"),
                       .shot("LOCK"), .expect("ACCESS GRANTED! STAIRS OPEN"), .assertFlag("stairsOpen", true),
                       .shot("stairs"), .expect("event:exitTop")],
        "conferenceMeeting": [.act("go:conference"), .wait(0.8), .shot("stairs"), .expect("SHHH! WE'RE IN A MEETING"),
                              .shot("PROJ"), .expect("NEXT SLIDE · 1 OF 3")] + hit("PROJ", "projector") + hit("PROJ", "projector")
            + [.expect("MEETING ADJOURNED! STAIRS OPEN"), .wait(1.2), .assertFlag("stairsOpen", true),
               .wait(25.5), .expect("BACK TO THE MEETING!"),
               .assertFlag("meeting", true), .assertValue("slides", 0...0)],
        "breakCoolers": [.act("go:break"), .wait(0.8), .markScore, .shot("cooler1"), .expect("event:cooler"),
                         .assertScoreDelta(250), .act("room:pops=19"), .shot("cooler2"), .expect("CLUNK! THE STAIRWELL KEY"),
                         .assertFlag("stairsOpen", true), .shot("stairs"), .expect("event:exitTop")],
        "copyJam": [.act("go:copy"), .wait(0.8), .shot("lane"), .expect("COPYING… 1 OF 2"), .act("room:idle"),
                    .shot("lane"), .expect("PAPER JAM"), .assertFlag("jammed", true), .act("room:idle"),
                    .shot("lane"), .expect("PAPER JAM"), .assertValue("copies", 2...2), .act("room:idle"),
                    .shot("A"), .expect("WRONG BUTTON · PRESS 1"),
                    .shot("B"), .expect("BUTTON 1 · NOW 2"), .shot("R"), .expect("WRONG BUTTON · PRESS 1"),
                    .assertValue("buttonsHit", 0...0)]
            + hit("B", "button") + hit("A", "button") + [.assertValue("buttonsHit", 2...2),
               .shot("B"), .expect("WRONG BUTTON · PRESS 2"), .assertValue("buttonsHit", 1...1)]
            + hit("A", "button") + [.shot("R"), .expect("JAM CLEARED!"), .expect("EXIT PASS PRINTED! STAIRS OPEN"), .assertFlag("stairsOpen", true)],
        "hrForm": [.act("go:hr"), .wait(0.8), .act("room:word=FAX")] + hit("W2", "wrongLetter")
            + hit("W1", "letter") + [.wait(0.3), .assertValue("letters", 1...1)]
            + hit("W3", "wrongLetter") + [.wait(0.8), .assertValue("letters", 0...0)]
            + hit("W1", "letter") + hit("W2", "letter") + [.shot("W3"), .expect("FORM FILED! STAIRS OPEN"),
                                                          .assertFlag("stairsOpen", true)],
        "mailSort": [.act("go:mail"), .wait(0.8), .act("room:package=L"), .shot("laneR"), .expect("RETURN TO SENDER"),
                     .assertValue("sorted", 0...0), .act("room:idle"),
                     .shot("laneL"), .expect("event:sorted"), .act("room:idle"), .act("room:package=R"),
                     .shot("laneR"), .expect("event:sorted"), .act("room:idle"), .act("room:package=L"),
                     .shot("laneL"), .expect("FREIGHT LIFT OPEN"), .assertFlag("stairsOpen", true)],
        "cafeteriaLine": [.act("go:cafeteria"), .wait(0.8), .shot("stairs"), .expect("NO CUTTING!")]
            + hit("B", "splat") + [.assertValue("inLine", 2...2),
               .act("room:backSoon"), .wait(1.0), .expect("event:lineBack"), .assertValue("inLine", 3...3)]
            + hit("B", "splat") + hit("A", "splat") + [.shot("R"), .expect("FOOD FIGHT! LINE CLEARED"),
               .assertFlag("stairsOpen", true), .shot("stairs"), .expect("event:exitTop")],
        "gymBelt": [.act("go:gym"), .wait(0.8), .act("room:beltOn"), .shot("stairs"), .expect("THE TREADMILL THROWS YOU BACK!"),
                    .act("room:beltOn"), .shot("lane"), .expect("COOL DOWN! TREADMILL OFF FOR 8 s"),
                    .assertValue("coolLeft", 7...8), .assertFlag("beltRunning", false), .shot("stairs"), .expect("event:exitTop")],
        "execSafe": [.act("go:exec"), .wait(0.8), .act("room:combo=241"),
                     .shot("3"), .expect("WRONG NUMBER · START OVER"), .assertValue("progress", 0...0),
                     .shot("2"), .expect("CLICK! 1 OF 3"), .shot("1"), .expect("WRONG NUMBER · START OVER"),
                     .assertValue("progress", 0...0),
                     .shot("2"), .expect("CLICK! 1 OF 3"), .shot("2"), .expect("WRONG NUMBER · CLICK! 1 OF 3"),
                     .shot("4"), .expect("CLICK! 2 OF 3"), .shot("3"), .expect("WRONG NUMBER · BACK TO 1 OF 3"),
                     .assertValue("progress", 1...1),
                     .shot("4"), .expect("CLICK! 2 OF 3"), .shot("1"), .expect("SAFE CRACKED!"),
                     .assertFlag("stairsOpen", true), .shot("stairs"), .expect("event:exitTop")],
        "copyBarricade": [.act("go:copy"), .wait(0.8)] + bar("desk"),
        "floorBarricades": [.act("go:cubicle"), .act("room:congaOff"), .wait(0.8)] + bar("cabinet")
            + [.act("go:server"), .wait(0.8)] + bar("desk")
            + [.act("go:conference"), .wait(0.8)] + bar("cabinet")
            + [.act("go:break"), .wait(0.8)] + bar("cabinet")
            + [.act("go:hr"), .wait(0.8)] + bar("desk")
            + [.act("go:cafeteria"), .wait(0.8)] + bar("cabinet", prefix: "C")
            + [.act("go:gym"), .wait(0.8)] + bar("desk"),
        // ---- The Roof (the first expect after the ladder shot is the escape: an earlier one would park the climbing ball)
        "roofEscape": [.act("go:roof"), .wait(0.8)] + hit("H", "flareH")
            + [.expect("HORDE STALLED"), .assertValue("stall", 4...5)]
            + hit("E", "flareE") + hit("L", "flareL") + hit("P", "flareP") + [.expect("event:help"),
               .wait(11.5), .shot("ladder"), .expect("event:escape"),
               .assertFlag("escaping", true), .wait(1.5), .assertBalls(2...3),
               .markScore] + hit("H", "jackpot") + [.assertScoreDelta(100_000)]
            + hit("E", "jackpot") + hit("L", "jackpot") + [.shot("P"), .expect("JACKPOTS RELIT")]
            + [.markScore] + hit("H", "jackpot") + [.assertScoreDelta(150_000),
               .drain, .expect("event:nextBuilding"), .wait(2.5), .assertValue("building", 1...1),
               .assertValue("hordeFloorSeconds", 65...65), .assertValue("ballsLeft", 3...3),
               .assertValue("floor", 0...0)],
        // ---- Saves and tilt
        "kickback": [.wait(0.6), .assertFlag("kickbackLit", true), .shot("leftOutlane"), .expect("event:kickback"),
                     .assertFlag("kickbackLit", false)],
        "outlaneSave": [.wait(0.6)] + hit("B", "deskB") + hit("A", "deskA") + hit("R", "deskR")
            + hit("GARY", "zombieGary") + [.shot("PAM"), .expect("OUTLANE SAVE LIT"),
               .shot("rightOutlane"), .expect("event:outlaneSave")],
        "tilt": [.wait(0.6), .nudge(.left), .nudge(.right), .nudge(.up), .nudge(.left), .nudge(.right),
                 .expect("TILT"), .assertFlag("tilted", true)],
    ]
        // Review: a test action that didn't apply fails the script (it would otherwise only print).
        return s.mapValues { $0 + [.assertFlag("rulesActFailed", false)] }
    }()
}
#endif
