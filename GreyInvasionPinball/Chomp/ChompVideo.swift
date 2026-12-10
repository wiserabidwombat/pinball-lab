// Pinball Lab Table 07 (CHOMP!), M6 v16: REVENGE OF KEVIN — the video mode (the plan: "the 8-bit mode where you play
// Kevin, picking off pool floats"; the real table's Shark Hunter harpoon video mode).
// The table freezes; an 8-bit pool is drawn over it (a child of the camera, in screen points). The flipper buttons swim
// Kevin left and right along the bottom; pool floats and flamingos drift down to be chomped; lifeguard buoys cost a
// life (three lives); an extra-ball icon floats down once (the plan: "the video mode icon").
// Rules from the Jaws rulesheet (code 1.01): "harpoon video mode with 2x scoring after 5000 points"; "final award is
// 3000 x video score, not multiplied by Machete". Not given (p): the length (30 s), what scores (float 100, flamingo
// 250), the speeds, when the icon appears (12 s).
import SpriteKit

@MainActor
final class ChompVideo: SKNode {
    struct Result { let videoScore: Int; let award: Int; let extraBall: Bool }

    #if DEBUG
    /// M6 v22 (Rules Lab): end on the next step with this score (and the extra ball caught or not).
    func debugEnd(score s: Int, extraBall e: Bool) { score = s; extraBallCaught = e; timeLeft = 0 }
    #endif

    static let seconds: TimeInterval = 30
    static let doubleAfter = 5_000
    static let awardPerPoint = 3_000
    static let floatPoints = 100, flamingoPoints = 250
    static let fieldW: CGFloat = 300, fieldH: CGFloat = 380
    static let px: CGFloat = 6                          // the 8-bit "pixel"

    private enum Kind { case float, flamingo, buoy, extraBall }
    private struct Item { let node: SKNode; let kind: Kind; var y: CGFloat; let x: CGFloat; let speed: CGFloat }

    private let kevin = SKNode()
    private var kevinX: CGFloat = 0
    private var items: [Item] = []
    private var spawnIn: TimeInterval = 0.4
    private(set) var timeLeft: TimeInterval = seconds
    private(set) var score = 0
    private(set) var lives = 3
    private var extraBallSpawned = false
    private var extraBallCaught = false
    private var chompUntil: TimeInterval = 0
    private var clock: TimeInterval = 0
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let infoLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let jaw = SKShapeNode()

    override init() {
        super.init()
        zPosition = 500
        let back = SKShapeNode(rectOf: CGSize(width: Self.fieldW + 24, height: Self.fieldH + 84), cornerRadius: 10)
        back.fillColor = SKColor(white: 0.04, alpha: 0.96)
        back.strokeColor = SKColor(red: 0.30, green: 0.85, blue: 1.0, alpha: 1)
        back.lineWidth = 3
        back.position = CGPoint(x: 0, y: 18)
        addChild(back)
        let pool = SKShapeNode(rectOf: CGSize(width: Self.fieldW, height: Self.fieldH))
        pool.fillColor = SKColor(red: 0.05, green: 0.35, blue: 0.70, alpha: 1)
        pool.strokeColor = .clear
        addChild(pool)
        for i in 0..<6 {                                   // lane ropes
            let rope = SKShapeNode(rectOf: CGSize(width: Self.fieldW, height: 2))
            rope.fillColor = SKColor(red: 0.95, green: 0.95, blue: 0.4, alpha: 0.35)
            rope.strokeColor = .clear
            rope.position = CGPoint(x: 0, y: -Self.fieldH / 2 + CGFloat(i + 1) * Self.fieldH / 7)
            addChild(rope)
        }
        for (label, y) in [(scoreLabel, Self.fieldH / 2 + 30), (infoLabel, Self.fieldH / 2 + 10)] {
            label.fontSize = 15
            label.fontColor = .white
            label.horizontalAlignmentMode = .center
            label.position = CGPoint(x: 0, y: y)
            addChild(label)
        }
        scoreLabel.text = "REVENGE OF KEVIN"
        buildKevin()
        kevin.position = CGPoint(x: 0, y: -Self.fieldH / 2 + 28)
        addChild(kevin)
        updateLabels()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Pixel art from rows of characters ("#" = the colour, "." = empty), centred on the node.
    private static func pixels(_ rows: [String], color: SKColor, extra: [Character: SKColor] = [:]) -> SKNode {
        let n = SKNode()
        let h = CGFloat(rows.count), w = CGFloat(rows.map(\.count).max() ?? 0)
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch != "." {
                let sq = SKShapeNode(rectOf: CGSize(width: px, height: px))
                sq.fillColor = ch == "#" ? color : (extra[ch] ?? color)
                sq.strokeColor = .clear
                sq.position = CGPoint(x: (CGFloat(c) - w / 2 + 0.5) * px, y: (h / 2 - CGFloat(r) - 0.5) * px)
                n.addChild(sq)
            }
        }
        return n
    }

    private func buildKevin() {
        let grey = SKColor(red: 0.62, green: 0.66, blue: 0.72, alpha: 1)
        let body = Self.pixels(["....#....",
                                "...###...",
                                ".#######.",
                                "#########",
                                "#w#####w#",
                                ".#######.",
                                "...#.#..."], color: grey, extra: ["w": .white])
        kevin.addChild(body)
        jaw.path = CGPath(rect: CGRect(x: -2 * Self.px, y: 2.5 * Self.px, width: 4 * Self.px, height: Self.px), transform: nil)
        jaw.fillColor = SKColor(red: 0.9, green: 0.2, blue: 0.25, alpha: 1)
        jaw.strokeColor = .clear
        jaw.isHidden = true
        kevin.addChild(jaw)
    }

    private func makeItem(_ kind: Kind) -> SKNode {
        switch kind {
        case .float:
            let c = [SKColor.systemPink, .systemYellow, .systemGreen, .systemOrange].randomElement()!
            return Self.pixels([".###.", "##.##", "##.##", ".###."], color: c)
        case .flamingo:
            return Self.pixels(["..##", "..#.", "####", ".##.", ".#.."], color: SKColor(red: 1, green: 0.45, blue: 0.7, alpha: 1))
        case .buoy:
            return Self.pixels([".rwr.", "w...w", "r...r", "w...w", ".rwr."], color: .white,
                               extra: ["r": SKColor(red: 0.95, green: 0.15, blue: 0.15, alpha: 1), "w": .white])
        case .extraBall:
            let n = Self.pixels([".###.", "#####", "#####", ".###."], color: SKColor(white: 0.85, alpha: 1))
            let l = SKLabelNode(fontNamed: "Menlo-Bold")
            l.text = "EB"; l.fontSize = 9; l.fontColor = .black; l.verticalAlignmentMode = .center
            n.addChild(l)
            return n
        }
    }

    private func spawn() {
        var kind: Kind = [.float, .float, .float, .flamingo, .buoy, .buoy].randomElement()!
        if !extraBallSpawned, Self.seconds - timeLeft >= 12 { kind = .extraBall; extraBallSpawned = true }
        let x = CGFloat.random(in: -Self.fieldW / 2 + 20 ... Self.fieldW / 2 - 20)
        let node = makeItem(kind)
        let y = Self.fieldH / 2 - 10
        node.position = CGPoint(x: x, y: y)
        addChild(node)
        let speed = CGFloat.random(in: 90...160) * (kind == .buoy ? 1.15 : 1)
        items.append(Item(node: node, kind: kind, y: y, x: x, speed: speed))
    }

    /// One frame; returns the result once it's over.
    func step(dt: TimeInterval, left: Bool, right: Bool) -> Result? {
        clock += dt
        timeLeft -= dt
        let dir: CGFloat = (right ? 1 : 0) - (left ? 1 : 0)
        kevinX = min(Self.fieldW / 2 - 28, max(-Self.fieldW / 2 + 28, kevinX + dir * 260 * CGFloat(dt)))
        kevin.position.x = kevinX
        jaw.isHidden = clock >= chompUntil
        spawnIn -= dt
        if spawnIn <= 0 { spawnIn = 0.55; spawn() }
        let kevinY = kevin.position.y
        var keep: [Item] = []
        for var it in items {
            it.y -= it.speed * CGFloat(dt)
            it.node.position.y = it.y
            if abs(it.y - kevinY) < 26, abs(it.x - kevinX) < 30 {
                it.node.removeFromParent()
                chompUntil = clock + 0.15
                switch it.kind {
                case .float: score += Self.floatPoints * (score >= Self.doubleAfter ? 2 : 1)
                case .flamingo: score += Self.flamingoPoints * (score >= Self.doubleAfter ? 2 : 1)
                case .buoy: lives -= 1
                case .extraBall: extraBallCaught = true
                }
                continue
            }
            if it.y < -Self.fieldH / 2 { it.node.removeFromParent(); continue }
            keep.append(it)
        }
        items = keep
        updateLabels()
        guard timeLeft <= 0 || lives <= 0 else { return nil }
        return Result(videoScore: score, award: score * Self.awardPerPoint, extraBall: extraBallCaught)
    }

    private func updateLabels() {
        let x2 = score >= Self.doubleAfter ? " · 2X" : ""
        infoLabel.text = "SCORE \(score)\(x2) · \(max(0, Int(timeLeft.rounded(.up))))s · " + String(repeating: "♥", count: max(0, lives))
    }
}
