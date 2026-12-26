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

    // MARK: Look
    static let oblique: CGFloat = 0.4040
    /// How high a hopping ball draws at most.
    static let deckHeight: CGFloat = 40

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

    // MARK: The station, the Reed Bed, the dock and the rides between them
    static let scoopHold: TimeInterval = 1.0
    /// A catch holds the ball a little longer, for the show.
    static let netHold: TimeInterval = 2.2
    static let reedHold: TimeInterval = 0.9
    static let dockHold: TimeInterval = 0.45
    /// A scoop ignores the ball it just let go for this long.
    static let scoopRecapture: TimeInterval = 0.6
    static let subwaySpeed: CGFloat = 900
    static let inlaneReleaseSpeed: CGFloat = 450
    /// A ball this far up the ramp's mouth is on it; one this far up the culvert's is straightened.
    static let rampTakesY: CGFloat = 848
    static let culvertTakesY: CGFloat = 842
    static let rampRideSpeed: CGFloat = 800
    static let wireRideSpeed: CGFloat = 700
    static let dockReleaseSpeed: CGFloat = 80
    static let reedKick = CGVector(dx: 150, dy: -260)
    static let lilyKick: CGFloat = 520

    // MARK: Creatures
    /// How near the ball's centre must pass to a creature's, for one of size 1.
    static let creatureReach: CGFloat = 42
    /// What a creature leaves of the ball's speed.
    static let creatureSlows: CGFloat = 0.7

    // MARK: Game
    static let ballsPerGame = 3
    static let bannerSeconds: TimeInterval = 1.8
    /// A ball that hasn't moved for this long (and isn't held on a flipper) gets a push.
    static let stuckSeconds: TimeInterval = 5
    /// Two balls wedged in an inlane are freed after this long.
    static let inlaneJamSeconds: TimeInterval = 0.35
    static let inlaneJamHop = CGVector(dx: 0, dy: 260)
    /// The left inlane's guide as InlaneGovernor wants it: [top, bend, end at the pivot]. The right side mirrors.
    static let governorGuide: [CGPoint] = [NatStationLayout.laneGuidePostLeft, NatStationLayout.guideBendLeft,
                                           NatStationLayout.laneGuideLeft.last!]
    static let mirrorSum: CGFloat = NatStationLayout.centerX * 2
}
