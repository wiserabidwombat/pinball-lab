import SwiftUI
import UIKit

// Pinball Lab Table 12 (Kaiju Protocol): How to Play guide.
// Covers the numbered comic playfield map, all 5 interlocking toys, Track A Kaiju Bosses,
// Track B Multiballs, Omega Protocol 4-Ball Wizard Mode, ball saves, and scoring tips.
// Every figure matches KaijuModes, KaijuTableLayout, and KaijuTableScene.

struct KaijuHowToPlayView: View {
    let onClose: () -> Void

    private static let accent = Color(red: 1.0, green: 0.30, blue: 0.26)
    private static let yellow = Color(red: 1.0, green: 0.88, blue: 0.22)
    private static let cyan = Color(red: 0.15, green: 0.94, blue: 1.0)

    private struct Spot: Identifiable {
        let id: Int
        let at: CGPoint
        let name: String
        let what: String
    }

    private static let spots: [Spot] = [
        Spot(id: 1, at: CGPoint(x: 284, y: 220), name: "Flippers",
             what: "Touch the left or right half of the screen. Each press also rotates the lit top D-E-F rollover lanes."),
        Spot(id: 2, at: CGPoint(x: 568, y: 110), name: "Plunger",
             what: "Pull down in the bottom-right corner and release to launch into the top D-E-F lanes."),
        Spot(id: 3, at: CGPoint(x: 284, y: 162), name: "Pop-Up Hex-Shield",
             what: "Rises between the flippers when you complete the Power Grid 3-bank, blocking one center drain."),
        Spot(id: 4, at: CGPoint(x: 47, y: 300), name: "Left Outlane Kickback",
             what: "Lit at the start of every ball (and relit by completing the Power Grid). Fires a draining ball back into play."),
        Spot(id: 5, at: CGPoint(x: 56, y: 565), name: "Sweeping Railgun",
             what: "Left mid-wall cannon that sweeps a laser across the skyline and Kaiju. Tap Action or either Flipper when loaded to fire a 1,950 pt/s shot that collapses any tower in one hit and deals 2× crit damage to the Kaiju Core."),
        Spot(id: 6, at: CGPoint(x: 516, y: 572), name: "Power Grid 3-Bank",
             what: "Hit all three right-wall standups (G1–G3) to raise the Hex-Shield, relight Kickback, and rebuild a collapsed skyscraper (20,000)."),
        Spot(id: 7, at: CGPoint(x: 138, y: 745), name: "Subway Ramp",
             what: "Left ramp shot (20,000) returning to the left inlane. Three shots start Evacuation 2-Ball Multiball."),
        Spot(id: 8, at: CGPoint(x: 430, y: 745), name: "Mecha Ramp",
             what: "Right ramp shot (20,000) returning to the right inlane. Three charges (after firing the Railgun or defeating a Kaiju) launch Mecha Deployment 3-Ball Multiball."),
        Spot(id: 9, at: CGPoint(x: 284, y: 820), name: "Destructible City Skyline",
             what: "West Tower, Metro Spire, and East Tower (3 HP each, or 1 Railgun hit). Collapsing a tower summons the next Kaiju; collapsing two launches Evacuation Multiball."),
        Spot(id: 10, at: CGPoint(x: 284, y: 912), name: "Hidden Subway Tunnel",
             what: "Opens directly behind Metro Spire once it collapses. Shooting the open grate streaks the ball straight into the Railgun (15,000)."),
        Spot(id: 11, at: CGPoint(x: 284, y: 1005), name: "Kaiju Jaw Magnet & Core",
             what: "Upper-center lock (25,000; 50,000 on Railgun crit). Holds the ball briefly and roars, adds +10 s to an active boss timer, and starts Omega Protocol once qualified."),
        Spot(id: 12, at: CGPoint(x: 46, y: 900), name: "Harbor Orbit",
             what: "Left outer loop from the right flipper (15,000). Counts for combos, Tidebreaker, Apex Rex, and Multiball Jackpots."),
        Spot(id: 13, at: CGPoint(x: 522, y: 815), name: "Airstrike Orbit & Spinner",
             what: "Right outer loop from the left flipper (15,000). Drives the Airstrike Spinner at 1,000 per spin."),
        Spot(id: 14, at: CGPoint(x: 284, y: 1192), name: "D-E-F Lanes & Reactor Bumpers",
             what: "Hit the flashing lane right after launch for a 25,000 Skill Shot +1X multiplier. Complete all three lanes for 15,000 and +1X (up to 6X)."),
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 0) {
                HStack {
                    Text("HOW TO PLAY")
                        .font(.orbitron(22, .black))
                        .foregroundStyle(Self.yellow)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        para("Defend Sector 12 from three giant Kaiju while keeping the city's skyline and power grid alive. Battle bosses on Track A and stack multiballs on Track B—then qualify Omega Protocol for the 4-ball wizard finale.")

                        section("THE PLAYFIELD") {
                            tableMap
                            ForEach(Self.spots) { spot in
                                HStack(alignment: .top, spacing: 10) {
                                    badge(spot.id)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(spot.name).font(.orbitron(13, .bold))
                                        para(spot.what)
                                    }
                                }
                            }
                        }

                        section("TRACK A · KAIJU BOSS BATTLES") {
                            para("Collapse any skyscraper (or hit the Kaiju Core twice while idle) to summon the next Kaiju. Each battle runs a 45-second clock (paused during multiball); Kaiju Core hits add +10 s, and a Railgun shot into the Core deals 2× crit damage.")
                            step(1, "Tidebreaker · 4 HP · 250,000", "Shoot the flashing Harbor Orbit, Subway Ramp, or Kaiju Core.")
                            step(2, "Voltjaw · 5 HP · 400,000", "Shoot the flashing Airstrike Orbit, Mecha Ramp, or Kaiju Core. Defeating Voltjaw lights Extra Ball at the Railgun / Subway.")
                            step(3, "Apex Rex · 6 HP · 600,000", "All four major shots plus the Kaiju Core deal damage. Defeat Apex Rex to qualify Omega Protocol.")
                        }

                        section("TRACK B · MULTIBALLS") {
                            step(1, "Evacuation 2-Ball Multiball", "Lock 3 Subway Ramp shots—or collapse 2 skyscrapers—to launch 2-ball multiball with a 6-second save. Lit orbits and ramps pay escalating Jackpots (100,000–250,000) and light the Kaiju Core for a 250,000 Super Jackpot.")
                            step(2, "Mecha Deployment 3-Ball Multiball", "Charge the Mecha Ramp 3 times (after firing the Railgun or defeating a Kaiju) for 3-ball multiball with an 8-second save. Major shots pay 150,000–300,000 Jackpots, and firing the Railgun scores a 350,000 Mecha Railgun Super.")
                        }

                        section("OMEGA PROTOCOL · 4-BALL WIZARD") {
                            para("Qualify by defeating all 3 Kaiju—or defeating 2 Kaiju and playing both Evacuation and Mecha multiballs. Shoot the Kaiju Core (or open Subway Portal) to launch 4-ball Omega Protocol with a 15-second ball save.")
                            step(1, "4 Omega Jackpots", "Collect four 200,000 Jackpots across the flashing orbits, ramps, and Core.")
                            step(2, "Final Sniper Shot · 1,500,000", "Once Omega Sniper lights, fire the Railgun or nail the Kaiju Core to trigger CITY SAVED for 1,500,000!")
                        }

                        section("SAVING YOUR BALL") {
                            tip("Ball Save", "Draining within 8 seconds of launch returns your ball once per ball.")
                            tip("Kickback", "Lit in the left outlane at the start of every ball; relit by completing the Power Grid.")
                            tip("Hex-Shield", "Completing the Power Grid raises a center barrier between the flippers that saves one center drain and rebuilds a fallen tower.")
                            tip("Extra Ball", "Defeating your second Kaiju lights Extra Ball—collect it at the Railgun Loader or open Subway Portal.")
                            tip("Nudge & Tilt", "Flick up, left, or right to nudge. Too many nudges trigger a warning, then TILT (flippers disable for the rest of the ball).")
                        }

                        section("SCORING TIPS") {
                            tip("Multiplier (up to 6×)", "Hit the flashing D-E-F Skill Shot off the plunge (+1× and 25,000) and complete D-E-F lanes to build up to 6×.")
                            tip("Shot Combos", "Chain distinct major shots within 4.5 seconds for escalating 15,000–75,000 combo awards (up to 5×).")
                            tip("City Defense Bonus", "At end of ball: 15,000 per intact tower + 5,000 per Kaiju Core hit, multiplied by your current multiplier.")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 420)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Self.accent.opacity(0.6), lineWidth: 1.5))
            .environment(\.colorScheme, .dark)
            .padding(.horizontal, 12)
            .padding(.vertical, 24)
        }
    }

    private var tableMap: some View {
        let world = KaijuTableLayout.worldSize
        let art = KaijuArtwork.howToPlayMap
        return Image(uiImage: art)
            .resizable()
            .aspectRatio(world.width / world.height, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    ForEach(Self.spots) { spot in
                        badge(spot.id)
                            .position(x: spot.at.x / world.width * geo.size.width,
                                      y: (world.height - spot.at.y) / world.height * geo.size.height)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Self.cyan.opacity(0.45), lineWidth: 1))
            .frame(maxWidth: .infinity)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.orbitron(14, .bold))
                .tracking(1.8)
                .foregroundStyle(Self.yellow)
            content()
        }
    }

    private func para(_ text: String) -> some View {
        Text(text)
            .font(.system(.subheadline))
            .foregroundStyle(.white.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func badge(_ number: Int) -> some View {
        Text("\(number)")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .frame(width: 20, height: 20)
            .background(Self.cyan, in: Circle())
            .overlay(Circle().stroke(.black.opacity(0.75), lineWidth: 1.2))
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.orbitron(13, .black))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Self.yellow, in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.orbitron(13.5, .bold))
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
