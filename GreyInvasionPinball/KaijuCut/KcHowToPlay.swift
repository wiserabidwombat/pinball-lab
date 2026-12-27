import SwiftUI
import UIKit

/// Table 13's How to Play (T13 H1 v1): Quest & Flipper's How to Play screen with the Kaiju Claude Cut's map and rules.
/// Opens from the menu and the pause card. A numbered map of the table (kc_howto_map.jpg: a Top-Down capture of the
/// game with `-kcPose map`), then a goal page per rule group, each picture (kc_goal_<name>.jpg) from
/// tools/kc_howto_goals.py over a `-kcPose <name>` capture of the real G1 v6 art. Every number here comes from
/// KcRules / KcScore / docs/rules/kaiju-claude-cut.md; update this screen if a rule changes.
struct KcHowToPlayView: View {
    let onClose: () -> Void

    private static let amber = KcTableView.accent                               // harbour-alert amber (headings)
    private static let cyan = Color(red: 0.36, green: 0.90, blue: 1.0)          // map badges, tips

    /// A numbered spot on the map: world position (KcLayout points) and what it is.
    private struct Spot: Identifiable {
        let id: Int
        let at: CGPoint
        let name: String
        let what: String
    }

    private static let spots: [Spot] = [
        Spot(id: 1, at: CGPoint(x: 284, y: 190), name: "Flippers",
             what: "Touch the left or right half of the screen."),
        Spot(id: 2, at: CGPoint(x: 570, y: 175), name: "Plunger",
             what: "Pull down in the bottom-right corner and let go."),
        Spot(id: 3, at: CGPoint(x: 284, y: 952), name: "The skyline",
             what: "Three towers shield the Kaiju. Each takes 3 hits (2,500 each) and falls (15,000), opening a channel to the jaw."),
        Spot(id: 4, at: CGPoint(x: 284, y: 1045), name: "Kaiju jaw",
             what: "Where the Kaiju surfaces. Hit it through an open channel: 50,000 a hit."),
        Spot(id: 5, at: CGPoint(x: 197, y: 860), name: "Subway ramp",
             what: "The left ramp (15,000). Every fourth one loads the railgun, and each one lights the Evac lock."),
        Spot(id: 6, at: CGPoint(x: 387, y: 860), name: "Mecha ramp",
             what: "The right ramp (15,000). It starts Mecha Deployment when that's lit."),
        Spot(id: 7, at: CGPoint(x: 66, y: 600), name: "Railgun",
             what: "Holds the ball, swings round and fires it over the skyline."),
        Spot(id: 8, at: CGPoint(x: 108, y: 796), name: "Evac scoop",
             what: "Locks balls for Evacuation Multiball and collects the extra ball (10,000)."),
        Spot(id: 9, at: CGPoint(x: 48, y: 960), name: "Harbour orbit",
             what: "The left orbit, round the top of the table (10,000)."),
        Spot(id: 10, at: CGPoint(x: 522, y: 960), name: "Airstrike orbit",
             what: "The right orbit, through the spinner (10,000, 300 a spin)."),
        Spot(id: 11, at: CGPoint(x: 455, y: 772), name: "Mecha bank",
             what: "Two targets on the right island (2,500 each, 10,000 for both)."),
        Spot(id: 12, at: CGPoint(x: 507, y: 612), name: "Power Grid",
             what: "Three targets on the right (2,500 each). All three raise the hex shield and rebuild the city."),
        Spot(id: 13, at: CGPoint(x: 300, y: 1238), name: "D-E-F lanes",
             what: "Three top lanes (2,500 each). All three raise the playfield multiplier."),
        Spot(id: 14, at: CGPoint(x: 284, y: 1118), name: "Reactor pops",
             what: "Three pop bumpers below the lanes (1,000 a pop)."),
        Spot(id: 15, at: CGPoint(x: 45, y: 300), name: "Kickback",
             what: "In the left outlane. While lit it sends a drained ball back into play."),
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
                        section("SKILL SHOT") {
                            para("Every new ball pulses one of the D-E-F lanes. Plunge into it within 5 seconds for 25,000, and the railgun charges: your next subway ramp loads it.")
                            picture("kc_goal_skill", "The pulsing lane (1). Pull the plunger part-way and let go (2) so the ball drops into it.")
                        }
                        section("THE SKYLINE SHIELD") {
                            step(1, "Topple a tower", "Each of the three towers takes 3 hard hits, then falls. A fallen tower opens its own channel up to the Kaiju's jaw.")
                            picture("kc_goal_towers", "Shoot up the middle at the towers (1–3). Each hit makes a tower shorter and redder.")
                            step(2, "Hit the jaw", "Toppling a tower draws out the next Kaiju. Hit its jaw through an open channel: each hit takes 1 HP and pays 50,000. While every tower stands, the jaw is shielded.")
                            picture("kc_goal_jaw", "Tower 1 has fallen and Tidebreaker has surfaced (2). Shoot up the open channel (1) to hit the jaw.")
                        }
                        section("THE RAILGUN") {
                            para("Every fourth subway ramp, or the subway portal behind a fallen middle tower, loads the railgun. The count starts again when a new Kaiju surfaces. The table goes dark while it charges, then it swings round and fires the ball over the skyline.")
                            tip("In a fight", "The shot hits the Kaiju's jaw for 1 HP, even with every tower standing. It can't finish a Kaiju off, so the last HP must come through a channel, with two exceptions. A railgun loaded through the subway portal (the centre channel) is a finisher: the display says RAILGUN ARMED · FINISHER. And on Tidebreaker, the first Kaiju, any railgun shot can finish.")
                            tip("With no Kaiju out", "It topples the weakest tower in one shot.")
                            picture("kc_goal_railgun", "Make the subway ramp (1) four times. The railgun (2) charges, then fires over the skyline (3).")
                        }
                        section("THE THREE KAIJU") {
                            para("They come in order, and each stays until beaten, across balls. Beating one pays its prize and rebuilds the skyline; the next surfaces on the next fallen tower.")
                            step(1, "Tidebreaker · 3 HP · 150,000", "The tide: after every hit but the first, the fallen towers rise again, so the first channel stays open for a second jaw hit. Then topple a tower before every hit, or use the railgun. As the first Kaiju, any railgun shot can finish him.")
                            picture("kc_goal_jaw", "Tidebreaker in the harbour (2): topple a tower, then shoot its channel (1).")
                            step(2, "Voltjaw · 4 HP · 250,000", "Power Surge: spin the spinner on the right orbit. After 20 spins the surge is ready, and the next hit, jaw or railgun, takes 1 extra HP.")
                            picture("kc_goal_voltjaw", "Shoot the right orbit (1) through the spinner (2). Its arrow chases while the surge charges and flashes when it's ready.")
                            step(3, "Apex Rex · 5 HP · 400,000", "The Stomp: 6 seconds after he surfaces, and every 18 seconds after that, he stomps. The table jolts and his foot blocks the plaza for 8 seconds. Complete the Mecha bank to knock it down sooner (25,000).")
                            picture("kc_goal_apex", "His foot (2) blocks the line to the middle tower. Hit both Mecha targets (1) to knock it down.")
                        }
                        section("EVACUATION") {
                            step(1, "Light the lock", "Every subway ramp lights the Evac lock.")
                            step(2, "Lock 3 balls", "The Evac scoop locks the ball and kicks it back out. The third lock starts Evacuation Multiball: 2 balls, with a 12-second ball save. Toppling 2 towers in one ball starts it too.")
                            step(3, "Jackpots", "Both ramps pay jackpots: 50,000, then 25,000 more each time. Every third jackpot lights the jaw for a 250,000 super jackpot.")
                            picture("kc_goal_evac", "The lock is lit: shoot the subway ramp (1) for jackpots, and the Evac scoop (2) to lock.")
                            tip("Evac hurry-up", "Locking a ball while a Kaiju is out starts a 15-second hurry-up on the ramps, worth 50,000 down to 10,000.")
                        }
                        section("MECHA DEPLOYMENT") {
                            para("Lit by beating the second Kaiju, or by two City Rebuilds; the mecha ramp chases. Shoot the mecha ramp to start it: 3 balls, with a 15-second ball save.")
                            tip("Railgun double jackpots", "The mecha ramp sends every ball over the crossover wire to the railgun: each railgun shot pays 150,000.")
                            tip("Super jackpot", "Both orbits and the subway ramp pay 100,000 each. Make all three to light the jaw for a 500,000 super.")
                            picture("kc_goal_mecha", "Mecha Deployment is lit: shoot the mecha ramp (1).")
                        }
                        section("EXTRA BALL") {
                            para("Beating the second Kaiju lights the extra ball at the Evac scoop, once a game.")
                            picture("kc_goal_extra", "Voltjaw beaten: the Evac scoop (1) collects the extra ball, and the mecha ramp (2) is lit for Mecha Deployment.")
                        }
                        section("OMEGA PROTOCOL") {
                            para("Beat all three Kaiju and Omega Protocol lights. Your next jaw hit, through a channel or by the railgun, starts it: 4 balls, with a 20-second ball save, and every tower falls.")
                            step(1, "The four major shots", "Both orbits and both ramps chase in white and blue: 250,000 each.")
                            step(2, "The Omega Core", "With all four made, both ramps feed the railgun, and its shot at the jaw is the Omega Core Sniper Shot: City Saved, 2,500,000.")
                            picture("kc_goal_omega", "Omega Protocol: the four major shots (1–4) chase. Then the ramps feed the railgun for the sniper shot.")
                            tip("If it fails", "Down to one ball before the sniper shot and the towers rise again. Omega stays lit, so you can start it again.")
                        }
                        section("PROTOCOL 2") {
                            para("City Saved starts Protocol 2, and the Kaiju come back one by one, stronger: 2 more HP each, and every score doubled. Voltjaw's surge needs 25 spins, Apex Rex stomps every 12 seconds, and Tidebreaker's tide also rebuilds the towers every 20 seconds. Protocol 3 is tougher still, and so on.")
                            picture("kc_goal_protocol2", "Protocol 2: Tidebreaker is back with 5 HP. Topple a tower and shoot its channel (1).")
                        }
                        section("THE CITY'S DEFENCES") {
                            step(1, "Hex shield and City Rebuild", "Hit all three Power Grid targets. The hex shield rises between the flippers for 20 seconds and stops one drain. It also rebuilds a fallen tower (City Rebuild) and counts toward relighting the kickback.")
                            picture("kc_goal_hex", "Complete the Power Grid (1). The hex shield (2) rises; a second Power Grid relights the kickback (3).")
                            step(2, "Kickback", "Lit at the start of the game. A ball heading down the left outlane is kicked back into play. Then it goes out: complete the Power Grid twice to relight it.")
                            step(3, "Ball save", "For 10 seconds after a ball leaves the plunger (15 seconds on your first ball), once a ball, a drained ball comes back free.")
                        }
                        section("MULTIPLIER AND BONUS") {
                            step(1, "D-E-F multiplier", "Roll through all three D-E-F lanes (10,000) to raise the playfield multiplier, up to 5X. It multiplies every score and your bonus, until the ball ends.")
                            picture("kc_goal_lanes", "D and F are lit. Get the ball into E (1) for the next multiplier. The pops (2) knock it about.")
                            step(2, "City Defense Bonus", "At the end of each ball: 15,000 for every standing tower, plus 10,000 for every HP of damage you did that ball, times the multiplier.")
                            picture("kc_goal_bonus", "Every standing tower (1–3) counts at the end of the ball.")
                            tip("Nudge", "Flick a finger up, left or right to nudge the table. Too many and you tilt: the flippers go dead until the next ball, and you lose the bonus, the hex shield and a ball held in the railgun.")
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
        para("Three giant Kaiju are attacking the harbour city, and you have 3 balls to defend it. Topple the towers to draw out each Kaiju, then hit its jaw, or blast it with the railgun. Beat all three to start Omega Protocol and save the city.")
    }

    /// The whole table (kc_howto_map.jpg) with a numbered badge on each part. The picture covers `mapWorld`, in world
    /// points (tools/kc_howto_goals.py crops it there).
    static let mapWorld = CGRect(x: -10, y: 30, width: 620, height: 1290)

    private var tableMap: some View {
        let world = Self.mapWorld
        return Group {
            if let art = UIImage(named: "kc_howto_map.jpg") {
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

    /// A goal picture (tools/kc_howto_goals.py: the game posed in the Simulator with `-kcPose`, the shots drawn on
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
                    .accessibilityHidden(true)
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
            .background(Self.cyan, in: Circle())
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
            Text(title).font(.orbitron(13, .bold)).foregroundStyle(Self.cyan)
            para(text)
        }
    }
}
