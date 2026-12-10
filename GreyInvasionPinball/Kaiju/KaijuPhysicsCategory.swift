import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): SpriteKit physics bitmasks.
enum KaijuPhysicsCategory {
    static let none: UInt32          = 0
    static let ball: UInt32          = 1 << 0
    static let wall: UInt32          = 1 << 1
    static let flipper: UInt32       = 1 << 2
    static let sling: UInt32         = 1 << 3
    static let bumper: UInt32        = 1 << 4
    static let rollover: UInt32      = 1 << 5
    static let tower: UInt32         = 1 << 6
    static let gridTarget: UInt32    = 1 << 7
    static let kaijuCore: UInt32     = 1 << 8
    static let hexShield: UInt32     = 1 << 9
    static let launchGate: UInt32    = 1 << 10
    static let plungeHook: UInt32    = 1 << 11
    static let orbitGate: UInt32     = 1 << 12
    static let plunger: UInt32       = 1 << 13
    static let plungeBall: UInt32    = 1 << 14
    /// Floor ball temporarily ghosted from flippers while the VPX coil flipper model solves its upswing.
    static let ghostBall: UInt32     = 1 << 15

    static let floorBallCollisions: UInt32 =
        wall | flipper | sling | bumper | tower | gridTarget | kaijuCore | hexShield | launchGate | orbitGate | plunger | ball | ghostBall
    static let ghostBallCollisions: UInt32 =
        wall | sling | bumper | tower | gridTarget | kaijuCore | hexShield | launchGate | orbitGate | plunger | ball | ghostBall
    static let plungeBallCollisions: UInt32 =
        wall | flipper | sling | bumper | tower | gridTarget | kaijuCore | hexShield | launchGate | plungeHook | plunger | ball | plungeBall
    static let floorBallContacts: UInt32 =
        sling | bumper | rollover | tower | gridTarget | kaijuCore | hexShield
}
