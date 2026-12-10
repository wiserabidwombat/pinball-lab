// Pinball Lab Table 12 (Kaiju Protocol), Phase 3: Physical Cabinet Art Blades, Apron Cards & Playfield Glass.
// Frames the 600x1300 playfield with side-wall art blades, brushed-metal side rails, lower lockdown bar,
// authentic pinball instruction/score cards on the apron, and an ultra-subtle parallax tempered glass sheen.
import SpriteKit
import UIKit
import CoreGraphics

@MainActor
final class KaijuCabinet: SKNode {
    /// Toggleable tempered playfield glass reflection (subtle diagonal ceiling glare at height 58 pt).
    var glassEnabled: Bool = true {
        didSet { glassSprite.isHidden = !glassEnabled }
    }

    let leftBladeHolder = SKNode()
    let rightBladeHolder = SKNode()
    let glassHolder = SKNode()
    private let glassSprite: SKSpriteNode

    override init() {
        glassSprite = SKSpriteNode(texture: Self.makeGlassTexture(), size: CGSize(width: 640, height: 1340))
        glassSprite.blendMode = .add
        glassSprite.alpha = 0.08
        super.init()
        buildCabinetFrame()
        buildApronCards()
        buildGlassLayer()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    /// Registers the cabinet art blades and tempered glass layer with KaijuParallax for authentic 3D cabinet depth.
    func registerParallax(_ parallax: KaijuParallax) {
        parallax.add(leftBladeHolder, anchor: CGPoint(x: 0, y: 650), height: 22, maxShift: 12)
        parallax.add(rightBladeHolder, anchor: CGPoint(x: 600, y: 650), height: 22, maxShift: 12)
        parallax.add(glassHolder, anchor: CGPoint(x: 300, y: 650), height: 58, maxShift: 26)
    }

    private func buildCabinetFrame() {
        let bladeTex = Self.makeArtBladeTexture()

        // Left cabinet inner art blade (x = -28..0)
        let leftAnchor = SKNode()
        leftAnchor.position = CGPoint(x: -14, y: 650)
        leftAnchor.zPosition = 68
        let leftBlade = SKSpriteNode(texture: bladeTex, size: CGSize(width: 28, height: 1320))
        leftBladeHolder.addChild(leftBlade)
        leftAnchor.addChild(leftBladeHolder)
        addChild(leftAnchor)

        // Right cabinet inner art blade (x = 600..628, mirrored)
        let rightAnchor = SKNode()
        rightAnchor.position = CGPoint(x: 614, y: 650)
        rightAnchor.zPosition = 68
        let rightBlade = SKSpriteNode(texture: bladeTex, size: CGSize(width: 28, height: 1320))
        rightBlade.xScale = -1
        rightBladeHolder.addChild(rightBlade)
        rightAnchor.addChild(rightBladeHolder)
        addChild(rightAnchor)

        // Outer brushed-black anodized side rails + top backbox trim + lower stainless lockdown bar
        let railColor = SKColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)
        let railStroke = SKColor(red: 0.34, green: 0.40, blue: 0.50, alpha: 0.85)

        for x in [-32.0, 632.0] as [CGFloat] {
            let rail = SKShapeNode(rectOf: CGSize(width: 10, height: 1356))
            rail.position = CGPoint(x: x, y: 650)
            rail.fillColor = railColor
            rail.strokeColor = railStroke
            rail.lineWidth = 1.2
            rail.zPosition = 72
            addChild(rail)
        }

        // Bottom brushed-steel lockdown bar (y = -28..0)
        let lockdown = SKSpriteNode(texture: Self.makeLockdownBarTexture(), size: CGSize(width: 676, height: 28))
        lockdown.position = CGPoint(x: 300, y: -14)
        lockdown.zPosition = 74
        addChild(lockdown)
    }

    private func buildApronCards() {
        let leftCard = SKSpriteNode(texture: Self.makeApronCardTexture(
            title: "KAIJU PROTOCOL",
            subtitle: "TOKYO DEFENSE · 3-BALL",
            lines: [
                "• COLLAPSE TOWERS → SUBWAY",
                "• HIT CORE → KAIJU BOSSES",
                "• POWER GRID → HEX-SHIELD",
            ],
            accent: UIColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 1)
        ), size: CGSize(width: 146, height: 68))
        leftCard.position = CGPoint(x: 112, y: 64)
        leftCard.zRotation = -0.14
        leftCard.zPosition = 6
        addChild(leftCard)

        let rightCard = SKSpriteNode(texture: Self.makeApronCardTexture(
            title: "OMEGA WIZARD",
            subtitle: "4-BALL FINAL STAND",
            lines: [
                "• SUBWAY RAMP → EVAC MB",
                "• MECHA RAMP → 3-BALL MB",
                "• DEFEAT 3 BOSSES → OMEGA",
            ],
            accent: UIColor(red: 1.0, green: 0.86, blue: 0.22, alpha: 1)
        ), size: CGSize(width: 146, height: 68))
        rightCard.position = CGPoint(x: 446, y: 64)
        rightCard.zRotation = 0.14
        rightCard.zPosition = 6
        addChild(rightCard)
    }

    private func buildGlassLayer() {
        let anchor = SKNode()
        anchor.position = CGPoint(x: 300, y: 650)
        anchor.zPosition = 85
        glassHolder.addChild(glassSprite)
        anchor.addChild(glassHolder)
        addChild(anchor)
    }

    // MARK: - Procedural Cabinet Textures

    private static func makeArtBladeTexture() -> SKTexture {
        let sz = CGSize(width: 56, height: 1024)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let g = ctx.cgContext
            // Deep midnight-navy cabinet side gradient
            let bgColors = [
                UIColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 1).cgColor,
                UIColor(red: 0.07, green: 0.11, blue: 0.19, alpha: 1).cgColor,
                UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1).cgColor,
            ] as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 0.5, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: sz.height), options: [])

            // Diagonal Kaiju Protocol hazard & neon trim stripes along the cabinet wall
            g.saveGState()
            UIColor(red: 0.12, green: 0.88, blue: 1.0, alpha: 0.18).setFill()
            for y in stride(from: 40, to: 980, by: 72) {
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 0, y: CGFloat(y)))
                p.addLine(to: CGPoint(x: sz.width, y: CGFloat(y) + 26))
                p.addLine(to: CGPoint(x: sz.width, y: CGFloat(y) + 42))
                p.addLine(to: CGPoint(x: 0, y: CGFloat(y) + 16))
                p.close()
                p.fill()
            }
            // Inner gold/crimson skyline accent stripe near the playfield seam
            UIColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 0.45).setFill()
            g.fill(CGRect(x: sz.width - 5, y: 0, width: 3, height: sz.height))
            UIColor(red: 1.0, green: 0.24, blue: 0.24, alpha: 0.35).setFill()
            g.fill(CGRect(x: sz.width - 11, y: 120, width: 2, height: 780))
            g.restoreGState()
        }
        return SKTexture(image: img)
    }

    private static func makeLockdownBarTexture() -> SKTexture {
        let sz = CGSize(width: 512, height: 48)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let g = ctx.cgContext
            let colors = [
                UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1).cgColor,
                UIColor(red: 0.32, green: 0.36, blue: 0.44, alpha: 1).cgColor,
                UIColor(red: 0.18, green: 0.20, blue: 0.25, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1).cgColor,
            ] as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.22, 0.65, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: sz.height), options: [])
            UIColor(white: 1, alpha: 0.25).setFill()
            g.fill(CGRect(x: 0, y: 2, width: sz.width, height: 2))
        }
        return SKTexture(image: img)
    }

    private static func makeApronCardTexture(title: String, subtitle: String, lines: [String], accent: UIColor) -> SKTexture {
        let sz = CGSize(width: 292, height: 136)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let g = ctx.cgContext
            let rect = CGRect(origin: .zero, size: sz).insetBy(dx: 3, dy: 3)
            let bg = UIBezierPath(roundedRect: rect, cornerRadius: 8)
            UIColor(red: 0.07, green: 0.09, blue: 0.14, alpha: 0.96).setFill()
            bg.fill()
            accent.withAlphaComponent(0.85).setStroke()
            bg.lineWidth = 3.5
            bg.stroke()

            // Header bar
            let hdr = CGRect(x: 10, y: 10, width: sz.width - 20, height: 28)
            accent.withAlphaComponent(0.18).setFill()
            g.fill(hdr)

            let titleAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "AvenirNext-Heavy", size: 17) ?? UIFont.boldSystemFont(ofSize: 17),
                .foregroundColor: accent,
            ]
            (title as NSString).draw(at: CGPoint(x: 16, y: 12), withAttributes: titleAttr)

            let subAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "AvenirNext-Bold", size: 11) ?? UIFont.boldSystemFont(ofSize: 11),
                .foregroundColor: UIColor(white: 0.85, alpha: 0.9),
            ]
            (subtitle as NSString).draw(at: CGPoint(x: 16, y: 42), withAttributes: subAttr)

            let lineAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "AvenirNext-DemiBold", size: 12) ?? UIFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: UIColor(white: 0.94, alpha: 0.95),
            ]
            for (i, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 16, y: 62 + CGFloat(i) * 21), withAttributes: lineAttr)
            }
        }
        return SKTexture(image: img)
    }

    private static func makeGlassTexture() -> SKTexture {
        let sz = CGSize(width: 256, height: 512)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let g = ctx.cgContext
            // Two soft diagonal arcade ceiling fluorescent tube reflections across tempered glass
            g.saveGState()
            g.translateBy(x: sz.width * 0.5, y: sz.height * 0.5)
            g.rotate(by: -0.42)
            let colors = [
                UIColor(white: 1, alpha: 0).cgColor,
                UIColor(red: 0.85, green: 0.95, blue: 1.0, alpha: 0.55).cgColor,
                UIColor(white: 1, alpha: 0).cgColor,
            ] as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
            g.drawLinearGradient(grad, start: CGPoint(x: -160, y: -220), end: CGPoint(x: -160, y: -110), options: [])
            g.drawLinearGradient(grad, start: CGPoint(x: -160, y: 60), end: CGPoint(x: -160, y: 155), options: [])
            g.restoreGState()
        }
        return SKTexture(image: img)
    }
}
