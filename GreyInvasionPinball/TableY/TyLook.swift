// Table Y: everything you see that isn't a ball or a flipper. The museum is a Blender render with the lights out and a
// second one with every lamp burning, faded in when there's something to see. The clock in the floor is live: its hand
// is the minute you're playing, and the marks round its edge are where the crew will be.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class TyLook {
    static let brass = SKColor(red: 1, green: 0.82, blue: 0.48, alpha: 1)
    static let cream = SKColor(red: 1, green: 0.95, blue: 0.84, alpha: 1)
    static let red = SKColor(red: 1, green: 0.30, blue: 0.24, alpha: 1)
    static let green = SKColor(red: 0.45, green: 0.95, blue: 0.62, alpha: 1)
    static let ice = SKColor(red: 0.72, green: 0.92, blue: 1, alpha: 1)
    static let tableRect = CGRect(x: 0, y: 0, width: 600, height: 1300)
    static let artRect = CGRect(x: -400, y: -10, width: 1400, height: 1360)
    static let lampAt: [CGPoint] = [
        CGPoint(x: 78, y: 646), CGPoint(x: 156, y: 640), CGPoint(x: 223, y: 728), CGPoint(x: 284, y: 742),
        CGPoint(x: 345, y: 728), CGPoint(x: 412, y: 640), CGPoint(x: 490, y: 646)]
    static let lampAim: [CGFloat] = [119, 104, 92, 90, 88, 76, 61]

    let hasArt = UIImage(named: "ty_museum") != nil
    let plunger: SKNode
    private weak var scene: SKScene?
    private var lit: SKSpriteNode?
    private var litTarget: CGFloat = 0, litNow: CGFloat = 0
    private var lamps: [TyLamp] = []
    private var laneLamps: [SKSpriteNode] = []
    private var gears: [SKSpriteNode] = [], gearSpin: [CGFloat] = [0, 0, 0]
    private let hand: SKSpriteNode
    private let digits = SKLabelNode(fontNamed: "Didot-Bold")
    private var seconds: [SKSpriteNode] = []
    private let marks = SKNode(), windows = SKNode()
    private var markList: [(at: Double, node: SKSpriteNode)] = []
    private let door: SKNode
    private let star: SKSpriteNode
    private var doorOpen: CGFloat = 0, doorTarget: CGFloat = 0
    private let man = SKNode(), pool = SKSpriteNode(imageNamed: "spark"), figure: SKSpriteNode
    private var spinner: SKSpriteNode?
    private var kickLamps: [SKSpriteNode] = []
    private let tint = SKSpriteNode(color: SKColor(red: 0.10, green: 0.22, blue: 0.34, alpha: 1), size: CGSize(width: 3000, height: 3000))
    private var tintTarget: CGFloat = 0
    private var time: CGFloat = 0
    var onBig: ((String, String?) -> Void)?

    init() {
        func part(_ n: String, _ s: CGSize, _ c: SKColor) -> SKSpriteNode {
            let has = UIImage(named: n) != nil
            let p = has ? SKSpriteNode(imageNamed: n) : SKSpriteNode(color: c, size: s)
            p.size = s; return p
        }
        plunger = part("ty_plunger", CGSize(width: 34, height: 70), SKColor(white: 0.6, alpha: 1))
        if !hasArt { (plunger as? SKSpriteNode)?.size = TyTableLayout.plungerSize }
        plunger.zPosition = 5
        hand = part("ty_hand", UIImage(named: "ty_hand") != nil ? CGSize(width: 24, height: 160) : CGSize(width: 4, height: 110), Self.red)
        door = part("ty_door", CGSize(width: 68, height: 68), SKColor(red: 0.5, green: 0.5, blue: 0.56, alpha: 1))
        star = part("ty_star", CGSize(width: 40, height: 40), Self.ice)
        figure = part("ty_watchman", CGSize(width: 72, height: 72), SKColor(red: 0.2, green: 0.25, blue: 0.4, alpha: 1))
        if UIImage(named: "ty_door") == nil { (door as? SKSpriteNode)?.size = CGSize(width: 60, height: 14) }
    }

    private func image(_ name: String, _ rect: CGRect, z: CGFloat) -> SKSpriteNode? {
        guard UIImage(named: name) != nil else { return nil }
        let t = SKTexture(imageNamed: name)
        t.preload {}
        let s = SKSpriteNode(texture: t, size: rect.size)
        s.position = CGPoint(x: rect.midX, y: rect.midY); s.zPosition = z
        scene?.addChild(s)
        return s
    }
    private func glow(_ p: CGPoint, _ size: CGFloat, _ c: SKColor, z: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(imageNamed: "spark"); s.size = CGSize(width: size, height: size); s.position = p
        s.color = c; s.colorBlendFactor = 1; s.blendMode = .add; s.zPosition = z; s.alpha = 0
        scene?.addChild(s); return s
    }

    /// Where a second sits on the clock in the floor.
    static func spot(_ t: Double, _ r: CGFloat) -> CGPoint {
        let a = CGFloat.pi / 2 - CGFloat(t) * .pi / 30
        return CGPoint(x: TyLayout.dial.x + r * cos(a), y: TyLayout.dial.y + r * sin(a))
    }

    func build(in scene: SKScene) {
        self.scene = scene
        _ = image("ty_museum", Self.artRect, z: -30)
        lit = image("ty_museum_lit", Self.artRect, z: -29)
        lit?.alpha = 0
        _ = image("ty_over", Self.tableRect, z: 21)

        // the clock
        if !hasArt {
            let c = SKShapeNode(circleOfRadius: TyLayout.dialRadius); c.position = TyLayout.dial; c.strokeColor = Self.brass; c.lineWidth = 2; c.zPosition = -20
            scene.addChild(c)
        }
        windows.zPosition = -19; marks.zPosition = -17
        scene.addChild(windows); scene.addChild(marks)
        for i in 0..<60 {
            let s = SKSpriteNode(imageNamed: "spark"); let big = i % 5 == 0
            s.size = CGSize(width: big ? 17 : 11, height: big ? 17 : 11); s.position = Self.spot(Double(i), 84)
            s.color = Self.cream; s.colorBlendFactor = 1; s.blendMode = .add; s.zPosition = -18; s.alpha = 0.1
            scene.addChild(s); seconds.append(s)
        }
        hand.anchorPoint = CGPoint(x: 0.5, y: UIImage(named: "ty_hand") != nil ? 50.0 / 160 : 0.1)
        hand.position = TyLayout.dial; hand.zPosition = -14
        scene.addChild(hand)
        digits.fontSize = 30; digits.fontColor = Self.cream; digits.verticalAlignmentMode = .center; digits.horizontalAlignmentMode = .center
        digits.position = CGPoint(x: TyLayout.dial.x, y: TyLayout.dial.y - 35); digits.zPosition = -16; digits.alpha = 0.9
        scene.addChild(digits)

        for s in TyShot.allCases {
            let l = TyLamp(angle: Self.lampAim[s.rawValue])
            l.position = Self.lampAt[s.rawValue]; l.zPosition = -13
            scene.addChild(l); lamps.append(l)
        }
        for x in TyLayout.laneXs { laneLamps.append(glow(CGPoint(x: x, y: 1112), 40, Self.brass, z: -13)) }
        kickLamps = [glow(CGPoint(x: 47, y: 330), 66, Self.brass, z: -13), glow(CGPoint(x: 521, y: 330), 66, Self.brass, z: -13)]
        for (i, p) in TyLayout.bumpers.enumerated() {
            let has = UIImage(named: "ty_gear") != nil
            let s = has ? SKSpriteNode(imageNamed: "ty_gear") : SKSpriteNode(color: Self.brass, size: CGSize(width: 40, height: 40))
            if has { s.size = CGSize(width: 66, height: 66) }
            s.position = p; s.zPosition = 3; s.zRotation = CGFloat(i) * 0.2
            scene.addChild(s); gears.append(s)
        }
        if UIImage(named: "ty_wheel") != nil {
            let s = SKSpriteNode(imageNamed: "ty_wheel"); s.size = CGSize(width: 48, height: 48); s.position = CGPoint(x: 521.5, y: 800); s.zPosition = 2; s.alpha = 0.95
            scene.addChild(s); spinner = s
        }
        let lift = hasArt ? 18 * TyTableLayout.oblique : 0
        star.position = CGPoint(x: 284, y: 818 + lift); star.zPosition = 1; scene.addChild(star)
        door.position = CGPoint(x: 284, y: hasArt ? 816 : 804); door.zPosition = 2; scene.addChild(door)

        pool.size = CGSize(width: 190, height: 190); pool.color = SKColor(red: 1, green: 0.76, blue: 0.40, alpha: 1); pool.colorBlendFactor = 1; pool.blendMode = .add; pool.alpha = 0.55
        pool.zPosition = -1
        man.addChild(pool); man.addChild(figure)
        man.zPosition = 11; man.isHidden = true; man.position = CGPoint(x: 284, y: 700)
        scene.addChild(man)

        tint.zPosition = 27; tint.alpha = 0; tint.position = CGPoint(x: 300, y: 650); tint.isHidden = true
        scene.addChild(tint)
    }

    func greyWall(_ path: CGPath, in scene: SKScene) {
        let n = SKShapeNode(path: path)
        n.strokeColor = SKColor(red: 0.35, green: 0.95, blue: 0.75, alpha: 1); n.lineWidth = 3; n.zPosition = -15
        scene.addChild(n)
    }

    // MARK: The clock's marks

    /// The crew's marks round the clock for this minute: every shot they'll make at a room the jobs still need.
    func setMarks(takes: [TyTake], game: TyGame) {
        marks.removeAllChildren(); markList = []
        windows.removeAllChildren()
        let wanted = Set(game.jobs.flatMap { $0.task.rooms })
        for k in takes {
            for e in k.events {
                guard case .shot(let s) = e.deed, game.phase == .thirteenth || wanted.contains(s) else { continue }
                let lock = game.jobs.contains { if case .locks = $0.task { return $0.task.rooms.contains(s) }; return false }
                let m = SKSpriteNode(color: TyGhost.color(k.who), size: CGSize(width: lock ? 6 : 4, height: lock ? 19 : 11))
                m.position = Self.spot(e.at, 101); m.zRotation = -CGFloat(e.at) * .pi / 30
                marks.addChild(m); markList.append((e.at, m))
            }
        }
        for j in game.jobs {
            guard case .timed(_, _, let a, let b) = j.task else { continue }
            let p = CGMutablePath()
            p.addArc(center: TyLayout.dial, radius: 70, startAngle: .pi / 2 - CGFloat(a) * .pi / 30, endAngle: .pi / 2 - CGFloat(b) * .pi / 30, clockwise: true)
            let n = SKShapeNode(path: p); n.strokeColor = Self.green; n.lineWidth = 7; n.alpha = 0.4; n.name = "\(j.id)"
            windows.addChild(n)
        }
    }

    // MARK: Every frame

    /// `shown`: what the clock in the floor says (it runs backwards while the watch rewinds).
    func step(dt: CGFloat, shown: Double, game: TyGame, soon: Set<TyShot>, kicks: [Bool], live: Bool, back: Bool) {
        time += dt
        litNow += (litTarget - litNow) * min(1, dt * 3)
        lit?.alpha = litNow
        let left = max(0, 60 - shown), last = live && left <= 10
        hand.zRotation = -CGFloat(shown) * .pi / 30
        let s = "\(Int(left.rounded(.up)))"
        if digits.text != s { digits.text = s; if last { digits.setScale(1.35) } }
        digits.fontColor = last ? Self.red : Self.cream
        digits.setScale(max(1, digits.xScale - dt * 1.2))
        let now = Int(shown)
        for i in 0..<60 {
            let on = i <= now && (live || back)
            seconds[i].alpha = on ? (last ? 0.9 : 0.6) : 0.12
            seconds[i].color = last ? Self.red : Self.cream
        }
        for m in markList {
            let d = m.at - shown
            m.node.alpha = d < 0 ? 0.35 : d < 3 ? 1 : 0.8
            m.node.setScale(abs(d) < 0.25 ? 1.7 : d > 0 && d < 3 ? 1.2 : 1)
        }
        for n in windows.children { if let id = Int(n.name ?? ""), game.jobs.indices.contains(id) { n.alpha = game.jobs[id].isDone ? 0.08 : 0.42 } }
        for s in TyShot.allCases {
            let mode = game.lamp(s, soon: soon), p = game.pips(s)
            lamps[s.rawValue].step(mode, left: CGFloat(game.lockLeft(s)), pips: p, time: time, dt: dt, thirteenth: game.phase == .thirteenth)
        }
        for (i, l) in laneLamps.enumerated() { l.alpha = game.lanes[i] ? 0.95 : 0.14 }
        for (i, l) in kickLamps.enumerated() { l.alpha = kicks[i] ? 0.5 : 0.03 }
        for i in 0..<3 {
            let dir: CGFloat = i == 1 ? -1 : 1
            gears[i].zRotation += dir * (0.25 + gearSpin[i] * 9) * dt * (back ? -8 : 1)
            gears[i].setScale(1 + 0.1 * gearSpin[i])
            gearSpin[i] = max(0, gearSpin[i] - dt * 2.4)
        }
        // the vault
        doorTarget = game.vaultOpen || game.stolen ? 1 : 0
        doorOpen += (doorTarget - doorOpen) * min(1, dt * 5)
        door.position.x = 284 - 58 * doorOpen * (hasArt ? 1 : 0.9)
        door.zRotation = 2.6 * doorOpen
        door.alpha = 1 - 0.75 * doorOpen
        star.alpha = game.stolen ? max(0, star.alpha - dt * 4) : 1
        star.zRotation = 0.2 * sin(time * 1.4)
        star.setScale(1 + (game.vaultOpen ? 0.12 * sin(time * 8) : 0))
        // the watchman walks from room to room
        man.isHidden = game.rounds.isEmpty
        if !man.isHidden {
            var to = CGPoint(x: 284 + 34 * sin(time * 0.5), y: 705)
            if game.isDistracted { to = CGPoint(x: 284 + 60 * sin(time * 2), y: 935) }
            else if let r = game.watchman(at: shown) { let q = Self.lampAt[r.rawValue]; to = CGPoint(x: q.x, y: q.y + 6) }
            let k = min(1, dt * 3.4), d = CGVector(dx: to.x - man.position.x, dy: to.y - man.position.y)
            man.position = CGPoint(x: man.position.x + d.dx * k, y: man.position.y + d.dy * k)
            if hypot(d.dx, d.dy) > 6 {
                var turn = atan2(d.dy, d.dx) - .pi / 2 - figure.zRotation
                while turn > .pi { turn -= 2 * .pi }; while turn < -.pi { turn += 2 * .pi }
                figure.zRotation += turn * min(1, dt * 9)
            }
            pool.alpha = 0.5 + 0.06 * sin(time * 9)
        }
        tint.alpha += (tintTarget - tint.alpha) * min(1, dt * 10)
        tint.isHidden = tint.alpha < 0.01
    }

    // MARK: Moments

    func lights(_ v: CGFloat) { litTarget = v }
    func rewinding(_ on: Bool) { tintTarget = on ? 0.34 : 0 }
    func flash(_ s: TyShot, _ c: SKColor? = nil) { lamps[s.rawValue].flash(c) }
    func gear(_ i: Int) { gearSpin[i] = 1 }
    func spin(_ v: CGFloat, dt: CGFloat) { spinner?.zRotation -= v * dt * 2 }
    func lanesDone() { for l in laneLamps { l.run(.sequence([.scale(to: 2.2, duration: 0.08), .scale(to: 1, duration: 0.4)])) } }
    func big(_ t: String, _ sub: String?) { onBig?(t, sub) }
    private static let ringTexture: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128))
        return SKTexture(image: r.image { c in
            UIColor.white.setStroke(); c.cgContext.setLineWidth(5); c.cgContext.strokeEllipse(in: CGRect(x: 6, y: 6, width: 116, height: 116))
        })
    }()
    func ring(at p: CGPoint, color: SKColor, size: CGFloat, alpha: CGFloat = 0.8, z: CGFloat = 8) {
        let s = SKSpriteNode(texture: Self.ringTexture, size: CGSize(width: size, height: size))
        s.position = p; s.color = color; s.colorBlendFactor = 1; s.blendMode = .add; s.alpha = alpha; s.zPosition = z; s.setScale(0.25)
        scene?.addChild(s)
        s.run(.sequence([.group([.scale(to: 1, duration: 0.4), .fadeOut(withDuration: 0.4)]), .removeFromParent()]))
    }
    func burst(at p: CGPoint, color: SKColor, count: Int = 18, speed: CGFloat = 260) {
        guard let scene else { return }
        Effects.burst(in: scene, at: p, color: color, count: count, speed: speed, lifetime: 0.6, size: 0.3)
    }
}

/// A room's lamp: an arrow let into the floor, and a pip for each shot the room still wants.
final class TyLamp: SKNode {
    private let core: SKSpriteNode, halo = SKSpriteNode(imageNamed: "spark"), ring = SKShapeNode()
    private var pips: [SKSpriteNode] = [], beds: [SKSpriteNode] = []
    private var burst: CGFloat = 0, shown: CGFloat = 0, burstColor: SKColor?
    private var ringLeft: CGFloat = -1
    private static let arrow: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96))
        return SKTexture(image: r.image { ctx in
            let c = ctx.cgContext
            UIColor.white.setFill()
            c.move(to: CGPoint(x: 48, y: 6)); c.addLine(to: CGPoint(x: 82, y: 58)); c.addLine(to: CGPoint(x: 60, y: 50)); c.addLine(to: CGPoint(x: 60, y: 90))
            c.addLine(to: CGPoint(x: 36, y: 90)); c.addLine(to: CGPoint(x: 36, y: 50)); c.addLine(to: CGPoint(x: 14, y: 58)); c.closePath(); c.fillPath()
        })
    }()
    private static let dot: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32))
        return SKTexture(image: r.image { c in UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 2, y: 2, width: 28, height: 28)) })
    }()
    init(angle: CGFloat) {
        core = SKSpriteNode(texture: Self.arrow, size: CGSize(width: 32, height: 32))
        super.init()
        for s in [halo, core] { s.colorBlendFactor = 1; s.blendMode = .add; addChild(s) }
        halo.size = CGSize(width: 104, height: 104)
        let a = angle * .pi / 180
        core.zRotation = a - .pi / 2
        for i in 0..<5 {
            let along = CGVector(dx: -cos(a), dy: -sin(a)), across = CGVector(dx: -sin(a), dy: cos(a))
            let bed = SKSpriteNode(texture: Self.dot, size: CGSize(width: 10, height: 10)); bed.color = .black; bed.colorBlendFactor = 1; bed.alpha = 0.55; bed.zPosition = 0.1
            let p = SKSpriteNode(texture: Self.dot, size: CGSize(width: 7.5, height: 7.5)); p.colorBlendFactor = 1; p.zPosition = 0.2
            for s in [bed, p] { s.position = CGPoint(x: along.dx * 25, y: along.dy * 25); addChild(s) }
            _ = across; _ = i
            beds.append(bed); pips.append(p)
        }
        axis = (CGVector(dx: -cos(a), dy: -sin(a)), CGVector(dx: -sin(a), dy: cos(a)))
        ring.lineWidth = 4; ring.lineCap = .round; ring.isHidden = true; ring.zPosition = 0.3
        addChild(ring)
    }
    private var axis = (CGVector.zero, CGVector.zero)
    private var laid = -1
    required init?(coder: NSCoder) { fatalError() }

    func step(_ mode: TyGame.Lamp, left: CGFloat, pips n: (need: Int, have: Int), time: CGFloat, dt: CGFloat, thirteenth: Bool) {
        burst = max(0, burst - dt * 2.2)
        let slow = 0.5 + 0.5 * sin(time * 3.2), fast = 0.5 + 0.5 * sin(time * 15)
        var b: CGFloat = 0, c = TyLook.brass
        switch mode {
        case .off: b = 0
        case .lit: b = 0.5 + 0.25 * slow
        case .soon: b = 0.35 + 0.6 * fast; c = TyLook.cream
        case .urgent: b = thirteenth ? 0.6 + 0.3 * slow : 0.55 + 0.45 * fast; c = thirteenth ? TyLook.ice : left > 0 ? TyLook.red : TyLook.green
        case .watched: b = 0.12
        case .vault: b = 0.55 + 0.45 * fast; c = TyLook.ice
        }
        shown += (b - shown) * min(1, dt * 16)
        let v = min(1, shown + burst), col = burst > 0.2 ? (burstColor ?? c) : c
        core.color = col; halo.color = col
        core.alpha = 0.1 + 0.9 * v
        halo.alpha = v * (mode == .urgent || mode == .vault ? 0.8 : 0.4)
        core.setScale(1 + 0.35 * burst)
        if n.need != laid {
            laid = n.need
            for i in 0..<5 {
                let on = i < n.need, off = (CGFloat(i) - CGFloat(n.need - 1) / 2) * 11
                for s in [beds[i], pips[i]] { s.isHidden = !on; s.position = CGPoint(x: axis.0.dx * 25 + axis.1.dx * off, y: axis.0.dy * 25 + axis.1.dy * off) }
            }
        }
        for i in 0..<min(5, n.need) {
            let full = i < n.have
            pips[i].color = full ? TyLook.green : SKColor(white: 0.55, alpha: 1); pips[i].alpha = full ? 1 : 0.35
        }
        if left > 0 {
            ring.isHidden = false; ring.strokeColor = TyLook.red
            if abs(left - ringLeft) > 0.01 {
                ringLeft = left
                let p = CGMutablePath(); p.addArc(center: .zero, radius: 25, startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi * left, clockwise: true); ring.path = p
            }
        } else if !ring.isHidden { ring.isHidden = true }
    }
    func flash(_ c: SKColor?) { burst = 1; burstColor = c }
}
