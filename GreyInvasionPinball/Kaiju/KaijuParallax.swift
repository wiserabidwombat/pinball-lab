// Pinball Lab Table 12 (Kaiju Protocol), Phase 1: Height-based parallax + ramp mesh warping.
// Positive heights (bumpers, slingshot plastics, towers, Kaiju head, balls) shift outward from the camera centre;
// negative heights (under-glass recessed subway tunnel in Phase 2) shift inward for true recessed depth.
// Purely visual — all SpriteKit physics bodies remain anchored at their exact floor coordinates.
import SpriteKit
import CoreGraphics

@MainActor
final class KaijuParallax {
    private struct Item {
        let node: SKNode
        let anchor: CGPoint
        let height: CGFloat
        let maxShift: CGFloat
    }

    private struct Warp {
        let sprite: SKSpriteNode
        let size: CGSize
        let columns: Int
        let rows: Int
        let source: [SIMD2<Float>]
        let points: [CGPoint]
        let heights: [CGFloat]
    }

    private var items: [Item] = []
    private var warps: [Warp] = []
    private var warpedFor: (camera: CGPoint, strength: CGFloat)?

    /// 0 = off, 1 = standard physical perspective, 2 = exaggerated (for visual tuning).
    var strength: CGFloat = 1

    /// Registers a visual holder node standing at floor `anchor` with elevation `height` (positive = raised, negative = recessed).
    func add(_ node: SKNode, anchor: CGPoint, height: CGFloat, maxShift: CGFloat = .infinity) {
        items.append(Item(node: node, anchor: anchor, height: height, maxShift: maxShift))
    }

    /// Registers a sprite covering `rect` whose vertices warp continuously by `heightAt(worldPoint)`.
    /// Used for sloped ramps so the entrance sits flush on the floor while the elevated return bends with the camera.
    func addWarped(_ sprite: SKSpriteNode, rect: CGRect, spacing: CGFloat = 16, heightAt: (CGPoint) -> CGFloat) {
        let cols = max(1, Int((rect.width / spacing).rounded()))
        let rows = max(1, Int((rect.height / spacing).rounded()))
        var source: [SIMD2<Float>] = []
        var points: [CGPoint] = []
        var heights: [CGFloat] = []
        source.reserveCapacity((cols + 1) * (rows + 1))
        points.reserveCapacity((cols + 1) * (rows + 1))
        heights.reserveCapacity((cols + 1) * (rows + 1))
        for r in 0...rows {
            for c in 0...cols {
                let u = CGFloat(c) / CGFloat(cols)
                let v = CGFloat(r) / CGFloat(rows)
                source.append(SIMD2(Float(u), Float(v)))
                let p = CGPoint(x: rect.minX + u * rect.width, y: rect.minY + v * rect.height)
                points.append(p)
                heights.append(heightAt(p))
            }
        }
        sprite.subdivisionLevels = 1
        warps.append(Warp(sprite: sprite, size: rect.size, columns: cols, rows: rows,
                          source: source, points: points, heights: heights))
    }

    /// World-space parallax offset for a point at elevation `height` viewed from `camera`.
    func shift(at p: CGPoint, height: CGFloat, camera: CGPoint) -> CGPoint {
        let k = strength * height / KaijuTableLayout.parallaxDepth
        return CGPoint(x: (p.x - camera.x) * k, y: (p.y - camera.y) * k)
    }

    /// Updates all registered holders and warped ramp meshes. Call once per frame after the camera updates.
    func update(camera: CGPoint) {
        for item in items {
            var p = shift(at: item.anchor, height: item.height, camera: camera)
            let len = hypot(p.x, p.y)
            if len > item.maxShift, len > 0.001 {
                p = CGPoint(x: p.x * item.maxShift / len, y: p.y * item.maxShift / len)
            }
            item.node.position = p
        }
        guard !warps.isEmpty else { return }
        if let w = warpedFor, w.strength == strength, hypot(w.camera.x - camera.x, w.camera.y - camera.y) < 0.25 {
            return
        }
        warpedFor = (camera, strength)
        for w in warps {
            var dest = w.source
            for i in dest.indices where abs(w.heights[i]) > 0.01 {
                let s = shift(at: w.points[i], height: w.heights[i], camera: camera)
                dest[i] += SIMD2(Float(s.x / w.size.width), Float(s.y / w.size.height))
            }
            w.sprite.warpGeometry = SKWarpGeometryGrid(columns: w.columns, rows: w.rows,
                                                       sourcePositions: w.source, destinationPositions: dest)
        }
    }
}
