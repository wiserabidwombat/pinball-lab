// Pinball Lab Table 10 (9 to Alive): the MAILROOM, a middle floor (T10 Floors round 3; Aaron 2026-12-22: "let's keep
// going on 9 to Alive for the rest of the floors"). Notion: "sort packages into the right scoops to open the freight
// lift". A room on Neon Labyrinth's shared cell engine. Geometry: the Lobby's door lane up the left (the RIGHT
// flipper's shot) and the same lane mirrored up the right (the LEFT flipper's), and the Lobby's stairs (NtaStairs) as
// the freight lift.
//
//   PACKAGES — a package comes down the conveyor (the lower middle) addressed LEFT (Accounting) or RIGHT (Marketing).
//     Shoot it into that side's chute: the chute holds the ball a moment ("SORTING…"), then sends it down its return
//     wire to the inlane. Right chute: sorted. Wrong chute: "RETURN TO SENDER", the same package comes again.
//   FREIGHT LIFT — three packages sorted: the stairs open.
//   No B · A · R here: the two chutes take both upper sides.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaMailroomRoom: NlRoom {
    typealias Y = NtaLobbyLayout

    weak var horde: NtaHorde?

    // MARK: Tuning (Floors round 3)
    static let packagesNeeded = 3
    static let sortHold: CGFloat = 0.8
    static let sortPoints = 3000

    private enum Tag { static let sortedLeft = 1, sortedRight = 2 }

    /// The mirrored (right) chute.
    private static func mirror(_ p: CGPoint) -> CGPoint { CGPoint(x: 2 * NlCellLayout.centerX - p.x, y: p.y) }
    static let rightBlock = Y.doorBlock.map(mirror)
    static let rightInnerWall = Y.doorInnerWall.map(mirror)
    static let rightMouthPost = mirror(Y.doorMouthPost)
    static let rightTrigger = (mirror(Y.doorTrigger.0), mirror(Y.doorTrigger.1))
    static let rightRide = Y.doorRide.map(mirror)
    static let rightAxis = CGVector(dx: -Y.doorAxis.dx, dy: Y.doorAxis.dy)

    private weak var cell: NlCellFloor?
    private let stairs = NtaStairs()
    private var sorted = 0
    private var wrongs = 0
    /// The package now on the conveyor: true = LEFT.
    private var packageLeft = true
    private var busy: Set<Int> = []
    private var packageNode: SKLabelNode?
    private var chuteLamps: [SKShapeNode] = []          // left, right
    private var sortLamps: [SKShapeNode] = []
    private var blink: CGFloat = 0

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [Y.doorBlock, NtaMailroomRoom.rightBlock]
    let targetEvents: [String: String] = [:]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [Y.doorBlock, Y.doorInnerWall, Self.rightBlock, Self.rightInnerWall] { cell.addWall(points: pts) }
        cell.addPost(at: Y.doorMouthPost, radius: Y.doorPostRadius)
        cell.addPost(at: Self.rightMouthPost, radius: Y.doorPostRadius)
        stairs.build(in: cell)
        addDrawnParts(cell)
        newGame()
    }

    func newGame() {
        horde?.reset()
        sorted = 0
        wrongs = 0
        busy = []
        packageLeft = Bool.random()
        stairs.setOpen(false)
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        stairs.update(dt)
        blink += dt
        if !busy.isEmpty, let cell, !cell.children.contains(where: { $0 is NlBall }) { busy = [] }   // review: never stuck busy
        guard !stairs.isOpen else { return }
        chuteLamps[packageLeft ? 0 : 1].alpha = 0.35 + 0.65 * abs(sin(blink * 5))   // the chute to shoot blinks
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor, ball.parent === cell else { return }
        stairs.checkEntry(ball, lockedBanner: "FREIGHT LIFT LOCKED · SORT THE MAIL")
        checkChute(ball, left: true)
        checkChute(ball, left: false)
    }

    private func checkChute(_ ball: NlBall, left: Bool) {
        guard let cell, let v = ball.physicsBody?.velocity else { return }
        let axis = left ? Y.doorAxis : Self.rightAxis
        let (a, b) = left ? Y.doorTrigger : Self.rightTrigger
        guard v.dx * axis.dx + v.dy * axis.dy > 0, NtaCopyRoom.crossed(ball.previousPosition, ball.position, a, b) else { return }
        let spot = left ? Y.doorRide[1] : Self.rightRide[1]
        let tag = left ? Tag.sortedLeft : Tag.sortedRight
        cell.labEvent(left ? "chuteLeft" : "chuteRight")
        cell.sfx(.orbit)
        guard !busy.contains(tag) else {           // a ball's already sorting there: straight on down the wire
            cell.ride(ball, path: [ball.position] + (left ? Y.doorRide : Self.rightRide), speed: NlTableLayout.wireRideSpeed,
                      height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed))
            return
        }
        busy.insert(tag)
        cell.ride(ball, path: [ball.position, spot], speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                  release: .zero, end: .room(tag), hold: Self.sortHold)
        guard !cell.isTilted, !stairs.isOpen else { return }
        if left == packageLeft {
            sorted += 1
            cell.score(Self.sortPoints)
            cell.labEvent("sorted")
            if sorted >= Self.packagesNeeded {
                stairs.setOpen(true)
                cell.score(NtaPoints.stairsOpen)
                cell.sfx(.lanesComplete)
                cell.haptic(1)
                cell.labEvent("stairsOpen")
                cell.showBanner("ALL SORTED! FREIGHT LIFT OPEN")
            } else {
                packageLeft = Bool.random()
                cell.showBanner("SORTED! \(sorted) OF \(Self.packagesNeeded) · NEXT: \(packageLeft ? "◀ ACCOUNTING" : "MARKETING ▶")")
            }
        } else {
            wrongs += 1
            cell.labEvent("wrongChute")
            cell.showBanner("RETURN TO SENDER! IT GOES \(packageLeft ? "◀ LEFT" : "RIGHT ▶")")
        }
        refreshLook()
    }

    func targetHit(_ name: String) -> String { name }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        if tag == Tag.sortedLeft || tag == Tag.sortedRight {
            busy.remove(tag)
            let ride = tag == Tag.sortedLeft ? Y.doorRide : Self.rightRide
            cell.ride(ball, path: Array(ride.dropFirst(1)), speed: NlTableLayout.wireRideSpeed, height: NlTableLayout.wireHeight,
                      release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed), event: "chuteWire")
            return
        }
        guard tag == NtaStairs.rideTag else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) { stairs.ballLeft() }

    var tagText: String {
        "T10 F3 v1 MAIL · \(horde?.tagText ?? "no horde") · sorted \(sorted)/\(Self.packagesNeeded) · next \(packageLeft ? "L" : "R")\(stairs.isOpen ? " · OPEN" : "") · wrong \(wrongs)"
    }

    var status: String? {
        stairs.isOpen ? "FREIGHT LIFT OPEN ▲  ·  GO UP!"
                      : "SORT THE MAIL  \(sorted) / \(Self.packagesNeeded)  ·  \(packageLeft ? "◀ ACCOUNTING" : "MARKETING ▶")"
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        let ink = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
        let belt = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - 60, y: 395, width: 120, height: 40), cornerRadius: 4)
        belt.fillColor = SKColor(white: 0.25, alpha: 1)
        belt.strokeColor = ink
        belt.lineWidth = 2
        belt.zPosition = -18.5
        cell.addChild(belt)
        let pkg = SKLabelNode(fontNamed: "Menlo-Bold")
        pkg.fontSize = 15
        pkg.verticalAlignmentMode = .center
        pkg.position = CGPoint(x: NlCellLayout.centerX, y: 415)
        pkg.zPosition = -18
        cell.addChild(pkg)
        packageNode = pkg
        for (i, spot) in [Y.doorRide[1], Self.rightRide[1]].enumerated() {   // the chutes, and a lamp at each mouth
            let chute = SKShapeNode(rectOf: CGSize(width: 40, height: 28), cornerRadius: 4)
            chute.position = spot
            chute.fillColor = SKColor(red: 0.62, green: 0.45, blue: 0.28, alpha: 1)
            chute.strokeColor = ink
            chute.lineWidth = 2
            chute.zPosition = 17
            cell.addChild(chute)
            let mouth = i == 0 ? Y.doorMouthPost : Self.rightMouthPost
            let lamp = SKShapeNode(circleOfRadius: 10)
            lamp.position = CGPoint(x: mouth.x + (i == 0 ? -10 : 10), y: mouth.y - 40)
            lamp.lineWidth = 2
            lamp.zPosition = -18
            cell.addChild(lamp)
            chuteLamps.append(lamp)
        }
        for i in 0..<Self.packagesNeeded {
            let lamp = SKShapeNode(rectOf: CGSize(width: 14, height: 12), cornerRadius: 2)
            lamp.position = CGPoint(x: NlCellLayout.centerX - 20 + CGFloat(i) * 20, y: 450)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            sortLamps.append(lamp)
        }
    }

    private func refreshLook() {
        let brown = SKColor(red: 0.85, green: 0.65, blue: 0.4, alpha: 1)
        packageNode?.text = stairs.isOpen ? "ALL SORTED" : (packageLeft ? "◀ ACCOUNTING" : "MARKETING ▶")
        packageNode?.fontColor = brown
        for (i, lamp) in chuteLamps.enumerated() {
            let on = !stairs.isOpen && (i == 0) == packageLeft
            lamp.alpha = 1
            lamp.fillColor = on ? brown : SKColor(white: 0.08, alpha: 1)
            lamp.strokeColor = on ? .white : brown.withAlphaComponent(0.4)
        }
        for (i, lamp) in sortLamps.enumerated() {
            let on = i < sorted || stairs.isOpen
            lamp.fillColor = on ? brown : SKColor(white: 0.08, alpha: 1)
            lamp.strokeColor = on ? .white : brown.withAlphaComponent(0.4)
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["chuteLeft", "chuteRight", "stairs"] }
    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "shotLine", y: 590), ShotLab.Probe(name: "chutes", y: 800)] }

    func shotLabReset() { newGame() }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "chuteLeft", text: "Shoot the left chute (right flipper)"),
         PlayObjective(name: "chuteRight", text: "Shoot the right chute (left flipper)"),
         PlayObjective(name: "sorted", text: "Sort a package into its chute"),
         PlayObjective(name: "stairsOpen", text: "Three sorted: the freight lift opens"),
         PlayObjective(name: "stairs", text: "Shoot into the lift's mouth"),
         PlayObjective(name: "exitTop", text: "Up and out the top"),
         PlayObjective(name: "wrongChute", text: "Wrong chute (not a goal)")]
    }

    var playLabShotObjectives: Set<String> { ["chuteLeft", "chuteRight", "sorted", "stairsOpen", "stairs", "exitTop"] }

    // This floor's Shot Lab (`-ntaOrder mail`): shotlab-alive-2026-12-22T01-02-20Z: chutes 0.642–0.674 both sides (~30 ms).
    let leftShots: [(name: String, delay: Double)] = [("stairs", 0.570), ("chuteRight", 0.657)]
    let rightShots: [(name: String, delay: Double)] = [("stairs", 0.571), ("chuteLeft", 0.659)]
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = []

    private var robotBase: [String] { stairs.isOpen ? ["stairs"] : [packageLeft ? "chuteLeft" : "chuteRight"] }
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out = robotBase
        for s in saveNeeds where !out.contains(s) { out.append(s) }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> { Set(robotBase + saveNeeds) }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g = [PlayGoal(name: stairs.isOpen ? "goUpstairs" : "sortMail", shots: robotBase)]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaMailroomRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        switch name {
        case "package=L": packageLeft = true; refreshLook(); return true
        case "package=R": packageLeft = false; refreshLook(); return true
        case "idle": busy = []; return true         // the Rules Lab parks the held ball, so the chute never lets go
        default: return false
        }
    }
    func rulesValue(_ key: String) -> Int? { key == "sorted" ? sorted : nil }
    func rulesFlags() -> Set<String> {
        var f: Set<String> = []
        if stairs.isOpen { f.insert("stairsOpen") }
        if packageLeft { f.insert("packageLeft") }
        return f
    }
}
#endif
