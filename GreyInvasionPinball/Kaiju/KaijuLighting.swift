// Pinball Lab Table 12 (Kaiju Protocol), Phase 1 & 3: Real-time normal-map lighting, GI mood washes, lightshow choreography, and flashers.
// Five SKLightNodes (3 Reactor Bumpers + Kaiju Core + Railgun Muzzle) each carry 1/5 of neutral ambient light so
// normal-mapped sprites render identically at rest and catch live coloured specular highlights when flashers fire.
import SpriteKit
import UIKit

enum KaijuLighting {
    static let category: UInt32 = 1
    static let falloff: CGFloat = 1.0
    /// 5 live SKLightNodes on the table (3 bumpers + Kaiju Core + Railgun); 5 × 0.2 = 1.0 neutral ambient.
    static let ambientShare = SKColor(white: 1.0 / 5.0, alpha: 1)
    static let flashDuration: TimeInterval = 0.30

    /// Dynamic normal-map flash colour at intensity `k` (0…1), capped below 0.50 so chrome never clips to flat white.
    static func flash(_ k: CGFloat, r: CGFloat = 0.45, g: CGFloat = 0.92, b: CGFloat = 1.0) -> SKColor {
        let a = LessFlashing.pick(0.48, 0.16) * max(0, min(1, k))
        return SKColor(red: r * a, green: g * a, blue: b * a, alpha: 1)
    }

    /// 0 = dynamic flash on hits, 1 = steady lights (profiling), 2 = off.
    nonisolated(unsafe) static var mode = 0
    static var spriteMask: UInt32 { mode == 2 ? 0 : category }
}

/// Manages table-wide General Illumination (GI) dimming, colored GI mood washes, additive flashers, and hero SKLightNodes.
@MainActor
final class KaijuFlasherRig: SKNode {
    enum GIMood: Equatable {
        case normal
        case attract
        case boss(KaijuBoss)
        case multiball(KaijuMultiballKind)
    }

    static let spots: [String: (at: CGPoint, color: SKColor, size: CGFloat)] = [
        "kaijuCore":  (KaijuTableLayout.kaijuCorePos, SKColor(red: 1.0, green: 0.32, blue: 0.22, alpha: 1), 320),
        "railgun":    (KaijuTableLayout.railgunPivot, SKColor(red: 0.15, green: 0.95, blue: 1.0, alpha: 1), 280),
        "subwayRamp": (KaijuTableLayout.subwayRampMouth, SKColor(red: 0.18, green: 0.88, blue: 1.0, alpha: 1), 250),
        "mechaRamp":  (KaijuTableLayout.mechaRampMouth, SKColor(red: 1.0, green: 0.86, blue: 0.25, alpha: 1), 250),
        "leftSling":  (CGPoint(x: 136, y: 365), SKColor(red: 1.0, green: 0.86, blue: 0.28, alpha: 1), 220),
        "rightSling": (CGPoint(x: 432, y: 365), SKColor(red: 1.0, green: 0.86, blue: 0.28, alpha: 1), 220),
    ]

    private let veil: SKSpriteNode
    private let moodWash: SKSpriteNode
    private var flashers: [String: SKSpriteNode] = [:]
    private var currentMood: GIMood = .normal
    let coreLight = SKLightNode()
    let railgunLight = SKLightNode()

    override init() {
        veil = SKSpriteNode(color: SKColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 1),
                            size: CGSize(width: 720, height: 1460))
        moodWash = SKSpriteNode(color: .clear, size: CGSize(width: 720, height: 1460))
        super.init()
        veil.position = CGPoint(x: 300, y: 650)
        veil.zPosition = -15
        veil.alpha = 0
        veil.isHidden = true
        addChild(veil)

        moodWash.position = CGPoint(x: 300, y: 650)
        moodWash.zPosition = -14
        moodWash.blendMode = .add
        moodWash.alpha = 0
        moodWash.isHidden = true
        addChild(moodWash)

        for (name, spot) in Self.spots {
            let l = SKSpriteNode(texture: Self.flashTexture, size: CGSize(width: spot.size, height: spot.size))
            l.position = spot.at
            l.color = spot.color
            l.colorBlendFactor = 1
            l.blendMode = .add
            l.alpha = 0
            l.isHidden = true
            l.zPosition = 62
            addChild(l)
            flashers[name] = l
        }

        configureLight(coreLight, at: KaijuTableLayout.kaijuCorePos)
        configureLight(railgunLight, at: KaijuTableLayout.railgunPivot)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    private func configureLight(_ light: SKLightNode, at point: CGPoint) {
        light.position = point
        light.categoryBitMask = KaijuLighting.category
        light.falloff = KaijuLighting.falloff
        light.ambientColor = KaijuLighting.ambientShare
        light.lightColor = .black
        light.isEnabled = KaijuLighting.mode != 2
        addChild(light)
    }

    /// Updates ambient GI tinting and background lightshow choreography when game state changes.
    func setMood(_ mood: GIMood) {
        guard mood != currentMood else { return }
        currentMood = mood
        removeAction(forKey: "lightshow")
        moodWash.removeAllActions()

        switch mood {
        case .normal:
            moodWash.run(.sequence([.fadeOut(withDuration: 0.35), .run { [weak self] in self?.moodWash.isHidden = true }]))

        case .attract:
            moodWash.isHidden = false
            moodWash.color = SKColor(red: 0.12, green: 0.65, blue: 1.0, alpha: 1)
            moodWash.alpha = 0.04

        case .boss(let boss):
            let tint: SKColor
            switch boss {
            case .tidebreaker: tint = SKColor(red: 0.08, green: 0.72, blue: 1.0, alpha: 1)
            case .voltjaw:     tint = SKColor(red: 1.0, green: 0.78, blue: 0.14, alpha: 1)
            case .apexRex:     tint = SKColor(red: 1.0, green: 0.20, blue: 0.18, alpha: 1)
            }
            moodWash.isHidden = false
            moodWash.color = tint
            moodWash.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.09, duration: 1.1),
                .fadeAlpha(to: 0.03, duration: 1.1),
            ])))

        case .multiball(let mb):
            let tint: SKColor
            let interval: TimeInterval
            switch mb {
            case .evacuation:
                tint = SKColor(red: 0.12, green: 0.85, blue: 1.0, alpha: 1); interval = 0.42
            case .mecha:
                tint = SKColor(red: 1.0, green: 0.80, blue: 0.18, alpha: 1); interval = 0.34
            case .omega:
                tint = SKColor(red: 1.0, green: 0.22, blue: 0.16, alpha: 1); interval = 0.24
            }
            moodWash.isHidden = false
            moodWash.color = tint
            moodWash.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.11, duration: 0.45),
                .fadeAlpha(to: 0.04, duration: 0.45),
            ])))
            let chase = ["leftSling", "rightSling", "subwayRamp", "mechaRamp", "railgun", "kaijuCore"]
            var idx = 0
            run(.repeatForever(.sequence([
                .run { [weak self] in
                    self?.flash(chase[idx % chase.count], times: 1, gap: 0.20, peak: 0.48)
                    idx += 1
                },
                .wait(forDuration: LessFlashing.pick(interval, 1.2)),
            ])), withKey: "lightshow")
        }
    }

    /// Synchronizes the 6 additive playfield flashers with the bottom-to-top attract sweep.
    func applyAttractSweep(_ isLit: (CGFloat) -> Bool) {
        for (name, node) in flashers {
            let on = isLit(node.position.y)
            node.removeAllActions()
            node.isHidden = !on
            node.alpha = on ? 0.36 : 0
            _ = name
        }
    }

    func clearAttractSweep() {
        for node in flashers.values {
            node.removeAllActions()
            node.alpha = 0
            node.isHidden = true
        }
    }

    /// Sweeping vertical flasher wave across the playfield (skill shots, tower collapses, extra balls).
    func playSweep(fromBottom: Bool) {
        let waves: [[String]] = fromBottom
            ? [["leftSling", "rightSling"], ["railgun"], ["subwayRamp", "mechaRamp"], ["kaijuCore"]]
            : [["kaijuCore"], ["subwayRamp", "mechaRamp"], ["railgun"], ["leftSling", "rightSling"]]
        for (i, group) in waves.enumerated() {
            run(.sequence([
                .wait(forDuration: Double(i) * 0.065),
                .run { [weak self] in
                    for name in group { self?.flash(name, times: 1, gap: 0.16, peak: 0.65) }
                }
            ]))
        }
    }

    /// Fires a soft additive flasher burst `times` times.
    func flash(_ name: String, times: Int = 1, gap: TimeInterval = 0.15, peak: CGFloat = 0.82) {
        guard let l = flashers[name] else { return }
        l.removeAllActions()
        if LessFlashing.on {                          // one soft glow instead of the pops
            l.isHidden = false
            l.run(.sequence([.fadeAlpha(to: peak * 0.3, duration: 0.3), .fadeAlpha(to: 0, duration: 0.6), .run { l.isHidden = true }]))
            return
        }
        let pop = SKAction.sequence([
            .fadeAlpha(to: peak, duration: 0.03),
            .fadeAlpha(to: 0, duration: 0.13),
            .wait(forDuration: max(0, gap - 0.16)),
        ])
        l.isHidden = false
        l.run(.sequence([.repeat(pop, count: times), .run { l.isHidden = true }]))
    }

    /// Ripples all 6 flashers for multiball, boss defeat, and Omega Protocol celebrations.
    func flashAll(times: Int = 3) {
        let order = ["leftSling", "rightSling", "railgun", "subwayRamp", "mechaRamp", "kaijuCore"]
        for (i, name) in order.enumerated() {
            run(.sequence([
                .wait(forDuration: Double(i) * 0.045),
                .run { [weak self] in self?.flash(name, times: times) }
            ]))
        }
    }

    /// Pulses the live SKLightNode at the Kaiju Core so nearby normal-mapped chrome, towers, and balls catch the roar.
    func pulseCoreLight(r: CGFloat = 1.0, g: CGFloat = 0.36, b: CGFloat = 0.22, duration: TimeInterval = 0.42) {
        guard KaijuLighting.mode == 0 else { return }
        coreLight.removeAction(forKey: "flash")
        coreLight.lightColor = KaijuLighting.flash(1, r: r, g: g, b: b)
        let d = CGFloat(duration)
        coreLight.run(.customAction(withDuration: duration) { node, t in
            (node as? SKLightNode)?.lightColor = KaijuLighting.flash(max(0, 1 - t / d), r: r, g: g, b: b)
        }, withKey: "flash")
    }

    /// Pulses the live SKLightNode at the Railgun muzzle on plasma discharge.
    func pulseRailgunLight(duration: TimeInterval = 0.35) {
        guard KaijuLighting.mode == 0 else { return }
        railgunLight.removeAction(forKey: "flash")
        railgunLight.lightColor = KaijuLighting.flash(1, r: 0.25, g: 0.96, b: 1.0)
        let d = CGFloat(duration)
        railgunLight.run(.customAction(withDuration: duration) { node, t in
            (node as? SKLightNode)?.lightColor = KaijuLighting.flash(max(0, 1 - t / d), r: 0.25, g: 0.96, b: 1.0)
        }, withKey: "flash")
    }

    /// Drops the table's General Illumination so lit inserts and flashers command the playfield.
    func giOut(for duration: TimeInterval, depth: CGFloat = 0.60) {
        veil.removeAllActions()
        veil.isHidden = false
        veil.run(.sequence([
            .fadeAlpha(to: LessFlashing.pick(depth, depth * 0.6), duration: LessFlashing.pick(0.06, 0.5)),
            .wait(forDuration: duration),
            .fadeAlpha(to: 0, duration: 0.42),
            .run { [weak self] in self?.veil.isHidden = true },
        ]))
    }

    private static let flashTexture: SKTexture = {
        let side: CGFloat = 128
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let colors = [
                UIColor(white: 1, alpha: 0.95).cgColor,
                UIColor(white: 1, alpha: 0.48).cgColor,
                UIColor(white: 1, alpha: 0.14).cgColor,
                UIColor(white: 1, alpha: 0).cgColor,
            ] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                               locations: [0, 0.20, 0.52, 1])!
            let c = CGPoint(x: side / 2, y: side / 2)
            ctx.cgContext.drawRadialGradient(g, startCenter: c, startRadius: 0,
                                             endCenter: c, endRadius: side / 2, options: [])
        }
        return SKTexture(image: image)
    }()
}
