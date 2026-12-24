// Table Y: the crew. Every minute you play is written down sixty times a second, with everything the ball hit and when.
// From then on that ball is one of the crew: it does exactly the same again, every minute, until the night is over.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

enum TyDeed: Equatable { case shot(TyShot), gear(Int), sling(Bool), lane(Int), spin }

struct TyEvent { let at: Double; let deed: TyDeed; let place: CGPoint }

/// One recorded minute.
final class TyTake {
    static let rate = 60.0
    let who: Int
    private(set) var track: [SIMD3<Float>] = []                  // x, y, height
    private(set) var events: [TyEvent] = []
    var next = 0                                                 // the next event to happen, while it plays
    var length: Double { Double(track.count) / Self.rate }
    init(who: Int) { self.who = who; track.reserveCapacity(3700) }

    func write(_ p: CGPoint, height: CGFloat, at t: Double) {
        let v = SIMD3<Float>(Float(p.x), Float(p.y), Float(height))
        while Double(track.count) / Self.rate <= t { track.append(v) }
    }
    func write(_ d: TyDeed, at t: Double, place: CGPoint) { events.append(TyEvent(at: t, deed: d, place: place)) }

    func sample(at t: Double) -> (CGPoint, CGFloat)? {
        guard t >= 0, let last = track.last else { return nil }
        let f = t * Self.rate, i = Int(f)
        guard i < track.count - 1 else { return t < length + 0.05 ? (CGPoint(x: CGFloat(last.x), y: CGFloat(last.y)), CGFloat(last.z)) : nil }
        var a = track[i]
        let b = track[i + 1]
        if abs(a.x - b.x) + abs(a.y - b.y) < 80 { a += (b - a) * Float(f - Double(i)) }   // a jump (a kick-out) isn't a glide
        return (CGPoint(x: CGFloat(a.x), y: CGFloat(a.y)), CGFloat(a.z))
    }
    /// The next time from `t` on that this thief makes one of these shots.
    func nextShot(_ rooms: Set<TyShot>, from t: Double) -> (TyShot, Double)? {
        for e in events where e.at >= t { if case .shot(let s) = e.deed, rooms.contains(s) { return (s, e.at) } }
        return nil
    }
}

/// How one of the crew looks: a ball of coloured light with a tail made from where it really was.
final class TyGhost: SKNode {
    static let colors: [SKColor] = [
        SKColor(red: 0.35, green: 0.90, blue: 0.85, alpha: 1), SKColor(red: 1.00, green: 0.58, blue: 0.40, alpha: 1),
        SKColor(red: 0.76, green: 0.62, blue: 1.00, alpha: 1), SKColor(red: 0.98, green: 0.84, blue: 0.36, alpha: 1),
        SKColor(red: 1.00, green: 0.50, blue: 0.66, alpha: 1), SKColor(red: 0.55, green: 0.76, blue: 1.00, alpha: 1),
        SKColor(red: 0.66, green: 0.92, blue: 0.45, alpha: 1), SKColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 1)]
    static func color(_ who: Int) -> SKColor { colors[who % colors.count] }

    let take: TyTake
    private let halo = SKSpriteNode(imageNamed: "spark"), core: SKSpriteNode, rim: SKSpriteNode
    private var tail: [SKSpriteNode] = []
    private var flash: CGFloat = 0
    /// Counted a handshake with this one already this minute.
    var greeted = false
    private static let ringTexture: SKTexture = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96))
        return SKTexture(image: r.image { c in
            UIColor.white.setStroke(); c.cgContext.setLineWidth(6); c.cgContext.strokeEllipse(in: CGRect(x: 6, y: 6, width: 84, height: 84))
        })
    }()
    init(take: TyTake) {
        self.take = take
        let c = Self.color(take.who), r = TyTableLayout.ballRadius
        core = SKSpriteNode(imageNamed: "ball"); core.size = CGSize(width: r * 2, height: r * 2)
        rim = SKSpriteNode(texture: Self.ringTexture, size: CGSize(width: r * 2.12, height: r * 2.12))
        super.init()
        core.color = c; core.colorBlendFactor = 0.75; core.alpha = 0.68
        rim.color = c; rim.colorBlendFactor = 1; rim.blendMode = .add; rim.alpha = 0.8
        halo.size = CGSize(width: 78, height: 78); halo.color = c; halo.colorBlendFactor = 1; halo.blendMode = .add; halo.alpha = 0.5
        for i in 0..<7 {
            let s = SKSpriteNode(imageNamed: "spark"), k = 1 - CGFloat(i) / 8
            s.size = CGSize(width: 30 * k, height: 30 * k); s.color = c; s.colorBlendFactor = 1; s.blendMode = .add; s.alpha = 0.34 * k; s.zPosition = -1
            addChild(s); tail.append(s)
        }
        addChild(halo); addChild(core); addChild(rim)
        zPosition = 9
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Puts it where it was at `t`. `back`: the watch is rewinding, so the tail points the other way.
    func show(at t: Double, dt: CGFloat, back: Bool = false, strong: Bool = false) {
        flash = max(0, flash - dt * 3)
        guard let (p, h) = take.sample(at: t) else {
            if alpha > 0 { alpha = max(0, alpha - dt * 3) }
            return
        }
        alpha = min(1, alpha + dt * 6)
        zPosition = h > 3 ? 29 : 9
        position = CGPoint(x: p.x, y: p.y + (TyTableLayout.ballRadius + h) * TyTableLayout.oblique)
        let far = strong ? 0.042 : 0.024
        for (i, s) in tail.enumerated() {
            let u = t + (back ? 1 : -1) * far * Double(i + 1)
            if let (q, g) = take.sample(at: u), hypot(q.x - p.x, q.y - p.y) < 420 {
                s.isHidden = false
                s.position = CGPoint(x: q.x - p.x, y: q.y - p.y + (g - h) * TyTableLayout.oblique)
            } else { s.isHidden = true }
        }
        halo.alpha = (strong ? 0.6 : 0.5) + 0.5 * flash
        core.alpha = (strong ? 0.8 : 0.68) + 0.3 * flash
        halo.setScale(1 + 0.8 * flash)
    }
    func glint() { flash = 1 }
}
