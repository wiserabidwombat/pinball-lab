// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut): the table's physics and part constants. The geometry is in
// KcLayout.swift, generated from tools/kc_layout.py (checked by tools/kc_checks.py).
// T13 M1 v1: the Naturalist's (Table 11) constants, i.e. real ball scale and real physics from CHOMP! by way of
// Quest & Flipper: a 30 pt ball, 80 pt flippers, gravity −6.0, the Visual-Pinball-style flipper model with a 51° stroke,
// CHOMP!'s plunger. Same physics family as Table 12 (the Gemini-built Kaiju Protocol), for a fair comparison.
import SpriteKit
import UIKit
import CoreGraphics

enum KcTableLayout {
    // MARK: World and ball
    static let worldSize = KcLayout.worldSize
    static let gravity: CGFloat = KcLayout.gravity
    static let ballRadius: CGFloat = KcLayout.ballRadius
    static let ballMass: CGFloat = 0.08
    static let ballRestitution: CGFloat = 0.1
    static let maxBallSpeed: CGFloat = 3500
    static let wallRestitution: CGFloat = 0.3
    static let wallFriction: CGFloat = 0.1
    static let railRestitution: CGFloat = 0.15
    static let railFriction: CGFloat = 0.02
    static let postRestitution: CGFloat = 0.1

    // MARK: Art (grey box for now; Blender look development is M2)
    static let oblique: CGFloat = 0.4040
    static let upperFlipperArtBox = CGRect(x: -76, y: -15, width: 91, height: 30)
    /// T13 M2 v2: the rendered flippers (tools/kc_render_parts.py, 6 px/pt): the left flipper's image round its pivot,
    /// pointing +x, with room for its baked shadow (the right flipper's is the mirror: x −102…22).
    static let flipperArtBox = CGRect(x: -22, y: -24, width: 124, height: 44)
    /// T13 M2 v2: the rendered plunger, boxes relative to the physics block's REST centre (plungerRestPosition), with
    /// the table's lean and baked shadows. Tip and rod ride on the block; housing and spring stay put (the spring's
    /// frame follows the pull: kc_plunger_spring_0…6 at 0, 10 … 60 pt).
    static let plungerTipArtBox = CGRect(x: -22, y: -16, width: 44, height: 54)
    static let plungerRodArtBox = CGRect(x: -10, y: -112, width: 20, height: 132)
    static let plungerHousingArtBox = CGRect(x: -22, y: -178, width: 44, height: 94)
    static let plungerSpringArtBox = CGRect(x: -22, y: -112, width: 44, height: 130)
    static let plungerSpringFrames = 7
    static let rampTopHeight: CGFloat = 40
    static func artSprite(_ name: String, box: CGRect) -> SKSpriteNode? {
        guard UIImage(named: name) != nil else { return nil }
        let s = SKSpriteNode(imageNamed: name)
        s.size = box.size
        s.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
        return s
    }

    // MARK: Flippers (CHOMP!'s model and values)
    static let flipperLength: CGFloat = KcLayout.flipperLength
    static let flipperPivotRadius: CGFloat = KcLayout.flipperPivotRadius
    static let flipperTipRadius: CGFloat = KcLayout.flipperTipRadius
    static let flipperRestAngle: CGFloat = KcLayout.flipperRestAngle
    static let flipperTravel: CGFloat = KcLayout.flipperTravel
    static let flipperUpSpeed: CGFloat = 35
    static let flipperModel = true
    static let flipperCoilAccel: CGFloat = 1200
    static let flipperCoilRamp: CGFloat = 0.006
    static let flipperMaxSpeed: CGFloat = 1000
    static let flipperElasticity: CGFloat = 0.85
    static let flipperElasticityFalloff: CGFloat = 0.35
    static let flipperRubberFriction: CGFloat = 0
    static let flipperBounceThreshold: CGFloat = 600
    static let flipperRestitution: CGFloat = 0.3
    static let flipperDownSpeed: CGFloat = 14
    static let flipperMass: CGFloat = 2
    static let flipperFriction: CGFloat = 0.4

    // MARK: Slings
    static let slingKickSpeed: CGFloat = 920
    static let slingKickFrom: CGFloat = 0.06
    static let slingKickTo: CGFloat = 0.94
    static let slingTopPostRadius: CGFloat = KcLayout.slingTopPostRadius
    static let slingTipPostRadius: CGFloat = KcLayout.slingTipPostRadius
    static let slingCornerPostRadius: CGFloat = KcLayout.slingCornerPostRadius
    static let slingPostRestitution: CGFloat = 0.1

    // MARK: Plunger (CHOMP!'s, in a 45 pt lane x 548–593)
    static let plungerSize = CGSize(width: 24, height: 50)
    static let plungerRestTop: CGFloat = 120
    static var laneCenterX: CGFloat { (KcLayout.laneWallX + KcLayout.laneOuterX) / 2 }
    static var plungerRestPosition: CGPoint { CGPoint(x: laneCenterX, y: plungerRestTop - plungerSize.height / 2) }
    static let plungerMaxPull: CGFloat = 60
    static let minLaunchSpeed: CGFloat = 1050
    static let maxLaunchSpeed: CGFloat = 2310
    static let plungePowerExponent: CGFloat = 1.4
    static let tapLaunchPower: CGFloat = 0.6
    static let plungerZoneMinX: CGFloat = 0.62
    static let plungerZoneMinY: CGFloat = 0.55

    // MARK: Subways (used by scoops from M4)
    static let subwaySpeed: CGFloat = 900
    static let inlaneReleaseSpeed: CGFloat = 450

    // MARK: Ramp layer (CHOMP!'s / Quest's values; the ramps come in M3–M4)
    static let rampEntryDistance: CGFloat = 12
    static let rampMadeAfterApex: CGFloat = 10
    static let rampExitBeforeEnd: CGFloat = 15
    static let rampFriction: CGFloat = 0.05
    static let rampRestitution: CGFloat = 0.1
    static let rampRiseLength: CGFloat = 110
    static let rampEndHeight: CGFloat = 12

    // MARK: Game
    static let ballsPerGame = 3
    static let bannerSeconds: TimeInterval = 1.6
    /// The left inlane's guide as InlaneGovernor wants it: [top, bend, end at the pivot]. The right side mirrors.
    static let governorGuide: [CGPoint] = [KcLayout.laneGuidePostLeft, KcLayout.guideBendLeft,
                                           KcLayout.laneGuideLeft.last!]
    static let mirrorSum: CGFloat = KcLayout.centerX * 2

    /// T13 M3 v3: where each inlane guide meets its flipper's pivot cap, the cap's crown poked ~0.7 pt above the
    /// guide's line, and a slow ball could stop on its near-level top and go to sleep (the M3 v2 stuck run held one at
    /// (378, 227); Window Seat had the same notch). A short straight from the guide, 10 pt before its end, tangent over
    /// the crown to the cap's far side (74.5° round the left pivot), so the surface only falls toward the flipper.
    /// From tools/kc_layout.py guide_bridge_l() (gap-checked by kc_checks.py). The guide, pivots and flippers are
    /// unchanged, so the shots' timing is too.
    static let guideBridgeLeft: [CGPoint] = [CGPoint(x: 172.24, y: 215.98), CGPoint(x: 188.20, y: 211.57)]
    static let guideBridgeRight: [CGPoint] = guideBridgeLeft.map { CGPoint(x: mirrorSum - $0.x, y: $0.y) }
}
