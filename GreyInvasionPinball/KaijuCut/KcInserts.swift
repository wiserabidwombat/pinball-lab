// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M3 v2: the playfield inserts.
// Blender-rendered sprites (tools/kc_render_inserts.py): frosted, diamond-cut white plastic under the clear coat, unlit
// (_off) and glowing from below (_on), and a pre-blurred bloom halo (_halo, tools/kc_insert_halos.py) drawn additively so
// the light bleeds onto the paint round the insert. No SKEffectNode. The game tints all three with the insert's colour.
// Each shot has an arrow and a small round pip behind it (a chase runs pip → arrow); each tower has 3 round HP lamps.
// States: off, lit, flashing (a rate) or chasing. Lamps fade like bulbs (fast on, a little slower off).
import SpriteKit
import CoreGraphics
import Foundation

@MainActor
final class KcInserts {
    enum State: Equatable {
        case off
        case lit
        case flash(Double)          // flashes per second
        case chase(Double)          // steps per second, across the shot's pip and arrow
    }

    /// One colour per job (the rules milestone gives each mode its own).
    enum Hue {
        static let orbit = SKColor(red: 0.35, green: 1.00, blue: 0.55, alpha: 1)
        static let spinner = SKColor(red: 0.80, green: 0.50, blue: 1.00, alpha: 1)
        static let evac = SKColor(red: 1.00, green: 0.40, blue: 0.70, alpha: 1)
        static let subway = SKColor(red: 0.25, green: 0.85, blue: 1.00, alpha: 1)
        static let railgun = SKColor(red: 0.95, green: 0.35, blue: 1.00, alpha: 1)
        static let skyline = SKColor(red: 1.00, green: 0.85, blue: 0.55, alpha: 1)
        static let weak = SKColor(red: 1.00, green: 0.55, blue: 0.15, alpha: 1)
        static let jaw = SKColor(red: 1.00, green: 0.18, blue: 0.15, alpha: 1)
        static let mecha = SKColor(red: 1.00, green: 0.72, blue: 0.25, alpha: 1)
        static let grid = SKColor(red: 0.35, green: 1.00, blue: 0.92, alpha: 1)
        static let hp = SKColor(red: 1.00, green: 0.30, blue: 0.22, alpha: 1)
    }

    private final class Lamp {
        let off: SKSpriteNode
        let on: SKSpriteNode
        let halo: SKSpriteNode
        var state: State = .off
        var slot = 0                // its place in its chase (pip 0, arrow 1)
        var slots = 1
        var level: CGFloat = 0
        var color: SKColor?
        init(off: SKSpriteNode, on: SKSpriteNode, halo: SKSpriteNode) {
            self.off = off; self.on = on; self.halo = halo
        }
    }

    /// The 8 shots, left to right: where the arrow sits and how far it's turned (0 = pointing up the table).
    static let shots: [(name: String, at: CGPoint, turn: CGFloat)] = [
        ("left orbit", CGPoint(x: 160, y: 643.5), 0.630),
        ("evac scoop", CGPoint(x: 196, y: 674.0), 0.625),
        ("subway ramp", CGPoint(x: 236, y: 695.8), 0.323),
        ("skyline", CGPoint(x: 284, y: 705.0), 0.000),
        ("mecha ramp", CGPoint(x: 332, y: 695.8), -0.323),
        ("mecha bank", CGPoint(x: 372, y: 674.0), -0.670),
        ("right orbit", CGPoint(x: 408, y: 643.5), -0.630),
        ("power grid", CGPoint(x: 436, y: 612.6), -1.579),
    ]
    private static let pipBack: CGFloat = 26
    private static let pipScale: CGFloat = 0.72
    private static let hpScale: CGFloat = 0.8

    private var arrows: [Lamp] = []
    private var pips: [Lamp] = []
    private var hp: [[Lamp]] = []
    private var clock: TimeInterval = 0

    init(in scene: SKScene, hpLamps: [[CGPoint]]) {
        let arrowTex = Self.textures("kc_insert_arrow")
        let roundTex = Self.textures("kc_insert_round")
        for s in Self.shots {
            let arrow = Self.lamp(arrowTex, at: s.at, turn: s.turn, scale: 1, in: scene)
            arrow.slot = 1; arrow.slots = 2
            arrows.append(arrow)
            let back = CGPoint(x: s.at.x + sin(s.turn) * Self.pipBack, y: s.at.y - cos(s.turn) * Self.pipBack)
            let pip = Self.lamp(roundTex, at: back, turn: 0, scale: Self.pipScale, in: scene)
            pip.slots = 2
            pips.append(pip)
        }
        for tower in hpLamps {
            hp.append(tower.map { Self.lamp(roundTex, at: $0, turn: 0, scale: Self.hpScale, in: scene) })
        }
    }

    private static func textures(_ name: String) -> (off: SKTexture, on: SKTexture, halo: SKTexture) {
        (SKTexture(imageNamed: name + "_off"), SKTexture(imageNamed: name + "_on"), SKTexture(imageNamed: name + "_halo"))
    }

    private static func lamp(_ t: (off: SKTexture, on: SKTexture, halo: SKTexture), at p: CGPoint, turn: CGFloat,
                             scale: CGFloat, in scene: SKScene) -> Lamp {
        // the insert sprites are 6 px/pt, the halo 3 px/pt
        func sprite(_ tex: SKTexture, pxPerPt: CGFloat, z: CGFloat) -> SKSpriteNode {
            let s = SKSpriteNode(texture: tex)
            s.size = CGSize(width: tex.size().width / pxPerPt * scale, height: tex.size().height / pxPerPt * scale)
            s.position = p
            s.zRotation = turn
            s.zPosition = z
            s.colorBlendFactor = 1
            scene.addChild(s)
            return s
        }
        // T13 M3 v4: above the mood layer (KcFlashers), so a mood dims the table but not its lamps
        let off = sprite(t.off, pxPerPt: 6, z: KcFlashers.insertZ)
        let on = sprite(t.on, pxPerPt: 6, z: KcFlashers.insertZ + 0.01)
        let halo = sprite(t.halo, pxPerPt: 3, z: KcFlashers.insertZ + 0.02)
        halo.blendMode = .add
        on.alpha = 0
        halo.alpha = 0
        return Lamp(off: off, on: on, halo: halo)
    }

    private static func set(_ lamp: Lamp, _ state: State, _ color: SKColor) {
        lamp.state = state
        guard lamp.color != color else { return }
        lamp.color = color
        // unlit, the plastic shows its colour faintly; lit, the glow is the colour, the halo a little softer
        lamp.off.color = color.withAlphaComponent(1)
        lamp.off.colorBlendFactor = 0.55
        lamp.on.color = color
        lamp.halo.color = color
    }

    // MARK: what the table asks for

    func setShot(_ i: Int, _ state: State, _ color: SKColor) {
        Self.set(arrows[i], state, color)
        Self.set(pips[i], state, color)
    }

    /// A tower's HP lamps: one lit per HP left; at 1 HP the last one flashes; fallen, all off.
    func setHP(tower i: Int, hp left: Int, fallen: Bool) {
        for (k, lamp) in hp[i].enumerated() {
            let state: State = fallen || k >= left ? .off : (left == 1 ? .flash(3) : .lit)
            Self.set(lamp, state, Hue.hp)
        }
    }

    func allOff() {
        for l in arrows + pips + hp.flatMap({ $0 }) { l.state = .off }
    }

    // MARK: each frame

    func update(dt: CGFloat) {
        clock += TimeInterval(dt)
        let rise = min(1, dt * 28), fall = min(1, dt * 12)
        for l in arrows + pips + hp.flatMap({ $0 }) {
            let want: CGFloat
            switch l.state {
            case .off: want = 0
            case .lit: want = 1
            case .flash(let rate): want = Int(clock * LessFlashing.blink(rate * 2)) % 2 == 0 ? 1 : 0
            case .chase(let rate): want = Int(clock * LessFlashing.blink(rate)) % l.slots == l.slot ? 1 : 0
            }
            l.level += (want - l.level) * (want > l.level ? rise : fall)
            if abs(want - l.level) < 0.002 { l.level = want }
            l.on.alpha = l.level
            l.halo.alpha = l.level * 0.85
        }
    }
}
