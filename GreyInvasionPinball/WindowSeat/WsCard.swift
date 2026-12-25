// Window Seat on the home screen.
import SwiftUI
import Foundation

enum WsCard {
    static let title = "Window Seat"
    static let blurb = "A hot night, a broken leg, and six windows across the courtyard. Somebody over there did it. Watch them, but not for too long: they can see you too."
    static let firsts = ["Ray traced, every lamp on its own", "A steel ball that reflects the table", "The culprit changes every time"]
    static let thumbnail: String? = "ws_thumb"
    static let stats: [LabStat] = [
        LabStat(label: "Table size", value: "600 × 1300 points, all of it on screen"),
        LabStat(label: "Camera", value: "A real one: perspective, from where you'd stand"),
        LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones"),
        LabStat(label: "Goal", value: "Watch windows for clues, work out who did it, call it in"),
        LabStat(label: "Art", value: "One machine in Blender, path traced once for each of its 60 or so lamps"),
        LabStat(label: "Drawing", value: "Its own Metal renderer. The lamps are mixed live and the ball is ray traced"),
        LabStat(label: "Sounds", value: "One tune in five layers, played by whoever is in the mood"),
    ]
    static let newNotes: [LabNote] = [
        LabNote(title: "Real light", detail: "Nothing on the table is painted to look lit. Every lamp was rendered on its own, with its reflections and shadows, and the game turns each one up and down."),
        LabNote(title: "The ball sees the table", detail: "Follow it past a lit arrow or under the building and look at what's in it."),
        LabNote(title: "The windows are the rules", detail: "A lit window is someone it still could be. A clue turns out the lights of everyone it doesn't fit."),
        LabNote(title: "They can see you too", detail: "Watch too much and somebody comes up the stairs. Then it's you, a torch, and every light in the place to find."),
    ]
    static let learned: [LabNote] = [
        LabNote(title: "Light adds up", detail: "Because light is just addition, sixty pictures of the same table can become any lighting at all, for the price of adding them."),
        LabNote(title: "Keep physics and pictures apart", detail: "The ball still rolls in flat SpriteKit. Only the drawing is in perspective, so the shots play like every other table's."),
    ]
}
