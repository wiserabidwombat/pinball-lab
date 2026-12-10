import CoreGraphics
import SpriteKit
import UIKit
import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): T12 M5 v1 — Phase 1 Visual Foundation & Hardware.
// 600 x 1300 full-length 2-flipper playfield on CHOMP!'s proven real-scale baseline:
//   - ballRadius 15 (30 pt real 1-1/16" scale), gravity -6.0 (real 6.5° rolling ball)
//   - 80 pt VPX coil + 0.5 ms sub-stepped flippers (51° modern stroke)
//   - All ball passages >= 45 pt (1.5 ball diameters) and solid ramp low-end U-walls.

enum KaijuTableLayout {
    static let worldSize = CGSize(width: 600, height: 1300)

    // MARK: Visual Perspective & Baked PBR Art (Phase 1)
    static let oblique: CGFloat = 0.4040
    static let parallaxDepth: CGFloat = 1600
    static let rampTopHeight: CGFloat = 44
    static let artPxPerPt: CGFloat = 6
    static let floorPxPerPt: CGFloat = 3

    /// Bounding rects (world points) matching `tools/kaiju_render_hardware.py` ramp renders.
    static let subwayRampArtRect = CGRect(x: 40, y: 416, width: 150, height: 420)
    static let mechaRampArtRect  = CGRect(x: 378, y: 416, width: 164, height: 420)

    /// Height profile (world points above floor) for warping the smoked-acrylic + chrome wireform ramps.
    static func rampHeight(at p: CGPoint, mouthY: CGFloat = 745, peakY: CGFloat = 800, exitY: CGFloat = 440) -> CGFloat {
        if p.y >= mouthY {
            let t = min(max((p.y - mouthY) / max(peakY - mouthY, 1), 0), 1)
            return rampTopHeight * (0.25 + 0.75 * t)
        } else {
            let t = min(max((p.y - exitY) / max(mouthY - exitY, 1), 0), 1)
            return rampTopHeight * (0.15 + 0.85 * sin(t * .pi * 0.5))
        }
    }

    /// Loads a baked Cycles PBR sprite (`name.png`) with optional tangent normal map (`name_n.png`).
    /// Returns `nil` when the PNG has not been rendered yet so every part falls back cleanly to vector art.
    static func artSprite(_ name: String, pxPerPt: CGFloat = artPxPerPt, lit: Bool = true) -> SKSpriteNode? {
        guard let image = UIImage(named: name) else { return nil }
        let sprite = SKSpriteNode(texture: SKTexture(image: image))
        sprite.size = CGSize(width: image.size.width * image.scale / pxPerPt,
                             height: image.size.height * image.scale / pxPerPt)
        if lit, let normImg = UIImage(named: name + "_n") {
            sprite.normalTexture = SKTexture(image: normImg)
            sprite.lightingBitMask = KaijuLighting.spriteMask
        }
        return sprite
    }

    // MARK: Physics (CHOMP! real-scale baseline)
    static let gravity: CGFloat = -6.0
    static let ballRadius: CGFloat = 15
    static let ballMass: CGFloat = 0.08
    static let ballRestitution: CGFloat = 0.1
    static var maxBallSpeed: CGFloat { LabOverrides.cg("Kaiju.maxSpeed", 3500) }
    static let wallRestitution: CGFloat = 0.3
    static let wallFriction: CGFloat = 0.1
    static let railRestitution: CGFloat = 0.15
    static let railFriction: CGFloat = 0.02

    // MARK: Outer Cabinet & Plunger Lane (widened for 30 pt ball)
    static let leftWallX: CGFloat = 20
    static let rightWallX: CGFloat = 589        // 41 pt shooter lane (exact CHOMP! width)
    static let laneWallX: CGFloat = 548
    static let laneFloorY: CGFloat = 40
    static let archStartY: CGFloat = 1000
    static let topY: CGFloat = 1270
    static let apronTopY: CGFloat = 185
    static let drainEdgeX: CGFloat = 250
    static let drainEdgeY: CGFloat = 105
    static let drainLipY: CGFloat = 85
    static var laneCenterX: CGFloat { (laneWallX + rightWallX) / 2 }
    static let mirrorSum: CGFloat = leftWallX + laneWallX   // 568
    static func mirrored(_ p: CGPoint) -> CGPoint { CGPoint(x: mirrorSum - p.x, y: p.y) }

    // MARK: Flippers (CHOMP! real-scale VPX coil model + Upper Right 3rd Mini-Flipper)
    static let leftFlipperPivot = CGPoint(x: 179, y: 220)
    static let rightFlipperPivot = CGPoint(x: 389, y: 220)
    static let flipperLength: CGFloat = 80                  // tip gap ~59.4 pt (~2 balls)
    static let flipperPivotRadius: CGFloat = 12
    static let flipperTipRadius: CGFloat = 6
    static let flipperRestAngle: CGFloat = .pi / 6
    static let flipperTravel: CGFloat = 51 * .pi / 180      // VPX standard modern 51° stroke

    // Upper 3rd Mini-Flipper on right mid-wall (below Power Grid, fires cross-table into Railgun / Subway Ramp)
    static let upperFlipperPivot = CGPoint(x: 522, y: 486)
    static let upperFlipperLength: CGFloat = 56
    static let upperFlipperPivotRadius: CGFloat = 10
    static let upperFlipperTipRadius: CGFloat = 5.5
    /// Sloped steel guide feeding right-wall returns cleanly onto the upper mini-flipper (blocks pivot pocket).
    static let upperFlipperGuide: [CGPoint] = [
        CGPoint(x: 548, y: 524),
        CGPoint(x: 524, y: 496),
        CGPoint(x: 524, y: 476),
        CGPoint(x: 548, y: 468),
    ]

    // Center Playfield Toy: Jaeger Reactor Magnet ("Breach Vortex" & 2x Drift Sync)
    static let reactorMagnetPos = CGPoint(x: 284, y: 540)
    static let reactorMagnetRadius: CGFloat = 30
    static let reactorCaptureRadius: CGFloat = 26
    static let reactorHoldSeconds: TimeInterval = 0.62
    static let reactorCooldown: TimeInterval = 4.5
    static let reactorSlingSpeed: CGFloat = 920
    static let driftSyncSeconds: TimeInterval = 20.0
    static let plasmaComboWindow: TimeInterval = 2.4
    static var flipperUpSpeed: CGFloat { LabOverrides.cg("Kaiju.flipUp", 35) }
    static var flipperDownSpeed: CGFloat { LabOverrides.cg("Kaiju.flipDown", 14) }
    static var flipperRestitution: CGFloat { LabOverrides.cg("Kaiju.flipBounce", 0.3) }
    static let flipperMass: CGFloat = 2
    static let flipperFriction: CGFloat = 0.4

    // VPX coil + 0.5 ms sub-stepped flipper model (exact CHOMP! tuning)
    static let flipperModel = true
    static let flipperCoilAccel: CGFloat = 1200
    static let flipperCoilRamp: CGFloat = 0.006
    static let flipperMaxSpeed: CGFloat = 1000
    static let flipperElasticity: CGFloat = 0.85
    static let flipperElasticityFalloff: CGFloat = 0.35
    static let flipperRubberFriction: CGFloat = 0
    static let flipperBounceThreshold: CGFloat = 600

    static var leftGuideEnd: CGPoint {
        let r = flipperPivotRadius + 1
        return CGPoint(x: leftFlipperPivot.x + r * sin(flipperRestAngle),
                       y: leftFlipperPivot.y + r * cos(flipperRestAngle))
    }

    // MARK: Plunger & Launch Gate
    static let plungerSize = CGSize(width: 24, height: 50)
    static let plungerRestTop: CGFloat = 120
    static var plungerRestPosition: CGPoint {
        CGPoint(x: laneCenterX, y: plungerRestTop - plungerSize.height / 2)
    }
    static let plungerMaxPull: CGFloat = 60
    static let minLaunchSpeed: CGFloat = 1020
    static let maxLaunchSpeed: CGFloat = 2050
    static let tapLaunchPower: CGFloat = 0.62
    static let plungerZoneMinX: CGFloat = 0.62
    static let plungerZoneMinY: CGFloat = 0.55

    static let laneWallTop: CGFloat = 955
    static var gateLow: CGPoint { CGPoint(x: laneWallX, y: laneWallTop) }
    static var gateHigh: CGPoint { CGPoint(x: rightWallX, y: laneWallTop + 28) }

    // MARK: Lower Cabinet — CHOMP! Real-Scale Inlanes, Outlanes, Slingshots, Kickback, Hex-Shield
    static let laneGuideX: CGFloat = 74
    static let laneGuideTop: CGFloat = 405
    static let laneGuideBend: CGFloat = 315
    static var leftLaneGuide: [CGPoint] {
        [CGPoint(x: laneGuideX, y: laneGuideTop), CGPoint(x: laneGuideX, y: laneGuideBend), leftGuideEnd]
    }
    static var rightLaneGuide: [CGPoint] { leftLaneGuide.map { mirrored($0) } }

    static let leftSling = (top: CGPoint(x: 124, y: 425),
                            corner: CGPoint(x: 124, y: 355),
                            tip: CGPoint(x: 160, y: 320))
    static var rightSling: (top: CGPoint, corner: CGPoint, tip: CGPoint) {
        (mirrored(leftSling.top), mirrored(leftSling.corner), mirrored(leftSling.tip))
    }
    static let slingKickSpeed: CGFloat = 780                // tuned for -6.0 gravity
    static let slingKickFrom: CGFloat = 0.06
    static let slingKickTo: CGFloat = 0.94
    static let slingTopPostRadius: CGFloat = 7
    static let slingTipPostRadius: CGFloat = 6
    static let slingCornerPostRadius: CGFloat = 5.5

    static var rightApron: [CGPoint] {
        [CGPoint(x: laneWallX, y: apronTopY),
         CGPoint(x: mirrorSum - drainEdgeX, y: drainEdgeY),
         CGPoint(x: mirrorSum - drainEdgeX, y: drainLipY)]
    }
    static let outlaneWallBottom: CGFloat = 215
    static var leftOutlaneWall: [CGPoint] {
        [CGPoint(x: laneGuideX, y: laneGuideBend), CGPoint(x: laneGuideX, y: outlaneWallBottom)]
    }
    static var rightOutlaneWall: [CGPoint] { leftOutlaneWall.map { mirrored($0) } }
    static let leftOutlanePostTip = CGPoint(x: 64, y: 417)
    static var leftOutlanePostRail: [CGPoint] { [CGPoint(x: laneGuideX, y: laneGuideTop), leftOutlanePostTip] }
    static var rightOutlanePostRail: [CGPoint] { leftOutlanePostRail.map { mirrored($0) } }

    static let inlaneRolloverXs: [CGFloat] = [47, 99, 469, 521]
    static let inlaneRolloverY: CGFloat = 370
    static let laneSensorSize = CGSize(width: 36, height: 10)

    // Toy 5: Pop-Up Hex-Shield Barrier between lower flippers
    static let hexShieldPos = CGPoint(x: 284, y: 162)
    static let hexShieldRadius: CGFloat = 10
    static let hexShieldRestitution: CGFloat = 0.65
    static let hexShieldDropDelay: TimeInterval = 0.6

    // Left Outlane Kickback (x = 20..74)
    static let kickbackLamp = CGPoint(x: 47, y: 300)
    static let kickbackMaxX: CGFloat = 74
    static let kickbackTriggerY: CGFloat = 240
    static let kickbackSpeed: CGFloat = 1380
    static let kickbackLaneX: CGFloat = 47

    // MARK: Toy 1 — Destructible City Skyline (51 pt gaps >= 1.7 ball diameters, clear of ramp LowU backs)
    static let towerMaxHP = 3
    static let towerSpecs: [(id: String, name: String, center: CGPoint, size: CGSize)] = [
        ("towerL", "WEST TOWER",   CGPoint(x: 186, y: 855), CGSize(width: 38, height: 28)),
        ("towerC", "METRO SPIRE",  CGPoint(x: 284, y: 815), CGSize(width: 56, height: 30)),
        ("towerR", "EAST TOWER",   CGPoint(x: 382, y: 855), CGSize(width: 38, height: 28)),
    ]

    // MARK: Toy 2 — Interactive Sweeping Railgun (Left Mid-Wall)
    static let railgunPivot = CGPoint(x: 56, y: 565)
    static let railgunLoaderPos = CGPoint(x: 56, y: 565)
    static let railgunCaptureRadius: CGFloat = 26
    static let railgunMuzzleOffset: CGFloat = 38
    static let railgunFireSpeed: CGFloat = 1950
    static let railgunMinAngle: CGFloat = 22 * .pi / 180
    static let railgunMaxAngle: CGFloat = 76 * .pi / 180
    static let railgunSweepSpeed: CGFloat = 1.35
    static let railgunAutoFireSeconds: TimeInterval = 5.0
    static let railgunCooldown: TimeInterval = 0.8
    /// Solid convex housing behind the Railgun so balls roll cleanly off its roof/floor with zero trapped pockets.
    static let railgunSolid = [
        CGPoint(x: 20, y: 504),
        CGPoint(x: 48, y: 538),
        CGPoint(x: 52, y: 598),
        CGPoint(x: 20, y: 636),
    ]

    // MARK: Toy 3 — Kaiju Jaw Magnet (Upper-Centerpiece)
    static let kaijuCorePos = CGPoint(x: 284, y: 1005)
    static let kaijuCoreRadius: CGFloat = 28
    static let kaijuJawCaptureRadius: CGFloat = 36
    static let kaijuJawHoldSeconds: TimeInterval = 0.8
    static let kaijuJawCooldown: TimeInterval = 0.9
    static let kaijuEjectSpeed: CGFloat = 460

    // MARK: Toy 4 — Hidden Subway Tunnel (Behind towerC -> Railgun Loader)
    static let subwayPortalPos = CGPoint(x: 284, y: 912)
    static let subwayCaptureRadius: CGFloat = 22
    static let subwayTransitSeconds: TimeInterval = 0.45

    // MARK: Right Mid-Wall — Power Grid 3-Bank (grid0..grid2)
    static let gridTargetSize = CGSize(width: 26, height: 8)
    static let gridNormal: CGFloat = 192 * .pi / 180
    static let gridCenters = [
        CGPoint(x: 522, y: 542),
        CGPoint(x: 516, y: 572),
        CGPoint(x: 510, y: 602),
    ]
    static let gridLabels = ["G1", "G2", "G3"]
    /// Solid backing behind the Power Grid standups capped at laneWallX (548) so the plunger lane stays clear.
    static let gridSolid = [
        CGPoint(x: 528, y: 524),
        CGPoint(x: 506, y: 620),
        CGPoint(x: 548, y: 656),
        CGPoint(x: 548, y: 524),
    ]
    static let gridRoof = [CGPoint(x: 506, y: 620), CGPoint(x: 548, y: 656)]

    // MARK: Orbits & Spinner (52 pt wide = 1.73 ball diameters)
    static func archOffset(inset: CGFloat, rightHalf: Bool, xRange: ClosedRange<CGFloat>) -> [CGPoint] {
        let mid = CGPoint(x: worldSize.width / 2, y: topY)
        let (p0, c, p1) = rightHalf
            ? (mid, CGPoint(x: rightWallX, y: topY), CGPoint(x: rightWallX, y: archStartY))
            : (CGPoint(x: leftWallX, y: archStartY), CGPoint(x: leftWallX, y: topY), mid)
        var points: [CGPoint] = []
        for i in 0...64 {
            let t = CGFloat(i) / 64, u = 1 - t
            let p = CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p1.x,
                            y: u * u * p0.y + 2 * u * t * c.y + t * t * p1.y)
            let d = CGVector(dx: 2 * u * (c.x - p0.x) + 2 * t * (p1.x - c.x),
                             dy: 2 * u * (c.y - p0.y) + 2 * t * (p1.y - c.y))
            let l = max(hypot(d.dx, d.dy), 0.001)
            let q = CGPoint(x: p.x + d.dy / l * inset, y: p.y - d.dx / l * inset)
            if xRange.contains(q.x) { points.append(q) }
        }
        return points
    }

    static let leftOrbitTip = CGPoint(x: 96, y: 830)
    static let leftOrbitBend = CGPoint(x: 72, y: 875)
    static var leftOrbitInner: [CGPoint] {
        [leftOrbitTip, leftOrbitBend] + archOffset(inset: 52, rightHalf: false, xRange: 0...164)
    }

    static let rightOrbitTip = CGPoint(x: 466, y: 705)
    static let rightOrbitBend = CGPoint(x: 496, y: 745)
    static var rightOrbitInner: [CGPoint] {
        [rightOrbitTip, rightOrbitBend] + archOffset(inset: 93, rightHalf: true, xRange: 406...600).reversed()
    }

    static let leftOrbitArm = TourSwitch(a: CGPoint(x: leftWallX, y: 970), b: CGPoint(x: 72, y: 970),
                                         forward: CGVector(dx: 0, dy: 1))
    static let rightOrbitArm = TourSwitch(a: CGPoint(x: 496, y: 900), b: CGPoint(x: laneWallX, y: 900),
                                          forward: CGVector(dx: 0, dy: 1))
    static let orbitMade = TourSwitch(a: CGPoint(x: 284, y: 1214), b: CGPoint(x: 284, y: 1275),
                                      forward: CGVector(dx: 1, dy: 0))
    static let orbitMadeWithin: TimeInterval = 2.4

    // Right Airstrike Spinner
    static let airstrikeSpinnerLine = (a: CGPoint(x: 496, y: 815), b: CGPoint(x: laneWallX, y: 815))
    static let airstrikeSpinnerSwitch = TourSwitch(a: airstrikeSpinnerLine.a, b: airstrikeSpinnerLine.b,
                                                   forward: CGVector(dx: 0, dy: 1))

    // MARK: Left Subway Ramp & Right Mecha Ramp (54 pt mouths + solid low-end U-walls for floor balls)
    static let subwayRampMouth = CGPoint(x: 138, y: 745)
    static let subwayRampSensor = TourSwitch(a: CGPoint(x: 111, y: 750), b: CGPoint(x: 165, y: 744),
                                             forward: CGVector(dx: -0.15, dy: 0.99))
    /// Solid floor-layer U-wall at the low end of Subway Ramp (54 pt deep so 3,200 pt/s shots cross the sensor before the back wall).
    static let subwayRampLowU: [CGPoint] = [
        CGPoint(x: 111, y: 748),
        CGPoint(x: 106, y: 796),
        CGPoint(x: 160, y: 790),
        CGPoint(x: 165, y: 742),
    ]
    static let subwayRampExit = CGPoint(x: 99, y: 440)      // feeds CHOMP! left inlane center

    static let mechaRampMouth = CGPoint(x: 430, y: 745)
    static let mechaRampSensor = TourSwitch(a: CGPoint(x: 403, y: 744), b: CGPoint(x: 457, y: 750),
                                            forward: CGVector(dx: 0.15, dy: 0.99))
    /// Solid floor-layer U-wall at the low end of Mecha Ramp (54 pt deep so 3,200 pt/s shots cross the sensor before the back wall).
    static let mechaRampLowU: [CGPoint] = [
        CGPoint(x: 403, y: 742),
        CGPoint(x: 408, y: 790),
        CGPoint(x: 462, y: 796),
        CGPoint(x: 457, y: 748),
    ]
    static let mechaRampExit = CGPoint(x: 508, y: 512)      // feeds upper mini-flipper for cross-table Plasma Loop combos (rolls to right inlane if unflipped)
    static let rampReturnTransit: TimeInterval = 0.7

    // MARK: Top D-E-F Rollover Lanes (48 pt wide = 1.6 ball diameters) & Reactor Bumpers
    static let defLetters = ["D", "E", "F"]
    static let defPostXs: [CGFloat] = [212, 260, 308, 356]
    static let defPostBottom: CGFloat = 1170
    static let defPostTop: CGFloat = 1212
    static var defLaneXs: [CGFloat] { zip(defPostXs, defPostXs.dropFirst()).map { ($0 + $1) / 2 } }
    static let defRolloverY: CGFloat = 1192
    static let defLampY: CGFloat = 1150

    static let bumperRadius: CGFloat = 22
    static let bumperKickSpeed: CGFloat = 980               // tuned for -6.0 gravity
    static let bumperCenters = [
        CGPoint(x: 184, y: 1082),
        CGPoint(x: 384, y: 1082),
        CGPoint(x: 284, y: 1108),
    ]

    // Plunge Hook & Top One-Way Orbit Gate (tangent to rightWallX = 589 arch at t = 0.25, R = 120; guides 60–100% plunges into D-E-F)
    static let plungeHook: [CGPoint] = [
        CGPoint(x: 426.4, y: 1253.1),
        CGPoint(x: 419.5, y: 1255.1),
        CGPoint(x: 412.5, y: 1256.6),
        CGPoint(x: 405.3, y: 1257.7),
        CGPoint(x: 398.2, y: 1258.3),
        CGPoint(x: 391.0, y: 1258.6),
        CGPoint(x: 383.8, y: 1258.3),
        CGPoint(x: 376.6, y: 1257.7),
        CGPoint(x: 369.5, y: 1256.7),
        CGPoint(x: 362.5, y: 1255.2),
        CGPoint(x: 355.5, y: 1253.3),
        CGPoint(x: 348.7, y: 1250.9),
        CGPoint(x: 342.0, y: 1248.2),
    ]
    static let plungeClearsBelowY: CGFloat = 900
    static let orbitGateTop = CGPoint(x: 366, y: 1265.0)
    static let orbitGateBottom = CGPoint(x: 366, y: 1214)

    // MARK: Rules Defaults
    static let ballsPerGame = 3
    static let bannerSeconds: TimeInterval = 1.6
    static let ballSaveSeconds: TimeInterval = 8.0

    // MARK: Outer Wall Polyline
    static var outerWall: [CGPoint] {
        var points: [CGPoint] = [
            CGPoint(x: drainEdgeX, y: drainLipY),
            CGPoint(x: drainEdgeX, y: drainEdgeY),
            CGPoint(x: leftWallX, y: apronTopY),
            CGPoint(x: leftWallX, y: archStartY),
        ]
        let midX = worldSize.width / 2
        points += quadCurve(from: CGPoint(x: leftWallX, y: archStartY),
                            control: CGPoint(x: leftWallX, y: topY),
                            to: CGPoint(x: midX, y: topY))
        points += quadCurve(from: CGPoint(x: midX, y: topY),
                            control: CGPoint(x: rightWallX, y: topY),
                            to: CGPoint(x: rightWallX, y: archStartY))
        points += [
            CGPoint(x: rightWallX, y: laneFloorY),
            CGPoint(x: laneWallX, y: laneFloorY),
            CGPoint(x: laneWallX, y: laneWallTop),
        ]
        return points
    }

    static func quadCurve(from p0: CGPoint, control c: CGPoint, to p1: CGPoint,
                          segments: Int = 16) -> [CGPoint] {
        (1...segments).map { i in
            let t = CGFloat(i) / CGFloat(segments)
            let u = 1 - t
            return CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p1.x,
                           y: u * u * p0.y + 2 * u * t * c.y + t * t * p1.y)
        }
    }
}
