// Pinball Lab Table 01 (Orbit Pinball): its Shot Lab host (debug builds), which the Sling Lab and the Stuck Lab use too:
// `-shotlab orbit`. The scene holds only the hooks (`labStep`, `labSpeed`, `onLabShot`) and the few things its private parts need.
//
// A trial starts from a bare table: no ball, targets up, lanes dark, the launch lane's gate shut as it is once a ball is in
// play. While the lab runs there is no drain, no save and no new ball, so no game ends and no high score is written.
#if DEBUG
import SpriteKit

@MainActor
final class OrbitLab {
    private static var current: OrbitLab?
    static var isLaunched: Bool { ShotLab.launchTable == "orbit" }

    private let shotLab: ShotLab

    private init(_ scene: OrbitTableScene) { shotLab = ShotLab(host: scene) }

    static func startIfLaunched(_ scene: OrbitTableScene, open: @escaping () -> Void) {
        guard isLaunched, current == nil else { return }
        Task { @MainActor in
            while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(500))
            open()
            scene.labBare()
            let lab = OrbitLab(scene)
            current = lab
            scene.onLabShot = { lab.shotLab.event($0, at: $1) }
            scene.labSpeed = { lab.shotLab.physicsSpeed }
            scene.labStep = { now in
                scene.physicsWorld.speed = CGFloat(lab.shotLab.physicsSpeed)
                if lab.shotLab.update(now: now) { return }
                _ = lab.shotLab.save(now: now)
                scene.labStep = nil
                scene.labSpeed = nil
                scene.onLabShot = nil
                ShotLab.quitIfLaunchedForLab()
            }
        }
    }
}

extension OrbitTableScene: ShotLabHost {
    private typealias L = OrbitTableLayout

    var shotLabTableName: String { "Orbit" }

    /// Bumpers and slings are noted too, but don't end a flip.
    var shotLabMajorEvents: Set<String> { ["wormhole", "target1", "target2", "target3", "target4", "lane1", "lane2", "lane3"] }

    /// Orbit's gravity is lighter than the later tables', so a held ball rolls down the flipper more slowly.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...1.20 }
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.30...1.30 }

    /// The cradle is where a held ball touches both the guide's end and the raised flipper. The two sides differ: the right
    /// guide is steeper than the left one. Measured by the lab's own check (2026-12-29).
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let l = L.leftFlipperPivot, r = L.rightFlipperPivot, top = L.leftSling.top.y + L.ballRadius
        return [
            ShotLab.FlipperSpec(name: "left", pivot: l, cradle: CGPoint(x: l.x + 2.8, y: l.y + 23.4),
                                starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: (L.leftWallX + L.leftSling.corner.x) / 2, inlaneTopY: top)),
            ShotLab.FlipperSpec(name: "right", pivot: r, cradle: CGPoint(x: r.x - 5.1, y: r.y + 24.6),
                                starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: (L.laneWallX + L.rightSling.corner.x) / 2, inlaneTopY: top)),
        ]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) { labPress(index, pressed) }
    func shotLabPlaceBall(at point: CGPoint) { labPut(at: point) }
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) { labPut(at: point, velocity: velocity) }
    func shotLabResetTable() { labBare() }
    var shotLabBall: (position: CGPoint, velocity: CGVector)? { labBall }

    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "midLine", y: 390), ShotLab.Probe(name: "shotLine", y: 560)] }

    // 390 x 844, ball r 10
    var shotLabWorld: CGRect { CGRect(origin: .zero, size: L.sceneSize) }
    var shotLabBallRadius: CGFloat? { L.ballRadius }
    var shotLabPlungerRest: CGPoint? { CGPoint(x: L.laneCenterX, y: L.plungerRestTop + L.ballRadius) }

    /// Both guides end at the flippers' pivots, above the flippers' tips, so the outline closes under them: down from each
    /// guide's end, then across.
    var shotLabDrains: [ShotLab.Line] {
        let a = L.leftGuideEnd, b = L.rightGuideEnd, y = L.leftFlipperPivot.y - 80
        return [ShotLab.Line(a: a, b: CGPoint(x: a.x, y: y)), ShotLab.Line(a: CGPoint(x: a.x, y: y), b: CGPoint(x: b.x, y: y)),
                ShotLab.Line(a: CGPoint(x: b.x, y: y), b: b)]
    }

    /// On the open floor: inside the walls with the gate shut, not in the slings, a bumper or the target bank.
    func shotLabValidScatterDrop(_ p: CGPoint) -> Bool {
        let r = L.ballRadius
        func inside(_ poly: [CGPoint]) -> Bool {
            var hit = false, j = poly.count - 1
            for i in poly.indices {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hit.toggle() }
                j = i
            }
            return hit
        }
        let floor = L.outerWall.prefix { $0.y > L.laneFloorY } + [L.gateHigh, L.gateLow] + L.rightGuide
        guard inside(Array(floor)), p.y > 215 else { return false }
        let bank = CGRect(x: L.dropTargetX - 6 - r, y: L.dropTargetYs.last! - 13 - r, width: 60, height: 180)
        return !bank.contains(p)
            && !L.bumperCenters.contains { hypot($0.x - p.x, $0.y - p.y) < L.bumperRadius + r }
            && ![L.leftSling, L.rightSling].contains { inside([$0.top, $0.corner, $0.tip]) }
    }
}
#endif
