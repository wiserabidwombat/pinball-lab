import SwiftUI
import UIKit
import Foundation

// Pinball Lab round 3 (Oct 2026): each table's "how it evolved" page, the shared credits and the shared
// sound/haptics settings, all reached from the Pinball Lab home screen.

/// One line in a table's "At a glance" list. The same labels are used for every table, in the same
/// order, so each page can show what the previous table had beside it.
struct LabStat: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// A short headline and a sentence: something a table added, or something we learned building it.
struct LabNote: Identifiable {
    let title: String
    let detail: String
    var id: String { title }
}

extension LabTable {
    /// The table before this one, if there is one.
    var previous: LabTable? {
        let all = LabTable.allCases
        guard let i = all.firstIndex(of: self), i > 0 else { return nil }
        return all[i - 1]
    }

    var stats: [LabStat] {
        switch self {
        case .orbit:
            return [
                LabStat(label: "Table size", value: "390 × 844 points, one screen"),
                LabStat(label: "Camera", value: "Fixed: the whole table is always in view"),
                LabStat(label: "Frame rate", value: "60 fps"),
                LabStat(label: "Goal", value: "High score: 3 balls, multiplier up to 5×"),
                LabStat(label: "Art", value: "Kenney space packs (free, CC0)"),
                LabStat(label: "Sounds", value: "13 effects"),
                LabStat(label: "Code", value: "About 2,000 lines in 13 files"),
                LabStat(label: "Testing", value: "Played by hand"),
            ]
        case .greyInvasion:
            return [
                LabStat(label: "Table size", value: "600 × 1300 points, bigger than the screen"),
                LabStat(label: "Camera", value: "Flies with the ball, or a Top-Down view"),
                LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Beat 3 waves of saucers, then the Mothership"),
                LabStat(label: "Art", value: "All drawn for this table, in code"),
                LabStat(label: "Sounds", value: "28 effects"),
                LabStat(label: "Code", value: "About 5,500 lines in 26 files"),
                LabStat(label: "Testing", value: "By hand, plus the Shot Lab robot"),
            ]
        case .cthulhu:
            // Polish round 2 (T3 M10 v2): the finished table's numbers.
            return [
                LabStat(label: "Table size", value: "600 × 1300 points, the same as Grey Invasion"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Read 3 tomes, perform the Ritual, banish Cthulhu"),
                LabStat(label: "Art", value: "Every part modelled and rendered in 3D, like a real machine"),
                LabStat(label: "Sounds", value: "39 effects and a looping drone for the finale"),
                LabStat(label: "Code", value: "About 6,100 lines in 23 files"),
                LabStat(label: "Testing", value: "Shot Lab and Sling Lab robots, plus a game simulator"),
            ]
        case .monsoon:
            // Polish round 2 (T4 M11 v3): the finished table's numbers.
            return [
                LabStat(label: "Table size", value: "600 × 1300 points, the same as Tables 02 and 03"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "120 fps on ProMotion iPhones, even in the storm"),
                LabStat(label: "Goal", value: "Paint the desert, call the Monsoon, reach the Superbloom"),
                LabStat(label: "Art", value: "A watercolor that starts as a pencil sketch, with parts rendered in 3D"),
                LabStat(label: "Sounds", value: "36 effects and a four-layer storm that follows the game"),
                LabStat(label: "Code", value: "About 6,500 lines in 21 files"),
                LabStat(label: "Testing", value: "Shot Lab robot and a game simulator"),
            ]
        case .lamplight:
            // T5 M9 v45: the finished table's numbers.
            return [
                LabStat(label: "Table size", value: "600 × 1300 points, plus a loft upstairs"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down; multiball goes top-down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Nothing to beat: fill the shelves and furnish the shop"),
                LabStat(label: "Art", value: "A bookshop rendered in 3D: bookcases, a loft, a live fire, a cat in five poses"),
                LabStat(label: "Sounds", value: "29 effects and two beds, the fire and the rain, made for this table"),
                LabStat(label: "Code", value: "About 7,300 lines in 22 files"),
                LabStat(label: "Testing", value: "Shot Lab robot and the Play Lab, robots that play whole evenings"),
            ]
        case .grandTour:
            // T6 M10 r4 → S6 (2026-12-10): with its own sound.
            return [
                LabStat(label: "Table size", value: "600 × 1300 points, with a raised Moon and Saturn at the top of the ramps"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down; liftoff pans up to watch the launch"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones; holds 117 or better in the finale"),
                LabStat(label: "Goal", value: "Fly the Grand Tour: Mercury out to Neptune, the Sun Slingshot, then Pluto"),
                LabStat(label: "Art", value: "Rendered in 3D: about 110 glass lamps, a window down into space, parts with depth"),
                LabStat(label: "Sounds", value: "Real pinball machines for the parts; lasers, radio chatter and a synth bed made in code"),
                LabStat(label: "Code", value: "About 9,200 lines in 25 files"),
                LabStat(label: "Testing", value: "Shot Lab robot and the Play Lab, robots that play whole tours"),
            ]
        case .quest:
            // T9 M1: the Haunted Forest in grey box.
            return [
                LabStat(label: "Table size", value: "640 × 1360 points at real ball size"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Fight the Haunted Forest's monsters, loot what you can, and leave before your HP runs out"),
                LabStat(label: "Art", value: "Coming later: dark pixel art lit only by lanterns"),
            ]
        case .naturalist:
            // T11 M2: the whole table.
            return [
                LabStat(label: "Table size", value: "640 × 1360 points at real ball size"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Lure creatures out of four habitats, stun them and catch them for the field journal"),
                LabStat(label: "Art", value: "A naturalist's sketchbook in ink and watercolour, drawn by code, with 24 AI-drawn creatures"),
                LabStat(label: "Sound", value: "One tune in five layers that join in as the game heats up, all synthesized"),
                LabStat(label: "Testing", value: "Robots play whole games on the Mac with no Simulator"),
            ]
        case .kaiju:
            // T12 M5: first Gemini-built table, 3D PBR Blender hardware, Reactor Magnet, upper mini-flipper, and full Lab verification.
            return [
                LabStat(label: "Built with", value: "Gemini — the first Gemini-built table in Pinball Lab"),
                LabStat(label: "Table size", value: "600 × 1300 points at real ball size (30 pt ball, VPX coil flippers + upper mini-flipper)"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Defend the skyline, defeat three Kaiju, and trigger Omega Protocol"),
                LabStat(label: "Art", value: "3D PBR hardware rendered in Blender over a neon-noir harbor playfield, with animated jaw, towers & railgun"),
                LabStat(label: "Sounds", value: "28 synthesized Kaiju, mecha, and mechanical effects"),
                LabStat(label: "Testing", value: "Shot Lab (0/80 stuck), Play Lab (0 incidents), and 75/75 Rules Lab (100% rulesheet coverage)"),
            ]
        case .tableX: return TxCard.stats
        case .tableY: return TyCard.stats
        case .windowSeat: return WsCard.stats
        case .kaijuCut:
            // T13 T1: the side-by-side with Table 12, from the labs' numbers in docs/HANDOFF.md (2026-12-26).
            return [
                LabStat(label: "Built with", value: "Claude, from Table 12's design brief"),
                LabStat(label: "Table size", value: "600 × 1300 points at real ball size, as Table 12"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Defend the city: topple the towers that shield each monster, then defeat it"),
                LabStat(label: "Art", value: "The whole table rendered in Blender and lit live in the game, with flashers and lighting moods"),
                LabStat(label: "Code", value: "Rules complete; now tuning in the labs"),
                LabStat(label: "Omega Protocol", value: "Robot players, 60 games per skill (beginner / intermediate / expert): Table 13 0 / 18 / 32% (T13 T1 v9), Table 12 0 / 17 / 80% (its saved build, T13 H1 v2 run)"),
                LabStat(label: "Not like for like", value: "Table 12 lights Omega after 3 Kaiju, or 2 plus both multiballs; Table 13 needs all 3 Kaiju. 40 of Table 12's 48 expert Omegas came after 2"),
                LabStat(label: "Time per ball", value: "Median 28 / 60 / 132 s on Table 13, 35 / 57 / 103 s on Table 12 (robot games on T13 T1 v9)"),
                LabStat(label: "Shot windows", value: "Timing windows from a held ball: ramps 25 ms on Table 13 (T1 v9), 17 ms on Table 12; scoop 28 ms (T1 v12), 17 ms"),
                LabStat(label: "Testing", value: "The same Shot Lab, Play Lab and Rules Lab. Table 13: no stuck balls in 180 robot games (T1 v9), 410 / 410 rule checks (T1 v12). Table 12: 1 stuck ball in 240 robot games (left as Gemini built it; the labs' 28 Dec run), 75 / 75"),
            ]
        case .alive:
            // T10 M1: the Lobby in grey box, on Neon Labyrinth's cells.
            return [
                LabStat(label: "Table size", value: "600 × 1060 points a floor, one screen each, at real ball size"),
                LabStat(label: "Camera", value: "The whole floor on screen; it pans up and down the tower"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Climb eight floors of an office tower to the roof before the zombie horde catches up"),
                LabStat(label: "Art", value: "Coming later: flat cartoon art drawn in code"),
            ]
        case .neon:
            // T8 M9 v2: finished (Aaron 12-27).
            return [
                LabStat(label: "Table size", value: "600 × 1060 points a cell, one screen each, at real ball size; a 3 × 3 maze, or 4 × 4 once you reach the Core"),
                LabStat(label: "Camera", value: "The whole cell on screen; it slides to the next cell as the ball leaves"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones"),
                LabStat(label: "Goal", value: "Breach each sector's lock and find the way through the maze to the Core"),
                LabStat(label: "Rooms", value: "Twelve: Data Vault, Power Ring, Sentinel, Bumper Cluster, Whack-a-Mole, Word and Toll Gate in the corridors; Switchyard, Gravity Well, Lock and Data Stream at the junctions; the Core"),
                LabStat(label: "Art", value: "Glowing neon outlines over a dark grid, drawn in code"),
                LabStat(label: "Sounds", value: "Real pinball machines for the parts; synth blips and a bed that adds a layer for every row you climb, made in code"),
                LabStat(label: "Code", value: "About 9,500 lines in 29 files"),
                LabStat(label: "Testing", value: "Shot Lab for every room's shots, Play Lab at four skills, and a Rules Lab that checks all 21 rules"),
            ]
        case .chomp:
            // T7 M9 v5: art, sound and rules done.
            return [
                LabStat(label: "Table size", value: "600 × 1360 points; the boat deck upstairs is saved for an update"),
                LabStat(label: "Camera", value: "Flies with the ball, a Wide view, or Top-Down"),
                LabStat(label: "Frame rate", value: "Built for 120 fps on ProMotion iPhones; its shapes are painted into pictures as it loads"),
                LabStat(label: "Goal", value: "Save the tourists, hunt four rival sharks, then get Kevin to say cheese"),
                LabStat(label: "Art", value: "A flat beach postcard drawn in code: sand to deep water, a rowboat, lifeguard towers, Kevin"),
                LabStat(label: "Sounds", value: "Real pinball machines for the parts; steel drums, ukulele, gulls and surf made in code"),
                LabStat(label: "Code", value: "About 13,000 lines in 40 files"),
                LabStat(label: "Testing", value: "Shot Lab, Play Lab, and a Rules Lab that checks all 453 branches of the rules"),
            ]
        }
    }

    /// What the table added. For the first table, what it started with.
    var newThings: [LabNote] {
        switch self {
        case .orbit:
            return [
                LabNote(title: "Flippers and a plunger", detail: "Touch the left or right half of the screen to flip; pull the plunger to launch."),
                LabNote(title: "Bumpers and slingshots", detail: "Three planet bumpers and two slingshots keep the ball moving."),
                LabNote(title: "Lanes and drop targets", detail: "Light all three top lanes to raise the multiplier; knock down all four asteroids for a bank bonus."),
                LabNote(title: "The wormhole", detail: "Swallows the ball, holds it for a moment, then fires it back into play."),
                LabNote(title: "Skill shot and ball save", detail: "A bonus for a well-judged launch, and a free ball if you drain straight away."),
            ]
        case .greyInvasion:
            return [
                LabNote(title: "A table bigger than the screen", detail: "Two ramps, an orbit lane, the Hangar and Abduction holes, and a camera that flies with the ball."),
                LabNote(title: "A story to play through", detail: "Three waves of saucers, shields to knock down, and a Mothership to destroy."),
                LabNote(title: "Multiball", detail: "Lock balls in the Abduction hole to start a multiball; the camera eases out to show the whole table."),
                LabNote(title: "Original art", detail: "The playfield, ball, saucers, Mothership and cow are all drawn by code written for this table."),
                LabNote(title: "Readable at any zoom", detail: "Table names are live labels that grow as the camera pulls back."),
                LabNote(title: "Settings and How to Play", detail: "Camera, volume, haptics and tips, and a guide to every part of the table."),
                LabNote(title: "The Shot Lab", detail: "A robot player that fires thousands of shots to measure how hard each one really is."),
            ]
        case .cthulhu:
            return [
                LabNote(title: "Four new toys", detail: "A spinner, a magnet, a vertical up-kicker with its brass wire, and Cthulhu himself, swaying as a moving target."),
                LabNote(title: "Art like a real table", detail: "Every part modelled and rendered in 3D with chrome, gloss and shadows. The ramp is clear plastic, and the ball climbs it."),
                LabNote(title: "A story in three acts", detail: "Research three tomes, light five candles in the Ritual multiball, then cut tentacles and strike the eye in a three-ball finale."),
                LabNote(title: "Real pinball parts", detail: "One-way gates, rubber-lined guides, a kickback and an Elder Sign ball save, where Grey Invasion had plain lines."),
                LabNote(title: "Its own sounds", detail: "Bells, gongs, a chant and Cthulhu's roar made in code for this table, and a drone under the finale."),
                LabNote(title: "Robot-tested from the start", detail: "Every shot is measured on the grey box, before the art is drawn."),
            ]
        case .monsoon:
            return [
                LabNote(title: "Color as progress", detail: "The table starts as a pencil sketch. Every goal lays a wash of watercolor that spreads from the shot you made, and no two games paint it the same way."),
                LabNote(title: "Wire habitrails", detail: "Wires that cross over each other at different heights, a gate that picks the route, and a corkscrew helix."),
                LabNote(title: "Two new toys", detail: "A captive ball you knock up its own channel, and a spinning dust devil that bends the ball's path."),
                LabNote(title: "A storm that builds", detail: "Wind and cicadas give way to thunder as you paint; Monsoon brings rain and lightning over the sky, and birds come out for the Superbloom."),
                LabNote(title: "Parts that color in", detail: "The storm-cloud bumpers and saguaro targets start in pencil and take on color with their part of the painting."),
            ]
        case .lamplight:
            return [
                LabNote(title: "Cozy pinball", detail: "No villain to beat: every evening adds books to the shelves and furniture to the shop, and it all stays."),
                LabNote(title: "Regulars and requests", detail: "Regulars come in wanting a book, a pot of tea, a favor or a chat. The arrows light their shots in order, with no clock."),
                LabNote(title: "Collections", detail: "Books from common to ultra rare, seasonal treasures and the cat's gifts, kept in a collection book; tips buy furniture that changes the rules."),
                LabNote(title: "A loft upstairs", detail: "A raised reading nook up its own ramp, with stairs back down, a dumbwaiter from the kettle and its own flipper. The ball grows as it climbs."),
                LabNote(title: "A cat", detail: "She walks her shelf, naps on her perches, swats passing balls and brings you gifts."),
                LabNote(title: "Seasons", detail: "Every seven evenings the season turns, the mantel and the window change, and a Festival Night waits at the fireplace."),
                LabNote(title: "A new lower table", detail: "A rubber center post between the flippers and only one outlane, where every earlier table had two."),
                LabNote(title: "A How to Play you can see", detail: "Every goal is shown on the table, with its lamps lit and the shot drawn on."),
            ]
        case .grandTour:
            return [
                LabNote(title: "Four rollover lanes", detail: "O-R-B-T in both inlanes and both outlanes. The flippers move the lit letters, and all four raise the multiplier."),
                LabNote(title: "A rocket post", detail: "Spell ORBT and a post pops up between the flippers to save one ball."),
                LabNote(title: "A kickback", detail: "The left outlane fires a draining ball back into play, once every ball."),
                LabNote(title: "Liftoff", detail: "Count down on the blast door and the rocket launches. Play holds and the camera pans up so you can watch it go."),
                LabNote(title: "A window into space", detail: "A round window in the floor looks down at the planet you're visiting, with its own weather: Venus's clouds, Jupiter's storm, Pluto's frost."),
                LabNote(title: "A tour of timed modes", detail: "Nine stops, each a different short challenge with its own clock, from Mercury Dash to the Sun Slingshot."),
                LabNote(title: "Ramps with height", detail: "The ramps, the Moon and Saturn shift against the floor as the camera moves, so the raised parts read as raised."),
                LabNote(title: "A hidden planet", detail: "Finish a tour and Pluto lights for that one ball."),
                LabNote(title: "A trap door to the rover", detail: "On Mars the bunker roof opens and the left orbit loops right round the table and drops in."),
                LabNote(title: "Recorded parts, made-up space", detail: "Flippers, bumpers and targets are recordings of real machines; every laser, beep and hum of space is synthesized."),
            ]
        case .naturalist:
            return [
                LabNote(title: "Four habitats, one station", detail: "A pond, a cave, a grove and the sky meet round the station cabin, each with its own lane, with the specimen scoop in the middle."),
                LabNote(title: "A pond upstairs", detail: "The pond is a raised table with its own two flippers. The mushroom bumpers sit under it, and the water clears when a ball rolls beneath."),
                LabNote(title: "Creatures that remember", detail: "Everything you net stays in the field journal between games, builds up the station, and can travel with you to help."),
            ]
        case .kaiju:
            return [
                LabNote(title: "First Gemini-built table", detail: "Table 12 is the first Pinball Lab table designed, coded, rendered, and verified from scratch with Gemini."),
                LabNote(title: "Destructible skyline", detail: "Three bashable skyscrapers collapse into rubble, physically opening hidden shot lanes behind them."),
                LabNote(title: "Sweeping Railgun", detail: "A left-wall cannon sweeps a targeting laser across the skyline and Kaiju; tap Action or Flipper to fire."),
                LabNote(title: "Jaeger Reactor Magnet", detail: "A flush center-playfield electromagnet that charges 2× Drift Sync and whips balls upward in Breach Vortex."),
                LabNote(title: "Upper mini-flipper & Plasma Loop", detail: "A right-wall third flipper fed directly by the Mecha Ramp for cross-table Railgun and Subway combos."),
                LabNote(title: "Hidden Subway Tunnel", detail: "Collapsing the center spire reveals a recessed subway scoop that streaks the ball straight into the Railgun."),
                LabNote(title: "Kaiju Jaw Magnet & Hex-Shield", detail: "An upper-center electromagnetic jaw lock and a pop-up center shield post powered by the right-wall Power Grid."),
            ]
        case .tableX: return TxCard.newNotes
        case .tableY: return TyCard.newNotes
        case .windowSeat: return WsCard.newNotes
        case .kaijuCut:
            return [
                LabNote(title: "Same brief, built again", detail: "Table 12's design doc, rebuilt by Claude so the two tables can be measured side by side."),
            ]
        case .alive:
            return [
                LabNote(title: "A tower of tables", detail: "Each floor is its own one-screen table. Solve the floor to open the stairs; a drain drops you a floor."),
            ]
        case .quest:
            return [
                LabNote(title: "Drains cost HP", detail: "There are no balls to lose. Each drain costs HP from your run, and zero HP ends it."),
                LabNote(title: "Damage from speed", detail: "A hit's damage is how fast the ball was going times its strength, so clean, hard shots hurt more."),
            ]
        case .neon:
            return [
                LabNote(title: "A maze of tables", detail: "Each cell is its own small table. Exits on the left, right and top lead to the next cell; a drain drops you to the cell below."),
                LabNote(title: "Every way in ends on a flipper", detail: "From the side or from above, a wire carries the ball to an inlane; from below, it rises up through the drain and drops onto a flipper."),
                LabNote(title: "A new maze every game", detail: "The maze is generated each game, with a room picked for every cell, and always has a way through to the Core."),
                LabNote(title: "Twelve rooms on one floor", detail: "Every cell shares the same flippers and inlanes; the room is everything above them, from a gravity well to a sweeping sentinel."),
                LabNote(title: "Climb for a multiplier", detail: "Each new row raises the bonus multiplier, and a lost ball pays for every sector you got out of."),
            ]
        case .chomp:
            return [
                LabNote(title: "A fourth flipper", detail: "A small pier flipper on the right wall, on the right button, shoots back across the table."),
                LabNote(title: "Up-posts", detail: "Posts pop up in the inlanes to hold the ball while a mode starts."),
                LabNote(title: "An action button", detail: "Press it just before a ball drains down the left outlane and the inner tube saves it."),
                LabNote(title: "A one-way gate", detail: "The right outlane has a post and a gate that can turn a draining ball back into the inlane."),
                LabNote(title: "A fin that roams", detail: "Kevin's fin is a drop target that slides back and forth along a curved slot in the water."),
                LabNote(title: "A shark in the boat", detail: "Kevin rises up through the rowboat whenever the boat is the shot to make, and wobbles when you hit it."),
                LabNote(title: "Every rule tested", detail: "A Rules Lab robot fires the exact shots each rule needs and checks what happens, branch by branch."),
            ]
        }
    }

    /// What building it taught us.
    var lessons: [LabNote] {
        switch self {
        case .orbit:
            return [
                LabNote(title: "Start small", detail: "One screen and a few toys was enough to get the flippers and ball feeling right."),
                LabNote(title: "Feel comes first", detail: "Flipper speed, ball weight and bounce took more tuning than any rule."),
            ]
        case .greyInvasion:
            return [
                LabNote(title: "Measure, don't guess", detail: "The Hangar felt hard. The Shot Lab showed it was hit only about 7% of the time from a caught ball; moving it lifted that to about 65%."),
                LabNote(title: "Smooth sound matters", detail: "Playing sounds the simple way caused stutters; preloading them fixed the lag."),
                LabNote(title: "Physics depend on the frame rate", detail: "The same shot can land differently at 60 and 120 fps, so shots are tested at the speed you play."),
                LabNote(title: "Playtests set the rules", detail: "Two scouts per wave and shields that drop from the orbit, Hangar and Abduction shots both came from testing."),
            ]
        case .cthulhu:
            return [
                LabNote(title: "Reuse what works", detail: "Starting from Grey Invasion's proven parts made the first playable build one step instead of four."),
                LabNote(title: "Simulate the whole game", detail: "Under the first rules, a game simulator found only about 4% of average players would banish Cthulhu. Fewer clues, a longer Necronomicon and one-hit tentacles lifted that to about 43%."),
                LabNote(title: "Test the slingshots too", detail: "A robot threw 640 balls at four slingshot designs. The original was already the best, so it stayed."),
                LabNote(title: "Judge it at phone size", detail: "A dropped target looked fine in a close-up but read as still standing on the phone, so it became an empty slot."),
                LabNote(title: "Make it look like pinball", detail: "Playtests turned plain lines into one-way gates, rubber guides and a real ramp the ball can't fall through."),
            ]
        case .monsoon:
            return [
                LabNote(title: "Started from a painting", detail: "The whole table grows out of one watercolor of a desert storm."),
                LabNote(title: "Check effects on the phone", detail: "The sketch-to-color shader failed silently from the first build and just showed the color art. One console line gave it away; now every new shader gets checked on the device first."),
                LabNote(title: "Paint should follow the rules", detail: "At first the picture filled in long before the storm came. Each wash is now measured on the painting itself, so the color always matches your progress."),
                LabNote(title: "A toy can steer the game", detail: "The Shot Lab found the dust devil was bending shots into the arroyo. Halving its pull brought the ramp back."),
                LabNote(title: "Contrast on paper", detail: "Chrome wires and lamps disappeared on the light painting, so they got dark ink outlines and sockets."),
            ]
        case .lamplight:
            return [
                LabNote(title: "Change the layout", detail: "Tables 02 to 04 shared a lower table and kept the drop targets and upper flipper in the same places; this one starts from a new lower table."),
                LabNote(title: "Let robots find the farm", detail: "The Play Lab's best robots spent whole games in the loft, shooting the window seat. One window seat per visit sent them back downstairs."),
                LabNote(title: "Simulate the economy", detail: "The robots owned every book within four evenings. A small simulator set the find rate so the shelves take a season or more to fill."),
                LabNote(title: "Measure contrast on the phone", detail: "Walnut flippers and a ginger cat vanished on the oak floor. Measured on a screenshot, they became ivory flippers and a black-and-white cat."),
                LabNote(title: "Draw height, keep physics simple", detail: "Balls seemed to fall through the ramp. Drawing the loft and ramp twice as tall fixed the look without a solid ramp that could trap balls."),
                LabNote(title: "Shapes, not boxes", detail: "A box round the fireplace's pointed roof caught balls rolling off its outside. The check now follows the roof."),
            ]
        case .grandTour:
            return [
                LabNote(title: "Start from what works", detail: "The walls, flippers and slings are the proven ones from Monsoon, so the new work goes into what sits around them."),
                LabNote(title: "Aim where the ball really goes", detail: "Shots curve under gravity. The K-E-T targets were placed from the Shot Lab's measured hits, not a straight line, after the K proved nearly unhittable."),
                LabNote(title: "Let robots find the traps", detail: "The Play Lab caught balls stuck inside a target bank in a quarter of its games; a solid block in place of thin walls fixed it."),
                LabNote(title: "Count where points come from", detail: "Combos first made half of every score. Tracking each award's share brought them down to about a fifth, so the tour matters most."),
                LabNote(title: "Stop the game for the show", detail: "The camera followed the ball and missed the launch. Now play freezes, keeps the ball's speed and carries on after."),
                LabNote(title: "Picture it from the game", detail: "The How to Play pictures are the game itself, posed in each goal, with the shots drawn on."),
                LabNote(title: "A shot needs an angle", detail: "Nobody could finish Mars: a held ball can't reach the sample bank. Measuring every flip showed it, and the orbits took over."),
                LabNote(title: "Phones can't play bass", detail: "The first liftoff roar was almost all below 100 Hz, silent on a phone speaker. Every sound is now built between 200 Hz and 5 kHz."),
            ]
        case .naturalist:
            return [
                LabNote(title: "Feeds you can catch", detail: "Angled inlane guides slow the ball onto the flipper (about 340 pt/s instead of 620 with curved ones), so a held flipper can trap it."),
                LabNote(title: "Moving targets need short ranges", detail: "A creature that roams the whole table is luck. One that keeps to a small patch in front of a lane is a shot you can plan."),
            ]
        case .kaiju:
            return [
                LabNote(title: "Interlocking toys first", detail: "Built all five physical toys in the grey box so Shot Lab and Rules Lab validate every lane and interaction before art."),
            ]
        case .tableX: return TxCard.learned
        case .tableY: return TyCard.learned
        case .windowSeat: return WsCard.learned
        case .kaijuCut:
            return [
                LabNote(title: "Start from the proven floor", detail: "The flippers, slings and angled inlane feeds are the ones testers already liked, so the new work goes into the upper table."),
            ]
        case .alive:
            return [
                LabNote(title: "Share the engine, not a copy", detail: "The tower runs on Neon Labyrinth's cells. The Lobby is a second room on the same engine, so fixes to the cells reach both tables."),
            ]
        case .quest:
            return [
                LabNote(title: "Numbers the table reads", detail: "HP, ball strength and armour come from the run, so the map, classes and gear can change them later without touching the table."),
            ]
        case .neon:
            return [
                LabNote(title: "Check the gaps before the code", detail: "Every lane and passage of a cell was measured and the ball's ways in were simulated before any Swift was written."),
                LabNote(title: "Frozen clocks fool the lab", detail: "The Shot Lab never ticked the rooms' clocks, so a bumper counted only its first pop. Resetting each room for every shot fixed the measurement."),
                LabNote(title: "Robots find the cheap drains", detail: "A sentinel hit dropped the ball straight down the middle every time. The robots lost two balls in a row to it, so a hit now sends the ball to an inlane."),
                LabNote(title: "Share the engine", detail: "9 to Alive's tower runs on these same cells, so colours, sounds and lab hooks were added once for both tables."),
            ]
        case .chomp:
            return [
                LabNote(title: "Borrow the rules, make the rest", detail: "A parody keeps a classic table's rules and layout and changes everything you see and hear."),
                LabNote(title: "Test every branch", detail: "Scripted shots at each rule found bugs no playtest hit, like a shack award that collected on the very ramp that lit it."),
                LabNote(title: "Light the art for the phone", detail: "Dark lamp arrows vanished on the new deep water, so every insert got a cream disc under it."),
                LabNote(title: "Save the deck for later", detail: "An upper deck would have reopened a locked layout. The classic table's rules already make a full game, so the deck waits for an update."),
            ]
        }
    }
}

// MARK: - How it evolved

struct LabTableStoryView: View {
    let table: LabTable
    let onPlay: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    section("AT A GLANCE") { glance }
                    section(table.previous.map { "NEW SINCE TABLE \(String(format: "%02d", $0.number))" } ?? "WHERE IT STARTED") {
                        notes(table.newThings)
                    }
                    section("WHAT WE LEARNED") { notes(table.lessons) }
                    // Plan 2 round 23: the robots' best games (HallOfFame/halloffame.json, from the Play Lab sweeps).
                    if let hall = LabHallOfFame.entries(for: table) {
                        section("HALL OF FAME") { LabHallOfFameView(table: table, entries: hall) }
                    }
                    Button {
                        dismiss()
                        onPlay()
                    } label: {
                        Text("PLAY \(table.title.uppercased()) ›")
                            .font(.orbitron(15, .black))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(table.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 20)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(LabHomeView.background.ignoresSafeArea())
            .navigationTitle("How it evolved")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            LabThumbnail(table: table, width: 110, height: 196)
            VStack(alignment: .leading, spacing: 6) {
                Text("TABLE \(String(format: "%02d", table.number))")
                    .font(.orbitron(12, .bold))
                    .tracking(2)
                    .foregroundStyle(table.accent)
                Text(table.title)
                    .font(.orbitron(22, .black))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(table.built)
                    .font(.system(.caption))
                    .foregroundStyle(.white.opacity(0.55))
                Text(table.blurb)
                    .font(.system(.subheadline))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
    }

    /// Each stat, with the previous table's value underneath when there is one.
    private var glance: some View {
        let before = table.previous?.stats ?? []
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(table.stats) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.label.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.5))
                    Text(stat.value)
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    if let old = before.first(where: { $0.label == stat.label }), let prev = table.previous {
                        Text("\(prev.title): \(old.value)")
                            .font(.system(.caption))
                            .foregroundStyle(prev.accent.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func notes(_ list: [LabNote]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(list) { note in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle()
                        .fill(table.accent)
                        .frame(width: 7, height: 7)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.title)
                            .font(.system(.subheadline, weight: .bold))
                            .foregroundStyle(.white)
                        Text(note.detail)
                            .font(.system(.subheadline))
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.orbitron(13, .bold))
                .tracking(2)
                .foregroundStyle(table.accent)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// A table's picture (or a numbered placeholder), used on the home cards and the story page.
struct LabThumbnail: View {
    let table: LabTable
    let width: CGFloat
    let height: CGFloat

    private var renderedImage: UIImage? {
        if table == .kaiju { return KaijuArtwork.labThumbnail }
        if let name = table.thumbnail { return UIImage(named: name) }
        return nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        if let image = renderedImage {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: width, height: height)
                .clipShape(shape)
                .overlay(shape.stroke(.white.opacity(0.15), lineWidth: 1))
        } else {
            shape
                .fill(LinearGradient(colors: [table.accent.opacity(0.5), .black],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: height)
                .overlay(Text("\(table.number)").font(.orbitron(34, .black)).foregroundStyle(.white.opacity(0.8)))
        }
    }
}

// MARK: - Shared credits

struct LabCreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Pinball Lab") {
                    Text("Made by Aaron Tilley, built with Claude and Gemini, in Swift, SwiftUI and SpriteKit.")
                    credit("App icon", "Drawn for Pinball Lab", "Original")
                    credit("Orbitron font", "Matt McInerney, The Orbitron Project Authors (Google Fonts)",
                           "SIL Open Font License 1.1")
                }
                Section("Table 01 · Orbit Pinball") {
                    credit("Planets", "Kenney · kenney.nl", "CC0 1.0 (public domain)")
                    credit("Space Shooter Remastered", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain): asteroids, wormhole ring, stars")
                    credit("Sci-fi Sounds and Impact Sounds", "Kenney · kenney.nl", "CC0 1.0 (public domain)")
                }
                Section("Table 02 · Grey Invasion") {
                    credit("Playfield, ball, saucers, Mothership, cow", "Drawn for this table", "Original")
                    credit("Sci-fi Sounds and Impact Sounds", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain), edited and levelled for the table")
                }
                Section("Table 03 · Cthulhu Rising") {
                    credit("Table art", "Modelled and rendered in Blender for this table", "Original")
                    credit("Cinzel font (in the table art)", "The Cinzel Project Authors", "SIL Open Font License 1.1")
                    credit("Bells, gongs, chants, Cthulhu's roar", "Synthesized for this table", "Original")
                    credit("Impact Sounds (flippers, bumpers, targets, holes)", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain), edited and levelled for the table")
                }
                Section("Table 04 · Monsoon") {
                    credit("Desert storm watercolor (the playfield painting and the card)",
                           "Made with ChatGPT from Aaron Tilley's description", "Original")
                    credit("Table art and parts", "Modelled and rendered in Blender for this table, with a watercolor and pencil pass",
                           "Original")
                    credit("Cinzel font (in the apron art)", "The Cinzel Project Authors", "SIL Open Font License 1.1")
                    credit("Thunder, rain, brush washes, desert chimes, sand, the helix whir", "Synthesized for this table", "Original")
                    credit("Impact Sounds (flippers, slings, targets, holes, gates)", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain), edited and levelled for the table")
                }
                Section("Table 05 · The Lamplight") {
                    credit("Table art (the shop floor, rug, fireplace, loft, cabinet and rails)",
                           "Painted and rendered in Blender for this table", "Original")
                    credit("The shop door's bell, teacups, the till, pages, the fire, chimes and the cat",
                           "Synthesized for this table", "Original")
                    credit("Impact Sounds (flippers, slings, targets, holes, gates)", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain), edited and levelled for the table")
                }
                Section("Table 06 · Orbit: Grand Tour") {
                    credit("Earth on the floor painting", "NASA Earth Observatory · Blue Marble: Next Generation", "Public domain")
                    credit("Floor painting, planets, parts and the ball", "Painted and rendered in Blender for this table", "Original")
                    credit("Pinball Machines (flippers, bumpers, slings, targets, holes, plunger, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Liftoff, lasers, radio chatter and the synth bed", "Synthesized for this table", "Original")
                }
                Section("Table 07 · CHOMP!") {
                    credit("Playfield, rowboat, lifeguard towers, signs and Kevin", "Drawn in code for this table", "Original")
                    credit("Shrikhand and Nunito (lettering printed in the table art)", "Google Fonts", "SIL Open Font License 1.1")
                    credit("Pinball Machines (flippers, bumper, slings, targets, rollovers, spinner, plunger, knocker, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Steel drums, ukulele, whistles, gulls, surf and Biscuit's bark", "Synthesized for this table", "Original")
                }
                Section("Table 08 · Neon Labyrinth") {
                    credit("The grid, walls, rooms and glow", "Drawn in code for this table", "Original")
                    credit("Pinball Machines (flippers, bumpers, slings, targets, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Synth blips, portals, the Core and the layered bed", "Synthesized for this table", "Original")
                }
                Section("Table 09 · Quest & Flipper") {
                    credit("Playfield, Treant, Knight, Witch, ghosts, lamps and parts", "Generated for this table with SpriteCook, then painted together in code", "Original")
                    credit("Pinball Machines (flippers, bumpers, slings, targets, plunger, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Forest sounds: the Treant falling, ghosts, gold, the Witch and the forest bed", "Synthesized for this table", "Original")
                }
                Section("Table 10 · 9 to Alive") {
                    credit("Floor art, props, zombies and the card picture", "Drawn for this table (pycairo)", "Original")
                    credit("Pinball Machines (flippers, bumpers, slings, targets, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Stairs, groans, rotor, jackpot and the office bed", "Synthesized for this table", "Original")
                }
                Section("Table 11 · The Naturalist") {
                    credit("Journal page, pond, boardwalk, pencil flippers and parts", "Drawn in code for this table", "Original")
                    credit("The 24 creatures", "Generated for this table with SpriteCook", "Original")
                    credit("Patrick Hand, Caveat Brush and IM Fell English (the journal's lettering)", "Google Fonts",
                           "SIL Open Font License 1.1")
                    credit("Pinball Machines (flippers, bumper, slings, targets, rollovers, spinner, holes, plunger)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                    credit("Music, creature calls and effects", "Synthesized for this table", "Original")
                }
                Section("Table 12 · Kaiju Protocol") {
                    credit("First Gemini-built table", "Designed, coded, and verified with Gemini for Pinball Lab", "Original")
                    credit("Table art and 3D hardware", "Playfield art and 3D PBR parts modelled and rendered in Blender for this table", "Original")
                    credit("Kaiju roars, railgun, reactor magnet, and mecha audio", "Synthesized for this table", "Original")
                }
                Section("Table 13 · Kaiju Protocol: Claude Cut") {
                    credit("Playfield, towers, Kaiju, ramps, parts and lights",
                           "Painted, modelled and rendered in Blender for this table", "Original")
                    credit("Rumbles, washes and chimes (shared with Monsoon)", "Synthesized for Pinball Lab", "Original")
                    credit("Impact Sounds (flippers, slings, targets, holes, gates; shared with Monsoon)", "Kenney · kenney.nl",
                           "CC0 1.0 (public domain), edited and levelled for the tables")
                }
                Section("Table 14 · \(TxCard.title)") {
                    credit("Table art and parts", "Modelled and rendered in Blender for this table", "Original")
                    if TxCard.opened {
                        credit("Double bass, piano, cello, trumpet and violin notes", "tonejs-instruments · Nicholas Brosowsky",
                               "CC BY 3.0, trimmed and levelled for the table")
                        credit("Drums, bottles, cat and night sounds", "Synthesized for this table", "Original")
                    } else {
                        credit("Recorded sounds", "tonejs-instruments · Nicholas Brosowsky", "CC BY 3.0, trimmed and levelled for the table")
                    }
                    credit("Pinball Machines (flippers, targets, holes, plunger, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                }
                Section("Table 15 · \(TyCard.title)") {
                    credit("Table art and parts", "Modelled and rendered in Blender for this table", "Original")
                    credit("Recorded instruments", "tonejs-instruments · Nicholas Brosowsky", "CC BY 3.0, retuned and arranged for the table")
                    credit("Other sounds", "Synthesized for this table", "Original")
                    credit("Pinball Machines (flippers, targets, plunger, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                }
                Section("Table 16 · \(WsCard.title)") {
                    credit("The machine, the building and everyone in it", "Modelled, drawn and path traced for this table", "Original")
                    credit("Yellowtail (the sign writing)", "Astigmatic · Google Fonts", "Apache License 2.0")
                    credit("Oswald and League Gothic (score drums, messages, printing)", "Google Fonts", "SIL Open Font License 1.1")
                    credit("Recorded instruments", "tonejs-instruments · Nicholas Brosowsky", "CC BY 3.0, retuned and arranged for the table")
                    credit("Other sounds", "Synthesized for this table", "Original")
                    credit("Pinball Machines (flippers, bumpers, slings, targets, plunger, ball roll)",
                           "C.A. Sound · via Sonniss", "Royalty-free licence, edited and levelled for the table")
                }
                Section {
                    Text("Thanks to Kenney for the free game assets.")
                        .foregroundStyle(.secondary)
                    Text("Version \(Self.appVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Credits")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func credit(_ title: String, _ author: String, _ license: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            Text(author).font(.subheadline)
            Text(license).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Shared settings

/// Sound and haptics for every table (Orbit has no settings screen of its own). Same saved values
/// as Grey Invasion's Settings, so a change in either place shows up in both.
struct LabSettingsView: View {
    @State private var settings = GameSettings()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("All tables") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Sound volume: \(Int((settings.soundVolume * 100).rounded()))%")
                        Slider(value: $settings.soundVolume, in: 0...1, step: 0.1)
                    }
                    Toggle("Haptics", isOn: $settings.hapticsOn)
                }
                Section {
                    BallHighlightPicker(choice: $settings.ballHighlight)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Dim the table art")
                        Picker("Dim the table art", selection: $settings.artDimming) {
                            ForEach(ArtDimming.allCases) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 4)
                    Toggle("Less flashing", isOn: $settings.lessFlashing)
                } header: {
                    Text("Easier to see")
                } footer: {
                    Text("The highlight is a bright ring round the ball. Dimming darkens the painted table, so the ball, flippers and lit lamps stand out. Less flashing softens the big light flashes, slows fast-blinking lamps and stops the screen shaking. They all work on every table.")
                }
                Section {
                    Text("Grey Invasion's camera, tips and bonus settings are in its own Settings menu.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
