// Window Seat: physics and part constants (Table 13's cabinet: real ball scale, the Visual-Pinball-style flipper model).
import SpriteKit
import UIKit
import CoreGraphics

enum WsTableLayout {
    // MARK: World and ball
    static let worldSize = WsLayout.worldSize
    static let gravity: CGFloat = WsLayout.gravity
    static let ballRadius: CGFloat = WsLayout.ballRadius
    static let ballMass: CGFloat = 0.08
    static let ballRestitution: CGFloat = 0.1
    static let maxBallSpeed: CGFloat = 3500
    static let wallRestitution: CGFloat = 0.3
    static let wallFriction: CGFloat = 0.1
    static let railRestitution: CGFloat = 0.15
    static let railFriction: CGFloat = 0.02
    static let postRestitution: CGFloat = 0.1

    // MARK: Art (the parts draw nothing themselves: WsRenderer draws the table)
    static let oblique: CGFloat = 0.25
    static let upperFlipperArtBox = CGRect(x: -76, y: -15, width: 91, height: 30)
    static let rampTopHeight: CGFloat = WsLayout.rampTop
    static func artSprite(_ name: String, box: CGRect) -> SKSpriteNode? {
        guard UIImage(named: name) != nil else { return nil }
        let s = SKSpriteNode(imageNamed: name)
        s.size = box.size
        s.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
        return s
    }

    // MARK: Flippers (CHOMP!'s model and values)
    static let flipperLength: CGFloat = WsLayout.flipperLength
    static let flipperPivotRadius: CGFloat = WsLayout.flipperPivotRadius
    static let flipperTipRadius: CGFloat = WsLayout.flipperTipRadius
    static let flipperRestAngle: CGFloat = WsLayout.flipperRestAngle
    static let flipperTravel: CGFloat = WsLayout.flipperTravel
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
    static let slingKickSpeed: CGFloat = 760
    static let slingKickFrom: CGFloat = 0.06
    static let slingKickTo: CGFloat = 0.94
    static let slingTopPostRadius: CGFloat = WsLayout.slingTopPostRadius
    static let slingTipPostRadius: CGFloat = WsLayout.slingTipPostRadius
    static let slingCornerPostRadius: CGFloat = WsLayout.slingCornerPostRadius
    static let slingPostRestitution: CGFloat = 0.1

    // MARK: Plunger (CHOMP!'s, in a 45 pt lane x 548–593)
    static let plungerSize = CGSize(width: 24, height: 50)
    static let plungerRestTop: CGFloat = 120
    static var laneCenterX: CGFloat { (WsLayout.laneWallX + WsLayout.laneOuterX) / 2 }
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
    static let rampEndHeight: CGFloat = WsLayout.rampEnd

    // MARK: Game
    static let ballsPerGame = 3
    static let bannerSeconds: TimeInterval = 1.6
    /// The left inlane's guide as InlaneGovernor wants it: [top, bend, end at the pivot]. The right side mirrors.
    static let governorGuide: [CGPoint] = [WsLayout.laneGuidePostLeft, WsLayout.guideBendLeft,
                                           WsLayout.laneGuideLeft.last!]
    static let mirrorSum: CGFloat = WsLayout.centerX * 2
}
