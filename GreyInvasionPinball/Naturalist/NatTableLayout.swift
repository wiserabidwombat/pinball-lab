// Pinball Lab Table 11 (The Naturalist): the table's physics and part constants. The field station's geometry is in
// NatStationLayout.swift, generated from tools/nat_deck.py + tools/nat_layout.py.
// T11 M1 v1: real ball scale and real physics, copied from Quest & Flipper (Table 09, CHOMP!'s values): a 30 pt ball,
// 80 pt flippers, gravity −6.0, the Visual-Pinball-style flipper model with a 51° stroke, CHOMP!'s plunger.
import SpriteKit
import UIKit
import CoreGraphics

enum NatTableLayout {
    // MARK: World and ball
    static let worldSize = NatStationLayout.worldSize
    static let gravity: CGFloat = NatStationLayout.gravity
    static let ballRadius: CGFloat = NatStationLayout.ballRadius
    static let ballMass: CGFloat = 0.08
    static let ballRestitution: CGFloat = 0.1
    static let maxBallSpeed: CGFloat = 3500
    static let wallRestitution: CGFloat = 0.3
    static let wallFriction: CGFloat = 0.1
    static let railRestitution: CGFloat = 0.15
    static let railFriction: CGFloat = 0.02
    static let postRestitution: CGFloat = 0.1

    // MARK: Art (grey box for now; the field-journal art comes in the art milestone)
    static let oblique: CGFloat = 0.4040
    static let upperFlipperArtBox = CGRect(x: -76, y: -15, width: 91, height: 30)
    static let rampTopHeight: CGFloat = 40
    static func artSprite(_ name: String, box: CGRect) -> SKSpriteNode? {
        guard UIImage(named: name) != nil else { return nil }
        let s = SKSpriteNode(imageNamed: name)
        s.size = box.size
        s.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
        return s
    }

    // MARK: Flippers (CHOMP!'s model and values)
    static let flipperLength: CGFloat = NatStationLayout.flipperLength
    static let flipperPivotRadius: CGFloat = NatStationLayout.flipperPivotRadius
    static let flipperTipRadius: CGFloat = NatStationLayout.flipperTipRadius
    static let flipperRestAngle: CGFloat = NatStationLayout.flipperRestAngle
    static let flipperTravel: CGFloat = NatStationLayout.flipperTravel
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
    static let slingTopPostRadius: CGFloat = NatStationLayout.slingTopPostRadius
    static let slingTipPostRadius: CGFloat = NatStationLayout.slingTipPostRadius
    static let slingCornerPostRadius: CGFloat = NatStationLayout.slingCornerPostRadius
    static let slingPostRestitution: CGFloat = 0.1

    // MARK: Pop bumpers (under the deck) — the kick nat_deck_sim.py used
    static let bumperKick: CGFloat = 900

    // MARK: Plunger (CHOMP!'s, in a 45 pt lane x 580–625)
    static let plungerSize = CGSize(width: 24, height: 50)
    static let plungerRestTop: CGFloat = 120
    static var laneCenterX: CGFloat { (NatStationLayout.laneWallX + NatStationLayout.laneOuterX) / 2 }
    static var plungerRestPosition: CGPoint { CGPoint(x: laneCenterX, y: plungerRestTop - plungerSize.height / 2) }
    static let plungerMaxPull: CGFloat = 60
    static let minLaunchSpeed: CGFloat = 1050
    static let maxLaunchSpeed: CGFloat = 2310
    static let plungePowerExponent: CGFloat = 1.4
    static let tapLaunchPower: CGFloat = 0.6
    static let plungerZoneMinX: CGFloat = 0.62
    static let plungerZoneMinY: CGFloat = 0.55

    // MARK: Scoops and subways
    /// The Reed Bed and the specimen scoop hold a caught ball this long before letting it go.
    static let scoopHold: TimeInterval = 1.0
    /// A scoop ignores the ball it just let go for this long.
    static let scoopRecapture: TimeInterval = 0.6
    /// The subways: a ball rides under the table to an inlane at this speed (hidden).
    static let subwaySpeed: CGFloat = 900
    static let inlaneReleaseSpeed: CGFloat = 450
    /// M1 v2: a ball that makes the boardwalk ramp rides it to the dock at this speed, waits there, then rides the
    /// waterfall wire down to the left inlane (the deck's physics come in M1 v3).
    static let rampRideSpeed: CGFloat = 800
    static let dockHold: TimeInterval = 0.8
    static let wireRideSpeed: CGFloat = 700

    // MARK: Ramp layer (CHOMP!'s / Quest's values; the sky ramp's layer comes in M1 v2)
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
    static let governorGuide: [CGPoint] = [NatStationLayout.laneGuidePostLeft, NatStationLayout.guideBendLeft,
                                           NatStationLayout.laneGuideLeft.last!]
    static let mirrorSum: CGFloat = NatStationLayout.centerX * 2
}
