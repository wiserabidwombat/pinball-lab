// Pinball Lab Table 11 (The Naturalist): its Shot Lab host (debug builds), which the Sling Lab and the Stuck Lab use too:
// `-shotlab naturalist`. The scene holds only the hooks (`labStep`, `labSpeed`), and its shots come through `onShot`.
//
// A trial starts from a bare table: no ball, no creature, no net on the left outlane, and an empty journal of the lab's own,
// so no companion catches a ball or softens the slings, and the player's journal is never touched.
#if DEBUG
import SpriteKit

@MainActor
final class NatLab {
    private static var current: NatLab?
    static var isLaunched: Bool { ShotLab.launchTable == "naturalist" }

    /// The journal the table opens with: the player's, or an empty one that isn't saved while the lab runs.
    static var journal: FieldJournal {
        isLaunched ? FieldJournal(saves: false) : .shared
    }

    private let shotLab: ShotLab

    private init(_ scene: NatTableScene) { shotLab = ShotLab(host: scene) }

    static func startIfLaunched(_ scene: NatTableScene, open: @escaping () -> Void) {
        guard isLaunched, current == nil else { return }
        Task { @MainActor in
            while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(500))
            open()
            scene.labStart()
            scene.shotLabResetTable()
            let lab = NatLab(scene)
            current = lab
            scene.onShot = { lab.shotLab.event($0, at: scene.gameTime) }
            scene.labSpeed = { lab.shotLab.physicsSpeed }
            scene.labStep = { now in
                scene.physicsWorld.speed = CGFloat(lab.shotLab.physicsSpeed)
                if lab.shotLab.update(now: now) { return }
                _ = lab.shotLab.save(now: now)
                scene.labStep = nil
                scene.labSpeed = nil
                scene.onShot = nil
                ShotLab.quitIfLaunchedForLab()
            }
        }
    }
}

extension NatTableScene: ShotLabHost {
    var shotLabTableName: String { "Naturalist" }

    /// The floor's five shots, as NatShot names them. Bumpers, creatures and the pond's targets are noted too.
    var shotLabMajorEvents: Set<String> { ["sky", "cave", "station", "pond", "grove"] }

    /// Neon's lower table and gravity: the same sweeps as Claude Cut's.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...1.00 }
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.30...1.30 }

    /// The floor's flippers (the pond's follow the same buttons). The cradle is where a ball set down on the raised flipper
    /// comes to rest, measured by the lab's own check (2026-12-29).
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let l = F.pivotLeft, r = F.pivotRight, m = NatTableLayout.mirrorSum
        let left = CGPoint(x: l.x - 0.6, y: l.y + 28.9), top = F.laneGuidePostLeft.y + 10
        return [
            ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: F.inlaneReleaseLeft.x, inlaneTopY: top)),
            ShotLab.FlipperSpec(name: "right", pivot: r, cradle: CGPoint(x: m - left.x, y: left.y),
                                starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: F.inlaneReleaseRight.x, inlaneTopY: top)),
        ]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        if index == 0 { robotLeft = pressed } else { robotRight = pressed }
        updateFlippers()
    }

    func shotLabPlaceBall(at point: CGPoint) { labBall(at: point) }
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) { labBall(at: point, velocity: velocity) }

    func shotLabResetTable() {
        labClear()
        game.labBare()
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        balls.first.map { ($0.position, $0.physicsBody?.velocity ?? .zero) }
    }

    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "midLine", y: 600), ShotLab.Probe(name: "shotLine", y: 765)] }

    // 640 x 1360, ball r 15
    var shotLabWorld: CGRect { CGRect(origin: .zero, size: NatTableLayout.worldSize) }
    var shotLabBallRadius: CGFloat? { NatTableLayout.ballRadius }
    var shotLabPlungerRest: CGPoint? { CGPoint(x: NatTableLayout.laneCenterX, y: NatTableLayout.plungerRestTop + NatTableLayout.ballRadius) }
    /// The outer wall starts at the drain's left lip, the right wall ends at its right one.
    var shotLabDrains: [ShotLab.Line] { [ShotLab.Line(a: F.outerWall.first!, b: F.rightWall.last!)] }

    /// On the open floor: not in the shooter lane, the slings, the solid blocks, or behind the knees.
    func shotLabValidScatterDrop(_ p: CGPoint) -> Bool {
        guard p.x > 36, p.x < F.laneWallX - 16, p.y > 140 else { return false }
        func inside(_ poly: [CGPoint]) -> Bool {
            var hit = false, j = poly.count - 1
            for i in poly.indices {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hit.toggle() }
                j = i
            }
            return hit
        }
        let rightKnee = F.rightWall.filter { $0.y >= 515 && $0.y <= 760 }
        return inside(F.outerWall)
            && ![F.slingLeft, F.slingRight, F.leftKnee, rightKnee, F.leftDivider, F.station, F.rightDivider].contains(where: inside)
    }
}
#endif
