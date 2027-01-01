// Pinball Lab Table 16 (Window Seat): its Shot Lab host (debug builds), which the Sling Lab and the Stuck Lab use too:
// `-shotlab windowseat`. The scene holds only the hooks (`labStep`, `labSpeed`, `labKicks`), and its shots come through `onShot`.
//
// A trial starts from a bare table: no ball, the outlane kickbacks off, the telephone and the spinner still. The rules never
// hear of it (`labMode`), so there are no saves, no extra balls and no score.
#if DEBUG
import SpriteKit

@MainActor
final class WsLab {
    private static var current: WsLab?
    static var isLaunched: Bool { ShotLab.launchTable == "windowseat" }

    private let shotLab: ShotLab

    private init(_ scene: WsScene) { shotLab = ShotLab(host: scene) }

    static func startIfLaunched(_ scene: WsScene, open: @escaping () -> Void) {
        guard isLaunched, current == nil else { return }
        Task { @MainActor in
            while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(500))
            open()
            scene.newGame()
            scene.labStart()
            scene.labBare()
            let lab = WsLab(scene)
            current = lab
            scene.onShot = { lab.shotLab.event("\($0)", at: scene.gameTime) }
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

extension WsScene: ShotLabHost {
    private typealias L = WsLayout

    /// One word, so the lab's result files carry the same name as `-shotlab windowseat`.
    var shotLabTableName: String { "WindowSeat" }

    /// The seven shots, as WsShot names them.
    var shotLabMajorEvents: Set<String> { Set(WsShot.allCases.map { "\($0)" }) }

    /// The table's own sweep found every shot between 480 and 1,180 ms.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...1.20 }
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.30...1.30 }

    /// The cradle is where a ball set down on the raised flipper comes to rest.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let l = L.pivotLeft, r = L.pivotRight, m = WsTableLayout.mirrorSum
        let left = CGPoint(x: l.x - 0.6, y: l.y + 28.9), top = L.laneGuidePostLeft.y + 10
        let lane = (L.laneGuidePostLeft.x + L.slingLeft[0].x) / 2             // the middle of the left inlane
        return [
            ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: lane, inlaneTopY: top)),
            ShotLab.FlipperSpec(name: "right", pivot: r, cradle: CGPoint(x: m - left.x, y: left.y),
                                starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: m - lane, inlaneTopY: top)),
        ]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        if index == 0 { robotLeft = pressed } else { robotRight = pressed }
        updateFlippers()
    }

    func shotLabPlaceBall(at point: CGPoint) { labAdd(at: point) }
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) { labAdd(at: point, v: velocity) }
    func shotLabResetTable() { labBare() }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        balls.first.map { ($0.position, $0.physicsBody?.velocity ?? .zero) }
    }

    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "midLine", y: 600), ShotLab.Probe(name: "shotLine", y: 765)] }

    // 600 x 1300, ball r 15
    var shotLabWorld: CGRect { CGRect(origin: .zero, size: WsTableLayout.worldSize) }
    var shotLabBallRadius: CGFloat? { WsTableLayout.ballRadius }
    var shotLabPlungerRest: CGPoint? { CGPoint(x: WsTableLayout.laneCenterX, y: WsTableLayout.plungerRestTop + WsTableLayout.ballRadius) }
    /// The outer wall starts at the drain's left lip, the right wall ends at its right one.
    var shotLabDrains: [ShotLab.Line] { [ShotLab.Line(a: L.outerWall.first!, b: L.rightWall.last!)] }

    /// On the open floor: not in the shooter lane, the slings or the telephone.
    func shotLabValidScatterDrop(_ p: CGPoint) -> Bool {
        guard p.x > 36, p.x < L.laneWallX - 16, p.y > 140 else { return false }
        func inside(_ poly: [CGPoint]) -> Bool {
            var hit = false, j = poly.count - 1
            for i in poly.indices {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hit.toggle() }
                j = i
            }
            return hit
        }
        return inside(L.outerWall) && ![L.slingLeft, L.slingRight, L.phone].contains(where: inside)
    }
}
#endif
