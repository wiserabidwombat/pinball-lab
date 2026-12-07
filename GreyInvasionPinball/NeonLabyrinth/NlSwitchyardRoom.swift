// Pinball Lab Table 08 (Neon Labyrinth): the SWITCHYARD room (T8 M2 v1's rules, moved out of the scene in M2 round A
// with no gameplay change). Geometry: NlSwitchyardLayout.swift (generated from tools/nl_room_switchyard.py).
//
// A ramp shot rides up onto the turntable; SWITCH ◄ / ► turn the turntable (W N E, stepping), RAILS steps the
// light-rail ring's bridge (W → N → E → W). Lined up, the turntable fires the ball down that light-rail and out through
// the exit portal; not lined up, the ball derails to the floor.
import SpriteKit
import CoreGraphics

@MainActor
final class NlSwitchyardRoom: NlRoom {
    typealias Y = NlSwitchyardLayout

    // MARK: Tuning (T8 M2 v1)
    /// A floor ball crossing into the ramp's mouth going up at least this fast is taken up the ramp (a scripted ride);
    /// slower, it stays on the floor and falls back off the U's gable (a weak shot).
    static let rampMinSpeed: CGFloat = 400
    /// Up the ramp at the shot's speed × 0.7, between these, rising to the turntable's height.
    static let rampRideScale: CGFloat = 0.7
    static let rampRideSpeeds: ClosedRange<CGFloat> = 450...900
    /// Held on the turntable this long before it fires the ball along its heading.
    static let turntableHold: CGFloat = 0.5
    /// The turntable and the bridge turn this fast (rad/s) on screen.
    static let turnRate: CGFloat = 7
    /// Along a light-rail to its exit portal.
    static let railRideSpeed: CGFloat = 700
    /// A derail (the turntable and the bridge don't line up): the ball leaves the turntable along its heading, past the
    /// ring, and drops to the floor here, with this velocity (tools/nl_derail_sim.py: no stuck balls; 87–97% reach a
    /// flipper first with the flippers down and no player).
    static let derailOut: CGFloat = Y.railRingRadii.1 + 10
    static let derailNorthOut: CGFloat = Y.railRingRadii.1 + 16
    static let derailSideVelocity = CGVector(dx: 250, dy: -60)     // W mirrored
    static let derailNorthVelocity = CGVector(dx: 60, dy: 150)     // ± dx, alternating

    /// The three ways the turntable and the bridge can point: 0 = W (◄), 1 = N (▲), 2 = E (►) — NlExit's raw values.
    static let headingAngle: [CGFloat] = [.pi, .pi / 2, 0]
    private static func glyph(_ k: Int) -> String { NlExit(rawValue: k)?.glyph ?? "?" }

    /// The room's rides, by tag.
    private enum Tag {
        static let turntable = 0          // up the ramp → held on the turntable
        static let fire = 1               // held → fired along the heading (rail or derail, decided as it fires)
        static let exitBase = 10          // + heading: down a light-rail → out the exit
        static let derailBase = 20        // + heading: off the turntable → the floor
    }

    private weak var cell: NlCellFloor?

    // Where the turntable and the bridge point (0 W, 1 N, 2 E), their drawn angles, and the nodes that show the route.
    private var turntable = 1
    private var bridge = 0
    private var turntableShown: CGFloat = .pi / 2
    private var bridgeShown: CGFloat = .pi
    private var turntablePointer: SKShapeNode?
    private var bridgeNode: SKShapeNode?
    private var railNodes: [[SKShapeNode]] = []
    private var routeLamps: [(lamp: SKShapeNode, label: SKLabelNode)] = []
    private var nextNorthDerailRight = true
    /// Lined up, and (T8 M4 v1) not at an exit the maze walls off: a ramp shot aimed at a wall derails.
    private var routeOpen: Bool {
        turntable == bridge && !(NlExit(rawValue: turntable).map { cell?.walled.contains($0) ?? false } ?? false)
    }

    // MARK: NlRoom

    let exits: Set<NlExit> = [.left, .top, .right]
    let solidBlocks: [[CGPoint]] = [Y.switchBlockLeft, Y.switchBlockRight, Y.railsBlock]
    let targetEvents = ["SWITCH ◄": "switchLeft", "SWITCH ►": "switchRight", "RAILS": "rails"]

    func build(in cell: NlCellFloor) {
        self.cell = cell
        for pts in [Y.switchBlockLeft, Y.switchBlockRight, Y.railsBlock, Y.rampU] { cell.addWall(points: pts) }
        for p in Y.rampMouthPosts { cell.addPost(at: p, radius: Y.rampMouthPostRadius) }
        cell.addPost(at: Y.hubCenter, radius: Y.hubBaseRadius, fill: SKColor(red: 0.08, green: 0.16, blue: 0.11, alpha: 1))
        cell.addTarget(name: "SWITCH ◄", face: Y.switchLeftFace, normal: Y.switchLeftNormal)
        cell.addTarget(name: "SWITCH ►", face: Y.switchRightFace, normal: Y.switchRightNormal)
        cell.addTarget(name: "RAILS", face: Y.railsFace, normal: Y.railsNormal)
        addDrawnParts(cell)
    }

    func newGame() {
        turntable = 1                              // the turntable points N, the bridge W (not lined up)
        bridge = 0
        nextNorthDerailRight = true
        refreshRoute(snap: true)
    }

    func update(_ dt: CGFloat) {
        turnRoute(dt)
    }

    func ballMoved(_ ball: NlBall) {
        checkRampEntry(ball)
    }

    func targetHit(_ name: String) -> String {
        switch name {
        case "SWITCH ◄": turntable = max(0, turntable - 1)
        case "SWITCH ►": turntable = min(2, turntable + 1)
        case "RAILS": bridge = (bridge + 1) % 3
        default: return name
        }
        refreshRoute()
        cell?.sfx(.diverter)
        if routeOpen { return "ROUTE OPEN \(Self.glyph(turntable))" }
        return name == "RAILS" ? "RAILS \(Self.glyph(bridge))" : "TURNTABLE \(Self.glyph(turntable))"
    }

    func rideEnded(_ ball: NlBall, tag: Int) {
        guard let cell else { return }
        let hub = Y.hubCenter
        let h = NlTableLayout.rampTopHeight
        switch tag {
        case Tag.turntable:
            cell.ride(ball, path: [hub, hub], speed: 0, height: h, release: .zero, end: .room(Tag.fire),
                      hold: Self.turntableHold)
            cell.showBanner("SWITCHYARD \(Self.glyph(turntable))")
            cell.sfx(.scoopIn)
        case Tag.fire:
            let k = turntable
            let a = Self.headingAngle[k]
            if routeOpen {
                let rail = [Y.railW, Y.railN, Y.railE][k]
                cell.ride(ball, path: [hub] + rail, speed: Self.railRideSpeed, height: h, release: .zero,
                          end: .room(Tag.exitBase + k))
                cell.sfx(.launch)
            } else {
                let out = k == 1 ? Self.derailNorthOut : Self.derailOut
                let to = CGPoint(x: hub.x + out * cos(a), y: hub.y + out * sin(a))
                cell.ride(ball, path: [hub, to], speed: Self.railRideSpeed, height: h, heightEnd: 0,
                          release: .zero, end: .room(Tag.derailBase + k))
            }
        case Tag.exitBase...(Tag.exitBase + 2):
            if let exit = NlExit(rawValue: tag - Tag.exitBase) { cell.leave(ball, by: exit) }
        case Tag.derailBase...(Tag.derailBase + 2):
            let k = tag - Tag.derailBase
            let v: CGVector
            switch k {
            case 0: v = CGVector(dx: -Self.derailSideVelocity.dx, dy: Self.derailSideVelocity.dy)
            case 2: v = Self.derailSideVelocity
            default:
                let n = Self.derailNorthVelocity
                v = CGVector(dx: nextNorthDerailRight ? n.dx : -n.dx, dy: n.dy)
                nextNorthDerailRight.toggle()
            }
            ball.setLayer(.floor)
            ball.rampHeight = 0
            ball.physicsBody?.velocity = v
            ball.previousPosition = ball.position
            cell.showBanner("DERAIL")
            cell.labEvent("derail")
            cell.sfx(.gate)
        default:
            break
        }
    }

    func ballLeft(by exit: NlExit) {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NlPoints.exit) }   // a tilted ball still leaves, but scores nothing
        cell.showBanner("EXIT \(exit.glyph) · \(NlPoints.exit)")
        cell.sfx(.jackpot)
        cell.haptic(1)
    }

    var tagText: String { "\(Self.glyph(turntable))\(routeOpen ? "=" : "≠")\(Self.glyph(bridge))" }

    var status: String? { nil }

    // MARK: The ramp

    /// A floor ball crossing into the ramp's mouth going up fast enough is taken up the ramp to the turntable.
    private func checkRampEntry(_ ball: NlBall) {
        guard let cell else { return }
        let p0 = ball.previousPosition, p = ball.position
        let c = NlCellLayout.centerX
        let entryY = Y.rampMouthY + 12
        guard ball.isOnFloor, p0.y < entryY, p.y >= entryY, abs(p.x - c) < Y.rampMouthPosts[1].x - c,
              let v = ball.physicsBody?.velocity, v.dy >= Self.rampMinSpeed else { return }
        let speed = min(max(hypot(v.dx, v.dy) * Self.rampRideScale, Self.rampRideSpeeds.lowerBound),
                        Self.rampRideSpeeds.upperBound)
        cell.ride(ball, path: [p, CGPoint(x: c, y: Y.rampUTopY), CGPoint(x: c, y: Y.rampTopY), Y.hubCenter],
                  speed: speed, height: 0, heightEnd: NlTableLayout.rampTopHeight, release: .zero,
                  end: .room(Tag.turntable))
        cell.score(NlPoints.ramp)
        cell.sfx(.ramp)
        cell.labEvent("ramp")
    }

    // MARK: Drawing and the route

    /// The ramp's raised part, the turntable with its pointer, the light-rail ring with its bridge, the three
    /// light-rails, and the route lamps (◄ ▲ ►) in the open lower table.
    private func addDrawnParts(_ cell: NlCellFloor) {
        typealias S = NlTableScene
        let c = NlCellLayout.centerX
        // The ramp's plastic above its solid low end.
        let ramp = CGMutablePath()
        let left = Y.rampLeftRail.filter { $0.y >= Y.rampUTopY }
        let right = Y.rampRightRail.filter { $0.y >= Y.rampUTopY }
        ramp.addLines(between: left + right.reversed())
        ramp.closeSubpath()
        let plastic = SKShapeNode(path: ramp)
        plastic.fillColor = S.wallColor.withAlphaComponent(0.16)
        plastic.strokeColor = S.wallColor.withAlphaComponent(0.5)
        plastic.lineWidth = 1.5
        plastic.zPosition = 15
        cell.addChild(plastic)
        if cell.neon {                             // T8 M3 v1: a cyan outline, a faint fill and chevrons up the ramp
            plastic.fillColor = NlNeon.cyan.withAlphaComponent(0.07)
            NlNeon.core(plastic, NlNeon.cyan, width: 1.6, alpha: 0.9)
            cell.halos.add(ramp, NlNeon.cyan, alpha: 0.5)
            let chev = CGMutablePath()             // one node for all the chevrons
            var y = Y.rampUTopY + 8
            while y < Y.rampTopY - 4 {
                let h = (c - Y.rampLeftRail.last!.x) - 7          // the 46 channel: 23 - 7
                chev.addLines(between: [CGPoint(x: c - h, y: y - 6), CGPoint(x: c, y: y + 2), CGPoint(x: c + h, y: y - 6)])
                y += 16
            }
            let n = SKShapeNode(path: chev)
            NlNeon.core(n, NlNeon.cyan, width: 1.0, alpha: 0.35)
            n.zPosition = 15.1
            cell.addChild(n)
        }
        // Turntable and the light-rail ring.
        for (r, w, a) in [(Y.hubTrackRadius, CGFloat(2.5), CGFloat(0.9)), (Y.railRingRadii.0, 1.2, 0.6), (Y.railRingRadii.1, 1.2, 0.6)] {
            let ring = SKShapeNode(circleOfRadius: r)
            ring.position = Y.hubCenter
            ring.strokeColor = S.wireColor.withAlphaComponent(a)
            ring.fillColor = r == Y.hubTrackRadius ? SKColor(white: 0.08, alpha: 1) : .clear
            ring.lineWidth = w
            ring.zPosition = 16
            cell.addChild(ring)
            if cell.neon {
                NlNeon.core(ring, NlNeon.cyan, width: r == Y.hubTrackRadius ? 2.0 : 1.0, alpha: a)
                if r == Y.hubTrackRadius {
                    ring.fillColor = SKColor(red: 0.0, green: 0.04, blue: 0.06, alpha: 1)
                    ring.blendMode = .alpha                // the turntable's dark disc covers the grid
                    cell.halos.addCircle(Y.hubCenter, r, NlNeon.cyan, width: 8, alpha: 0.7)
                }
            }
        }
        // The turntable's pointer and the ring's bridge (drawn pointing east; turned by zRotation).
        let pointer = CGMutablePath()
        pointer.addLines(between: [CGPoint(x: -14, y: 9), CGPoint(x: Y.hubTrackRadius - 4, y: 0), CGPoint(x: -14, y: -9)])
        pointer.closeSubpath()
        let pointerNode = SKShapeNode(path: pointer)
        pointerNode.position = Y.hubCenter
        pointerNode.lineWidth = 2
        pointerNode.zPosition = 16.5
        cell.addChild(pointerNode)
        turntablePointer = pointerNode
        if cell.neon {
            NlNeon.core(pointerNode, NlNeon.orange, width: 2.2)
            NlNeon.addHalo(to: pointerNode, NlNeon.orange, width: 10, alpha: 0.32)
        }
        let bridgeShape = SKShapeNode(rect: CGRect(x: Y.railRingRadii.0 - 2, y: -Y.railHalfWidth,
                                                   width: Y.railRingRadii.1 - Y.railRingRadii.0 + 6, height: 2 * Y.railHalfWidth),
                                      cornerRadius: 3)
        bridgeShape.position = Y.hubCenter
        bridgeShape.lineWidth = 2
        bridgeShape.zPosition = 16.4
        cell.addChild(bridgeShape)
        bridgeNode = bridgeShape
        if cell.neon {
            NlNeon.core(bridgeShape, NlNeon.orange, width: 2.0)
            NlNeon.addHalo(to: bridgeShape, NlNeon.orange, width: 10, alpha: 0.3)
        }
        // The light-rails: two silver rails each.
        railNodes = [Y.railW, Y.railN, Y.railE].map { cell.addRails($0, halfWidth: Y.railHalfWidth, z: 16, bakeHalo: false) }
        if cell.neon { railNodes.flatMap { $0 }.forEach { NlNeon.addHalo(to: $0, NlNeon.cyan, width: 8, alpha: 0.25) } }
        // Route lamps (◄ ▲ ►) in the open lower table.
        for (dx, glyph) in [(CGFloat(-46), "◄"), (0, "▲"), (46, "►")] {
            let lamp = SKShapeNode(circleOfRadius: 15)
            lamp.position = CGPoint(x: c + dx, y: 505)
            lamp.strokeColor = S.entryColor.withAlphaComponent(0.5)
            lamp.fillColor = SKColor(white: 0.05, alpha: 1)
            lamp.lineWidth = 1.5
            lamp.zPosition = -18
            cell.addChild(lamp)
            if cell.neon {
                lamp.blendMode = .add
                NlNeon.addHalo(to: lamp, NlNeon.cyan, width: 10, alpha: 0.3)
            }
            let label = SKLabelNode(text: glyph)
            label.fontName = "Menlo-Bold"
            label.fontSize = 14
            label.fontColor = S.entryColor.withAlphaComponent(0.6)
            label.verticalAlignmentMode = .center
            label.position = lamp.position
            label.zPosition = -17.9
            cell.addChild(label)
            routeLamps.append((lamp: lamp, label: label))
        }
        refreshRoute(snap: true)
    }

    /// Colours the route: the turntable's pointer and its route lamp cyan when the bridge lines up (the route is
    /// open), orange when it doesn't (a ramp shot would derail); the bridge and its lamp's ring magenta; the open
    /// route's light-rail bright, and its exit portal lit. `snap` puts the drawn angles straight on their headings.
    private func refreshRoute(snap: Bool = false) {
        typealias S = NlTableScene
        if snap {
            turntableShown = Self.headingAngle[turntable]
            bridgeShown = Self.headingAngle[bridge]
        }
        if cell?.neon == true {
            refreshRouteNeon()
            for exit in NlExit.allCases { cell?.setExitLit(exit, routeOpen && exit.rawValue == turntable) }
            return
        }
        let orange = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1)
        let aim = routeOpen ? S.entryColor : orange
        turntablePointer?.strokeColor = aim
        turntablePointer?.fillColor = aim.withAlphaComponent(0.35)
        turntablePointer?.zRotation = turntableShown
        bridgeNode?.strokeColor = routeOpen ? S.entryColor : S.exitColor
        bridgeNode?.fillColor = (routeOpen ? S.entryColor : S.exitColor).withAlphaComponent(0.25)
        bridgeNode?.zRotation = bridgeShown
        for (i, nodes) in railNodes.enumerated() {
            let open = routeOpen && i == turntable
            for n in nodes {
                n.strokeColor = open ? S.entryColor : S.wireColor
                n.lineWidth = open ? 2.6 : 1.6
            }
        }
        for (i, l) in routeLamps.enumerated() {
            let aimed = i == turntable
            l.lamp.fillColor = aimed ? aim.withAlphaComponent(routeOpen ? 0.85 : 0.45) : SKColor(white: 0.05, alpha: 1)
            l.lamp.strokeColor = i == bridge ? S.exitColor : S.entryColor.withAlphaComponent(0.5)
            l.lamp.lineWidth = i == bridge ? 3 : 1.5
            l.label.fontColor = aimed ? .white : S.entryColor.withAlphaComponent(0.6)
        }
        for exit in NlExit.allCases { cell?.setExitLit(exit, routeOpen && exit.rawValue == turntable) }
    }

    /// T8 M3 v1, the neon route: lined up = magenta (the pointer, the bridge, that light-rail, its lamp; the exit blooms),
    /// not lined up = orange (a ramp shot would derail). The bridge's lamp gets a white ring.
    private func refreshRouteNeon() {
        let state = routeOpen ? NlNeon.magenta : NlNeon.orange
        if let p = turntablePointer {
            p.fillColor = state.withAlphaComponent(0.35)
            NlNeon.setColor(p, state)
            p.zRotation = turntableShown
        }
        if let b = bridgeNode {
            b.fillColor = state.withAlphaComponent(0.22)
            NlNeon.setColor(b, state)
            b.zRotation = bridgeShown
        }
        for (i, nodes) in railNodes.enumerated() {
            let open = routeOpen && i == turntable
            for n in nodes {
                NlNeon.setColor(n, open ? NlNeon.magenta : NlNeon.cyan, alpha: open ? 1 : 0.4)
                n.lineWidth = open ? 1.8 : 1.1
            }
        }
        for (i, l) in routeLamps.enumerated() {
            let aimed = i == turntable
            l.lamp.fillColor = aimed ? state.withAlphaComponent(0.55) : .clear
            NlNeon.setColor(l.lamp, i == bridge ? NlNeon.white : (aimed ? state : NlNeon.cyan),
                            alpha: aimed || i == bridge ? 1 : 0.35)
            l.lamp.lineWidth = i == bridge ? 2.4 : 1.6
            l.label.fontColor = aimed ? NlNeon.white : NlNeon.cyan.withAlphaComponent(0.5)
        }
    }

    /// Eases the drawn turntable and bridge toward their headings (every game frame, so a pause holds them).
    private func turnRoute(_ dt: CGFloat) {
        let step = Self.turnRate * dt
        func ease(_ shown: inout CGFloat, _ target: CGFloat) -> Bool {
            let d = target - shown
            guard abs(d) > 0.0001 else { return false }
            shown = abs(d) <= step ? target : shown + (d > 0 ? step : -step)
            return true
        }
        let a = ease(&turntableShown, Self.headingAngle[turntable])
        let b = ease(&bridgeShown, Self.headingAngle[bridge])
        if a || b {
            turntablePointer?.zRotation = turntableShown
            bridgeNode?.zRotation = bridgeShown
        }
    }

    // MARK: Labs

    #if DEBUG
    var shotLabMajorEvents: Set<String> { ["ramp", "switchLeft", "switchRight", "rails"] }

    /// Where shots cross the shot line (the ramp mouth and the SWITCH targets, y ~560–610) and the RAILS target's height.
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "shotLine", y: 580), ShotLab.Probe(name: "rails", y: 752)]
    }

    func shotLabReset() {
        newGame()
    }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "ramp", text: "Shoot into the ramp's mouth"),
         PlayObjective(name: "switchLeft", text: "Hit SWITCH ◄"),
         PlayObjective(name: "switchRight", text: "Hit SWITCH ►"),
         PlayObjective(name: "rails", text: "Hit RAILS"),
         PlayObjective(name: "exitLeft", text: "Out the left exit (turntable and bridge ◄, then the ramp)"),
         PlayObjective(name: "exitTop", text: "Out the top exit (▲)"),
         PlayObjective(name: "exitRight", text: "Out the right exit (►)"),
         PlayObjective(name: "derail", text: "A ramp shot derails")]
    }

    var playLabShotObjectives: Set<String> {
        ["ramp", "switchLeft", "switchRight", "rails", "exitLeft", "exitTop", "exitRight", "derail"]
    }

    // T8 M4 v5: re-measured on the angled feeds (T11's kit port; Aaron 2026-11-25: they stay). Shot delays: the middle
    // of each 120 Hz cradle window, shotlab-neon-2026-11-25T21-20-37Z (FAST=8, the V cradle). Inlane bands:
    // shotlab-neon-inlane-2026-11-25T21-25-03Z, 4 pt bins of the ball's distance from the pivot at the flip, the bins
    // where that shot wins (the feed reaches the flipper ~0.9-1.3 s after the release now).
    // T8 M6 v4: re-measured on B1 after 844dba1 moved the lane guides (shotlab-neon-2026-11-29T22-39-18Z and
    // -inlane-…T22-43-43Z). The old cross shots (0.728 / 0.789 / 0.730) had fallen just outside their windows:
    // left switchLeft 0.303–0.431, ramp 0.563–0.664, switchRight 0.685–0.719, rails 0.743–0.781; right switchRight
    // 0.304–0.414, ramp 0.559–0.664, switchLeft 0.685–0.722.
    // T8 M6 v7: re-measured with the Shot Lab's ball dropped where play balls rest (shotlab-neon-2026-12-01T01-02-45Z):
    // ~40 ms earlier than above. Left switchLeft 0.259–0.390, ramp 0.522–0.621, switchRight 0.645–0.680, rails
    // 0.701–0.741; right switchRight 0.259–0.390, ramp 0.517–0.625, switchLeft 0.645–0.678.
    // The cross SWITCH shots aim at the early part of their 0.645–0.68 window: in play (playlab-neon-2026-12-01T01-18-35Z)
    // flips that started 54–56 pt along hit 8 of 10 and 57+ missed nearly all, and the play ball runs 1–2 pt ahead.
    let leftShots: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Neon", flipper: "left", sixty: false)
    let rightShots: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Neon", flipper: "right", sixty: false)
    let leftShots60: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Neon", flipper: "left", sixty: true)
    let rightShots60: [(name: String, delay: Double)] = PlayLabWindows.shots(table: "Neon", flipper: "right", sixty: true)
    // Inlane: the same-side SWITCH window is only 35–36 pt, narrower than the robot's timing noise (±9 pt at
    // 450 pt/s), so it isn't live-flipped (Play Lab 2026-11-29: 2 of 34 made); that feed is caught and shot from the
    // cradle instead.
    let leftInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Neon", flipper: "left", sixty: false)
    let rightInlane: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Neon", flipper: "right", sixty: false)
    let leftInlane60: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Neon", flipper: "left", sixty: true)
    let rightInlane60: [(name: String, lo: CGFloat, hi: CGFloat)] = PlayLabWindows.inlane(table: "Neon", flipper: "right", sixty: true)

    /// The route first: the ramp when it's open, else the target that lines it up soonest; then the targets the cell
    /// still needs for the outlane save; then the ramp and the rest.
    func robotWanted(saveNeeds: [String]) -> [String] {
        var route: [String] = ["ramp"]
        // T8 M4 v1: aim for the open heading (not walled by the maze) that takes the fewest target hits to line up.
        // With every heading walled, the ramp (a derail) is all there is.
        let headings = (0...2).filter { h in !(NlExit(rawValue: h).map { cell?.walled.contains($0) ?? false } ?? false) }
        // T8 M5 v3: in a maze, aim at the cell's way on to the Core when it has one (else the cheapest open heading).
        let goal = cell?.robotGoal.map(\.rawValue).flatMap { headings.contains($0) ? $0 : nil }
        if let aim = goal ?? (routeOpen ? nil : headings.min(by: { cost($0) < cost($1) })),
           !(routeOpen && turntable == aim) {
            // T8 M5 v2 (Play Lab 11-27: 109 of 123 ramp shots derailed): while the route isn't lined up on the aim,
            // the robot wants only targets, best first by how close each leaves the route to the aim. No ramp (it
            // derails) and no save targets (any hit moves the turntable or the bridge). A flipper without the best
            // target plays the next one, so the misses don't undo the alignment as often.
            func hits(_ t: String) -> Int {
                let tt = t == "switchLeft" ? max(0, turntable - 1) : t == "switchRight" ? min(2, turntable + 1) : turntable
                let br = t == "rails" ? (bridge + 1) % 3 : bridge
                return abs(tt - aim) + (aim - br + 3) % 3
            }
            // T8 M6 v8: only the targets that bring the route closer, then the ramp. The ramp only derails (no change)
            // and brings the ball back, so a flipper without a helpful target (the right one has no RAILS) plays it
            // instead of a target that undoes the alignment. Play Lab 11-30: in B1 the left flipper aimed SWITCH ► and
            // the right SWITCH ◄ 43 times to 2 same-side, and B2 was never left.
            let helpful = ["switchLeft", "switchRight", "rails"].filter { hits($0) < cost(aim) }
            return helpful.sorted { hits($0) < hits($1) } + ["ramp"]
        }
        var out: [String] = []
        for s in route + saveNeeds + ["ramp", "switchLeft", "switchRight", "rails"] where !out.contains(s) {
            out.append(s)
        }
        return out
    }

    func robotLit(saveNeeds: [String]) -> Set<String> {
        let headings = (0...2).filter { h in !(NlExit(rawValue: h).map { cell?.walled.contains($0) ?? false } ?? false) }
        let goal = cell?.robotGoal.map(\.rawValue).flatMap { headings.contains($0) ? $0 : nil }
        if let aim = goal ?? (routeOpen ? nil : headings.min(by: { cost($0) < cost($1) })),
           !(routeOpen && turntable == aim) {
            func hits(_ t: String) -> Int {
                let tt = t == "switchLeft" ? max(0, turntable - 1) : t == "switchRight" ? min(2, turntable + 1) : turntable
                let br = t == "rails" ? (bridge + 1) % 3 : bridge
                return abs(tt - aim) + (aim - br + 3) % 3
            }
            return Set(["switchLeft", "switchRight", "rails"].filter { hits($0) < cost(aim) })
        }
        return Set(["ramp"] + saveNeeds)
    }

    func robotGoals(saveNeeds: [String]) -> [PlayGoal] {
        let headings = (0...2).filter { h in !(NlExit(rawValue: h).map { cell?.walled.contains($0) ?? false } ?? false) }
        let goal = cell?.robotGoal.map(\.rawValue).flatMap { headings.contains($0) ? $0 : nil }
        if let aim = goal ?? (routeOpen ? nil : headings.min(by: { cost($0) < cost($1) })),
           !(routeOpen && turntable == aim) {
            func hits(_ t: String) -> Int {
                let tt = t == "switchLeft" ? max(0, turntable - 1) : t == "switchRight" ? min(2, turntable + 1) : turntable
                let br = t == "rails" ? (bridge + 1) % 3 : bridge
                return abs(tt - aim) + (aim - br + 3) % 3
            }
            let helpful = ["switchLeft", "switchRight", "rails"].filter { hits($0) < cost(aim) }.sorted { hits($0) < hits($1) }
            return [PlayGoal(name: "alignRoute", shots: helpful.isEmpty ? ["ramp"] : helpful)]
        }
        var g = [PlayGoal(name: "exit", shots: ["ramp"])]
        if !saveNeeds.isEmpty { g.append(PlayGoal(name: "save", shots: saveNeeds)) }
        return g
    }

    /// Target hits to line the route up on heading `h`: SWITCH hits to turn the turntable, RAILS hits to step the bridge.
    private func cost(_ h: Int) -> Int { abs(turntable - h) + (h - bridge + 3) % 3 }
    #endif
}
