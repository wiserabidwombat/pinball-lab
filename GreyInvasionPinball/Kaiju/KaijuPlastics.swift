// Pinball Lab Table 12 (Kaiju Protocol): Physical Silkscreened Acrylic Playfield Plastics,
// Flush Illuminated Inserts, 3D Flasher Domes, Overhead Neon Ramp Gantries,
// Top-Arch Shatterdome Backboard, and Lower Hardware Dressing.
// Pure visual layer (zero physics bodies) that gives the deck authentic multi-level Stern/Williams depth.
import SpriteKit
import UIKit
import CoreGraphics

@MainActor
final class KaijuPlastics: SKNode {
    private var parallaxHolders: [(node: SKNode, anchor: CGPoint, height: CGFloat)] = []

    // Dynamic flush playfield insert references
    private struct InsertLamp {
        let y: CGFloat
        let lens: SKShapeNode
        let bloom: SKSpriteNode
        let label: SKLabelNode
        let litColor: SKColor
        let dimColor: SKColor
    }

    private var multInserts: [(threshold: Int, lamp: InsertLamp)] = []
    private var lockInserts: [InsertLamp] = []
    private var mechaInserts: [InsertLamp] = []
    private var shootAgainInsert: InsertLamp?
    private var extraBallInsert: InsertLamp?
    private var lastBallSavePulse = false
    private var lastExtraBallPulse = false

    override init() {
        super.init()
        zPosition = 22
        buildUnderPlasticGlows()
        buildFlushPlayfieldInserts()
        buildTopBackboard()
        buildAcrylicPlastics()
        buildRampGantries()
        buildFlasherDomes()
        buildLowerHardwareDressing()
        buildChromePosts()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func registerParallax(_ parallax: KaijuParallax) {
        for item in parallaxHolders {
            parallax.add(item.node, anchor: item.anchor, height: item.height)
        }
    }

    // MARK: - Live Flush Playfield Insert State Sync

    func updateInserts(multiplier: Int, subwayLocks: Int, mechaCharges: Int, extraBallLit: Bool, ballSaveActive: Bool) {
        for entry in multInserts {
            setLamp(entry.lamp, lit: multiplier >= entry.threshold, pulse: false, pulseKey: "m\(entry.threshold)")
        }
        for (i, lamp) in lockInserts.enumerated() {
            setLamp(lamp, lit: subwayLocks > i, pulse: false, pulseKey: "l\(i)")
        }
        for (i, lamp) in mechaInserts.enumerated() {
            setLamp(lamp, lit: mechaCharges > i, pulse: false, pulseKey: "mc\(i)")
        }
        if let sa = shootAgainInsert {
            setLamp(sa, lit: ballSaveActive, pulse: ballSaveActive, pulseKey: "sa", wasPulsing: &lastBallSavePulse)
        }
        if let eb = extraBallInsert {
            setLamp(eb, lit: extraBallLit, pulse: extraBallLit, pulseKey: "eb", wasPulsing: &lastExtraBallPulse)
        }
    }

    /// Drives all flush playfield inserts from a bottom-to-top attract-mode sweep predicate.
    func applyAttractSweep(_ isLit: (CGFloat) -> Bool) {
        for entry in multInserts {
            setLamp(entry.lamp, lit: isLit(entry.lamp.y), pulse: false, pulseKey: "m\(entry.threshold)")
        }
        for (i, lamp) in lockInserts.enumerated() {
            setLamp(lamp, lit: isLit(lamp.y), pulse: false, pulseKey: "l\(i)")
        }
        for (i, lamp) in mechaInserts.enumerated() {
            setLamp(lamp, lit: isLit(lamp.y), pulse: false, pulseKey: "mc\(i)")
        }
        if let sa = shootAgainInsert {
            setLamp(sa, lit: isLit(sa.y), pulse: false, pulseKey: "sa", wasPulsing: &lastBallSavePulse)
        }
        if let eb = extraBallInsert {
            setLamp(eb, lit: isLit(eb.y), pulse: false, pulseKey: "eb", wasPulsing: &lastExtraBallPulse)
        }
    }

    private func setLamp(_ lamp: InsertLamp, lit: Bool, pulse: Bool, pulseKey: String) {
        lamp.lens.fillColor = lit ? lamp.litColor : lamp.dimColor
        lamp.lens.strokeColor = lit
            ? lamp.litColor.withAlphaComponent(0.95)
            : SKColor(red: 0.14, green: 0.18, blue: 0.26, alpha: 0.90)
        lamp.label.fontColor = lit ? SKColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1) : SKColor(white: 0.62, alpha: 0.72)
        lamp.bloom.isHidden = !lit
        if !pulse {
            lamp.bloom.removeAction(forKey: pulseKey)
            lamp.bloom.alpha = lit ? 0.55 : 0
        }
    }

    private func setLamp(_ lamp: InsertLamp, lit: Bool, pulse: Bool, pulseKey: String, wasPulsing: inout Bool) {
        setLamp(lamp, lit: lit, pulse: pulse, pulseKey: pulseKey)
        if pulse && !wasPulsing {
            wasPulsing = true
            lamp.bloom.alpha = 0.72
            lamp.bloom.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.24, duration: 0.26),
                .fadeAlpha(to: 0.78, duration: 0.26),
            ])), withKey: pulseKey)
            lamp.lens.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.55, duration: 0.26),
                .fadeAlpha(to: 1.0, duration: 0.26),
            ])), withKey: pulseKey)
        } else if !pulse && wasPulsing {
            wasPulsing = false
            lamp.bloom.removeAction(forKey: pulseKey)
            lamp.lens.removeAction(forKey: pulseKey)
            lamp.lens.alpha = 1.0
            lamp.bloom.alpha = lit ? 0.55 : 0
        }
    }

    // MARK: - Warm & Kaiju-Blue Under-Plastic GI LED Pools

    private func buildUnderPlasticGlows() {
        let glows: [(CGPoint, CGFloat, UIColor, CGFloat)] = [
            // Warm amber Shatterdome GI pools beneath slingshots & lower lanes
            (CGPoint(x: 132, y: 372), 88, UIColor(red: 1.0, green: 0.72, blue: 0.20, alpha: 1), 0.34),
            (CGPoint(x: 436, y: 372), 88, UIColor(red: 1.0, green: 0.72, blue: 0.20, alpha: 1), 0.34),
            // Electric Kaiju Blue under-plastic pool around Railgun & left harbor
            (CGPoint(x: 54, y: 568), 96, UIColor(red: 0.12, green: 0.90, blue: 1.0, alpha: 1), 0.36),
            // Crimson/amber industrial glow behind Power Grid bank
            (CGPoint(x: 522, y: 580), 92, UIColor(red: 1.0, green: 0.34, blue: 0.20, alpha: 1), 0.32),
            // Upper-left & upper-right orbit pocket under-plastic GI pools
            (CGPoint(x: 110, y: 952), 84, UIColor(red: 0.14, green: 0.90, blue: 1.0, alpha: 1), 0.30),
            (CGPoint(x: 458, y: 952), 84, UIColor(red: 1.0, green: 0.76, blue: 0.22, alpha: 1), 0.30),
            // Cool cyan Breach halo beneath upper bumpers & Kaiju Core
            (CGPoint(x: 284, y: 1085), 145, UIColor(red: 0.14, green: 0.86, blue: 1.0, alpha: 1), 0.28),
            // Ramp entrance spotlights
            (CGPoint(x: 138, y: 742), 68, UIColor(red: 0.14, green: 0.92, blue: 1.0, alpha: 1), 0.28),
            (CGPoint(x: 430, y: 742), 68, UIColor(red: 1.0, green: 0.80, blue: 0.20, alpha: 1), 0.28),
        ]
        for (pos, radius, color, alpha) in glows {
            let s = SKSpriteNode(texture: Self.radialGlowTexture(color: color),
                                 size: CGSize(width: radius * 2, height: radius * 2))
            s.position = pos
            s.blendMode = .add
            s.alpha = alpha
            s.zPosition = -35 // world z = -13 (above playfield -20, below inserts & hardware)
            addChild(s)
        }
    }

    // MARK: - Flush Illuminated Playfield Inserts (Under Clearcoat, World z = -10)

    private func buildFlushPlayfieldInserts() {
        let insertLayer = SKNode()
        insertLayer.zPosition = -32 // world z = 22 - 32 = -10 (flush on deck, below balls/flippers/toys)
        addChild(insertLayer)

        // 1. Bonus Multiplier Arc (2X / 3X / 4X / 6X) between flippers and Boss Badges
        let multSpecs: [(Int, String, CGPoint, SKColor)] = [
            (2, "2X", CGPoint(x: 212, y: 292), SKColor(red: 0.18, green: 0.94, blue: 1.0, alpha: 1)),
            (3, "3X", CGPoint(x: 260, y: 284), SKColor(red: 1.0, green: 0.86, blue: 0.22, alpha: 1)),
            (4, "4X", CGPoint(x: 308, y: 284), SKColor(red: 1.0, green: 0.56, blue: 0.18, alpha: 1)),
            (6, "6X", CGPoint(x: 356, y: 292), SKColor(red: 1.0, green: 0.26, blue: 0.24, alpha: 1)),
        ]
        for (thresh, title, pos, col) in multSpecs {
            let path = CGPath(ellipseIn: CGRect(x: -14, y: -14, width: 28, height: 28), transform: nil)
            let lamp = makeFlushInsert(path: path, title: title, fontSize: 10.5, at: pos, litColor: col, in: insertLayer)
            multInserts.append((thresh, lamp))
        }

        // 2. SHOOT AGAIN / BALL SAVE triangle insert centered between the flippers
        let tri = CGMutablePath()
        tri.move(to: CGPoint(x: 0, y: 17))
        tri.addLine(to: CGPoint(x: -22, y: -14))
        tri.addLine(to: CGPoint(x: 22, y: -14))
        tri.closeSubpath()
        shootAgainInsert = makeFlushInsert(
            path: tri,
            title: "SAVE",
            fontSize: 8.5,
            labelOffset: CGPoint(x: 0, y: -4),
            at: CGPoint(x: 284, y: 236),
            litColor: SKColor(red: 1.0, green: 0.26, blue: 0.24, alpha: 1),
            in: insertLayer
        )

        // 3. Subway Lock Pips (L1 / L2 / L3) below Subway Ramp arrow
        let cyan = SKColor(red: 0.16, green: 0.96, blue: 1.0, alpha: 1)
        for i in 0..<3 {
            let pos = CGPoint(x: 116 + CGFloat(i) * 22, y: 656)
            let diamond = makeDiamondPath(rx: 9.5, ry: 11.5)
            let lamp = makeFlushInsert(path: diamond, title: "L\(i + 1)", fontSize: 7.5, at: pos, litColor: cyan, in: insertLayer)
            lockInserts.append(lamp)
        }

        // 4. Mecha Charge Pips (M1 / M2 / M3) below Mecha Ramp arrow
        let gold = SKColor(red: 1.0, green: 0.86, blue: 0.22, alpha: 1)
        for i in 0..<3 {
            let pos = CGPoint(x: 408 + CGFloat(i) * 22, y: 656)
            let diamond = makeDiamondPath(rx: 9.5, ry: 11.5)
            let lamp = makeFlushInsert(path: diamond, title: "M\(i + 1)", fontSize: 7.5, at: pos, litColor: gold, in: insertLayer)
            mechaInserts.append(lamp)
        }

        // 5. EXTRA BALL glowing pill insert beside the Railgun
        let ebPath = CGPath(roundedRect: CGRect(x: -28, y: -9.5, width: 56, height: 19),
                            cornerWidth: 9.5, cornerHeight: 9.5, transform: nil)
        extraBallInsert = makeFlushInsert(
            path: ebPath,
            title: "EX BALL",
            fontSize: 8.5,
            at: CGPoint(x: 106, y: 526),
            litColor: SKColor(red: 1.0, green: 0.42, blue: 0.14, alpha: 1),
            in: insertLayer
        )

        updateInserts(multiplier: 1, subwayLocks: 0, mechaCharges: 0, extraBallLit: false, ballSaveActive: false)
    }

    private func makeDiamondPath(rx: CGFloat, ry: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: ry))
        p.addLine(to: CGPoint(x: rx, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -ry))
        p.addLine(to: CGPoint(x: -rx, y: 0))
        p.closeSubpath()
        return p
    }

    private func makeFlushInsert(path: CGPath, title: String, fontSize: CGFloat,
                                 labelOffset: CGPoint = .zero, at point: CGPoint,
                                 litColor: SKColor, in parent: SKNode) -> InsertLamp {
        let container = SKNode()
        container.position = point

        // Dark recessed clearcoat bezel
        let bezel = SKShapeNode(path: path)
        bezel.fillColor = SKColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 0.92)
        bezel.strokeColor = SKColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.98)
        bezel.lineWidth = 4.2
        bezel.lineJoin = .round
        container.addChild(bezel)

        // Additive glow bloom
        let bloom = SKSpriteNode(texture: Self.radialGlowTexture(color: litColor),
                                 size: CGSize(width: 58, height: 58))
        bloom.blendMode = .add
        bloom.alpha = 0
        bloom.isHidden = true
        bloom.zPosition = 0.5
        container.addChild(bloom)

        // Translucent colored acrylic lens
        let dimColor = litColor.withAlphaComponent(0.16)
        let lens = SKShapeNode(path: path)
        lens.fillColor = dimColor
        lens.strokeColor = SKColor(red: 0.18, green: 0.24, blue: 0.34, alpha: 0.90)
        lens.lineWidth = 1.6
        lens.lineJoin = .round
        lens.zPosition = 1
        container.addChild(lens)

        let lbl = SKLabelNode(text: title)
        lbl.fontName = "AvenirNext-Heavy"
        lbl.fontSize = fontSize
        lbl.fontColor = SKColor(white: 0.65, alpha: 0.75)
        lbl.verticalAlignmentMode = .center
        lbl.horizontalAlignmentMode = .center
        lbl.position = labelOffset
        lbl.zPosition = 2
        container.addChild(lbl)

        parent.addChild(container)
        return InsertLamp(y: point.y, lens: lens, bloom: bloom, label: lbl, litColor: litColor, dimColor: dimColor)
    }

    // MARK: - Top-Arch Riveted Shatterdome Backboard (Behind D-E-F Lanes)

    private func buildTopBackboard() {
        let board = SKNode()
        board.zPosition = -10 // world z = 12 (behind balls/bumpers, above floor)

        // Curved riveted gunmetal steel bulkhead hugging the upper arch
        let pts: [CGPoint] = [
            CGPoint(x: 150, y: 1236),
            CGPoint(x: 205, y: 1262),
            CGPoint(x: 284, y: 1274),
            CGPoint(x: 363, y: 1262),
            CGPoint(x: 418, y: 1236),
            CGPoint(x: 408, y: 1220),
            CGPoint(x: 356, y: 1244),
            CGPoint(x: 284, y: 1254),
            CGPoint(x: 212, y: 1244),
            CGPoint(x: 160, y: 1220),
        ]
        let path = CGMutablePath()
        path.addLines(between: pts)
        path.closeSubpath()

        let plate = SKShapeNode(path: path)
        plate.fillColor = SKColor(red: 0.08, green: 0.11, blue: 0.17, alpha: 0.94)
        plate.strokeColor = SKColor(red: 0.48, green: 0.56, blue: 0.68, alpha: 0.85)
        plate.lineWidth = 2.0
        plate.lineJoin = .round
        board.addChild(plate)

        // Backlit Shatterdome bulkhead glow strip along the inner edge
        let strip = CGMutablePath()
        strip.move(to: CGPoint(x: 168, y: 1226))
        strip.addQuadCurve(to: CGPoint(x: 400, y: 1226), control: CGPoint(x: 284, y: 1272))
        let neon = SKShapeNode(path: strip)
        neon.strokeColor = SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 0.85)
        neon.lineWidth = 2.4
        neon.glowWidth = 4.0
        board.addChild(neon)

        // Small chrome rivets along the top arch bulkhead
        for rx in stride(from: CGFloat(176), through: CGFloat(392), by: 36) {
            let norm = (rx - 284) / 120
            let ry = 1264 - norm * norm * 24
            let rivet = makeChromeBolt(radius: 2.6)
            rivet.position = CGPoint(x: rx, y: ry)
            board.addChild(rivet)
        }

        addChild(board)
    }

    // MARK: - Silkscreened Acrylic Deck Plastics (Floating at height 16 pt with drop shadow & specular bevel)

    private func buildAcrylicPlastics() {
        // 1. Railgun armored deck plastic (covers railgunSolid)
        addPlastic(
            points: [CGPoint(x: 20, y: 504), CGPoint(x: 52, y: 538), CGPoint(x: 56, y: 598), CGPoint(x: 20, y: 638)],
            fill: SKColor(red: 0.08, green: 0.14, blue: 0.22, alpha: 0.92),
            accent: SKColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 0.95),
            bolts: [CGPoint(x: 30, y: 530), CGPoint(x: 32, y: 612)],
            height: 16
        )

        // 2. Power Grid armored reactor plastic (covers gridSolid)
        addPlastic(
            points: [CGPoint(x: 528, y: 522), CGPoint(x: 504, y: 620), CGPoint(x: 548, y: 658), CGPoint(x: 548, y: 522)],
            fill: SKColor(red: 0.16, green: 0.08, blue: 0.10, alpha: 0.92),
            accent: SKColor(red: 1.0, green: 0.42, blue: 0.22, alpha: 0.95),
            bolts: [CGPoint(x: 536, y: 544), CGPoint(x: 534, y: 632)],
            height: 16
        )

        // 3. Left & Right Lower Outlane/Inlane Shoulder Plastics
        let leftShoulder = [CGPoint(x: 20, y: 386), CGPoint(x: 72, y: 405), CGPoint(x: 64, y: 424), CGPoint(x: 20, y: 448)]
        addPlastic(
            points: leftShoulder,
            fill: SKColor(red: 0.09, green: 0.13, blue: 0.20, alpha: 0.88),
            accent: SKColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 0.9),
            bolts: [CGPoint(x: 36, y: 416)],
            height: 15
        )
        let rightShoulder = leftShoulder.map { KaijuTableLayout.mirrored($0) }
        addPlastic(
            points: rightShoulder,
            fill: SKColor(red: 0.09, green: 0.13, blue: 0.20, alpha: 0.88),
            accent: SKColor(red: 1.0, green: 0.82, blue: 0.22, alpha: 0.9),
            bolts: [KaijuTableLayout.mirrored(CGPoint(x: 36, y: 416))],
            height: 15
        )

        // 4. Upper-Left & Upper-Right Orbit Shoulder Acrylic Plastics (fills dark upper pockets cleanly inside orbit walls)
        let leftUpper = [
            CGPoint(x: 82, y: 878),
            CGPoint(x: 132, y: 912),
            CGPoint(x: 144, y: 1002),
            CGPoint(x: 102, y: 1028),
            CGPoint(x: 76, y: 952),
        ]
        addPlastic(
            points: leftUpper,
            fill: SKColor(red: 0.07, green: 0.14, blue: 0.24, alpha: 0.88),
            accent: SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 0.95),
            bolts: [CGPoint(x: 96, y: 902), CGPoint(x: 118, y: 1004)],
            height: 18
        )
        let rightUpper = leftUpper.map { KaijuTableLayout.mirrored($0) }
        addPlastic(
            points: rightUpper,
            fill: SKColor(red: 0.14, green: 0.11, blue: 0.07, alpha: 0.88),
            accent: SKColor(red: 1.0, green: 0.82, blue: 0.22, alpha: 0.95),
            bolts: [KaijuTableLayout.mirrored(CGPoint(x: 96, y: 902)),
                    KaijuTableLayout.mirrored(CGPoint(x: 118, y: 1004))],
            height: 18
        )
    }

    private func addPlastic(points: [CGPoint], fill: SKColor, accent: SKColor, bolts: [CGPoint], height: CGFloat) {
        guard !points.isEmpty else { return }
        let cx = points.map(\.x).reduce(0, +) / CGFloat(points.count)
        let cy = points.map(\.y).reduce(0, +) / CGFloat(points.count)
        let anchor = CGPoint(x: cx, y: cy)

        let localPath = CGMutablePath()
        for (i, p) in points.enumerated() {
            let lp = CGPoint(x: p.x - cx, y: p.y - cy)
            if i == 0 { localPath.move(to: lp) } else { localPath.addLine(to: lp) }
        }
        localPath.closeSubpath()

        // Floor contact shadow (anchored on floor)
        let shadow = SKShapeNode(path: localPath)
        shadow.position = CGPoint(x: cx + 4, y: cy - 5)
        shadow.fillColor = SKColor(white: 0, alpha: 0.45)
        shadow.strokeColor = .clear
        shadow.zPosition = -2
        addChild(shadow)

        // Elevated parallax acrylic plate
        let container = SKNode()
        container.position = anchor
        let holder = SKNode()

        // Translucent acrylic rim thickness
        let acrylicEdge = SKShapeNode(path: localPath)
        acrylicEdge.fillColor = fill
        acrylicEdge.strokeColor = SKColor(white: 0.95, alpha: 0.42)
        acrylicEdge.lineWidth = 2.6
        acrylicEdge.lineJoin = .round
        holder.addChild(acrylicEdge)

        // Crisp inner painted accent line
        let inner = SKShapeNode(path: localPath)
        inner.setScale(0.86)
        inner.fillColor = .clear
        inner.strokeColor = accent
        inner.lineWidth = 1.6
        inner.lineJoin = .round
        holder.addChild(inner)

        // Chrome acorn hex nuts mounting the plastic
        for b in bolts {
            let nut = makeChromeBolt()
            nut.position = CGPoint(x: b.x - cx, y: b.y - cy)
            holder.addChild(nut)
        }

        container.addChild(holder)
        addChild(container)
        parallaxHolders.append((node: holder, anchor: anchor, height: height))
    }

    // MARK: - 3D Overhead Neon Ramp Entrance Gantries (Arches Over Floor Balls)

    private func buildRampGantries() {
        addRampGantry(center: KaijuTableLayout.subwayRampMouth,
                      angle: 0.16,
                      accent: SKColor(red: 0.16, green: 0.96, blue: 1.0, alpha: 1))
        addRampGantry(center: KaijuTableLayout.mechaRampMouth,
                      angle: -0.16,
                      accent: SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 1))
    }

    private func addRampGantry(center: CGPoint, angle: CGFloat, accent: SKColor) {
        let span: CGFloat = 62
        let half = span / 2

        // Floor shadow under gantry arch
        let shadow = SKShapeNode(rectOf: CGSize(width: span + 6, height: 10), cornerRadius: 3)
        shadow.position = CGPoint(x: center.x + 3, y: center.y - 6)
        shadow.zRotation = angle
        shadow.fillColor = SKColor(white: 0, alpha: 0.42)
        shadow.strokeColor = .clear
        shadow.zPosition = -12
        addChild(shadow)

        // Elevated overhead steel & neon arch (world z = 22 + 34 = 56, above floor balls at z = 50)
        let container = SKNode()
        container.position = center
        container.zPosition = 34
        let holder = SKNode()
        holder.zRotation = angle

        // Brushed steel overhead truss beam
        let beam = SKShapeNode(rectOf: CGSize(width: span + 8, height: 9), cornerRadius: 3)
        beam.fillColor = SKColor(red: 0.12, green: 0.16, blue: 0.24, alpha: 0.96)
        beam.strokeColor = SKColor(red: 0.78, green: 0.84, blue: 0.92, alpha: 0.92)
        beam.lineWidth = 1.8
        holder.addChild(beam)

        // Glowing neon crossbar strip across front of arch
        let neon = SKShapeNode(rectOf: CGSize(width: span - 8, height: 3.2), cornerRadius: 1.5)
        neon.position = CGPoint(x: 0, y: -1.2)
        neon.fillColor = accent
        neon.strokeColor = accent
        neon.glowWidth = 4.2
        holder.addChild(neon)

        // Dual chrome side stanchion caps
        for sx in [-half - 2, half + 2] {
            let cap = makeChromeBolt(radius: 4.8)
            cap.position = CGPoint(x: sx, y: 0)
            holder.addChild(cap)
        }

        container.addChild(holder)
        addChild(container)
        parallaxHolders.append((node: holder, anchor: center, height: 28))
    }

    // MARK: - 3D Faceted Colored Flasher Domes

    private func buildFlasherDomes() {
        let domes: [(CGPoint, SKColor, CGFloat)] = [
            // Upper-left & upper-right orbit plastic flasher domes
            (CGPoint(x: 112, y: 956), SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 1), 22),
            (CGPoint(x: 456, y: 956), SKColor(red: 1.0, green: 0.80, blue: 0.18, alpha: 1), 22),
            // Railgun & Power Grid side domes
            (CGPoint(x: 34, y: 572), SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 1), 20),
            (CGPoint(x: 534, y: 590), SKColor(red: 1.0, green: 0.30, blue: 0.22, alpha: 1), 20),
        ]
        for (pos, color, height) in domes {
            addFlasherDome(at: pos, color: color, height: height)
        }
    }

    private func addFlasherDome(at point: CGPoint, color: SKColor, height: CGFloat) {
        let container = SKNode()
        container.position = point
        container.zPosition = 8
        let holder = SKNode()

        // Chrome mounting collar
        let base = SKShapeNode(circleOfRadius: 12.5)
        base.fillColor = SKColor(red: 0.14, green: 0.18, blue: 0.26, alpha: 0.96)
        base.strokeColor = SKColor(red: 0.82, green: 0.88, blue: 0.95, alpha: 0.95)
        base.lineWidth = 2.0
        holder.addChild(base)

        // Translucent colored fluted dome
        let dome = SKShapeNode(circleOfRadius: 10.0)
        dome.fillColor = color.withAlphaComponent(0.76)
        dome.strokeColor = color
        dome.lineWidth = 1.6
        dome.glowWidth = 3.5
        holder.addChild(dome)

        // Radial fluting ribs
        let flutes = CGMutablePath()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3
            flutes.move(to: CGPoint(x: cos(a) * 3.2, y: sin(a) * 3.2))
            flutes.addLine(to: CGPoint(x: cos(a) * 9.5, y: sin(a) * 9.5))
        }
        let ribNode = SKShapeNode(path: flutes)
        ribNode.strokeColor = SKColor(white: 1, alpha: 0.42)
        ribNode.lineWidth = 1.0
        holder.addChild(ribNode)

        // Hot incandescent center filament highlight
        let core = SKShapeNode(circleOfRadius: 3.8)
        core.fillColor = SKColor(white: 1, alpha: 0.92)
        core.strokeColor = .clear
        core.position = CGPoint(x: -1.5, y: 1.5)
        holder.addChild(core)

        container.addChild(holder)
        addChild(container)
        parallaxHolders.append((node: holder, anchor: point, height: height))
    }

    // MARK: - Lower-Third Brushed-Steel Lane Guide Brackets & Rubber Post Rings

    private func buildLowerHardwareDressing() {
        let hw = SKNode()
        hw.zPosition = -8 // world z = 14 (sits cleanly on deck rails below balls)

        // Brushed-steel lane divider brackets flanking left & right inlanes
        let leftBracketPts = [
            CGPoint(x: 74, y: 405),
            CGPoint(x: 74, y: 294),
            CGPoint(x: 174, y: 224),
        ]
        for isRight in [false, true] {
            let pts = isRight ? leftBracketPts.map { KaijuTableLayout.mirrored($0) } : leftBracketPts
            let p = CGMutablePath()
            p.addLines(between: pts)

            let rail = SKShapeNode(path: p)
            rail.strokeColor = SKColor(red: 0.72, green: 0.78, blue: 0.86, alpha: 0.82)
            rail.lineWidth = 4.0
            rail.lineCap = .round
            rail.lineJoin = .round
            hw.addChild(rail)

            let spec = SKShapeNode(path: p)
            spec.strokeColor = SKColor(white: 1, alpha: 0.55)
            spec.lineWidth = 1.2
            spec.lineCap = .round
            spec.lineJoin = .round
            hw.addChild(spec)

            // Screw heads at the elbow bend
            let screw = makeChromeBolt(radius: 3.4)
            screw.position = pts[1]
            hw.addChild(screw)
        }

        addChild(hw)
    }

    // MARK: - Physical Chrome Posts, Rubber Rings & Acorn Nuts

    private func buildChromePosts() {
        let postPositions: [CGPoint] = [
            CGPoint(x: 74, y: 405),
            CGPoint(x: 64, y: 417),
            CGPoint(x: 494, y: 405),
            CGPoint(x: 504, y: 417),
            CGPoint(x: 96, y: 830),
            CGPoint(x: 466, y: 705),
        ]
        for p in postPositions {
            let post = SKNode()
            post.position = p
            post.zPosition = 4

            // Molded dark rubber bumper ring around each post
            let rubber = SKShapeNode(circleOfRadius: 8.2)
            rubber.fillColor = SKColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.92)
            rubber.strokeColor = SKColor(red: 0.24, green: 0.28, blue: 0.36, alpha: 0.85)
            rubber.lineWidth = 1.4
            post.addChild(rubber)

            let bolt = makeChromeBolt(radius: 5.2)
            post.addChild(bolt)
            addChild(post)
        }
    }

    private func makeChromeBolt(radius: CGFloat = 4.2) -> SKNode {
        let g = SKNode()
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.fillColor = SKColor(red: 0.78, green: 0.83, blue: 0.90, alpha: 1)
        ring.strokeColor = SKColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 0.95)
        ring.lineWidth = 1.4
        let spec = SKShapeNode(circleOfRadius: radius * 0.42)
        spec.position = CGPoint(x: -radius * 0.22, y: radius * 0.22)
        spec.fillColor = .white
        spec.strokeColor = .clear
        g.addChild(ring)
        g.addChild(spec)
        return g
    }

    private static func radialGlowTexture(color: UIColor) -> SKTexture {
        let side: CGFloat = 128
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let colors = [
                color.withAlphaComponent(0.95).cgColor,
                color.withAlphaComponent(0.35).cgColor,
                color.withAlphaComponent(0.0).cgColor,
            ] as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
            let c = CGPoint(x: side / 2, y: side / 2)
            ctx.cgContext.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: side / 2, options: [])
        }
        return SKTexture(image: img)
    }
}
