// Pinball Lab Table 10 (9 to Alive): the LOBBY, the run's first floor. A room on Neon Labyrinth's shared cell engine
// (NlRoom / NlCellFloor / NlColumn), with no copy of the engine. Geometry: NtaLobbyLayout.swift (generated from
// tools/nta_room_lobby.py; checked by nta_lobby_checks.py, nta_lobby_fan.py and nta_lobby_sim.py).
//
// T10 M1 v1 (grey box, placeholder rules until the rules milestone):
//   REVOLVING DOOR — a spinner across a short lane up the left side (the right flipper's shot). Every spin counts toward
//     opening the stairs. A ball that reaches the lane's end rides the kit's left return wire down to the left inlane.
//   STAIRS — the ramp up the middle, the floor's only exit. Shut, a shot in rolls back out ("STAIRS LOCKED"); open,
//     the ball rides up the stairs and out the top, and comes up from below on the floor above.
//   RECEPTION DESK — targets B · A · R. All three: "BARRICADE!" — T10 M3 v4: it stalls the horde (NtaHorde.barricade).
//   ZOMBIES (T10 M2 v2) — GARY under the revolving door's block and PAM on the right wall below the desk, where the
//     Lobby's Shot Lab found steep cross shots that hit nothing. A hit bonks the zombie: points, a groan, a wobble.
//     T10 M3 v5: they shamble out and block a lane until bonked, but only while the horde is right below the ball's
//     floor (never on the Lobby; Aaron 11-29). GARY lurches across the door lane after 20 s of that; PAM steps to the
//     middle of the table, then in front of the stairs (30 s, then 3 s), angled so a bonk sends the ball down the left,
//     not the middle. One zombie out at a time. A bonk
//     knocks a zombie home and its wait starts again. They step between checked spots (tools/nta_zombie_walk.py: every
//     gap closed or a passage), never onto a ball, and only while the ball is on their floor.
import SpriteKit
import CoreGraphics

/// Table 10 point values (placeholders until the rules milestone).
enum NtaPoints {
    static let spin = 100
    static let doorThrough = 1000
    static let stairsOpen = 5000
    static let upstairs = 5000
    static let barricade = 10000
    static let zombie = 2500
    /// T10 M3 v5: a bonk that clears a blocked lane.
    static let zombieClear = 5000
}

@MainActor
final class NtaLobbyRoom: NlRoom {
    typealias Y = NtaLobbyLayout

    /// T10 M3 v1: the run's horde (shared by every floor; NtaColumn sets it). Its debug note joins the build tag.
    weak var horde: NtaHorde?

    // MARK: Tuning (T10 M1 v1)
    /// Spins of the revolving door that open the stairs (proposal: ~15–25 spins per good door shot, so 2–3 shots).
    static let spinsToOpen = 40
    /// T10 L1 (Aaron 12-24: one door shot opening the stairs "feels a bit easy. Maybe it should take 2 or 3 times"): one
    /// shot's spins count at most this many toward opening (every spin still scores), so it takes two shots. Three
    /// (15) kept 22 of 40 Play Lab robots on the Lobby (playlab-alive-2026-12-24T17-04-21Z; 8 of 40 before).
    static let spinsPerShot = 20
    /// A floor ball crossing into the stairs' mouth going up at least this fast is taken up (the Switchyard's ramp rule).
    static let stairsMinSpeed: CGFloat = 400
    static let stairsRideScale: CGFloat = 0.7
    static let stairsRideSpeeds: ClosedRange<CGFloat> = 450...900
    /// "STAIRS LOCKED" at most this often (s), so a ball rattling in the mouth doesn't flood the banner.
    static let lockedBannerGap: CGFloat = 1.5

    private enum Tag {
        static let stairs = 0             // up the stairs → out the top exit
    }

    private weak var cell: NlCellFloor?
    private var spinner: NtaSpinner?
    private var spins = 0
    /// T10 L1: the spins counted from the door's current spin (it starts over when the door stops).
    private var shotSpins = 0
    private var stairsOpen = false
    private var deskHit: Set<String> = []
    private var barricades = 0
    private var bonks = 0
    /// Each zombie's drawn head, and when its wobble (after a bonk) ends.
    private var zombieHeads: [String: SKNode] = [:]
    private var wobbleLeft: [String: CGFloat] = [:]

    // MARK: T10 M3 v5: zombies that block a lane
    /// Where a zombie stands: its face's centre, and the angle its face looks (toward the flippers).
    private struct ZombieSpot { let center: CGPoint; let angle: CGFloat }
    private final class Zombie {
        let name: String
        let lane: String                  // what it blocks, for the banners
        let spots: [ZombieSpot]           // home first, the blocking spot last (tools/nta_zombie_walk.py)
        let wait: CGFloat                 // seconds on the ball's floor before it sets out
        let step: CGFloat                 // seconds between steps once it's out
        var spot = 0
        var timer: CGFloat = 0
        var face: SKShapeNode?
        var label: SKNode?
        var headFrom: CGPoint?
        var headTween: CGFloat = 0
        init(_ name: String, lane: String, spots: [ZombieSpot], wait: CGFloat, step: CGFloat) {
            self.name = name; self.lane = lane; self.spots = spots; self.wait = wait; self.step = step
        }
        var isBlocking: Bool { spot == spots.count - 1 }
    }
    private static func deg(_ d: CGFloat) -> CGFloat { d * .pi / 180 }
    private let zombieCrew: [Zombie] = [
        Zombie("GARY", lane: "DOOR", spots: [ZombieSpot(center: CGPoint(x: 105.0, y: 705.0), angle: deg(-66.86)),
                                             ZombieSpot(center: CGPoint(x: 152.2, y: 775.9), angle: deg(-65.00))],
               wait: 20, step: 3),
        Zombie("PAM", lane: "STAIRS", spots: [ZombieSpot(center: CGPoint(x: 529.6, y: 648.0), angle: deg(-119.00)),
                                              ZombieSpot(center: CGPoint(x: 430.0, y: 610.0), angle: deg(-130.00)),
                                              ZombieSpot(center: CGPoint(x: 300.0, y: 566.0), angle: deg(-115.00))],
               wait: 30, step: 3),
    ]
    /// The head shambles after the face over this long (the face, label and body step at once).
    static let zombieHeadTween: CGFloat = 0.35
    private var lockedBannerCooldown: CGFloat = 0
    // Drawn state
    private var stairDoor: SKShapeNode?
    private var stairsPlastic: SKShapeNode?
    private var spinLamps: [SKShapeNode] = []
    private var stairsArrow: SKShapeNode?
    private var deskLamps: [String: SKShapeNode] = [:]
    private var blink: CGFloat = 0
    /// One spinner tick sound per 50 ms at most (Grand Tour's rule).
    private var tickCooldown: CGFloat = 0

    // MARK: NlRoom

    let exits: Set<NlExit> = [.top]
    let solidBlocks: [[CGPoint]] = [Y.doorBlock, Y.deskBlock, Y.zombieWallBlock]
    let targetEvents = ["B": "deskB", "A": "deskA", "R": "deskR", "GARY": "zombieGary", "PAM": "zombiePam"]
    /// How long a bonked zombie wobbles (s), and how far (rad).
    static let wobbleTime: CGFloat = 0.6
    static let wobbleAngle: CGFloat = 0.45

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [Y.doorBlock, Y.doorInnerWall, Y.deskBlock, Y.zombieWallBlock, Y.stairsU] { cell.addWall(points: pts) }
        for p in Y.stairsMouthPosts { cell.addPost(at: p, radius: Y.stairsPostRadius) }
        cell.addPost(at: Y.doorMouthPost, radius: Y.doorPostRadius)
        for t in Y.deskTargets { cell.addTarget(name: t.name, face: t.face, normal: t.normal) }
        for z in Y.zombies { cell.addTarget(name: z.name, face: z.face, normal: z.normal) }
        addDrawnParts(cell)
        makeZombiesMovable(cell)
        refreshLook()
    }

    func newGame() {
        horde?.reset()                  // T10 M3 v1: every floor's room calls it; resetting twice is harmless
        spins = 0
        shotSpins = 0
        stairsOpen = false
        deskHit = []
        barricades = 0
        bonks = 0
        for (name, head) in zombieHeads {
            head.zRotation = 0
            wobbleLeft[name] = nil
        }
        lockedBannerCooldown = 0
        for z in zombieCrew { place(z, at: 0, tween: false) }
        spinner?.stop()                            // a door still turning from the last game (or Shot Lab trial) stops
        refreshLook()
    }

    func update(_ dt: CGFloat) {
        updateZombies(dt)
        lockedBannerCooldown = max(0, lockedBannerCooldown - dt)
        tickCooldown = max(0, tickCooldown - dt)
        for (name, left) in wobbleLeft {              // a bonked zombie wobbles, then stands back up
            let t = max(0, left - dt)
            wobbleLeft[name] = t > 0 ? t : nil
            let k = t / Self.wobbleTime
            zombieHeads[name]?.zRotation = Self.wobbleAngle * k * sin((1 - k) * 18)
        }
        if let spinner {
            let n = spinner.update(dt: dt)
            if n > 0 { addSpins(n) }
            if !spinner.isSpinning { shotSpins = 0 }       // T10 L1: the door stopped, the next shot counts afresh
        }
        if !stairsOpen {                           // the spin lamps' next lamp blinks: shoot the door
            blink += dt
            let lit = Self.litLamps(spins)
            if lit < spinLamps.count {
                spinLamps[lit].alpha = 0.45 + 0.55 * abs(sin(blink * 4))
            }
        } else if let arrow = stairsArrow {        // the stairs arrow blinks once they're open
            blink += dt
            arrow.alpha = 0.45 + 0.55 * abs(sin(blink * 4))
        }
    }

    func ballMoved(_ ball: NlBall) {
        guard ball.isOnFloor else { return }
        checkSpinner(ball)
        checkDoorEnd(ball)
        checkStairsEntry(ball)
    }

    func targetHit(_ name: String) -> String {
        if Y.zombies.contains(where: { $0.name == name }) {
            bonks += 1
            if !(cell?.isTilted ?? true) { cell?.score(NtaPoints.zombie) }   // the cell plays the hit sound and haptic
            wobbleLeft[name] = Self.wobbleTime
            if let z = zombieCrew.first(where: { $0.name == name }), z.spot > 0 {   // T10 M3 v5: knocked home
                let wasBlocking = z.isBlocking
                place(z, at: 0, tween: true)
                if wasBlocking {
                    if !(cell?.isTilted ?? true) { cell?.score(NtaPoints.zombieClear) }
                    cell?.labEvent(name == "GARY" ? "garyCleared" : "pamCleared")
                    return "BONK! \(z.lane) CLEAR"
                }
            }
            return "BONK! \(name)"
        }
        guard Y.deskTargets.contains(where: { $0.name == name }) else { return name }
        deskHit.insert(name)
        if deskHit.count == Y.deskTargets.count {
            deskHit = []
            barricades += 1
            cell?.score(NtaPoints.barricade)
            cell?.sfx(.lanesComplete)
            cell?.haptic(0.9)
            cell?.labEvent("barricade")
            refreshLook()
            if cell?.isTilted ?? true { return "BARRICADE!" }  // a tilted table builds nothing that counts
            return horde?.barricade() ?? "BARRICADE!"          // T10 M3 v4: the horde stops climbing for a while
        }
        refreshLook()
        return Y.deskTargets.map { deskHit.contains($0.name) ? $0.name : "_" }.joined(separator: " · ")
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell, tag == Tag.stairs else { return }
        cell.leave(ball, by: .top)
    }

    func ballLeft(by exit: NlExit) {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NtaPoints.upstairs) }
        cell.showBanner("UPSTAIRS!")
        cell.sfx(.jackpot)
        cell.haptic(1)
    }

    var tagText: String { "T10 F1 LOBBY · \(horde?.tagText ?? "no horde") · spins \(spins)/\(Self.spinsToOpen)\(stairsOpen ? " · OPEN" : "") · bar \(barricades) · bonk \(bonks)\(zombieCrew.map { $0.spot > 0 ? " · \($0.name) \($0.isBlocking ? "BLOCKS" : "out")" : "" }.joined())" }

    var status: String? {
        stairsOpen ? "STAIRS OPEN ▲  ·  GO UP!" : "REVOLVING DOOR \(min(spins, Self.spinsToOpen))/\(Self.spinsToOpen)"
    }

    // MARK: T10 M3 v5: the zombies' steps

    /// The cell drew each zombie's face with absolute points; re-centre it on its home so it can be moved and turned.
    private func makeZombiesMovable(_ cell: NlCellFloor) {
        for z in zombieCrew {
            guard let def = Y.zombies.first(where: { $0.name == z.name }),
                  let node = cell.targets.first(where: { $0.name == z.name })?.face,
                  let old = node.physicsBody else { continue }
            let c = def.center
            let a = CGPoint(x: def.face.0.x - c.x, y: def.face.0.y - c.y)
            let b = CGPoint(x: def.face.1.x - c.x, y: def.face.1.y - c.y)
            let path = CGMutablePath()
            path.addLines(between: [a, b])
            node.path = path
            let body = SKPhysicsBody(edgeFrom: a, to: b)
            body.restitution = old.restitution
            body.friction = old.friction
            body.categoryBitMask = old.categoryBitMask
            body.collisionBitMask = old.collisionBitMask
            body.contactTestBitMask = old.contactTestBitMask
            node.physicsBody = body
            node.position = c
            z.face = node
            z.label = cell.children.first(where: { ($0 as? SKLabelNode)?.text == z.name })
            place(z, at: 0, tween: false)
        }
    }

    private static func normal(_ s: ZombieSpot) -> CGVector { CGVector(dx: cos(s.angle), dy: sin(s.angle)) }

    /// Puts zombie `z` on spot `i`: its face (and body) and label at once; its head at once or shambling after.
    private func place(_ z: Zombie, at i: Int, tween: Bool) {
        let s = z.spots[i], home = z.spots[0]
        z.spot = i
        z.timer = 0
        z.face?.position = s.center
        z.face?.zRotation = s.angle - home.angle
        let n = Self.normal(s)
        z.label?.position = CGPoint(x: s.center.x - n.dx * 24, y: s.center.y - n.dy * 24)
        if tween, let head = zombieHeads[z.name] {
            z.headFrom = head.position
            z.headTween = Self.zombieHeadTween
        } else {
            z.headFrom = nil
            z.headTween = 0
            zombieHeads[z.name]?.position = CGPoint(x: s.center.x - n.dx * 42, y: s.center.y - n.dy * 42)
        }
    }

    /// No ball within reach of the zombie's face on spot `i` (it never steps onto a ball).
    private func spotIsClear(_ z: Zombie, _ i: Int) -> Bool {
        guard let cell else { return false }
        let s = z.spots[i], n = Self.normal(s)
        let t = CGVector(dx: -n.dy, dy: n.dx)
        let half: CGFloat = z.name == "GARY" ? 25 : 20
        let a = CGPoint(x: s.center.x + t.dx * half, y: s.center.y + t.dy * half)
        let b = CGPoint(x: s.center.x - t.dx * half, y: s.center.y - t.dy * half)
        let reach = NlTableLayout.ballRadius + 8
        for case let ball as NlBall in cell.children {
            let p = ball.position
            let ab = CGVector(dx: b.x - a.x, dy: b.y - a.y)
            let k = max(0, min(1, ((p.x - a.x) * ab.dx + (p.y - a.y) * ab.dy) / (ab.dx * ab.dx + ab.dy * ab.dy)))
            if hypot(p.x - (a.x + ab.dx * k), p.y - (a.y + ab.dy * k)) < reach { return false }
            // Review (T10 M3 v5): a blocking spot never closes behind a ball. A ball up the lane past the spot would come
            // back down onto the zombie's back and could rest there (the lane's other end only lets balls out going up).
            if i == z.spots.count - 1 {
                let up = (p.x - s.center.x) * -n.dx + (p.y - s.center.y) * -n.dy        // distance up the lane
                let side = abs((p.x - s.center.x) * t.dx + (p.y - s.center.y) * t.dy)
                if up > 0, up < 140, side < half + 20 { return false }
            }
        }
        return true
    }

    private func updateZombies(_ dt: CGFloat) {
        guard let cell else { return }
        let ballHere = cell.children.contains { $0 is NlBall }
        for z in zombieCrew {
            if z.headTween > 0, let from = z.headFrom, let head = zombieHeads[z.name] {   // the head shambles after
                z.headTween = max(0, z.headTween - dt)
                let k = 1 - z.headTween / Self.zombieHeadTween
                let e = k * k * (3 - 2 * k)
                let s = z.spots[z.spot], n = Self.normal(s)
                let to = CGPoint(x: s.center.x - n.dx * 42, y: s.center.y - n.dy * 42)
                head.position = CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e + 10 * sin(.pi * e))
            }
            guard ballHere, !z.isBlocking else { continue }
            // Aaron (11-29): zombies come out only while the horde is right below the ball's floor, never on the Lobby:
            // they're the horde's warning sign. A zombie at home waits only while that holds (its wait starts over
            // when the horde falls back); one already out keeps going until it's bonked.
            // T10 B1 v2 (the Lobby is the only floor with zombies, so they never came out): from the second building
            // on they come out on the Lobby too (the horde's always right below it); the first building's Lobby stays calm.
            let hordeClose = (horde?.ballFloor ?? 0) > 0 ? (horde?.isAtTheDoor ?? false) : (horde?.building ?? 0) > 0
            if z.spot == 0, !hordeClose { z.timer = 0; continue }
            // Play Lab (playlab-alive-2026-11-29T14-08-07Z, waits 15/20 s, both out together): the door was blocked so
            // often the stairs hardly opened (door shots 70 → 1 a run). One zombie out at a time, longer waits.
            if z.spot == 0, zombieCrew.contains(where: { $0 !== z && $0.spot > 0 }) { continue }
            z.timer += dt
            guard z.timer >= (z.spot == 0 ? z.wait : z.step), spotIsClear(z, z.spot + 1) else { continue }
            place(z, at: z.spot + 1, tween: true)
            cell.sfx(.saguaros)                             // T10 S1: a groan (nta_sfx_groan via NtaColumn's theme clips)
            if z.isBlocking {
                cell.showBanner("\(z.name) BLOCKS THE \(z.lane)! BONK \(z.name == "GARY" ? "HIM" : "HER")!")
                cell.haptic(0.6)
                cell.labEvent(z.name == "GARY" ? "garyBlocks" : "pamBlocks")
            } else {
                cell.showBanner("\(z.name) IS SHAMBLING TO THE \(z.lane)!")
            }
        }
    }

    // MARK: The revolving door

    /// A floor ball crossing the spinner's line inside the lane (either way) spins the door.
    private func checkSpinner(_ ball: NlBall) {
        let (a, b) = Y.doorSpinner
        guard Self.crossed(ball.previousPosition, ball.position, a, b), let body = ball.physicsBody else { return }
        let v = body.velocity
        spinner?.kick(ballSpeed: hypot(v.dx, v.dy))
        body.velocity = CGVector(dx: v.dx * NtaSpinner.ballSpeedKept, dy: v.dy * NtaSpinner.ballSpeedKept)
        if v.dx * Y.doorAxis.dx + v.dy * Y.doorAxis.dy > 0 { cell?.labEvent("door") }   // going up the lane
    }

    /// A floor ball crossing the trigger near the lane's end going up rides onto the left return wire to the inlane.
    private func checkDoorEnd(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let (a, b) = Y.doorTrigger
        guard Self.crossed(ball.previousPosition, ball.position, a, b), let v = ball.physicsBody?.velocity,
              v.dx * Y.doorAxis.dx + v.dy * Y.doorAxis.dy > 0 else { return }
        cell.ride(ball, path: [ball.position] + Y.doorRide, speed: NlTableLayout.wireRideSpeed,
                  height: NlTableLayout.wireHeight, release: CGVector(dx: 0, dy: -NlCellLayout.wireReleaseSpeed), event: "doorWire")
        if !cell.isTilted { cell.score(NtaPoints.doorThrough) }
        cell.sfx(.orbit)
    }

    private func addSpins(_ n: Int) {
        guard let cell, !cell.isTilted else { return }     // a tilted table's door counts nothing
        let counted = min(n, max(0, Self.spinsPerShot - shotSpins))
        shotSpins += counted
        spins += counted
        cell.score(NtaPoints.spin * n)
        if tickCooldown == 0 {
            cell.sfx(.spinner)
            tickCooldown = 0.05
        }
        if !stairsOpen && spins >= Self.spinsToOpen {
            stairsOpen = true
            cell.score(NtaPoints.stairsOpen)
            cell.showBanner("STAIRS OPEN!")
            cell.sfx(.lanesComplete)
            cell.haptic(1)
            cell.labEvent("stairsOpen")
        }
        refreshLook()
    }

    // MARK: The stairs

    /// A floor ball crossing into the stairs' mouth going up fast enough: up the stairs if they're open, else locked.
    private func checkStairsEntry(_ ball: NlBall) {
        guard let cell, ball.isOnFloor else { return }
        let p0 = ball.previousPosition, p = ball.position
        let c = NlCellLayout.centerX
        let entryY = Y.stairsMouthY + 12
        guard p0.y < entryY, p.y >= entryY, abs(p.x - c) < Y.stairsMouthPosts[1].x - c,
              let v = ball.physicsBody?.velocity, v.dy >= Self.stairsMinSpeed else { return }
        cell.labEvent("stairs")
        guard stairsOpen else {
            if lockedBannerCooldown == 0 {
                cell.showBanner("STAIRS LOCKED · SPIN THE DOOR")
                cell.sfx(.gate)
                lockedBannerCooldown = Self.lockedBannerGap
            }
            return
        }
        let speed = min(max(hypot(v.dx, v.dy) * Self.stairsRideScale, Self.stairsRideSpeeds.lowerBound),
                        Self.stairsRideSpeeds.upperBound)
        cell.ride(ball, path: [p, CGPoint(x: c, y: Y.stairsUTopY), CGPoint(x: c, y: Y.stairsTopY), Y.stairsExit],
                  speed: speed, height: 0, heightEnd: NlTableLayout.rampTopHeight, release: .zero,
                  end: .room(Tag.stairs))
        cell.sfx(.ramp)
    }

    // MARK: Drawing (grey box)

    private func addDrawnParts(_ cell: NlCellFloor) {
        typealias S = NlTableScene
        // The stairs ramp's plastic above its solid low end, with step lines.
        let ramp = CGMutablePath()
        let left = Y.stairsLeftRail.filter { $0.y >= Y.stairsUTopY }
        let right = Y.stairsRightRail.filter { $0.y >= Y.stairsUTopY }
        ramp.addLines(between: left + right.reversed())
        ramp.closeSubpath()
        var y = Y.stairsUTopY + 24
        while y < Y.stairsTopY - 8 {
            ramp.move(to: CGPoint(x: NlCellLayout.centerX - Y.stairsChannelHalfWidth + 4, y: y))
            ramp.addLine(to: CGPoint(x: NlCellLayout.centerX + Y.stairsChannelHalfWidth - 4, y: y))
            y += 26
        }
        let plastic = SKShapeNode(path: ramp)
        plastic.fillColor = S.wallColor.withAlphaComponent(0.16)
        plastic.strokeColor = S.wallColor.withAlphaComponent(0.5)
        plastic.lineWidth = 1.5
        plastic.zPosition = 15
        cell.addChild(plastic)
        stairsPlastic = plastic
        // The stair door across the U's top (orange while shut, gone when open).
        let door = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - Y.stairsChannelHalfWidth, y: Y.stairsUTopY - 3,
                                            width: 2 * Y.stairsChannelHalfWidth, height: 7), cornerRadius: 2)
        door.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1)
        door.strokeColor = .clear
        door.zPosition = 15.5
        cell.addChild(door)
        stairDoor = door
        // The revolving door (spinner), and the ride's link from the lane's end to the return wire.
        let (a, b) = Y.doorSpinner
        let s = NtaSpinner(from: a, to: b)
        s.zPosition = 6
        cell.addChild(s)
        spinner = s
        let link = CGMutablePath()
        link.addLines(between: Array(Y.doorRide.prefix(3)))
        let linkNode = SKShapeNode(path: link)
        linkNode.strokeColor = S.wireColor
        linkNode.lineWidth = 1.6
        linkNode.zPosition = 16
        cell.addChild(linkNode)
        // Spin lamps: 8 lamps up the open lower table's left side, one per 5 spins.
        for i in 0..<8 {
            let lamp = SKShapeNode(circleOfRadius: 8)
            lamp.position = CGPoint(x: 205 + CGFloat(i) * 8, y: 470 + CGFloat(i) * 22)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            spinLamps.append(lamp)
        }
        // The stairs arrow in front of the mouth.
        let arrow = CGMutablePath()
        let c = NlCellLayout.centerX
        arrow.addLines(between: [CGPoint(x: c - 20, y: 500), CGPoint(x: c, y: 540), CGPoint(x: c + 20, y: 500)])
        arrow.closeSubpath()
        let arrowNode = SKShapeNode(path: arrow)
        arrowNode.lineWidth = 2
        arrowNode.zPosition = -18
        cell.addChild(arrowNode)
        stairsArrow = arrowNode
        // The zombies (grey box): a green head behind each face, tilted by the wobble after a bonk.
        for z in Y.zombies {
            let head = SKShapeNode(circleOfRadius: 13)
            head.position = CGPoint(x: z.center.x - z.normal.dx * 42, y: z.center.y - z.normal.dy * 42)   // behind the name label
            head.fillColor = SKColor(red: 0.65, green: 0.79, blue: 0.34, alpha: 1)
            head.strokeColor = SKColor(red: 0.17, green: 0.13, blue: 0.20, alpha: 1)
            head.lineWidth = 2.5
            head.zPosition = 3
            for (dx, r) in [(CGFloat(-5), CGFloat(3.5)), (5, 2.5)] {       // goofy mismatched eyes
                let eye = SKShapeNode(circleOfRadius: r)
                eye.position = CGPoint(x: dx, y: 3)
                eye.fillColor = .white
                eye.strokeColor = .clear
                head.addChild(eye)
            }
            NtaZombieArt.dress(head, size: 34, variant: z.name == "GARY" ? 0 : 4)   // T10 F1
            cell.addChild(head)
            zombieHeads[z.name] = head
        }
        // Desk lamps: one under each target, lit when hit.
        for t in Y.deskTargets {
            let lamp = SKShapeNode(circleOfRadius: 7)
            lamp.position = CGPoint(x: t.center.x + t.normal.dx * 26, y: t.center.y + t.normal.dy * 26)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            deskLamps[t.name] = lamp
        }
    }

    /// Lamps lit for this many spins (one per 5, up to 8).
    private static func litLamps(_ spins: Int) -> Int { min(spins / max(spinsToOpen / 8, 1), 8) }

    private func refreshLook() {
        typealias S = NlTableScene
        let lit = Self.litLamps(spins)
        let gold = SKColor(red: 1.0, green: 0.82, blue: 0.35, alpha: 1)
        for (i, lamp) in spinLamps.enumerated() {
            let on = stairsOpen || i < lit
            lamp.fillColor = on ? gold : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : gold.withAlphaComponent(0.5)
            lamp.alpha = 1
        }
        stairDoor?.isHidden = stairsOpen
        let green = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
        stairsArrow?.fillColor = stairsOpen ? green.withAlphaComponent(0.7) : SKColor(white: 0.06, alpha: 1)
        stairsArrow?.strokeColor = stairsOpen ? .white : green.withAlphaComponent(0.4)
        if !stairsOpen { stairsArrow?.alpha = 1 }
        stairsPlastic?.strokeColor = stairsOpen ? green : S.wallColor.withAlphaComponent(0.5)
        let red = SKColor(red: 1.0, green: 0.42, blue: 0.42, alpha: 1)
        for (name, lamp) in deskLamps {
            let on = deskHit.contains(name)
            lamp.fillColor = on ? red : SKColor(white: 0.06, alpha: 1)
            lamp.strokeColor = on ? .white : red.withAlphaComponent(0.5)
        }
        cell?.setExitLit(.top, stairsOpen)
    }

    /// Whether the move p0 → p crossed segment a–b.
    private static func crossed(_ p0: CGPoint, _ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Bool {
        func side(_ q: CGPoint) -> CGFloat { (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x) }
        let s0 = side(p0), s1 = side(p)
        guard (s0 < 0) != (s1 < 0) else { return false }
        // where along a–b the move crossed
        let d = CGVector(dx: p.x - p0.x, dy: p.y - p0.y), e = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let den = d.dx * e.dy - d.dy * e.dx
        guard abs(den) > 1e-9 else { return false }
        let t = ((a.x - p0.x) * d.dy - (a.y - p0.y) * d.dx) / den
        return t >= -0.05 && t <= 1.05
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["stairs", "door", "deskB", "deskA", "deskR", "zombieGary", "zombiePam"] }

    /// The shot line (the stairs' mouth, y 580) and the door's and desk's height (~800).
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "shotLine", y: 590), ShotLab.Probe(name: "doorDesk", y: 800)]
    }

    func shotLabReset() {
        newGame()
    }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "door", text: "Shoot through the revolving door"),
         PlayObjective(name: "doorWire", text: "Through the door to the wire"),
         PlayObjective(name: "stairsOpen", text: "Open the stairs (\(Self.spinsToOpen) spins)"),
         PlayObjective(name: "stairs", text: "Shoot into the stairs' mouth"),
         PlayObjective(name: "exitTop", text: "Up the stairs and out the top"),
         PlayObjective(name: "deskB", text: "Hit B"),
         PlayObjective(name: "deskA", text: "Hit A"),
         PlayObjective(name: "deskR", text: "Hit R"),
         PlayObjective(name: "barricade", text: "B · A · R: a barricade"),
         PlayObjective(name: "zombieGary", text: "Bonk GARY (the right flipper's steep cross shot)"),
         PlayObjective(name: "zombiePam", text: "Bonk PAM (the left flipper's steep cross shot)"),
         PlayObjective(name: "garyBlocks", text: "GARY blocks the door (T10 M3 v5)"),
         PlayObjective(name: "garyCleared", text: "Bonk GARY out of the door lane"),
         PlayObjective(name: "pamBlocks", text: "PAM blocks the stairs"),
         PlayObjective(name: "pamCleared", text: "Bonk PAM away from the stairs")]
    }

    var playLabShotObjectives: Set<String> {
        ["door", "doorWire", "stairsOpen", "stairs", "exitTop", "deskB", "deskA", "deskR", "barricade", "zombieGary",
         "zombiePam", "garyCleared", "pamCleared"]
    }

    // T10 M3 v3: re-measured after the guide's end moved off the raised flipper (nl_kit GUIDE_END_ANGLE 84°, r + 2).
    // 120 Hz, FAST=8. Cradle: shotlab-alive-2026-11-25T21-46-18Z (402 trials).
    // Inlane: shotlab-alive-inlane-2026-11-25T21-50-52Z, 4 pt bins of the ball's distance from the pivot at the flip.
    // (M3 v2, the first angled-feed run: cradle door 0.362, stairs 0.622, desk 0.734/0.752/0.769; right stairs 0.620,
    // door 0.726; inlane stairs 40–43, deskB 52–55, deskA 56–59, door 52–55.)
    let leftShots: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Alive", flipper: "left", sixty: false)
    let rightShots: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Alive", flipper: "right", sixty: false)
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Alive", flipper: "left", sixty: false)
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Alive", flipper: "right", sixty: false)

    /// The door until the stairs open, then the stairs; then the desk targets still needed for the outlane save.
    func robotWanted(saveNeeds: [String]) -> [String] {
        var out: [String] = stairsOpen ? ["stairs"] : ["door"]
        for s in saveNeeds + ["deskB", "deskA", "deskR", "zombieGary", "zombiePam", "door", "stairs"] where !out.contains(s) {
            out.append(s)
        }
        return out
    }
    func robotLit(saveNeeds: [String]) -> Set<String> {
        var s: Set<String> = [stairsOpen ? "stairs" : "door"]
        for z in zombieCrew where z.isBlocking { s.insert(z.name == "GARY" ? "zombieGary" : "zombiePam") }
        s.formUnion(saveNeeds)
        return s
    }
    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        var g: [PlayGoal] = []
        let blockers = zombieCrew.filter(\.isBlocking).map { $0.name == "GARY" ? "zombieGary" : "zombiePam" }
        if !blockers.isEmpty { g.append(PlayGoal(name: "clearZombie", shots: blockers)) }
        g.append(stairsOpen ? PlayGoal(name: "goUpstairs", shots: ["stairs"]) : PlayGoal(name: "openStairs", shots: ["door"]))
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "outlaneSave", shots: saveNeeds)) }
        return g
    }
    #endif
}

// T10 B1: the Rules Lab hooks (NtaRules).
#if DEBUG
extension NtaLobbyRoom: NtaRulesRoom {
    var rulesCell: NlCellFloor? { cell }
    func rulesAct(_ name: String) -> Bool {
        if name == "open" { shotSpins = 0; spins = Self.spinsToOpen - 1; addSpins(1); return true }
        if name.hasPrefix("spins="), let n = Int(name.dropFirst(6)) { spinner?.stop(); shotSpins = 0; spins = n; refreshLook(); return true }
        if name == "zombieOut", let z = zombieCrew.first {         // T10 H1 (How to Play): GARY out blocking the door lane
            place(z, at: z.spots.count - 1, tween: false); return true
        }
        return false
    }
    func rulesValue(_ key: String) -> Int? { key == "spins" ? spins : nil }
    func rulesFlags() -> Set<String> { stairsOpen ? ["stairsOpen"] : [] }
}
#endif
