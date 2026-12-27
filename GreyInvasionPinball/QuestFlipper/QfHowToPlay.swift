import SwiftUI
import UIKit

/// Table 09's How to Play (T9 M4 v1): Grand Tour's How to Play screen with the Haunted Forest's map and rules. Opens
/// from the menu and the pause card. A numbered map of the table (qf_howto_map.jpg: a Top-Down capture of the game with
/// `-questPose map`), then the Treant, the Forest Gate, the Lantern Witch, the other monsters, the scoops and your HP.
/// Each goal picture (qf_goal_<name>.jpg) comes from tools/qf_howto_goals.py over a `-questPose <name>` capture. Every
/// number here comes from QfTableLayout / QfRunState / QfGameState / QfTableScene; update this screen if a rule changes.
struct QfHowToPlayView: View {
    let onClose: () -> Void

    private static let amber = QfTableView.accent                              // lantern light (headings)
    private static let wisp = Color(red: 0.50, green: 0.89, blue: 1.0)          // map badges, tips

    /// A numbered spot on the map: world position (QfForestLayout points) and what it is.
    private struct Spot: Identifiable {
        let id: Int
        let at: CGPoint
        let name: String
        let what: String
    }

    // T9 M9 v1: the redesigned table (five shots across the forest island, the glade's bumpers and moon lanes).
    private static let spots: [Spot] = [
        Spot(id: 1, at: CGPoint(x: 300, y: 214), name: "Flippers",
             what: "Touch the left or right half of the screen. A press also moves the lit moons along the moon lanes."),
        Spot(id: 2, at: CGPoint(x: 602, y: 150), name: "Plunger",
             what: "Pull down in the bottom-right corner and let go."),
        Spot(id: 3, at: CGPoint(x: 300, y: 930), name: "The Treant",
             what: "The centre shot. Three bark targets guard its trunk (500 each, 1,000 for all three). Break them, then hit the trunk to fell it."),
        Spot(id: 4, at: CGPoint(x: 150, y: 880), name: "Old Road",
             what: "The ramp left of the Treant (3,000). It hairpins over the forest and its wire brings the ball back to the left inlane. Once the Treant falls and the Witch takes a hit, it leads out through the Forest Gate."),
        Spot(id: 5, at: CGPoint(x: 48, y: 1205), name: "Forest Gate",
             what: "The way out, at the Old Road's hairpin. It blinks when it's open."),
        Spot(id: 6, at: CGPoint(x: 70, y: 655), name: "Old Well",
             what: "A scoop on the left wall (2,000). It searches the well, then sends the ball under the table to the left inlane."),
        Spot(id: 7, at: CGPoint(x: 420, y: 880), name: "Hollow Log",
             what: "The scoop right of the Treant (2,000). It kicks the ball back out to your left flipper."),
        Spot(id: 8, at: CGPoint(x: 45, y: 930), name: "Graveyard",
             what: "The left orbit: 100 a spin through the spinner, 3,000 for the orbit round the top."),
        Spot(id: 9, at: CGPoint(x: 488, y: 862), name: "East Lantern",
             what: "A target on the forest's right corner (500), facing the left flipper. The Witch hides in it."),
        Spot(id: 10, at: CGPoint(x: 555, y: 900), name: "East orbit",
             what: "The right orbit, round the top and down the Graveyard lane (3,000)."),
        Spot(id: 11, at: CGPoint(x: 320, y: 1100), name: "Witch's Glade",
             what: "Three glowing mushroom bumpers (every 10th hit shakes loose 2 gold), three moon lanes under the arch and the wisps."),
        Spot(id: 12, at: CGPoint(x: 305, y: 738), name: "Ghost haunts",
             what: "A ghost fades in at one of these two spots between the shots, and can only be hit while it's solid."),
        Spot(id: 13, at: CGPoint(x: 454, y: 474), name: "Roots",
             what: "Rise on the right slingshot during the Treant fight."),
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 0) {
                HStack {
                    Text("How to Play")
                        .font(.orbitron(24, .black))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        intro
                        section("THE TABLE") {
                            tableMap
                            ForEach(Self.spots) { spot in
                                HStack(alignment: .top, spacing: 10) {
                                    badge(spot.id)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(spot.name).font(.orbitron(14, .bold))
                                        para(spot.what)
                                    }
                                }
                            }
                        }
                        section("THE TREANT") {
                            step(1, "Break the bark", "Hit all three bark targets in front of the Treant's trunk. If you don't fell it within 20 seconds, the bark grows back.")
                            picture("qf_goal_bark", "The three bark targets (1) guard the trunk. Shoot up the middle from either flipper.")
                            step(2, "Fell the Treant", "With the bark broken, hit the trunk. It has 60 HP, and a hard, fast shot deals about 15. Felling it pays 25,000 and 25 gold. While you fight it, roots rise on the right slingshot.")
                            picture("qf_goal_trunk", "Bark broken: hit the trunk (1). The roots (2) grab a slow ball for a second; hit them hard to knock them back for 8 seconds.")
                            step(3, "Leave the forest", "Once the Treant has fallen, hit the Lantern Witch once and the Forest Gate opens. Make the Old Road and the ball rides out through the gate: the visit ends, and you keep your HP and gold.")
                            picture("qf_goal_gate", "The gate is open: shoot the Old Road (1), and the ball rides into the Forest Gate (2).")
                        }
                        section("THE LANTERN WITCH") {
                            para("A moment after the Treant falls, the Lantern Witch rises, and she holds the Forest Gate shut. Hit her once to open it. Then you can leave, or stay and banish her for 50 gold and a perk.")
                            step(1, "Find her lantern", "She hides in one of three lanterns: the Old Well, the Treant's stump and the East Lantern. Hit her lantern to hurt her. An empty one tells you where she is. She moves every 8 seconds, and right after every hit.")
                            step(2, "Sink the gravestone", "A gravestone rises in the middle of the table and blocks the way to the stump. Three hits sink it for 10 seconds.")
                            step(3, "Banish her", "She has 60 HP. A catch in the Old Well while she's there deals 20. Banishing her pays 150,000 and 50 gold, and a new Treant grows.")
                            step(4, "Choose a perk", "Then the table pauses: pick 1 of 3 perks for the rest of your run. Vigour (+10 max HP), Might (hit 25% harder), Thick Hide (drains cost 1 HP less), Fortune (half as much gold again), Second Wind (heal to full) or Long Save (a longer ball save).")
                            picture("qf_goal_witch", "Here she's on the stump (2). Her other lanterns are the Old Well (1) and the East Lantern (3). Sink the gravestone (4) to open the way to the stump.")
                        }
                        section("MORE MONSTERS") {
                            step(1, "Wisps", "Three wisps drift round the Witch's Glade. One hit each: 500 and 5 gold. They drift back 12 seconds later.")
                            picture("qf_goal_glade", "Orbits and launches (1) ride round the top past the wisps (2). Balls that fall into the glade bounce off the mushrooms and roll down the moon lanes (3).")
                            step(3, "Moon lanes", "Roll down all three moon lanes for a FULL MOON: +3 HP and a bigger multiplier. The flippers move the lit moons along.")
                            step(2, "Ghosts", "A ghost fades in at one of its two haunts for 5 seconds (20 HP, 10 gold). Now and then a second ghost drifts across the lower table: the ball passes through it, and a touch while it's solid hurts it half as much again (15 HP, 10 gold).")
                            picture("qf_goal_ghosts", "The ghost at its haunt (1), solid for a few seconds. The drifting ghost (2) crosses the table; roll the ball through it.")
                        }
                        section("SEARCHING THE FOREST") {
                            picture("qf_goal_scoops", "The Old Well (1) sends the ball to the left inlane; the Hollow Log (2) kicks it back to your left flipper. The Graveyard (3) is the left orbit and its spinner.")
                            tip("Old Well and Hollow Log", "2,000 each. The first catch of each visit finds something. The log: a healing herb (+5 HP) or 10 gold. The well, the risky shot: a piece of gear you don't have yet, from the Bark Shield, the Lantern Ball, the Iron Ring (hit 25% harder) and the Moth Charm (the Witch stops fleeing after a hit).")
                            tip("Graveyard", "100 a spin through the spinner, 3,000 for the orbit round the top. After 25 spins in a visit it digs up a herb (+10 HP) or 25 gold.")
                        }
                        section("YOUR HP") {
                            tip("Ball save", "For 10 seconds after each launch, a drained ball comes back free.")
                            tip("The Knight's shield", "The first drain of every visit costs no HP.")
                            tip("Drains", "A drained ball costs 4 HP, and you start with 30: eight balls. The number turns red when one more drain would end the visit. At 0 HP the forest takes you.")
                            tip("Damage", "Every hit on a monster deals damage from the ball's speed: hit hard.")
                            tip("Gold", "Monsters drop gold: 5 a wisp, 10 a ghost, 25 for the Treant and 50 for the Witch.")
                            tip("Nudge", "Flick a finger up, left or right to nudge the table. Too many and you get a warning, then a tilt: the flippers go dead until the next ball.")
                        }
                        section("THE JOURNEY") {                    // T9 M8
                            para("Journey on the menu starts a run. Walk the map one tile at a time; every step takes a day, and the fog lifts round you. Your HP, gold, gear and perks go with you from place to place, and 0 HP ends the run. Play on the menu is a single visit, just for fun.")
                            tip("The Haunted Forest", "This table. Leave through the Forest Gate to keep what you found. Fleeing from the pause card keeps your HP but leaves that visit's gold behind.")
                            tip("The Haunted Grove", "The forest at its worst: every monster has half as much HP again and drops double gold. Fell its Treant to clear it.")
                            tip("Merchant", "Healing Potion (15 gold, +10 HP), Bark Shield (40), Lantern Ball (50).")
                            tip("Rest camp and shrine", "A rest camp heals 15 HP once. A shrine gives one blessing: more max HP, a harder-hitting ball or a full heal.")
                            tip("Something strange", "A risky choice. Try it or leave it; it never ends your run.")
                            tip("Run score", "Gold × 10, each Witch 5,000, each Treant 2,000, HP left × 100, plus 200 a day for finishing in under 30 days. End the journey from the map whenever you like.")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 420)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .environment(\.colorScheme, .dark)
            .padding(.horizontal, 12)
            .padding(.vertical, 24)
        }
    }

    // MARK: - Pieces

    private var intro: some View {
        para("A visit to the Haunted Forest. You're a Knight with 30 HP, and every drained ball costs HP. Break the Treant's bark, fell it, and hit the Lantern Witch once to open the Forest Gate, then escape up the Old Road with your gold, or stay and fight the Lantern Witch for more.")
    }

    /// The whole table (qf_howto_map.jpg) with a numbered badge on each part. The picture covers `mapWorld`, in world
    /// points (tools/qf_howto_goals.py crops it there).
    static let mapWorld = CGRect(x: -10, y: 20, width: 660, height: 1330)

    private var tableMap: some View {
        let world = Self.mapWorld
        return Group {
            if let art = UIImage(named: "qf_howto_map.jpg") {
                Image(uiImage: art)
                    .resizable()
                    .aspectRatio(world.width / world.height, contentMode: .fit)
                    .overlay {
                        GeometryReader { geo in
                            ForEach(Self.spots) { spot in
                                badge(spot.id)
                                    .position(x: (spot.at.x - world.minX) / world.width * geo.size.width,
                                              y: (world.maxY - spot.at.y) / world.height * geo.size.height)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// A goal picture (tools/qf_howto_goals.py: the game posed in the Simulator with `-questPose`, the shots drawn on
    /// in gold) with a caption under it. Skipped if the image is missing.
    @ViewBuilder
    private func picture(_ name: String, _ caption: String) -> some View {
        if let art = UIImage(named: name + ".jpg") {
            VStack(alignment: .leading, spacing: 6) {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 460)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.amber.opacity(0.5), lineWidth: 1))
                Text(caption)
                    .font(.system(.footnote).italic())
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.orbitron(15, .bold))
                .tracking(2)
                .foregroundStyle(Self.amber)
            content()
        }
    }

    private func para(_ text: String) -> some View {
        Text(text)
            .font(.system(.subheadline))
            .foregroundStyle(.white.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func badge(_ number: Int) -> some View {
        Text("\(number)")
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .frame(width: 20, height: 20)
            .background(Self.wisp, in: Circle())
            .overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1))
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.orbitron(13, .black))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Self.amber, in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.orbitron(14, .bold))
                para(text)
            }
        }
    }

    private func tip(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.orbitron(13, .bold)).foregroundStyle(Self.wisp)
            para(text)
        }
    }
}
