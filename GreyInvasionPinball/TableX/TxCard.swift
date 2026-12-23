// Table X on the home screen: a closed door until the table has been played once, then its own name.
import SwiftUI
import Foundation

enum TxCard {
    static var opened: Bool { UserDefaults.standard.bool(forKey: "tableX.played") }
    static var title: String { opened ? "Quiet Hours" : "?" }
    static var blurb: String {
        opened ? "Three in the morning, and nobody in the building can sleep. Wake the neighbours, and whatever the ball does becomes the song they play."
               : "No description, on purpose. Play it."
    }
    static var firsts: [String] { opened ? ["Writes a song as you play", "Flip on the beat", "Light you can hear"] : ["?", "?", "?"] }
    static var thumbnail: String? { opened ? "tx_thumb" : "tx_thumb_closed" }
    static var stats: [LabStat] {
        guard opened else { return [LabStat(label: "Goal", value: "You'll see")] }
        return [
            LabStat(label: "Table size", value: "600 × 1300 points, all of it on screen"),
            LabStat(label: "Camera", value: "Fixed, so you can watch every window"),
            LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones"),
            LabStat(label: "Goal", value: "Get the whole building playing, and keep it up until sunrise"),
            LabStat(label: "Art", value: "One building in Blender, rendered at night and at dawn, with a separate light for every window"),
            LabStat(label: "Sounds", value: "Five recorded instruments and a synthesized drum kit, played live by the ball"),
            LabStat(label: "Testing", value: "Its own robot, at four skill levels"),
        ]
    }
    static var newNotes: [LabNote] {
        guard opened else { return [LabNote(title: "?", detail: "Play it first.")] }
        return [
            LabNote(title: "The ball writes the music", detail: "Every hit is moved to the next beat and given a note that fits the chord. The notes a neighbour records become their part for the rest of the night."),
            LabNote(title: "The beat is part of the rules", detail: "Flip within a tenth of a second of the beat and that flip's shots count double."),
            LabNote(title: "Catching the ball is a shot", detail: "For the cello, holding the ball still is the point."),
            LabNote(title: "Your songs are kept", detail: "Each game's song goes on a shelf, and the building will play it back to you."),
        ]
    }
    static var learned: [LabNote] {
        guard opened else { return [] }
        return [
            LabNote(title: "Light is cheap when it's baked", detail: "Each window's glow was rendered on its own and is added on top of the dark building, so seven rooms can flicker with the music for the price of seven pictures."),
            LabNote(title: "Music hides in the physics", detail: "Height on the table chooses the pitch, so a ball that climbs plays a rising line without anyone deciding it should."),
        ]
    }
}
