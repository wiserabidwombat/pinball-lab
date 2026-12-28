import Foundation

/// The tables' random generator for anything that can change a game (skill lanes, lit shots, awards, where the cat goes):
/// `Int.random(in: 0..<3, using: &labRandom)`.
///
/// In normal play it is the system generator, exactly what `Int.random(in:)` uses. In a Play Lab run (Debug only) each
/// game draws from its own stream, made from the run's seed and the game's number, so the same `-lab-seed` plays the same
/// games again. `-override "Lab.seedTables=0"` keeps the system generator in the lab too.
///
/// Purely visual randomness (camera shake, flicker, bolts) stays on the system generator.
nonisolated struct LabRandom: RandomNumberGenerator {
    #if DEBUG
    /// The game's stream while a Play Lab game is on; nil in normal play. Main thread only.
    /// A Shot Lab run with a seed starts with one: a table that draws its building at launch draws the same one every time.
    nonisolated(unsafe) private static var stream: LabRNG? =
        UserDefaults.standard.string(forKey: "shotlab") == nil ? nil : LabRNG.launchSeed.map { LabRNG(seed: $0 ^ 0x5461_626c_6552_4e47) }

    /// Called by the Play Lab before each game's set-up.
    static func beginLabGame(seed: UInt64, index: Int) {
        // Not the robot's own seed for the game, or the table and the robot would draw the same numbers.
        stream = LabOverrides.on("Lab.seedTables")
            ? LabRNG(seed: LabRNG.gameSeed(base: seed, index: index) ^ 0x5461_626c_6552_4e47) : nil
    }

    static func endLab() { stream = nil }

    /// Rules Lab: the tables draw from `seed` from here on (nil: the system generator again).
    static func seedRules(_ seed: UInt64?) { stream = seed.map { LabRNG(seed: $0) } }

    /// Rules Lab: `body` with the tables drawing from `seed`; what was on before carries on where it was.
    static func seeded<T>(_ seed: UInt64, _ body: () -> T) -> T {
        let before = stream
        defer { stream = before }
        stream = LabRNG(seed: seed)
        return body()
    }
    #endif

    mutating func next() -> UInt64 {
        #if DEBUG
        if Self.stream != nil { return Self.stream!.next() }
        #endif
        var system = SystemRandomNumberGenerator()
        return system.next()
    }
}

nonisolated(unsafe) var labRandom = LabRandom()
