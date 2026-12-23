// Table X: everything you see that isn't a ball or a flipper. The building is one Blender render of an unlit night; each
// neighbour's window has its own rendered light, added on top, so a lit room really spills onto the bricks around it
// and swells with the notes that neighbour plays. The dawn is a second render the night fades into.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class TxLook {
    static let lampGold = SKColor(red: 1, green: 0.8, blue: 0.45, alpha: 1)
    /// The colour of each neighbour's light.
    static let colors: [SKColor] = [
        SKColor(red: 1.00, green: 0.52, blue: 0.28, alpha: 1), SKColor(red: 1.00, green: 0.76, blue: 0.36, alpha: 1),
        SKColor(red: 1.00, green: 0.50, blue: 0.62, alpha: 1), SKColor(red: 0.72, green: 0.58, blue: 1.00, alpha: 1),
        SKColor(red: 1.00, green: 0.88, blue: 0.40, alpha: 1), SKColor(red: 0.45, green: 0.93, blue: 0.80, alpha: 1),
        SKColor(red: 0.86, green: 0.92, blue: 1.00, alpha: 1)]
    /// The two bays stand out from the wall, so in the slightly tilted view their windows sit this much higher.
    static let bayLift: CGFloat = 6.5
    /// Each window's opening (world points): centre x, sill y, width, height.
    static let windows: [CGRect] = [
        CGRect(x: 83, y: 505, width: 90, height: 108), CGRect(x: 120, y: 752 + bayLift, width: 60, height: 88),
        CGRect(x: 395, y: 505, width: 90, height: 108), CGRect(x: 418, y: 768 + bayLift, width: 64, height: 92),
        CGRect(x: 239, y: 505, width: 90, height: 108), CGRect(x: 239, y: 1010, width: 90, height: 60),
        CGRect(x: 262, y: 800 + bayLift, width: 68, height: 50)]
    /// The rendered extent of the building (wider than the table, for iPads).
    static let tableRect = CGRect(x: 0, y: 0, width: 600, height: 1300)
    static let artRect = CGRect(x: -400, y: -10, width: 1400, height: 1360)
    static let lampAt: [CGPoint] = [
        CGPoint(x: 80, y: 655), CGPoint(x: 164, y: 622), CGPoint(x: 226, y: 715), CGPoint(x: 297, y: 752),
        CGPoint(x: 369, y: 742), CGPoint(x: 432, y: 652), CGPoint(x: 494, y: 655)]
    static let lampAim: [CGFloat] = [121, 113, 103, 94, 77, 67, 59]

    let hasArt = UIImage(named: "tx_night") != nil
    let plunger: SKNode
    private weak var scene: SKScene?
    private weak var camera: SKCameraNode?
    private var dawn: SKSpriteNode?
    private var lights: [SKSpriteNode] = []
    private var people: [TxPerson] = []
    private var lamps: [TxLampNode] = []
    private var laneLamps: [SKSpriteNode] = []
    private var festoon: [SKSpriteNode] = []
    private var laundry: [TxLaundry] = []
    private var chimneys: [SKSpriteNode] = []
    private var smokeAt: [CGFloat] = [0, 0, 0]
    private var fan: SKSpriteNode?
    private var shutters: [SKNode] = []
    private let dark = SKSpriteNode()
    private let fade = SKSpriteNode(color: .black, size: CGSize(width: 3000, height: 3000))
    private var holdRing = SKShapeNode()
    private let cat = SKNode(), catTail = SKSpriteNode(imageNamed: "tx_cat_tail")
    private var catEyes: [SKShapeNode] = []
    private var blinkAt: CGFloat = 2
    private var lift: SKSpriteNode?
    private let doormanLamp = SKSpriteNode(imageNamed: "spark")
    private var level = [CGFloat](repeating: 0, count: 7)      // how lit each window is
    private var target = [CGFloat](repeating: 0, count: 7)
    private var pulse = [CGFloat](repeating: 0, count: 7)
    private(set) var isDark = false
    private var darkness: CGFloat = 0
    private var dimmed: CGFloat = 0, dimTarget: CGFloat = 0
    private var sun: CGFloat = 0, sunTarget: CGFloat = 0
    private var partying = false
    private var lastBeat = 0
    private var time: CGFloat = 0
    private var sparkAt: CGFloat = 0
    private var rippleTexture = SKTexture(imageNamed: "spark")
    var onBig: ((String, String?) -> Void)?

    init() {
        if UIImage(named: "tx_plunger") != nil {
            let s = SKSpriteNode(imageNamed: "tx_plunger"); s.size = CGSize(width: 34, height: 70); plunger = s
        } else {
            plunger = SKSpriteNode(color: SKColor(white: 0.6, alpha: 1), size: TxTableLayout.plungerSize)
        }
        plunger.zPosition = 5
    }

    private func image(_ name: String, _ rect: CGRect, z: CGFloat, add: Bool = false) -> SKSpriteNode? {
        guard UIImage(named: name) != nil else { return nil }
        let t = SKTexture(imageNamed: name)
        t.preload {}
        let s = SKSpriteNode(texture: t, size: rect.size)
        s.position = CGPoint(x: rect.midX, y: rect.midY)
        s.zPosition = z
        if add { s.blendMode = .add }
        scene?.addChild(s)
        return s
    }

    func build(in scene: SKScene, camera: SKCameraNode) {
        self.scene = scene
        self.camera = camera
        _ = image("tx_night", Self.artRect, z: -30)
        dawn = image("tx_dawn", Self.artRect, z: -29)
        dawn?.alpha = 0
        for i in 0..<7 {
            let w = Self.windows[i]
            let person = TxPerson(part: i, window: w, color: Self.colors[i])
            person.zPosition = -27
            scene.addChild(person)
            people.append(person)
            let spill = CGRect(x: w.midX - 210, y: w.midY - ([1, 3, 6].contains(i) ? Self.bayLift : 0) - 210, width: 420, height: 420)
            let l = image("tx_light_\(i)", spill, z: -28, add: true) ?? {
                let s = SKSpriteNode(imageNamed: "spark"); s.size = CGSize(width: 260, height: 260); s.position = CGPoint(x: w.midX, y: w.midY)
                s.color = Self.colors[i]; s.colorBlendFactor = 1; s.blendMode = .add; s.zPosition = -28; scene.addChild(s); return s
            }()
            l.alpha = 0
            lights.append(l)
            if !hasArt {
                let f = SKShapeNode(rect: w); f.strokeColor = Self.colors[i]; f.lineWidth = 2; f.zPosition = -26; scene.addChild(f)
            }
        }
        // front pieces that sit over the people: window bars, railings
        _ = image("tx_front", Self.tableRect, z: -26)
        // the fire escape and the washing line: a ball on the floor runs under them
        _ = image("tx_over", Self.tableRect, z: 21)
        for s in TxShot.allCases {
            let color = TxNeighbour.all.first(where: { $0.shot == s }).map { Self.colors[$0.part.rawValue] } ?? Self.lampGold
            let l = TxLampNode(color: color, angle: Self.lampAim[s.rawValue])
            l.position = Self.lampAt[s.rawValue]
            l.zPosition = -20
            scene.addChild(l)
            lamps.append(l)
        }
        for x in TxLayout.laneXs {
            let s = SKSpriteNode(imageNamed: "spark"); s.size = CGSize(width: 40, height: 40)
            s.position = CGPoint(x: x, y: 1112); s.color = Self.lampGold; s.colorBlendFactor = 1; s.blendMode = .add; s.zPosition = -20
            scene.addChild(s); laneLamps.append(s)
        }
        // a string of bulbs along the arch
        let arch = TxLayout.outerWall.filter { $0.y > 965 }
        for (i, p) in arch.enumerated() where i % 3 == 1 {
            let s = SKSpriteNode(imageNamed: "spark"); s.size = CGSize(width: 34, height: 34)
            let c = CGPoint(x: 306, y: 960), d = hypot(p.x - c.x, p.y - c.y)
            s.position = CGPoint(x: p.x + (p.x - c.x) / d * 7, y: p.y + (p.y - c.y) / d * 7)
            s.color = Self.lampGold; s.colorBlendFactor = 1; s.blendMode = .add; s.zPosition = -19; s.alpha = 0.3
            scene.addChild(s); festoon.append(s)
        }
        for (i, p) in TxLayout.bumpers.enumerated() {
            let s = SKSpriteNode(imageNamed: "tx_chimney")
            s.size = CGSize(width: 66, height: 66); s.position = p; s.zPosition = 3
            if UIImage(named: "tx_chimney") == nil { s.texture = nil; s.color = .brown; s.size = CGSize(width: 44, height: 44) }
            s.name = "c\(i)"
            scene.addChild(s); chimneys.append(s)
        }
        if UIImage(named: "tx_fan") != nil {
            let s = SKSpriteNode(imageNamed: "tx_fan"); s.size = CGSize(width: 50, height: 50)
            s.position = CGPoint(x: 521.5, y: 800); s.zPosition = 2; s.alpha = 0.92
            scene.addChild(s); fan = s
        }
        if UIImage(named: "tx_shutter_0") != nil {
            let w = Self.windows[6]
            for side in 0...1 {
                let hinge = SKNode()
                hinge.position = CGPoint(x: side == 0 ? w.minX : w.maxX, y: w.midY); hinge.zPosition = -25
                let s = SKSpriteNode(imageNamed: "tx_shutter_\(side)"); s.size = CGSize(width: w.width / 2, height: w.height)
                s.anchorPoint = CGPoint(x: side == 0 ? 0 : 1, y: 0.5)
                hinge.addChild(s)
                scene.addChild(hinge); shutters.append(hinge)
            }
        }
        if UIImage(named: "tx_cat") != nil {
            cat.position = CGPoint(x: 446, y: 116); cat.zPosition = -12
            let size = CGSize(width: 48, height: 45)
            let body = SKSpriteNode(imageNamed: "tx_cat"); body.size = size; body.anchorPoint = CGPoint(x: 0.5, y: 0)
            catTail.size = size; catTail.anchorPoint = CGPoint(x: 42.0 / 60, y: 4.0 / 56); catTail.position = CGPoint(x: (42.0 / 60 - 0.5) * 48, y: 3); catTail.zPosition = -0.1
            cat.addChild(catTail); cat.addChild(body)
            for x in [CGFloat(17.6), 24.6] {
                let e = SKShapeNode(ellipseOf: CGSize(width: 3, height: 3.4)); e.fillColor = SKColor(red: 0.95, green: 0.9, blue: 0.45, alpha: 1); e.lineWidth = 0
                e.position = CGPoint(x: (x / 60 - 0.5) * 48, y: 38.4 / 56 * 45); e.zPosition = 0.2
                cat.addChild(e); catEyes.append(e)
            }
            scene.addChild(cat)
        }
        holdRing = SKShapeNode(circleOfRadius: 26)
        holdRing.strokeColor = Self.colors[3]; holdRing.lineWidth = 3; holdRing.lineCap = .round; holdRing.zPosition = 20; holdRing.isHidden = true
        scene.addChild(holdRing)
        doormanLamp.size = CGSize(width: 70, height: 70); doormanLamp.position = CGPoint(x: 47, y: 330); doormanLamp.color = Self.lampGold
        doormanLamp.colorBlendFactor = 1; doormanLamp.blendMode = .add; doormanLamp.zPosition = -20
        scene.addChild(doormanLamp)
        let li = SKSpriteNode(imageNamed: "spark"); li.size = CGSize(width: 36, height: 36); li.color = Self.colors[3]; li.colorBlendFactor = 1; li.blendMode = .add
        li.zPosition = -18; li.alpha = 0; scene.addChild(li); lift = li
        dark.texture = Self.holeTexture()
        dark.size = CGSize(width: 3200, height: 3200); dark.zPosition = 32; dark.alpha = 0; dark.isHidden = true
        scene.addChild(dark)
        fade.zPosition = 31; fade.alpha = 0; fade.position = CGPoint(x: 300, y: 650)
        scene.addChild(fade)
    }

    /// Black with a soft round hole: the pool of light the ball carries when the fuse has gone.
    private static func holeTexture() -> SKTexture {
        let n = 1024
        let cs = CGColorSpaceCreateDeviceRGB()
        let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let stops: [(CGFloat, CGFloat)] = [(0, 0), (0.028, 0.02), (0.052, 0.32), (0.085, 0.72), (0.125, 0.88), (0.18, 0.925), (1, 0.925)]
        let g = CGGradient(colorsSpace: cs, colors: stops.map { SKColor(red: 0.004, green: 0.006, blue: 0.02, alpha: $0.1).cgColor } as CFArray, locations: stops.map { $0.0 })!
        let m = CGPoint(x: n / 2, y: n / 2)
        c.drawRadialGradient(g, startCenter: m, startRadius: 0, endCenter: m, endRadius: CGFloat(n) / 2, options: [.drawsAfterEndLocation])
        return SKTexture(cgImage: c.makeImage()!)
    }

    func greyWall(_ path: CGPath, in scene: SKScene) {
        let n = SKShapeNode(path: path)
        n.strokeColor = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1); n.lineWidth = 3; n.zPosition = -15
        scene.addChild(n)
    }

    /// Washing on the line the ball rides.
    func addClothesline(path: TxRampPath, from apex: CGFloat, height: (CGFloat) -> CGFloat) {
        guard let scene else { return }
        for (i, s) in stride(from: apex + 52, to: apex + TxLayout.rampLine - 5, by: 41).enumerated() {
            let (p, _) = path.sample(at: s)
            let n = TxLaundry(kind: i % 6)
            n.position = CGPoint(x: p.x + 7, y: p.y - 19 + height(s) * TxTableLayout.oblique)
            n.zPosition = 24
            scene.addChild(n); laundry.append(n)
        }
    }

    func fit(viewSize: CGSize) {}

    // MARK: Every frame

    func step(dt: CGFloat, beat: Double, game: TxGame, balls: [TxBall], kickback: Bool) {
        time += dt
        let onBeat = CGFloat(beat - beat.rounded(.down))
        let throb = pow(1 - onBeat, 2.2)
        if Int(beat) != lastBeat { lastBeat = Int(beat); newBeat() }
        darkness += ((isDark ? 1 : 0) - darkness) * min(1, dt * (isDark ? 9 : 5))
        dimmed += (dimTarget - dimmed) * min(1, dt * 3)
        sun += (sunTarget - sun) * min(1, dt * 0.9)
        dawn?.alpha = sun
        for i in 0..<7 {
            level[i] += (target[i] - level[i]) * min(1, dt * 6)
            pulse[i] = max(0, pulse[i] - dt * (i == 3 || i == 6 ? 0.9 : 3.2))
            let l = level[i]
            lights[i].alpha = min(1, l * (0.62 + 0.38 * pulse[i] + (partying ? 0.12 * throb : 0))) * (1 - 0.45 * sun)
            people[i].step(dt: dt, beat: beat, level: l, pulse: pulse[i], joined: game.states[i] == .joined, active: game.states[i] != .asleep)
        }
        for s in TxShot.allCases {
            let mode = game.lamp(s)
            let b: CGFloat = mode == 0 ? 0 : mode == 1 ? 0.5 + 0.2 * throb : 0.35 + 0.65 * throb
            lamps[s.rawValue].set(b, bright: mode == 2, dt: dt, dark: isDark)
        }
        for (i, l) in laneLamps.enumerated() { l.alpha = game.lanes[i] ? 0.95 : 0.12 }
        for (i, f) in festoon.enumerated() {
            let on = partying ? (i + lastBeat) % 2 == 0 : true
            f.alpha = isDark ? 0 : (partying ? (on ? 0.95 : 0.25) : 0.34 + 0.06 * sin(time * 1.7 + CGFloat(i)))
        }
        // the cat keeps time with its tail and watches the ball; when the lights go, its eyes don't
        catTail.zRotation = 0.16 * CGFloat(sin(beat * .pi)) - 0.05
        cat.zPosition = darkness > 0.3 ? 33 : -12
        cat.children.forEach { if $0 is SKSpriteNode { $0.alpha = 1 - darkness } }
        if time > blinkAt + 0.13 { blinkAt = time + .random(in: 1.5...5) }
        let watch = balls.first.map { max(-1, min(1, ($0.position.x - cat.position.x) / 200)) } ?? 0
        for (i, e) in catEyes.enumerated() {
            e.yScale = time > blinkAt ? 0.1 : 1
            e.position.x = ((i == 0 ? 17.6 : 24.6) / 60 - 0.5) * 48 + watch * 1.1
        }
        doormanLamp.alpha = kickback ? 0.55 : 0.04
        laundry.forEach { $0.step(dt: dt, time: time) }
        for i in 0..<3 { chimneys[i].setScale(1 + 0.12 * smokeAt[i]); smokeAt[i] = max(0, smokeAt[i] - dt * 6) }
        // the dark
        dark.isHidden = darkness < 0.01
        dark.alpha = darkness
        if !dark.isHidden, let b = balls.min(by: { $0.position.y < $1.position.y }) {
            let k = min(1, dt * 20)
            dark.position = CGPoint(x: dark.position.x + (b.position.x - dark.position.x) * k, y: dark.position.y + (b.position.y - dark.position.y) * k)
            dark.setScale(1 + 0.03 * sin(time * 3))
        }
        for b in balls { b.glow.alpha = 0.10 + 0.5 * darkness }
        fade.alpha = dimmed * 0.45
        fade.isHidden = fade.alpha < 0.01
        if isDark {                                              // the fuse spits sparks, so it can be found in the dark
            sparkAt -= dt
            if sparkAt <= 0, let s = TxShot.allCases.first(where: { game.lamp($0) == 2 }), let scene {
                sparkAt = .random(in: 0.25...0.7)
                Effects.burst(in: scene, at: Self.lampAt[s.rawValue], color: SKColor(red: 0.7, green: 0.85, blue: 1, alpha: 1), count: 9, speed: 190, lifetime: 0.4, size: 0.2)
                scene.children.last?.zPosition = 40
            }
        }
    }
    private func newBeat() {}

    // MARK: Moments

    func played(part: Int, velocity: CGFloat, contour: CGFloat) {
        pulse[part] = max(pulse[part], min(1, velocity))
        people[part].note(velocity)
    }
    func neighbourPlays(_ p: TxPart) { pulse[p.rawValue] = 1; people[p.rawValue].note(1) }
    func wake(_ p: TxPart) {
        target[p.rawValue] = 0.62
        people[p.rawValue].appear()
    }
    func join(_ p: TxPart) {
        target[p.rawValue] = 1
        pulse[p.rawValue] = 1
        people[p.rawValue].appear()
        guard let scene else { return }
        let w = Self.windows[p.rawValue]
        Effects.burst(in: scene, at: CGPoint(x: w.midX, y: w.midY), color: Self.colors[p.rawValue], count: 26, speed: 260, lifetime: 0.7, size: 0.3)
    }
    func newNight(_ n: Int, animated: Bool) {
        for i in 0..<7 { target[i] = 0; people[i].leave(animated: animated) }
        sunTarget = 0
        if !animated { sun = 0; for i in 0..<7 { level[i] = 0 } }
        isDark = false; partying = false; dimTarget = 0
        closeShutters()
    }
    func blackout(_ on: Bool) {
        isDark = on
        if on { for i in 0..<7 { target[i] = 0 } }
        else { for i in 0..<6 { target[i] = 1; pulse[i] = 1 } }
    }
    func dim(_ on: Bool) { dimTarget = on ? 1 : 0 }
    func party(_ on: Bool) { partying = on }
    func sunrise(_ p: CGFloat) { sunTarget = p < 1 ? p * 0.72 : 1 }
    func fuse(_ n: Int, at s: TxShot) {
        guard let scene else { return }
        for i in [[3], [2, 1], []][min(2, n - 1)] { target[i] = 0.5 }
        Effects.burst(in: scene, at: Self.lampAt[s.rawValue], color: .white, count: 34, speed: 420, lifetime: 0.6, size: 0.3)
        scene.children.last?.zPosition = 40
    }
    func galeOpens(_ n: Int) {
        target[6] = [0.3, 0.55, 0.75, 1][min(3, n)]
        people[6].appear()
        let open = [0.25, 0.55, 0.8, 1][min(3, n)]
        for s in shutters { s.run(.scaleX(to: 1 - 0.82 * open, duration: 0.25)) }
    }
    private func closeShutters() { for s in shutters { s.run(.scaleX(to: 1, duration: 0.3)) } }
    func galeThump() {
        for s in shutters { s.run(.sequence([.moveBy(x: 0, y: 3, duration: 0.03), .moveBy(x: 0, y: -3, duration: 0.09)])) }
        if target[6] < 0.2 {                                     // his light flicks on: he heard that
            pulse[6] = 1; level[6] = max(level[6], 0.5)
        }
    }
    func shot(_ s: TxShot) { lamps[s.rawValue].flash() }
    func pocketFlash(right: Bool) {
        guard let scene else { return }
        let p = right ? TxLayout.pivotRight : TxLayout.pivotLeft
        ring(at: p, color: Self.lampGold, size: 120, alpha: 0.9)
        _ = scene
    }
    func ripple(at p: CGPoint) { ring(at: p, color: SKColor(red: 0.8, green: 0.88, blue: 1, alpha: 1), size: 64, alpha: 0.5) }
    private static let ringTexture: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128))
        return SKTexture(image: r.image { c in
            UIColor.white.setStroke(); c.cgContext.setLineWidth(5); c.cgContext.strokeEllipse(in: CGRect(x: 6, y: 6, width: 116, height: 116))
        })
    }()
    private func ring(at p: CGPoint, color: SKColor, size: CGFloat, alpha: CGFloat) {
        let s = SKSpriteNode(texture: Self.ringTexture, size: CGSize(width: size, height: size))
        s.position = p; s.color = color; s.colorBlendFactor = 1; s.blendMode = .add; s.alpha = alpha; s.zPosition = 8; s.setScale(0.3)
        scene?.addChild(s)
        s.run(.sequence([.group([.scale(to: 1, duration: 0.35), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
    }
    func spin(_ v: CGFloat, dt: CGFloat) { fan?.zRotation -= v * dt * 2 }
    func chimney(_ i: Int) {
        guard chimneys.indices.contains(i), let scene else { return }
        smokeAt[i] = 1
        for k in 0..<3 {
            let s = SKSpriteNode(imageNamed: "spark"); s.size = CGSize(width: 34, height: 34); s.alpha = 0.32; s.zPosition = 26
            s.position = chimneys[i].position; s.color = SKColor(red: 0.7, green: 0.75, blue: 0.9, alpha: 1); s.colorBlendFactor = 1
            scene.addChild(s)
            s.run(.sequence([.wait(forDuration: Double(k) * 0.05), .group([.moveBy(x: .random(in: -18...30), y: 70 + CGFloat(k) * 14, duration: 1), .scale(to: 2.4, duration: 1), .fadeOut(withDuration: 1)]), .removeFromParent()]))
        }
    }
    func awning(left: Bool) {}
    func lane(_ i: Int) { laneLamps[i].run(.sequence([.scale(to: 1.8, duration: 0.06), .scale(to: 1, duration: 0.25)])) }
    func lanesDone() { for l in laneLamps { l.run(.sequence([.scale(to: 2.2, duration: 0.08), .scale(to: 1, duration: 0.4)])) } }
    func washing(ballAt p: CGPoint) { for l in laundry where abs(l.position.x - p.x) < 26 { l.push() } }
    func dumbwaiter(_ f: CGFloat) {
        lift?.alpha = f > 0 ? 0.95 : 0
        lift?.position = CGPoint(x: 405 + 4, y: 745 + f * 130)
    }
    func doorman() { ring(at: CGPoint(x: 47, y: 310), color: Self.lampGold, size: 110, alpha: 1) }
    func holding(_ b: TxBall?, _ f: CGFloat) {
        guard let b, f > 0 else { holdRing.isHidden = true; return }
        holdRing.isHidden = false
        holdRing.position = b.position
        let p = CGMutablePath()
        p.addArc(center: .zero, radius: 26, startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi * f, clockwise: true)
        holdRing.path = p
    }
    func big(_ t: String, _ sub: String?) { onBig?(t, sub) }

    /// The menu and song playback: put the building in a given state with no rules running.
    func show(parts: [Int], sun: CGFloat = 0) {
        for i in 0..<7 {
            let on = parts.contains(i)
            target[i] = on ? 1 : 0
            if on { people[i].appear() } else { people[i].leave(animated: true) }
        }
        if parts.contains(6) { galeOpens(3) } else { closeShutters() }
        sunTarget = sun
        isDark = false; dimTarget = 0
    }
}

/// An arrow of light painted on the building in front of a shot.
final class TxLampNode: SKNode {
    private let core: SKSpriteNode, halo = SKSpriteNode(imageNamed: "spark")
    private var shown: CGFloat = 0, burst: CGFloat = 0
    private static let arrow: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96))
        return SKTexture(image: r.image { ctx in
            let c = ctx.cgContext
            UIColor.white.setStroke()
            c.setLineCap(.round); c.setLineJoin(.round); c.setLineWidth(11)
            for y in [CGFloat(30), 56] { c.move(to: CGPoint(x: 22, y: y + 18)); c.addLine(to: CGPoint(x: 48, y: y - 6)); c.addLine(to: CGPoint(x: 74, y: y + 18)) }
            c.strokePath()
        })
    }()
    init(color: SKColor, angle: CGFloat) {
        core = SKSpriteNode(texture: Self.arrow, size: CGSize(width: 34, height: 34))
        super.init()
        for s in [halo, core] { s.color = color; s.colorBlendFactor = 1; s.blendMode = .add; addChild(s) }
        halo.size = CGSize(width: 96, height: 96)
        core.zRotation = (angle - 90) * .pi / 180
        core.alpha = 0.1; halo.alpha = 0
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ b: CGFloat, bright: Bool, dt: CGFloat, dark: Bool) {
        burst = max(0, burst - dt * 2.5)
        shown += (b - shown) * min(1, dt * 14)
        let v = min(1, shown + burst)
        core.alpha = 0.1 + 0.9 * v
        halo.alpha = v * (bright ? 0.75 : 0.4)
        zPosition = dark && b > 0 ? 33 : -20                     // in the dark the fuse's glow shows faintly through
        if dark { core.alpha *= 0.35; halo.alpha *= 0.4 }
        setScale(1 + 0.3 * burst + (bright ? 0.12 * shown : 0))
    }
    func flash() { burst = 1 }
}

/// A shirt, a towel, a sock: swings by itself, and hard when the ball runs along the line above it.
final class TxLaundry: SKNode {
    private let s: SKSpriteNode
    private var angle: CGFloat = 0, swing: CGFloat = 0
    private let phase = CGFloat.random(in: 0...6)
    init(kind: Int) {
        let name = "tx_wash_\(kind)"
        s = UIImage(named: name) != nil ? SKSpriteNode(imageNamed: name) : SKSpriteNode(color: SKColor(hue: CGFloat(kind) / 6, saturation: 0.3, brightness: 0.8, alpha: 0.7), size: CGSize(width: 22, height: 30))
        let r = s.size.width / max(1, s.size.height)
        s.size = CGSize(width: 40 * r, height: 40)
        s.anchorPoint = CGPoint(x: 0.5, y: 0.97)
        super.init()
        addChild(s)
    }
    required init?(coder: NSCoder) { fatalError() }
    func push() { swing += swing < 3 ? 1.6 : 0 }
    func step(dt: CGFloat, time: CGFloat) {
        swing += (-26 * angle - 1.5 * swing + 0.7 * sin(time * 1.3 + phase)) * dt
        angle += swing * dt
        s.zRotation = angle
    }
}

/// Someone at their window: a figure lit from behind, with the arm that plays on its own joint.
final class TxPerson: SKNode {
    private let part: Int
    private let body: SKSpriteNode
    private var arm: SKSpriteNode?
    private let glass: SKSpriteNode
    private var kick: CGFloat = 0
    private var shownY: CGFloat = 1                              // 1 = out of sight below the sill
    private var here = false
    private let baseY: CGFloat
    private let crop: CGRect
    /// Where each arm's joint is, and how it moves: (joint x, joint y, swing on a note, idle sway), in window fractions.
    private static let joints: [(CGPoint, CGFloat, CGFloat)] = [
        (CGPoint(x: 59.0 / 90, y: 56.0 / 108), -1.1, 0.04), (CGPoint(x: 50.0 / 60, y: 47.0 / 88), 0.16, 0.03),
        (CGPoint(x: 29.0 / 90, y: 55.0 / 108), -0.11, 0.03), (CGPoint(x: 43.0 / 64, y: 52.0 / 92), 0.1, 0.16),
        (CGPoint(x: 49.0 / 90, y: 67.0 / 108), 0.13, 0.03), (CGPoint(x: 60.0 / 90, y: 19.0 / 60), 0.55, 0.05),
        (CGPoint(x: 48.0 / 68, y: 17.0 / 50), 0.1, 0.14)]
    init(part: Int, window w: CGRect, color: SKColor) {
        self.part = part
        crop = w
        glass = SKSpriteNode(color: color, size: w.size)
        let has = UIImage(named: "tx_who_\(part)") != nil
        body = has ? SKSpriteNode(imageNamed: "tx_who_\(part)") : SKSpriteNode(color: SKColor(white: 0.05, alpha: 1), size: CGSize(width: w.width * 0.4, height: w.height * 0.6))
        baseY = 0
        super.init()
        position = CGPoint(x: w.midX, y: w.minY)
        // the lit room behind them
        if UIImage(named: "tx_room_\(part)") != nil { glass.texture = SKTexture(imageNamed: "tx_room_\(part)"); glass.colorBlendFactor = 0 }
        glass.anchorPoint = CGPoint(x: 0.5, y: 0); glass.alpha = 0
        addChild(glass)
        let mask = SKCropNode()
        let m = SKSpriteNode(color: .white, size: w.size); m.anchorPoint = CGPoint(x: 0.5, y: 0)
        mask.maskNode = m
        mask.zPosition = 0.1
        addChild(mask)
        if has { body.size = w.size }
        body.anchorPoint = CGPoint(x: 0.5, y: 0)
        mask.addChild(body)
        if UIImage(named: "tx_arm_\(part)") != nil {
            let j = Self.joints[part].0
            let a = SKSpriteNode(imageNamed: "tx_arm_\(part)")
            a.size = w.size
            a.anchorPoint = j
            a.position = CGPoint(x: (j.x - 0.5) * w.width, y: j.y * w.height)
            a.zPosition = 0.1
            body.addChild(a)
            arm = a
        }
        body.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }
    func appear() { here = true; body.isHidden = false }
    func leave(animated: Bool) { here = false; if !animated { shownY = 1; body.isHidden = true } }
    func note(_ v: CGFloat) { kick = 1 }
    func step(dt: CGFloat, beat: Double, level: CGFloat, pulse: CGFloat, joined: Bool, active: Bool) {
        glass.alpha = min(1, level * (0.78 + 0.22 * pulse))
        shownY += ((here ? 0 : 1) - shownY) * min(1, dt * 7)
        if !here, shownY > 0.97 { body.isHidden = true }
        guard !body.isHidden else { return }
        kick = max(0, kick - dt * 5)
        let b = CGFloat(beat)
        let bob = joined || active ? abs(sin(b * .pi)) * 1.6 : 0
        body.position = CGPoint(x: sin(b * .pi / 2) * 0.9, y: -shownY * crop.height * 0.9 - bob)
        body.zRotation = sin(b * .pi / 2) * 0.022
        let j = Self.joints[part]
        let bowing = part == 3 || part == 6
        arm?.zRotation = bowing ? sin(b * .pi / (part == 3 ? 2 : 1)) * j.2 * (0.35 + 0.65 * min(1, pulse * 1.5)) : kick * j.1 + sin(b * .pi) * j.2
    }
}
