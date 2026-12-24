// Table Y on the home screen: a closed door until the table has been played once, then its own name.
import SwiftUI
import Foundation

enum TyCard {
    static var opened: Bool { UserDefaults.standard.bool(forKey: "tableY.played") }
    static var title: String { opened ? "Second Hand" : "??" }
    static var blurb: String {
        opened ? "A museum full of clocks, a vault, and a stolen watch that can take back a minute. The job needs a whole crew. You are the whole crew."
               : "No description, on purpose. Play it."
    }
    static var firsts: [String] { opened ? ["Plays you against the clock", "Teams you up with your past balls", "Every minute happens again"] : ["??", "??", "??"] }
    static var thumbnail: String? { opened ? "ty_thumb" : "ty_thumb_closed" }
    static var stats: [LabStat] {
        guard opened else { return [LabStat(label: "Goal", value: "You'll see")] }
        return [
            LabStat(label: "Table size", value: "600 × 1300 points, all of it on screen"),
            LabStat(label: "Camera", value: "Fixed, so you can see the whole crew"),
            LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones"),
            LabStat(label: "Goal", value: "Finish a night's jobs inside one minute, then rob the vault"),
            LabStat(label: "Art", value: "One museum in Blender, rendered with the lights out and with them on"),
            LabStat(label: "Sounds", value: "One tune exactly a minute long, in six parts: one for each of you"),
            LabStat(label: "Testing", value: "Its own robot, which had to learn to work with itself"),
        ]
    }
    static var newNotes: [LabNote] {
        guard opened else { return [LabNote(title: "??", detail: "Play it first.")] }
        return [
            LabNote(title: "Your last ball is your partner", detail: "Every minute you play is recorded. The next time round that ball does it all again beside you, and everything it hits still counts."),
            LabNote(title: "Losing the ball isn't the end", detail: "It only ends that ball's minute. What it did before that is yours for the rest of the night."),
            LabNote(title: "The clock is the map", detail: "The marks round the clock in the floor show when each of your crew will make each shot, so you can plan to be somewhere else."),
            LabNote(title: "Jobs for two", detail: "Some locks need two keys turned seconds apart by two different balls. Both of them are you."),
        ]
    }
    static var learned: [LabNote] {
        guard opened else { return [] }
        return [
            LabNote(title: "A replay can be a teammate", detail: "Recording where a ball was sixty times a second costs almost nothing, and it turns a miss into something you can build on."),
            LabNote(title: "Rules that only ever add up", detail: "Nothing a new ball does can undo what an old one did, so the crew's minute always still works."),
        ]
    }
}
