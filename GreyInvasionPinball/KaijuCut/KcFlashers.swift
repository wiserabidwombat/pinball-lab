// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M3 v4: flashers that light the table, and lighting moods.
// - Four flasher domes (tools/kc_render_flashers.py, Blender: frosted plastic on a chrome ring, in the table's lean): over
//   the skyline (on the Kaiju chamber's roof), on the railgun, and at the top of each ramp. Each throws a pool of light
//   (kc_flasher_pool, a white floor lit by a hot point light 70 pt up, pre-blurred by the light's own size) drawn
//   additively and tinted. No SKEffectNode. The scene also flashes the matching KcLightRig light, so the normal-mapped
//   flippers and plunger and the chrome ball's rim catch the flash's colour from its side.
// - Moods: one multiply layer over the playfield (under the ball, the inserts, the pools and the domes), so a mood
//   tints and dims the table but every lamp still glows. Normal hides it (no cost). Alert pulses red (the Kaiju is
//   exposed); blackout dims everything but the lamps (the railgun charging). The ramps fade with it.
import SpriteKit
import CoreGraphics
import Foundation

@MainActor
final class KcFlashers {
    enum Flasher: Int, CaseIterable { case skyline, railgun, leftRamp, rightRamp }
    enum Mood: Equatable { case normal, alert, blackout }

    /// Draw order (the ball is at 10, its shadow at 5): the mood layer, then the lamps above it.
    static let moodZ: CGFloat = 4.0
    static let insertZ: CGFloat = 4.1          // KcInserts: off 4.10, on 4.11, halo 4.12
    static let poolZ: CGFloat = 4.3
    static let domeZ: CGFloat = 4.4

    private final class Dome {
        let at: CGPoint
        let reach: CGFloat
        let off: SKSpriteNode
        let on: SKSpriteNode
        let pool: SKSpriteNode
        let fade: CGFloat
        var level: CGFloat = 0
        var color: SKColor = .white
        init(at: CGPoint, reach: CGFloat, fade: CGFloat, off: SKSpriteNode, on: SKSpriteNode, pool: SKSpriteNode) {
            self.at = at; self.reach = reach; self.fade = fade; self.off = off; self.on = on; self.pool = pool
        }
    }
    private var domes: [Dome] = []
    private let moodLayer: SKSpriteNode
    private(set) var mood: Mood = .normal
    private var shownMood: Mood = .blackout      // the mood being faded in or out (normal fades the last one out)
    private var moodLevel: CGFloat = 0          // 0 = normal, eases toward the mood
    private var clock: TimeInterval = 0
    /// 1 in normal light, down to the mood's floor: things above the mood layer that should still dim (the ramps).
    private(set) var brightness: CGFloat = 1

    /// Where each dome sits and how far its light reaches (the pool's radius, pt).
    static func places() -> [(CGPoint, CGFloat)] {
        let left = KcUpperLayout.rampPath(mirrored: false).sample(at: 262).point
        let right = KcUpperLayout.rampPath(mirrored: true).sample(at: 262).point
        return [(CGPoint(x: 284, y: 1078), 230), (CGPoint(x: 60, y: 618), 170), (left, 180), (right, 180)]
    }

    init(in scene: SKScene) {
        let offTex = SKTexture(imageNamed: "kc_flasher_off")
        let onTex = SKTexture(imageNamed: "kc_flasher_on")
        let poolTex = SKTexture(imageNamed: "kc_flasher_pool")
        for (i, (p, reach)) in Self.places().enumerated() {
            // the dome sprites are 6 px/pt; the box is x −14…14, y −13…22 round the dome's foot
            func dome(_ tex: SKTexture, z: CGFloat) -> SKSpriteNode {
                let s = SKSpriteNode(texture: tex)
                s.size = CGSize(width: tex.size().width / 6, height: tex.size().height / 6)
                s.anchorPoint = CGPoint(x: 0.5, y: 13.0 / 35.0)
                s.position = p
                s.zPosition = z
                s.colorBlendFactor = 1
                scene.addChild(s)
                return s
            }
            // the ramp domes stand on the ramps, above their tubes
            let raised: CGFloat = i >= 2 ? 50 : 0
            let off = dome(offTex, z: Self.domeZ + raised)
            let on = dome(onTex, z: Self.domeZ + raised + 0.01)
            on.alpha = 0
            let pool = SKSpriteNode(texture: poolTex)
            pool.size = CGSize(width: reach * 2, height: reach * 2)
            pool.position = p
            pool.zPosition = Self.poolZ
            pool.blendMode = .add
            pool.colorBlendFactor = 1
            pool.alpha = 0
            scene.addChild(pool)
            domes.append(Dome(at: p, reach: reach, fade: 0.38, off: off, on: on, pool: pool))
        }
        moodLayer = SKSpriteNode(color: .white, size: CGSize(width: 900, height: 1700))
        moodLayer.position = CGPoint(x: 300, y: 650)
        moodLayer.zPosition = Self.moodZ
        moodLayer.blendMode = .multiply
        moodLayer.isHidden = true
        scene.addChild(moodLayer)
        for d in domes { tint(d, .white) }
    }

    private func tint(_ d: Dome, _ c: SKColor) {
        d.color = c
        d.on.color = c
        d.pool.color = c
        d.off.color = c
        d.off.colorBlendFactor = 0.35
    }

    /// Fire a flasher: it lights at once and fades.
    func flash(_ f: Flasher, color: SKColor, strength: CGFloat = 1) {
        let strength = LessFlashing.pick(strength, strength * 0.45)
        let d = domes[f.rawValue]
        if d.level < 0.2 || strength >= d.level { tint(d, color) }
        d.level = max(d.level, min(1, strength))
    }

    func position(of f: Flasher) -> CGPoint { domes[f.rawValue].at }

    func setMood(_ m: Mood) {
        mood = m
        if m != .normal { shownMood = m }
    }

    func update(dt: CGFloat) {
        clock += TimeInterval(dt)
        for d in domes {
            d.level = max(0, d.level - dt / d.fade)
            // a flash is brightest for its first instant: a square curve reads as a strobe, not a lamp
            let a = d.level * d.level
            d.on.alpha = min(1, d.level * 1.5)
            d.pool.alpha = a * 0.9
        }
        // moods ease in over ~0.3 s and out over ~0.6 s
        let want: CGFloat = mood == .normal ? 0 : 1
        moodLevel += (want - moodLevel) * min(1, dt * (want > moodLevel ? 3.5 : 1.8))
        if abs(want - moodLevel) < 0.002 { moodLevel = want }
        guard moodLevel > 0 else {
            if !moodLayer.isHidden { moodLayer.isHidden = true }
            brightness = 1
            return
        }
        moodLayer.isHidden = false
        let target: (CGFloat, CGFloat, CGFloat)
        switch shownMood {
        case .normal, .blackout:
            target = (0.20, 0.22, 0.30)                               // moonless: only the lamps
        case .alert:
            let pulse = 0.5 + 0.5 * CGFloat(sin(clock * 2 * .pi * 1.2))
            target = (1.0, 0.45 + 0.25 * pulse, 0.42 + 0.22 * pulse)  // red, breathing
        }
        let k = moodLevel
        let r = 1 + (target.0 - 1) * k, g = 1 + (target.1 - 1) * k, b = 1 + (target.2 - 1) * k
        moodLayer.color = SKColor(red: r, green: g, blue: b, alpha: 1)
        brightness = (r + g + b) / 3
    }
}
