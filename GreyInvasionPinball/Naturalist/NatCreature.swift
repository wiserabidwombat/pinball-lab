// Pinball Lab Table 11 (The Naturalist): the creatures on the table. They have no physics body: the ball passes through
// and the scene measures how near it came, so a creature in front of a lane never blocks the shot behind it.
// Each kind of creature moves in its own way (Creature.move.kind in nat_roster.json).
import SpriteKit
import Foundation

/// Where creatures roam: in front of their habitat's lane, or on the pond.
struct NatRange {
    let box: CGRect
    /// A closed path to swim along, for the pond.
    var loop: [CGPoint] = []

    static func home(_ h: Habitat) -> NatRange {
        switch h {
        case .sky: return NatRange(box: CGRect(x: 95, y: 675, width: 400, height: 65))
        case .cave: return NatRange(box: CGRect(x: 135, y: 650, width: 125, height: 120))
        case .grove: return NatRange(box: CGRect(x: 405, y: 610, width: 125, height: 130))
        case .pond: return NatRange(box: CGRect(x: 130, y: 1125, width: 190, height: 90), loop: NatStationLayout.deckSwim)
        }
    }
    func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: box.minX + box.width * u, y: box.minY + box.height * v) }
    func along(_ f: CGFloat) -> CGPoint {
        guard loop.count > 2 else { return at(0.5 + 0.5 * cos(f * 2 * .pi), 0.5 + 0.5 * sin(f * 2 * .pi)) }
        let n = loop.count - 1, g = (f - f.rounded(.down)) * CGFloat(n), i = min(Int(g), n - 1), k = g - CGFloat(i)
        return CGPoint(x: loop[i].x + (loop[i + 1].x - loop[i].x) * k, y: loop[i].y + (loop[i + 1].y - loop[i].y) * k)
    }
}

/// How a creature stands at one moment.
struct NatStance {
    var at: CGPoint
    var lift: CGFloat = 0
    var tilt: CGFloat = 0
    var alpha: CGFloat = 1
    /// Out of sight or in its shell: the ball goes by.
    var canBeHit = true
    /// The heron's beak is up: it bats the ball away.
    var strikes = false
    var stretch: CGFloat = 1
}

enum NatMotion {
    /// A number from 0 to 1 that stays the same for the same step and creature.
    private static func roll(_ i: Int, _ seed: Int) -> CGFloat {
        let x = sin(Double(i) * 127.1 + Double(seed) * 311.7) * 43758.5453
        return CGFloat(x - x.rounded(.down))
    }
    private static func ease(_ x: CGFloat) -> CGFloat { let k = min(max(x, 0), 1); return k * k * (3 - 2 * k) }

    static func stance(_ kind: String, _ time: TimeInterval, in r: NatRange, seed: Int, stirred: TimeInterval) -> NatStance {
        let t = CGFloat(time)
        /// Moves between random places: `stay` seconds at each, `go` seconds on the way.
        func between(stay: CGFloat, go: CGFloat) -> (CGPoint, CGFloat) {
            let whole = stay + go, i = Int(t / whole), f = t - CGFloat(i) * whole
            let a = r.at(roll(i, seed), roll(i, seed + 7)), b = r.at(roll(i + 1, seed), roll(i + 1, seed + 7))
            let k = ease((f - stay) / go)
            return (CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k), k)
        }
        let breath = 1 + 0.025 * sin(t * 3)
        switch kind {
        case "hop":
            let (p, k) = between(stay: 1.2, go: 0.45)
            return NatStance(at: p, lift: 30 * sin(k * .pi), stretch: breath)
        case "hide", "crawl":
            let f = t * (kind == "hide" ? 0.045 : 0.03) + roll(1, seed)
            return NatStance(at: r.along(f), tilt: 0.03 * sin(t * 4), stretch: breath)
        case "shimmer":
            return NatStance(at: r.along(t * 0.07), alpha: 0.45 + 0.4 * sin(t * 1.7), stretch: breath)
        case "strike":
            let i = Int(t / 3.4), f = t - CGFloat(i) * 3.4, up = f > 2.1
            return NatStance(at: r.at(0.2 + 0.6 * roll(i, seed), 0.45), tilt: up ? -0.22 * ease((f - 2.1) * 5) : 0.05 * sin(t * 2), strikes: up)
        case "swim":
            return NatStance(at: r.along(t * 0.11), tilt: 0.10 * sin(t * 3))
        case "swoop":
            return NatStance(at: r.at(0.5 + 0.5 * sin(t * 1.5), 0.5 + 0.5 * sin(t * 3)), tilt: -0.25 * cos(t * 1.5), stretch: 1 + 0.06 * sin(t * 14))
        case "scuttle":
            let (p, k) = between(stay: 1.1, go: 0.9)
            return NatStance(at: p, tilt: k > 0 && k < 1 ? 0.07 * sin(t * 26) : 0, stretch: breath)
        case "burrow":
            let i = Int(t / 3), f = t - CGFloat(i) * 3, up = min(ease(f * 4), ease((2.4 - f) * 4))
            return NatStance(at: r.at([0.1, 0.5, 0.9][Int(roll(i, seed) * 2.99)], 0.3 + 0.5 * roll(i, seed + 3)), alpha: up, canBeHit: up > 0.5, stretch: 0.3 + 0.7 * up)
        case "still":
            return NatStance(at: r.at(0.5, 0.45), tilt: 0.05 * sin(t * 1.6), stretch: 1 + 0.05 * sin(t * 3))
        case "shy":
            // it feels the mushrooms shake: out for a while after a hit on one, and for a moment now and then
            let f = t.truncatingRemainder(dividingBy: 7), out = max(min(ease((f - 3) * 2), ease((7 - f) * 2)), CGFloat(min(1, max(0, stirred))))
            return NatStance(at: r.at(0.5 + 0.3 * sin(t * 0.7), 0.5), alpha: 0.12 + 0.88 * out, canBeHit: out > 0.5, stretch: breath)
        case "dash":
            let (p, k) = between(stay: 0.9, go: 0.32)
            return NatStance(at: p, lift: 8 * abs(sin(k * 2 * .pi)), stretch: breath)
        case "sidestep":
            let (p, k) = between(stay: 0.75, go: 0.25)
            return NatStance(at: CGPoint(x: p.x, y: r.at(0, 0.5).y), lift: 16 * sin(k * .pi), stretch: breath)
        case "flutter":
            return NatStance(at: r.at(0.5 + 0.35 * sin(t * 1.1) + 0.15 * sin(t * 3.7), 0.5 + 0.35 * cos(t * 1.4) + 0.15 * sin(t * 5.1)), tilt: 0.12 * sin(t * 2.3), stretch: 1 + 0.08 * sin(t * 11))
        case "circle":
            return NatStance(at: r.at(0.5 + 0.42 * cos(t * 2.2), 0.5 + 0.42 * sin(t * 2.2)), tilt: 0.1 * sin(t * 9))
        case "race":
            return NatStance(at: r.at(0.5 - 0.5 * cos(t * 1.25), 0.5 + 0.4 * sin(t * 2.9)), tilt: 0.12 * sin(t * 1.25))
        case "glide":
            return NatStance(at: r.at(0.5 - 0.42 * cos(t * 0.62), 0.5 + 0.35 * sin(t * 1.2)), tilt: 0.08 * sin(t * 0.62))
        case "ledge":
            let (p, k) = between(stay: 3, go: 0.6)
            return NatStance(at: p, lift: 20 * sin(k * .pi), tilt: 0.06 * sin(t * 2), stretch: breath)
        case "pivot":
            let (p, _) = between(stay: 4, go: 1.2)
            return NatStance(at: p, tilt: 0.22 * sin(t * 0.9))
        case "quick":
            let (p, k) = between(stay: 0.55, go: 0.3)
            return NatStance(at: p, lift: 12 * sin(k * .pi), stretch: 1 + 0.06 * sin(t * 13))
        default:
            return NatStance(at: r.at(0.5, 0.5))
        }
    }
}

/// One creature on the table: a cut-out drawing standing on the page.
final class NatCreatureNode: SKNode {
    let creature: Creature
    let isOnPond: Bool
    /// The one being chased (the rest are a multiball's crowd).
    let isQuarry: Bool
    private let range: NatRange
    private let seed: Int
    private let picture: SKSpriteNode
    private let shade: SKSpriteNode
    private let stars = SKNode()
    private var pips: [SKSpriteNode] = []
    private let ring: SKSpriteNode?
    private var time: TimeInterval = 0
    private(set) var stance: NatStance
    private(set) var isLeaving = false
    var isStunned = false { didSet { if isStunned != oldValue { stars.isHidden = !isStunned } } }
    /// The turtle sits in its shell until then.
    private var shellUntil: TimeInterval = 0
    private var missUntil: TimeInterval = 0
    private var flash: CGFloat = 0
    private var stirred: TimeInterval = 0
    /// A crowd that is passing through walks this fast (points a second), or stays if 0.
    private let march: CGFloat
    static let height: CGFloat = 92

    init(_ c: Creature, isQuarry: Bool, range: NatRange? = nil, onPond: Bool? = nil, seed: Int = .random(in: 0...999), march: CGFloat = 0) {
        creature = c
        self.isQuarry = isQuarry
        isOnPond = onPond ?? (c.habitat == .pond)
        self.range = range ?? .home(c.habitat)
        self.seed = seed
        self.march = march
        stance = NatMotion.stance(c.move.kind, 0, in: self.range, seed: seed, stirred: 0)
        let tex = SKTexture(imageNamed: "nat_c_\(c.id)")
        let size = tex.size(), wide = size.width / max(size.height, 1)              // long creatures and tall ones take up the same room
        let h = Self.height * 1.1 * CGFloat(c.move.size) * (isQuarry ? 1 : 0.82) / max(0.7, wide.squareRoot())
        picture = SKSpriteNode(texture: tex, size: CGSize(width: h * wide, height: h))
        picture.anchorPoint = CGPoint(x: 0.5, y: 0.35)
        shade = SKSpriteNode(imageNamed: "nat_shade")
        shade.size = CGSize(width: picture.size.width * 0.8, height: h * 0.28)
        shade.position.y = -h * 0.33
        shade.zPosition = -1
        if isQuarry {
            let r = SKSpriteNode(imageNamed: "nat_ring")
            r.size = CGSize(width: h * 1.25, height: h * 1.25)
            r.zPosition = -0.5
            r.position.y = h * 0.12
            ring = r
        } else { ring = nil }
        super.init()
        zPosition = isOnPond ? 19 : 11
        addChild(shade)
        if let ring { addChild(ring) }
        addChild(picture)
        for i in 0..<3 {
            let s = SKSpriteNode(imageNamed: "nat_star")
            s.size = CGSize(width: 17, height: 17)
            s.name = "\(i)"
            stars.addChild(s)
        }
        stars.position.y = h * 0.62
        stars.zPosition = 1
        stars.isHidden = true
        addChild(stars)
        position = stance.at
        setScale(0.01)
        run(.sequence([.scale(to: 1.15, duration: 0.18), .scale(to: 1, duration: 0.12)]))
    }
    required init?(coder: NSCoder) { fatalError() }

    /// How near the ball has to come.
    var reach: CGFloat { NatTableLayout.creatureReach * (0.65 + 0.35 * CGFloat(creature.move.size)) }
    var middle: CGPoint { CGPoint(x: position.x, y: position.y + 8) }
    var canBeHit: Bool { !isLeaving && !isStunned && stance.canBeHit && time > shellUntil && time > missUntil && time > 0.25 }

    /// Red dots over its head: how many hits are left.
    func show(hitsLeft: Int) {
        while pips.count > max(0, hitsLeft) { pips.removeLast().removeFromParent() }
        while pips.count < hitsLeft {
            let p = SKSpriteNode(imageNamed: "nat_pip")
            p.size = CGSize(width: 13, height: 13)
            p.zPosition = 1
            addChild(p); pips.append(p)
        }
        for (i, p) in pips.enumerated() { p.position = CGPoint(x: (CGFloat(i) - CGFloat(pips.count - 1) / 2) * 15, y: picture.size.height * 0.74) }
    }
    func struck() {
        flash = 1
        missUntil = time + 0.35
        if creature.move.kind == "hide" { shellUntil = time + 1.6 }
    }
    /// The heron parried: no hit, but it can't parry again at once.
    func parried() { missUntil = time + 0.4 }
    func stir() { stirred = 6 }

    /// True once a passing creature has left the table.
    @discardableResult
    func step(_ dt: TimeInterval) -> Bool {
        guard !isLeaving else { return false }
        let was = position
        if stirred > 0 { stirred -= dt }
        if isStunned {
            time += dt * 0.3
            picture.zRotation += (1.45 - picture.zRotation) * CGFloat(min(1, dt * 9))
            for s in stars.children { let a = CGFloat(time * 9) + CGFloat(Int(s.name!)!) * 2.1; s.position = CGPoint(x: cos(a) * 24, y: sin(a) * 8) }
        } else {
            time += dt
            let slow = time < shellUntil
            if march != 0 {
                stance = NatStance(at: CGPoint(x: range.box.minX + march * CGFloat(time), y: range.box.minY + 12 * sin(CGFloat(time) * 1.3 + CGFloat(seed))),
                                   lift: 7 * abs(sin(CGFloat(time) * 7 + CGFloat(seed))), tilt: 0.05 * sin(CGFloat(time) * 7))
            } else {
                stance = NatMotion.stance(creature.move.kind, time, in: range, seed: seed, stirred: stirred)
            }
            let k = CGFloat(min(1, dt * (slow ? 1 : 14)))
            position.x += (stance.at.x - position.x) * k
            position.y += (stance.at.y - position.y) * k
            picture.zRotation += (stance.tilt - picture.zRotation) * CGFloat(min(1, dt * 14))
            picture.position.y = stance.lift
            picture.yScale = slow ? 0.72 : stance.stretch
            alpha += (stance.alpha - alpha) * CGFloat(min(1, dt * 12))
            let vx = position.x - was.x                       // the drawings face left
            if abs(vx) > 0.15 { picture.xScale = vx > 0 ? -1 : 1 }
        }
        if flash > 0 { flash = max(0, flash - CGFloat(dt) * 5) }
        picture.color = .white
        picture.colorBlendFactor = flash * 0.7
        if let ring { ring.zRotation += CGFloat(dt) * 0.8; ring.alpha = isStunned ? 1 : 0.65 }
        return march != 0 && position.x > NatStationLayout.wallRightX + 30 && march > 0 || march < 0 && position.x < -30
    }

    /// Gone: into the net (`to` is where), or away.
    func leave(to p: CGPoint? = nil) {
        guard !isLeaving else { return }
        isLeaving = true
        stars.isHidden = true
        ring?.isHidden = true
        pips.forEach { $0.isHidden = true }
        if let p {
            zPosition = 40
            run(.sequence([.group([.move(to: p, duration: 0.45), .scale(to: 0.25, duration: 0.45)]), .removeFromParent()]))
        } else {
            run(.sequence([.group([.fadeOut(withDuration: 0.35), .scale(to: 0.6, duration: 0.35)]), .removeFromParent()]))
        }
    }
}
