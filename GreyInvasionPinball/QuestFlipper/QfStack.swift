import SpriteKit

/// T9 M2 v7: SPRITE STACKING. A voxel model (tools/qf_stack.py) drawn as a stack of top-down slices, bottom first.
/// Each frame every slice is raised by its height times the table's lean, and tilted by the camera's parallax (the top
/// leans away from the middle of the screen), so a static prop reads as a solid object seen from above.
@MainActor
final class QfStack {
    /// Height drawn per pt of height (the lean towards the top of the screen).
    static let lean: CGFloat = 0.75
    /// Extra lean per pt of height at the edge of the view (half its height away from the camera).
    static let parallax: CGFloat = 0.35

    let node = SKNode()
    private(set) var slices: [SKSpriteNode] = []
    private let voxel: CGFloat
    private var shadow: SKShapeNode!
    /// T9 M3 v7: how much of the stack stands above the ground (0 = sunk out of sight, 1 = whole). Props rise out of
    /// the ground and sink back instead of fading (an alpha fade showed every slice through the others): the stack
    /// is lowered by (1 − grown) of its height and the slices below the ground are hidden. (Tried first: the
    /// sprite-stacking skill's bottom-up "slice bloom" — mid-way its compressed upper slices drew as stripes.)
    private(set) var grown: CGFloat = 1

    /// `sheet`: one row of `count` slices, each `voxelsX` x `voxelsY` voxels; `voxel` pt per voxel.
    init(sheet name: String, count: Int, voxelsX: Int, voxelsY: Int, voxel: CGFloat = 2, at centre: CGPoint) {
        self.voxel = voxel
        let tex = SKTexture(imageNamed: name)
        tex.filteringMode = .nearest
        let size = CGSize(width: CGFloat(voxelsX) * voxel, height: CGFloat(voxelsY) * voxel)
        for k in 0..<count {
            let t = SKTexture(rect: CGRect(x: CGFloat(k) / CGFloat(count), y: 0, width: 1 / CGFloat(count), height: 1),
                              in: tex)
            t.filteringMode = .nearest
            let s = SKSpriteNode(texture: t, size: size)
            s.zPosition = CGFloat(k) * 0.001
            node.addChild(s)
            slices.append(s)
        }
        // a soft shadow on the floor, down and to the right of the base (moonlight from the top left)
        shadow = SKShapeNode(ellipseOf: CGSize(width: size.width * 1.15, height: size.height * 0.9))
        shadow.fillColor = SKColor(white: 0, alpha: 0.45)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 3, y: -4)
        shadow.zPosition = -0.01
        node.addChild(shadow)
        node.position = centre
        update(camera: centre, viewHalfHeight: 1)
    }

    /// Grows the stack up out of the ground (`to` 1) or sinks it back (`to` 0) over `duration` seconds; the slices move
    /// on the next update(). Instant when `duration` is 0.
    func grow(to target: CGFloat, duration: TimeInterval) {
        node.removeAction(forKey: "grow")
        guard duration > 0 else { grown = target; return }
        let from = grown
        let a = SKAction.customAction(withDuration: duration) { [weak self] _, t in
            let f = CGFloat(t) / CGFloat(duration)
            let e = f * f * (3 - 2 * f)                                  // smoothstep: a gentle start and settle
            self?.grown = from + (target - from) * e
        }
        a.timingMode = .linear
        node.run(a, withKey: "grow")
    }

    /// Call once a frame after the camera moves. `camera` is the view's centre in world pt.
    func update(camera: CGPoint, viewHalfHeight: CGFloat) {
        var world = node.position
        if let parent = node.parent, let scene = node.scene { world = parent.convert(node.position, to: scene) }
        let rx = (world.x - camera.x) / max(viewHalfHeight, 1)
        let ry = (world.y - camera.y) / max(viewHalfHeight, 1)
        let sunk = (1 - grown) * CGFloat(slices.count)          // slices below the ground
        for (k, s) in slices.enumerated() {
            s.isHidden = CGFloat(k) < sunk
            let z = max(CGFloat(k) - sunk, 0) * voxel
            s.position = CGPoint(x: Self.parallax * z * rx, y: Self.lean * z + Self.parallax * z * ry)
        }
        shadow.alpha = min(grown * 2, 1)
        shadow.setScale(0.6 + 0.4 * grown)
    }
}
