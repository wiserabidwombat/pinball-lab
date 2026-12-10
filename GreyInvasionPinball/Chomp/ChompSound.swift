// Pinball Lab Table 07 (CHOMP!), M9 v1 (plan step 11, juice): CHOMP!'s sounds, all on the shared kit player
// (KitSound.swift), as Grand Tour does. Mechanical parts are the kit's real machine recordings (KitSounds/, Sonniss
// "Pinball Machines" by C. A. Sound); the beach is the table's own clips (ChompSounds/chomp_sfx_<name>.wav, 48 kHz mono,
// synthesized by tools/chomp_make_sfx.py). A missing file is skipped.
import Foundation

/// CHOMP!'s sound events. Each plays a kit sound, one of the table's clips, or both (the kit first).
enum ChompSound: String, CaseIterable {
    // parts
    case flipper, sling, bumper, standup, lane, spinner, ramp, orbit, gate, kickback, launch, drain, ballSave, boat, finHit
    // the beach: awards, modes and multiballs
    case extraBall, skillShot, modeStart, multiball, addBall, award, combo, bark, wizardStart, wizardComplete
    case jackpot, superJackpot                              // M9 v2: from the scene's jackpot banners

    /// The kit part, with its gain and rate (< 1 lower and longer).
    var kit: (sound: KitSound, gain: Float, rate: Float)? {
        switch self {
        case .flipper: return (.flipper, 1, 1)
        case .sling: return (.sling, 1, 1)
        case .bumper: return (.bumper, 1, 1)
        case .standup: return (.standup, 1, 1)
        case .lane: return (.rollover, 1, 1)
        case .spinner: return (.spinner, 0.8, 1)
        case .gate: return (.rollover, 0.45, 0.8)          // the gate flap
        case .kickback: return (.kickout, 1, 1)            // the kickback's solenoid
        case .launch: return (.plungerRelease, 1, 1)
        case .boat: return (.standup, 1, 0.8)              // the captive ball knocking the boat's target, heavier
        case .finHit: return (.drop, 1, 1)                 // the fin is a drop target
        case .extraBall: return (.knocker, 1, 1)
        default: return nil
        }
    }

    /// The table's own clip (chomp_sfx_<name>), with its gain.
    var clip: (name: String, gain: Float)? {
        switch self {
        case .ramp, .orbit, .drain, .ballSave, .extraBall, .skillShot, .modeStart, .multiball, .addBall, .award, .combo,
             .bark, .wizardStart, .wizardComplete, .jackpot, .superJackpot:
            return ("chomp_sfx_\(rawValue)", 1)
        case .launch: return ("chomp_sfx_launch", 0.45)   // a little splash under the plunger
        default: return nil
        }
    }

    /// Every clip name, to preload while the table builds.
    static var clipNames: [String] { Array(Set(allCases.compactMap { $0.clip?.name })).sorted() }
}
