// Pinball Lab Table 10 (9 to Alive): the floors' look (T10 A1). Each floor has its own palette: a floor colour and
// pattern (marble, carpet, parquet, lino, concrete, tar …) drawn once into a texture, and a wall colour. NtaColumn hands
// them to Neon's engine through NlColumn.cellColors (fill, walls, posts) and NlColumn.cellDecor (the pattern, above the
// engine's grid at −19.8 and under the walls at −19.5). The rooms' own parts (targets, props, the stairs) draw on top.
import SpriteKit
import UIKit

enum NtaArt {
    /// What a cell of the column is.
    enum Kind: Hashable { case lobby, roof, floor(NtaFloor) }

    enum Pattern { case checker(CGFloat), carpet, planks, tiles(CGFloat), speckle, stripes(CGFloat) }

    struct Look {
        let floor: SKColor          // the fill (and the pattern's base)
        let alt: SKColor            // the pattern's second colour
        let wall: SKColor           // walls and post rims
        let pattern: Pattern
    }

    private static func c(_ r: Int, _ g: Int, _ b: Int) -> SKColor {
        SKColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    /// The palettes: mid-dark floors, so the yellow targets, white flippers and silver ball stand out on every one.
    static func look(_ kind: Kind) -> Look {
        switch kind {
        case .lobby: return Look(floor: c(120, 104, 86), alt: c(138, 121, 101), wall: c(245, 220, 170), pattern: .checker(100))  // marble
        case .roof: return Look(floor: c(44, 40, 52), alt: c(66, 60, 74), wall: c(255, 165, 80), pattern: .speckle)             // tar and gravel at dusk
        case .floor(let f):
            switch f {
            case .cubicle: return Look(floor: c(70, 78, 92), alt: c(78, 86, 100), wall: c(230, 215, 180), pattern: .carpet)      // office carpet
            case .server: return Look(floor: c(26, 40, 62), alt: c(40, 58, 86), wall: c(120, 220, 255), pattern: .tiles(60))     // raised floor
            case .conference: return Look(floor: c(92, 62, 42), alt: c(104, 72, 50), wall: c(240, 210, 150), pattern: .planks)   // parquet
            case .breakRoom: return Look(floor: c(40, 96, 96), alt: c(52, 112, 110), wall: c(255, 240, 210), pattern: .checker(50)) // lino
            case .copy: return Look(floor: c(84, 84, 90), alt: c(98, 98, 104), wall: c(255, 200, 120), pattern: .tiles(40))      // grey tile
            case .hr: return Look(floor: c(90, 66, 86), alt: c(100, 74, 96), wall: c(240, 200, 230), pattern: .carpet)           // mauve carpet
            case .mail: return Look(floor: c(90, 90, 86), alt: c(112, 112, 106), wall: c(255, 210, 60), pattern: .speckle)       // concrete, safety yellow
            case .cafeteria: return Look(floor: c(104, 40, 40), alt: c(122, 98, 90), wall: c(255, 240, 220), pattern: .checker(60)) // diner checks
            case .gym: return Look(floor: c(34, 52, 40), alt: c(44, 66, 52), wall: c(170, 255, 120), pattern: .stripes(80))      // rubber mats
            case .exec: return Look(floor: c(86, 24, 34), alt: c(98, 32, 42), wall: c(240, 200, 90), pattern: .carpet)           // burgundy and gold
            }
        }
    }

    /// The column's cells in order (the Lobby, the middle floors, the Roof; nil in `middle` is a Lobby).
    static func kinds(middle: [NtaFloor?], roofOnly: Bool) -> [Kind] {
        roofOnly ? [.roof] : [.lobby] + middle.map { $0.map(Kind.floor) ?? .lobby } + [.roof]
    }

    /// Puts the kind's floor pattern on a cell (NlColumn.cellDecor).
    static func decorate(_ kind: Kind, on cell: SKNode) {
        let art = SKSpriteNode(texture: baked(kind) ?? texture(kind))
        art.anchorPoint = .zero
        art.position = .zero
        art.size = NlCellLayout.cellSize
        art.zPosition = -19.7
        art.name = "ntaFloorArt"
        cell.addChild(art)
    }

    private static var cache: [Kind: SKTexture] = [:]

    /// T10 F1 (full art): the floor's baked picture, nta_floor_<kind>.jpg (tools/nta_art_render.py: the floor, its
    /// printed props and every wall drawn as a solid rail, from the floor's real shapes), if it's in the bundle.
    private static var bakedCache: [Kind: SKTexture] = [:]
    static func key(_ kind: Kind) -> String {
        switch kind {
        case .lobby: return "lobby"
        case .roof: return "roof"
        case .floor(let f): return f.rawValue
        }
    }
    private static func baked(_ kind: Kind) -> SKTexture? {
        if let t = bakedCache[kind] { return t }
        guard let image = UIImage(named: "nta_floor_\(key(kind)).jpg") else { return nil }
        let t = SKTexture(image: image)
        bakedCache[kind] = t
        return t
    }

    /// The pattern drawn once per kind (600 × 1060 at 1×, clipped to the cell's outline), then shared.
    private static func texture(_ kind: Kind) -> SKTexture {
        if let t = cache[kind] { return t }
        let look = look(kind)
        let size = NlCellLayout.cellSize, H = size.height
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            let outline = CGMutablePath()
            outline.addLines(between: NlCellLayout.outerWall.map { CGPoint(x: $0.x, y: H - $0.y) })   // UIKit's y runs down
            outline.closeSubpath()
            g.addPath(outline)
            g.clip()
            g.setFillColor(look.floor.cgColor)
            g.fill(CGRect(origin: .zero, size: size))
            g.setFillColor(look.alt.cgColor)
            switch look.pattern {
            case .checker(let s):
                for row in 0...Int(H / s) {
                    for col in 0...Int(size.width / s) where (row + col) % 2 == 0 {
                        g.fill(CGRect(x: CGFloat(col) * s, y: CGFloat(row) * s, width: s, height: s))
                    }
                }
            case .carpet:                                   // fine diagonal weave
                g.setStrokeColor(look.alt.cgColor)
                g.setLineWidth(6)
                for k in stride(from: -H, through: size.width, by: 14) {
                    g.move(to: CGPoint(x: k, y: 0)); g.addLine(to: CGPoint(x: k + H, y: H))
                }
                g.strokePath()
            case .planks:                                   // rows of boards, seams staggered
                g.setStrokeColor(look.alt.cgColor)
                g.setLineWidth(3)
                for (i, y) in stride(from: CGFloat(0), through: H, by: 36).enumerated() {
                    g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: size.width, y: y))
                    for x in stride(from: CGFloat(i % 2 == 0 ? 0 : 90), through: size.width, by: 180) {
                        g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x, y: y + 36))
                    }
                }
                g.strokePath()
            case .tiles(let s):                             // grout lines
                g.setStrokeColor(look.alt.cgColor)
                g.setLineWidth(3)
                for x in stride(from: CGFloat(0), through: size.width, by: s) {
                    g.move(to: CGPoint(x: x, y: 0)); g.addLine(to: CGPoint(x: x, y: H))
                }
                for y in stride(from: CGFloat(0), through: H, by: s) {
                    g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: size.width, y: y))
                }
                g.strokePath()
            case .speckle:                                  // gravel / concrete: the same specks every time
                var seed: UInt32 = 12345
                func next() -> CGFloat { seed = seed &* 1_664_525 &+ 1_013_904_223; return CGFloat(seed >> 8) / CGFloat(1 << 24) }
                for _ in 0..<9000 {
                    let r = 1 + next() * 2
                    g.fillEllipse(in: CGRect(x: next() * size.width, y: next() * H, width: r, height: r))
                }
            case .stripes(let s):
                for x in stride(from: CGFloat(0), through: size.width, by: s * 2) {
                    g.fill(CGRect(x: x, y: 0, width: s, height: H))
                }
            }
        }
        let t = SKTexture(image: image)
        cache[kind] = t
        return t
    }
}

/// T10 F1 (full art): the zombies' faces. Every zombie a room draws (the Lobby's GARY and PAM, the conga line, the
/// meeting, the cafeteria queue) keeps its own node, physics and motion; this puts a drawn office zombie on top
/// (nta_zombie_0…5.png, tools/nta_zombie_render.py) and takes off the grey-box eyes, ties and trays.
enum NtaZombieArt {
    static func dress(_ node: SKShapeNode, size: CGFloat, variant: Int) {
        node.removeAllChildren()
        node.fillColor = .clear
        node.strokeColor = .clear
        let face = SKSpriteNode(imageNamed: "nta_zombie_\(((variant % 6) + 6) % 6)")
        face.size = CGSize(width: size, height: size)
        face.zPosition = 0.5
        face.name = "ntaZombieFace"
        node.addChild(face)
    }
}
