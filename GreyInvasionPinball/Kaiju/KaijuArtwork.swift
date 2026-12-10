import SpriteKit
import UIKit
import CoreGraphics

// Pinball Lab Table 12 (Kaiju Protocol): Milestone 3 procedural comic-book playfield art & reactive shot inserts.
// Renders a crisp @2x halftone comic playfield texture (midnight harbor, searchlights, city grid,
// subway schematic, power-grid conduits, central emblem) plus dynamic pulsing shot-arrow chevrons.

enum KaijuArtwork {
    /// Cached full playfield map with real 3D PBR table parts for the How to Play screen.
    static let howToPlayMap: UIImage = makeCompositeTableImage(scale: 1.5, cropRect: nil)

    /// Cached full-table card thumbnail (0.56 aspect ratio matching 84×150 & 110×196 cards)
    /// composited from Kaiju Protocol's real 3D PBR Blender hardware and playfield art.
    static let labThumbnail: UIImage = makeCompositeTableImage(
        scale: 0.75,
        cropRect: CGRect(x: -16, y: 138, width: 632, height: 1128)
    )

    /// Pre-renders the 600 x 1300 procedural playfield backdrop fallback into a crisp SKTexture.
    static func makePlayfieldTexture() -> SKTexture {
        let image = makePlayfieldImage(scale: 2.0, includeTableParts: false)
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    /// Composites the real baked playfield, 3D PBR Blender hardware, Jaeger Reactor Magnet,
    /// and upper mini-flipper at exact `KaijuTableLayout` world coordinates.
    static func makeCompositeTableImage(scale: CGFloat, cropRect: CGRect?) -> UIImage {
        let worldSize = KaijuTableLayout.worldSize
        let viewRect = cropRect ?? CGRect(origin: .zero, size: worldSize)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: viewRect.size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext

            // Deep midnight cabinet backdrop for any side framing margin
            cg.setFillColor(UIColor(red: 0.03, green: 0.05, blue: 0.10, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: viewRect.size))

            // Flip UIKit Y-down to SpriteKit Y-up and shift into viewRect so world coordinates map 1:1.
            cg.translateBy(x: -viewRect.minX, y: viewRect.size.height + viewRect.minY)
            cg.scaleBy(x: 1, y: -1)

            // Helper to draw a bundled PNG sprite upright in Y-up world coordinates
            func drawSprite(_ name: String, at center: CGPoint, pxPerPt: CGFloat = KaijuTableLayout.artPxPerPt,
                            scale: CGFloat = 1.0, rotation: CGFloat = 0,
                            explicitSize: CGSize? = nil, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
                guard let uiImg = UIImage(named: name), let cgImg = uiImg.cgImage else { return }
                let sz = explicitSize ?? CGSize(
                    width: uiImg.size.width * uiImg.scale / pxPerPt * scale,
                    height: uiImg.size.height * uiImg.scale / pxPerPt * scale
                )
                cg.saveGState()
                cg.translateBy(x: center.x, y: center.y)
                if rotation != 0 { cg.rotate(by: rotation) }
                let rect = CGRect(x: -sz.width * anchor.x, y: -sz.height * anchor.y,
                                  width: sz.width, height: sz.height)
                cg.draw(cgImg, in: rect)
                cg.restoreGState()
            }

            func drawSpriteInRect(_ name: String, rect: CGRect) {
                guard let uiImg = UIImage(named: name), let cgImg = uiImg.cgImage else { return }
                cg.draw(cgImg, in: rect)
            }

            func strokePolyline(_ pts: [CGPoint], color: UIColor, width: CGFloat) {
                guard let first = pts.first else { return }
                cg.saveGState()
                cg.beginPath()
                cg.move(to: first)
                for p in pts.dropFirst() { cg.addLine(to: p) }
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(width)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.strokePath()
                cg.restoreGState()
            }

            // 1. Baked Playfield (falls back to procedural playfield if asset is missing)
            if let pf = UIImage(named: "kaiju_playfield")?.cgImage {
                cg.draw(pf, in: CGRect(origin: .zero, size: worldSize))
            } else {
                let fallback = makePlayfieldImage(scale: scale, includeTableParts: false)
                if let fcg = fallback.cgImage {
                    cg.draw(fcg, in: CGRect(origin: .zero, size: worldSize))
                }
            }

            // 2. Subway Grate & Elevated Ramp Floor Shadows
            drawSprite("kaiju_subway_grate_closed", at: KaijuTableLayout.subwayPortalPos)
            drawSpriteInRect("kaiju_ramp_subway_lo", rect: KaijuTableLayout.subwayRampArtRect)
            drawSpriteInRect("kaiju_ramp_mecha_lo", rect: KaijuTableLayout.mechaRampArtRect)

            // 3. Brushed-Steel Cabinet Walls, Lane Guides & Upper Flipper Guide
            let steelOuter = UIColor(red: 0.62, green: 0.72, blue: 0.86, alpha: 0.82)
            let railCyan = UIColor(red: 0.22, green: 0.88, blue: 1.0, alpha: 0.82)
            strokePolyline(KaijuTableLayout.outerWall, color: steelOuter, width: 4.5)
            strokePolyline(KaijuTableLayout.rightApron, color: steelOuter, width: 4.0)
            strokePolyline(KaijuTableLayout.leftOrbitInner, color: railCyan, width: 3.5)
            strokePolyline(KaijuTableLayout.rightOrbitInner, color: railCyan, width: 3.5)
            strokePolyline(KaijuTableLayout.leftLaneGuide, color: steelOuter, width: 3.5)
            strokePolyline(KaijuTableLayout.rightLaneGuide, color: steelOuter, width: 3.5)
            strokePolyline(KaijuTableLayout.upperFlipperGuide, color: steelOuter, width: 3.0)

            // 4. Center Playfield Toy: Jaeger Reactor Magnet ("Breach Vortex" & 2X Drift Sync)
            cg.saveGState()
            let rm = KaijuTableLayout.reactorMagnetPos
            let rmR = KaijuTableLayout.reactorMagnetRadius
            cg.setFillColor(UIColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 0.82).cgColor)
            cg.fillEllipse(in: CGRect(x: rm.x - rmR - 3, y: rm.y - rmR - 3, width: (rmR + 3) * 2, height: (rmR + 3) * 2))
            cg.setStrokeColor(UIColor(red: 0.56, green: 0.66, blue: 0.80, alpha: 0.9).cgColor)
            cg.setLineWidth(2.6)
            cg.strokeEllipse(in: CGRect(x: rm.x - rmR - 3, y: rm.y - rmR - 3, width: (rmR + 3) * 2, height: (rmR + 3) * 2))
            cg.setFillColor(UIColor(red: 0.14, green: 0.88, blue: 1.0, alpha: 0.22).cgColor)
            cg.fillEllipse(in: CGRect(x: rm.x - rmR + 6, y: rm.y - rmR + 6, width: (rmR - 6) * 2, height: (rmR - 6) * 2))
            cg.setStrokeColor(UIColor(red: 0.18, green: 0.96, blue: 1.0, alpha: 0.95).cgColor)
            cg.setLineWidth(3.2)
            cg.strokeEllipse(in: CGRect(x: rm.x - rmR + 6, y: rm.y - rmR + 6, width: (rmR - 6) * 2, height: (rmR - 6) * 2))
            for i in 0..<3 {
                let a0 = CGFloat(i) * (.pi * 2 / 3) + 0.35
                cg.beginPath()
                cg.addArc(center: rm, radius: rmR - 12, startAngle: a0, endAngle: a0 + 0.95, clockwise: false)
                cg.setStrokeColor(UIColor(red: 0.35, green: 0.98, blue: 1.0, alpha: 0.9).cgColor)
                cg.setLineWidth(2.8)
                cg.strokePath()
            }
            for i in 0..<3 {
                let ang = .pi / 2 + CGFloat(i - 1) * 0.78
                let px = rm.x + cos(ang) * (rmR + 1), py = rm.y + sin(ang) * (rmR + 1)
                cg.setFillColor(UIColor(red: 1.0, green: 0.86, blue: 0.22, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: px - 4.5, y: py - 4.5, width: 9, height: 9))
            }
            cg.restoreGState()

            // 5. Power Grid 3-Bank Standups (Right Mid-Wall)
            for p in KaijuTableLayout.gridCenters {
                drawSprite("kaiju_standup_lit", at: p, scale: 1.12, rotation: KaijuTableLayout.gridNormal - .pi / 2)
            }

            // 6. Destructible Skyline Towers
            for spec in KaijuTableLayout.towerSpecs {
                let kind = (spec.id == "towerC") ? "center" : "side"
                drawSprite("kaiju_tower_\(kind)_intact", at: spec.center, scale: 1.12)
            }

            // 7. Reactor Pop Bumpers
            for c in KaijuTableLayout.bumperCenters {
                drawSprite("kaiju_bumper", at: c)
            }

            // 8. Kaiju Jaw Head Centerpiece + Subtle Gold Halo & Glowing Eyes
            let kPos = KaijuTableLayout.kaijuCorePos
            let kR = KaijuTableLayout.kaijuCoreRadius + 9
            cg.saveGState()
            cg.setStrokeColor(UIColor(red: 1.0, green: 0.78, blue: 0.20, alpha: 0.75).cgColor)
            cg.setLineWidth(3.0)
            cg.strokeEllipse(in: CGRect(x: kPos.x - kR, y: kPos.y - kR, width: kR * 2, height: kR * 2))
            cg.restoreGState()
            drawSprite("kaiju_head_jaw", at: kPos)
            drawSprite("kaiju_head_upper", at: kPos)

            // 9. Interactive Sweeping Railgun + Targeting Laser
            let rgPos = KaijuTableLayout.railgunPivot
            let rgAngle: CGFloat = 44 * .pi / 180
            cg.saveGState()
            cg.setStrokeColor(UIColor(red: 0.16, green: 0.96, blue: 1.0, alpha: 0.55).cgColor)
            cg.setLineWidth(3.5)
            cg.move(to: CGPoint(x: rgPos.x + cos(rgAngle) * 34, y: rgPos.y + sin(rgAngle) * 34))
            cg.addLine(to: CGPoint(x: rgPos.x + cos(rgAngle) * 290, y: rgPos.y + sin(rgAngle) * 290))
            cg.strokePath()
            cg.restoreGState()
            drawSprite("kaiju_railgun_base", at: rgPos)
            drawSprite("kaiju_railgun_barrel", at: rgPos, rotation: rgAngle,
                       explicitSize: CGSize(width: 76, height: 36),
                       anchor: CGPoint(x: 20.0 / 76.0, y: 0.5))

            // 10. Slingshots
            for (s, name) in [(KaijuTableLayout.leftSling, "kaiju_sling_l"),
                              (KaijuTableLayout.rightSling, "kaiju_sling_r")] {
                let cx = (min(s.top.x, s.corner.x, s.tip.x) + max(s.top.x, s.corner.x, s.tip.x)) / 2
                let cy = (min(s.top.y, s.corner.y, s.tip.y) + max(s.top.y, s.corner.y, s.tip.y)) / 2
                drawSprite(name, at: CGPoint(x: cx, y: cy))
            }

            // 11. Pop-Up Hex-Shield Center Post (Raised)
            drawSprite("kaiju_hexshield_up", at: KaijuTableLayout.hexShieldPos)

            // 12. Lower Flippers + Upper Right 3rd Mini-Flipper
            let rest = KaijuTableLayout.flipperRestAngle
            drawSprite("kaiju_flipper_l", at: KaijuTableLayout.leftFlipperPivot, rotation: -rest,
                       explicitSize: CGSize(width: 112, height: 36),
                       anchor: CGPoint(x: 18.0 / 112.0, y: 0.5))
            drawSprite("kaiju_flipper_r", at: KaijuTableLayout.rightFlipperPivot, rotation: rest,
                       explicitSize: CGSize(width: 112, height: 36),
                       anchor: CGPoint(x: 94.0 / 112.0, y: 0.5))
            let miniW = 112 * KaijuTableLayout.upperFlipperLength / KaijuTableLayout.flipperLength
            let miniH = 36 * KaijuTableLayout.upperFlipperPivotRadius / KaijuTableLayout.flipperPivotRadius
            drawSprite("kaiju_flipper_r", at: KaijuTableLayout.upperFlipperPivot, rotation: rest,
                       explicitSize: CGSize(width: miniW, height: miniH),
                       anchor: CGPoint(x: 94.0 / 112.0, y: 0.5))

            // 13. Plunger
            drawSprite("kaiju_plunger", at: KaijuTableLayout.plungerRestPosition)

            // 14. Elevated Smoked-Acrylic & Chrome Wireform Ramps
            drawSpriteInRect("kaiju_ramp_subway", rect: KaijuTableLayout.subwayRampArtRect)
            drawSpriteInRect("kaiju_ramp_mecha", rect: KaijuTableLayout.mechaRampArtRect)

            // 15. Polished Steel Pinball in Live Play (near the Reactor Magnet)
            let bPos = CGPoint(x: 326, y: 618)
            let bR = KaijuTableLayout.ballRadius
            cg.saveGState()
            cg.setFillColor(UIColor(white: 0, alpha: 0.45).cgColor)
            cg.fillEllipse(in: CGRect(x: bPos.x - bR + 4, y: bPos.y - bR - 4, width: bR * 2, height: bR * 2))
            let ballGradColors = [
                UIColor(white: 1.0, alpha: 1.0).cgColor,
                UIColor(red: 0.78, green: 0.84, blue: 0.92, alpha: 1.0).cgColor,
                UIColor(red: 0.24, green: 0.29, blue: 0.38, alpha: 1.0).cgColor,
            ] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: ballGradColors, locations: [0, 0.45, 1]) {
                cg.addEllipse(in: CGRect(x: bPos.x - bR, y: bPos.y - bR, width: bR * 2, height: bR * 2))
                cg.clip()
                cg.drawRadialGradient(
                    g,
                    startCenter: CGPoint(x: bPos.x - bR * 0.35, y: bPos.y + bR * 0.35),
                    startRadius: 0,
                    endCenter: bPos,
                    endRadius: bR * 1.15,
                    options: [.drawsAfterEndLocation]
                )
            }
            cg.restoreGState()
        }
    }

    static func makePlayfieldImage(scale: CGFloat, includeTableParts: Bool) -> UIImage {
        let size = KaijuTableLayout.worldSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            // Flip UIKit Y-down to SpriteKit Y-up so table coordinates draw 1:1.
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: 1, y: -1)

            // 1. Base midnight city-to-harbor gradient
            let colors = [
                UIColor(red: 0.05, green: 0.07, blue: 0.13, alpha: 1).cgColor, // lower apron
                UIColor(red: 0.08, green: 0.11, blue: 0.20, alpha: 1).cgColor, // mid city
                UIColor(red: 0.05, green: 0.14, blue: 0.26, alpha: 1).cgColor, // upper harbor
                UIColor(red: 0.03, green: 0.07, blue: 0.16, alpha: 1).cgColor, // deep night sky
            ] as CFArray
            let locs: [CGFloat] = [0.0, 0.42, 0.78, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 300, y: 0), end: CGPoint(x: 300, y: size.height), options: [])
            }

            // 2. Comic-book searchlight beams sweeping behind the Kaiju Core
            cg.saveGState()
            drawSearchlight(cg, from: CGPoint(x: 70, y: 840), angle: 56 * .pi / 180, spread: 13 * .pi / 180, length: 560,
                            color: UIColor(red: 0.15, green: 0.90, blue: 1.0, alpha: 0.09))
            drawSearchlight(cg, from: CGPoint(x: 500, y: 840), angle: 124 * .pi / 180, spread: 13 * .pi / 180, length: 560,
                            color: UIColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 0.08))
            drawSearchlight(cg, from: CGPoint(x: 284, y: 740), angle: 90 * .pi / 180, spread: 18 * .pi / 180, length: 540,
                            color: UIColor(red: 1.0, green: 0.28, blue: 0.30, alpha: 0.08))
            cg.restoreGState()

            // 3. Ben-Day comic halftone dots in upper harbor sky and lower apron
            drawHalftoneBand(cg, yRange: stride(from: CGFloat(980), through: 1250, by: 16),
                             xRange: stride(from: CGFloat(36), through: 540, by: 16),
                             color: UIColor(red: 0.15, green: 0.88, blue: 1.0, alpha: 0.11), maxRadius: 3.4, upward: true)
            drawHalftoneBand(cg, yRange: stride(from: CGFloat(130), through: 310, by: 16),
                             xRange: stride(from: CGFloat(40), through: 530, by: 16),
                             color: UIColor(red: 1.0, green: 0.26, blue: 0.30, alpha: 0.10), maxRadius: 3.2, upward: false)

            // 4. Stylized harbor shoreline wave silhouette above the skyline
            let shore = UIBezierPath()
            shore.move(to: CGPoint(x: 20, y: 880))
            shore.addCurve(to: CGPoint(x: 284, y: 896), controlPoint1: CGPoint(x: 110, y: 905), controlPoint2: CGPoint(x: 195, y: 868))
            shore.addCurve(to: CGPoint(x: 548, y: 880), controlPoint1: CGPoint(x: 375, y: 918), controlPoint2: CGPoint(x: 465, y: 865))
            shore.addLine(to: CGPoint(x: 548, y: 855))
            shore.addLine(to: CGPoint(x: 20, y: 855))
            shore.close()
            UIColor(red: 0.10, green: 0.42, blue: 0.62, alpha: 0.22).setFill()
            shore.fill()
            UIColor(red: 0.20, green: 0.85, blue: 1.0, alpha: 0.35).setStroke()
            shore.lineWidth = 2.0
            shore.stroke()

            // 5. Perspective city-block grid in the mid-playfield
            cg.saveGState()
            cg.setStrokeColor(UIColor(red: 0.22, green: 0.32, blue: 0.50, alpha: 0.32).cgColor)
            cg.setLineWidth(1.5)
            for y in stride(from: CGFloat(310), through: 830, by: 65) {
                cg.move(to: CGPoint(x: 34, y: y))
                cg.addLine(to: CGPoint(x: 534, y: y))
            }
            for x in stride(from: CGFloat(92), through: 492, by: 64) {
                cg.move(to: CGPoint(x: x, y: 290))
                cg.addLine(to: CGPoint(x: x, y: 845))
            }
            cg.strokePath()

            // Glowing city avenues leading toward the skyline & ramps
            cg.setStrokeColor(UIColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 0.18).cgColor)
            cg.setLineWidth(3.0)
            cg.move(to: CGPoint(x: 284, y: 310)); cg.addLine(to: CGPoint(x: 284, y: 810))
            cg.move(to: CGPoint(x: 186, y: 490)); cg.addLine(to: CGPoint(x: 186, y: 820))
            cg.move(to: CGPoint(x: 382, y: 490)); cg.addLine(to: CGPoint(x: 382, y: 820))
            cg.strokePath()
            cg.restoreGState()

            // 6. Power-Grid conduit lines (right standups -> center Hex-Shield & left Kickback)
            cg.saveGState()
            cg.setStrokeColor(UIColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 0.24).cgColor)
            cg.setLineWidth(4.0)
            cg.setLineDash(phase: 0, lengths: [10, 6])
            cg.move(to: CGPoint(x: 515, y: 540))
            cg.addLine(to: CGPoint(x: 470, y: 490))
            cg.addLine(to: CGPoint(x: 284, y: 390))
            cg.addLine(to: KaijuTableLayout.hexShieldPos)
            cg.strokePath()
            cg.restoreGState()

            // 7. Subway Tunnel schematic track under the playfield (behind towerC -> Railgun)
            cg.saveGState()
            let subPath = CGMutablePath()
            subPath.move(to: KaijuTableLayout.subwayPortalPos)
            subPath.addQuadCurve(to: KaijuTableLayout.railgunLoaderPos, control: CGPoint(x: 135, y: 740))
            cg.addPath(subPath)
            cg.setStrokeColor(UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.65).cgColor)
            cg.setLineWidth(18)
            cg.setLineCap(.round)
            cg.strokePath()

            cg.addPath(subPath)
            cg.setStrokeColor(UIColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 0.38).cgColor)
            cg.setLineWidth(6)
            cg.setLineDash(phase: 0, lengths: [12, 8])
            cg.strokePath()
            cg.restoreGState()

            // 8. Central Comic-Book Emblem ("KAIJU PROTOCOL · SECTOR 12")
            drawCentralEmblem(cg, at: CGPoint(x: 284, y: 430))

            // 9. Plunger lane hazard stripes
            cg.saveGState()
            cg.setFillColor(UIColor(red: 1.0, green: 0.85, blue: 0.20, alpha: 0.12).cgColor)
            for y in stride(from: CGFloat(140), through: 900, by: 36) {
                cg.fill(CGRect(x: 552, y: y, width: 33, height: 14))
            }
            cg.restoreGState()

            if includeTableParts {
                drawSchematicTableParts(cg)
            }
        }
    }

    private static func drawSchematicTableParts(_ cg: CGContext) {
        cg.saveGState()
        func strokePolyline(_ pts: [CGPoint], color: UIColor, width: CGFloat) {
            guard let first = pts.first else { return }
            cg.beginPath()
            cg.move(to: first)
            for p in pts.dropFirst() { cg.addLine(to: p) }
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(width)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.strokePath()
        }

        let railCyan = UIColor(red: 0.18, green: 0.88, blue: 1.0, alpha: 0.85)
        let wallInk = UIColor(red: 0.72, green: 0.80, blue: 0.94, alpha: 0.72)
        strokePolyline(KaijuTableLayout.outerWall, color: wallInk, width: 5)
        strokePolyline(KaijuTableLayout.rightApron, color: wallInk, width: 4.5)
        strokePolyline(KaijuTableLayout.leftOrbitInner, color: railCyan, width: 4)
        strokePolyline(KaijuTableLayout.rightOrbitInner, color: railCyan, width: 4)
        strokePolyline(KaijuTableLayout.leftLaneGuide, color: railCyan, width: 4)
        strokePolyline(KaijuTableLayout.rightLaneGuide, color: railCyan, width: 4)
        strokePolyline(KaijuTableLayout.subwayRampLowU, color: UIColor(red: 1.0, green: 0.82, blue: 0.20, alpha: 0.85), width: 4)
        strokePolyline(KaijuTableLayout.mechaRampLowU, color: UIColor(red: 1.0, green: 0.45, blue: 0.25, alpha: 0.85), width: 4)

        // Three comic skyscraper towers
        for spec in KaijuTableLayout.towerSpecs {
            let rect = CGRect(x: spec.center.x - spec.size.width / 2,
                              y: spec.center.y - spec.size.height / 2,
                              width: spec.size.width,
                              height: spec.size.height)
            cg.setFillColor(UIColor(red: 0.16, green: 0.30, blue: 0.56, alpha: 0.95).cgColor)
            cg.fill(rect)
            cg.setStrokeColor(UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1).cgColor)
            cg.setLineWidth(3)
            cg.stroke(rect)
        }

        // Kaiju Jaw Core centerpiece
        let kPos = KaijuTableLayout.kaijuCorePos
        let kR = KaijuTableLayout.kaijuCoreRadius + 10
        cg.setFillColor(UIColor(red: 0.95, green: 0.24, blue: 0.24, alpha: 0.92).cgColor)
        cg.fillEllipse(in: CGRect(x: kPos.x - kR, y: kPos.y - kR, width: kR * 2, height: kR * 2))
        cg.setStrokeColor(UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1).cgColor)
        cg.setLineWidth(4)
        cg.strokeEllipse(in: CGRect(x: kPos.x - kR, y: kPos.y - kR, width: kR * 2, height: kR * 2))

        // Reactor bumpers
        for c in KaijuTableLayout.bumperCenters {
            let r = KaijuTableLayout.bumperRadius
            cg.setFillColor(UIColor(red: 0.12, green: 0.78, blue: 0.96, alpha: 0.92).cgColor)
            cg.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineWidth(3)
            cg.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }

        // Sweeping Railgun turret & laser beam
        let rg = KaijuTableLayout.railgunPivot
        cg.setFillColor(UIColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 0.95).cgColor)
        cg.fillEllipse(in: CGRect(x: rg.x - 16, y: rg.y - 16, width: 32, height: 32))
        cg.setStrokeColor(UIColor(red: 0.15, green: 0.95, blue: 1.0, alpha: 0.65).cgColor)
        cg.setLineWidth(3)
        cg.move(to: rg)
        cg.addLine(to: CGPoint(x: rg.x + 170, y: rg.y + 150))
        cg.strokePath()

        // Power Grid standup targets
        cg.setFillColor(UIColor(red: 1.0, green: 0.86, blue: 0.20, alpha: 0.95).cgColor)
        for p in KaijuTableLayout.gridCenters {
            cg.fill(CGRect(x: p.x - 6, y: p.y - 11, width: 12, height: 22))
        }

        // Slingshots
        for s in [KaijuTableLayout.leftSling, KaijuTableLayout.rightSling] {
            cg.beginPath()
            cg.move(to: s.top); cg.addLine(to: s.corner); cg.addLine(to: s.tip); cg.closePath()
            cg.setFillColor(UIColor(red: 0.98, green: 0.30, blue: 0.24, alpha: 0.9).cgColor)
            cg.fillPath()
            cg.setStrokeColor(UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1).cgColor)
            cg.setLineWidth(3)
            cg.strokePath()
        }

        // Flippers & Hex-Shield
        let fl = KaijuTableLayout.flipperLength
        let rest = KaijuTableLayout.flipperRestAngle
        let lf = KaijuTableLayout.leftFlipperPivot
        let rf = KaijuTableLayout.rightFlipperPivot
        strokePolyline([lf, CGPoint(x: lf.x + cos(-rest) * fl, y: lf.y + sin(-rest) * fl)],
                       color: UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1), width: 14)
        strokePolyline([rf, CGPoint(x: rf.x - cos(-rest) * fl, y: rf.y + sin(-rest) * fl)],
                       color: UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1), width: 14)
        let hs = KaijuTableLayout.hexShieldPos
        cg.setFillColor(UIColor(red: 0.15, green: 0.95, blue: 1.0, alpha: 0.95).cgColor)
        cg.fillEllipse(in: CGRect(x: hs.x - 10, y: hs.y - 10, width: 20, height: 20))
        cg.restoreGState()
    }

    private static func drawSearchlight(_ cg: CGContext, from origin: CGPoint, angle: CGFloat, spread: CGFloat, length: CGFloat, color: UIColor) {
        let p1 = CGPoint(x: origin.x + cos(angle - spread) * length, y: origin.y + sin(angle - spread) * length)
        let p2 = CGPoint(x: origin.x + cos(angle + spread) * length, y: origin.y + sin(angle + spread) * length)
        cg.beginPath()
        cg.move(to: origin)
        cg.addLine(to: p1)
        cg.addLine(to: p2)
        cg.closePath()
        cg.setFillColor(color.cgColor)
        cg.fillPath()
    }

    private static func drawHalftoneBand(_ cg: CGContext, yRange: StrideThrough<CGFloat>, xRange: StrideThrough<CGFloat>,
                                         color: UIColor, maxRadius: CGFloat, upward: Bool) {
        cg.saveGState()
        cg.setFillColor(color.cgColor)
        let ys = Array(yRange)
        guard let lo = ys.first, let hi = ys.last, hi > lo else { cg.restoreGState(); return }
        for (row, y) in ys.enumerated() {
            let t = upward ? (y - lo) / (hi - lo) : (hi - y) / (hi - lo)
            let r = max(0.8, maxRadius * t)
            let offset: CGFloat = (row % 2 == 0) ? 0 : 8
            for x in xRange {
                cg.fillEllipse(in: CGRect(x: x + offset - r, y: y - r, width: r * 2, height: r * 2))
            }
        }
        cg.restoreGState()
    }

    private static func drawCentralEmblem(_ cg: CGContext, at center: CGPoint) {
        cg.saveGState()
        // Outer hazard ring
        let outerR: CGFloat = 66
        cg.setFillColor(UIColor(red: 0.08, green: 0.11, blue: 0.20, alpha: 0.88).cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))
        cg.setStrokeColor(UIColor(red: 1.0, green: 0.26, blue: 0.26, alpha: 0.85).cgColor)
        cg.setLineWidth(4.5)
        cg.strokeEllipse(in: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))

        let innerR: CGFloat = 56
        cg.setStrokeColor(UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 0.72).cgColor)
        cg.setLineWidth(2.0)
        cg.setLineDash(phase: 0, lengths: [10, 6])
        cg.strokeEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
        cg.setLineDash(phase: 0, lengths: [])

        // Draw crisp comic title text (flip locally back to UIKit Y-down for NSString drawing)
        cg.translateBy(x: center.x, y: center.y)
        cg.scaleBy(x: 1, y: -1)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "AvenirNext-HeavyItalic", size: 22) ?? UIFont.boldSystemFont(ofSize: 22),
            .foregroundColor: UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1),
            .strokeColor: UIColor.black,
            .strokeWidth: -3.5,
        ]
        let title = "KAIJU" as NSString
        let tSize = title.size(withAttributes: titleAttrs)
        title.draw(at: CGPoint(x: -tSize.width / 2, y: -22), withAttributes: titleAttrs)

        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "AvenirNext-Heavy", size: 12) ?? UIFont.boldSystemFont(ofSize: 12),
            .foregroundColor: UIColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 1),
        ]
        let sub = "PROTOCOL" as NSString
        let sSize = sub.size(withAttributes: subAttrs)
        sub.draw(at: CGPoint(x: -sSize.width / 2, y: 2), withAttributes: subAttrs)

        let secAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "AvenirNext-Bold", size: 8.5) ?? UIFont.boldSystemFont(ofSize: 8.5),
            .foregroundColor: UIColor(white: 0.78, alpha: 0.85),
        ]
        let sec = "SECTOR 12" as NSString
        let secSize = sec.size(withAttributes: secAttrs)
        sec.draw(at: CGPoint(x: -secSize.width / 2, y: 18), withAttributes: secAttrs)
        cg.restoreGState()
    }
}

// MARK: - Reactive Comic Shot-Arrow Chevron Insert

final class KaijuShotInsert: SKNode {
    let shotId: String
    private let arrow: SKShapeNode
    private let halo: SKShapeNode
    private var currentState: State = .off

    enum State: Equatable {
        case off
        case solid(SKColor)
        case pulse(SKColor)
    }

    init(shotId: String, at point: CGPoint, angle: CGFloat) {
        self.shotId = shotId
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 14))
        path.addLine(to: CGPoint(x: 11, y: -8))
        path.addLine(to: CGPoint(x: 0, y: -3))
        path.addLine(to: CGPoint(x: -11, y: -8))
        path.closeSubpath()

        halo = SKShapeNode(path: path)
        halo.fillColor = .clear
        halo.strokeColor = .clear
        halo.lineWidth = 4.5
        halo.glowWidth = 8.0
        halo.blendMode = .add
        halo.setScale(1.24)

        let bezel = SKShapeNode(path: path)
        bezel.fillColor = SKColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 0.92)
        bezel.strokeColor = SKColor(white: 0.72, alpha: 0.78)
        bezel.lineWidth = 2.2
        bezel.lineJoin = .round
        bezel.setScale(1.18)

        arrow = SKShapeNode(path: path)
        arrow.fillColor = SKColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 0.92)
        arrow.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
        arrow.lineWidth = 2.0
        arrow.lineJoin = .round

        super.init()
        position = point
        zRotation = angle
        zPosition = 5
        addChild(bezel)
        addChild(halo)
        addChild(arrow)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func setState(_ state: State) {
        guard state != currentState else { return }
        currentState = state
        arrow.removeAllActions()
        halo.removeAllActions()
        arrow.alpha = 1.0
        halo.alpha = 0.0

        switch state {
        case .off:
            arrow.fillColor = SKColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 0.92)
            halo.strokeColor = .clear
            halo.fillColor = .clear
        case .solid(let color):
            arrow.fillColor = color.withAlphaComponent(1.0)
            halo.strokeColor = color.withAlphaComponent(0.85)
            halo.fillColor = color.withAlphaComponent(0.28)
            halo.alpha = 0.85
        case .pulse(let color):
            arrow.fillColor = color.withAlphaComponent(1.0)
            halo.strokeColor = color
            halo.fillColor = color.withAlphaComponent(0.40)
            halo.alpha = 1.0
            let blink = SKAction.repeatForever(.sequence([
                .fadeAlpha(to: 0.35, duration: 0.24),
                .fadeAlpha(to: 1.0, duration: 0.24),
            ]))
            arrow.run(blink)
            halo.run(blink)
        }
    }
}

// MARK: - Mid-Playfield Kaiju Boss Progress Badges (Tidebreaker / Voltjaw / Apex Rex)

final class KaijuBossBadge: SKNode {
    let boss: KaijuBoss
    private let bg: SKShapeNode
    private let label: SKLabelNode

    init(boss: KaijuBoss, at point: CGPoint) {
        self.boss = boss
        bg = SKShapeNode(rectOf: CGSize(width: 72, height: 18), cornerRadius: 5)
        bg.fillColor = SKColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 0.85)
        bg.strokeColor = SKColor(white: 0.35, alpha: 0.6)
        bg.lineWidth = 1.8

        label = SKLabelNode(text: boss.title)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 8.0
        label.fontColor = SKColor(white: 0.6, alpha: 0.9)
        label.verticalAlignmentMode = .center

        super.init()
        position = point
        zPosition = 2
        addChild(bg)
        bg.addChild(label)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(active: Bool, defeated: Bool) {
        bg.removeAllActions()
        bg.alpha = 1.0
        if defeated {
            bg.fillColor = SKColor(red: 1.0, green: 0.85, blue: 0.20, alpha: 0.95)
            bg.strokeColor = .black
            label.fontColor = .black
        } else if active {
            bg.fillColor = KaijuJawHead.palette(for: boss).primary
            bg.strokeColor = .white
            label.fontColor = .black
            bg.run(.repeatForever(.sequence([.fadeAlpha(to: 0.5, duration: 0.28), .fadeAlpha(to: 1.0, duration: 0.28)])))
        } else {
            bg.fillColor = SKColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 0.85)
            bg.strokeColor = SKColor(white: 0.35, alpha: 0.6)
            label.fontColor = SKColor(white: 0.62, alpha: 0.85)
        }
    }

    func setAttractLit(_ lit: Bool) {
        bg.removeAllActions()
        bg.alpha = 1.0
        if lit {
            bg.fillColor = KaijuJawHead.palette(for: boss).accent
            bg.strokeColor = .white
            label.fontColor = .black
        } else {
            bg.fillColor = SKColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 0.85)
            bg.strokeColor = SKColor(white: 0.35, alpha: 0.6)
            label.fontColor = SKColor(white: 0.62, alpha: 0.85)
        }
    }
}
