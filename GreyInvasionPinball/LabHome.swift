import SwiftUI
import UIKit
import Foundation

/// Pinball Lab (Oct 2026): every table we build, in the order we built it, so players can see how the
/// tables evolve as we get better at making them. The home screen lists the tables; tapping one plays it,
/// and each table's own menu has a "Tables" button back here.
enum LabTable: String, CaseIterable, Identifiable {
    case orbit, greyInvasion, cthulhu, monsoon, lamplight, grandTour, chomp, neon, quest, alive, naturalist, kaiju, kaijuCut, tableX, tableY, windowSeat

    var id: String { rawValue }

    var number: Int {
        switch self {
        case .orbit: return 1
        case .greyInvasion: return 2
        case .cthulhu: return 3
        case .monsoon: return 4
        case .lamplight: return 5
        case .grandTour: return 6
        case .chomp: return 7
        case .neon: return 8
        case .quest: return 9
        case .alive: return 10
        case .naturalist: return 11
        case .kaiju: return 12
        case .kaijuCut: return 13
        case .tableX: return 14
        case .tableY: return 15
        case .windowSeat: return 16
        }
    }

    var title: String {
        switch self {
        case .orbit: return "Orbit Pinball"
        case .greyInvasion: return "Grey Invasion"
        case .cthulhu: return "Cthulhu Rising"
        case .monsoon: return "Monsoon"
        case .lamplight: return "The Lamplight"
        case .grandTour: return "Orbit: Grand Tour"
        case .chomp: return "CHOMP!"
        case .neon: return "Neon Labyrinth"
        case .quest: return "Quest & Flipper"
        case .alive: return "9 to Alive"
        case .naturalist: return "The Naturalist"
        case .kaiju: return "Kaiju Protocol"
        case .kaijuCut: return "Kaiju Protocol: Claude Cut"
        case .tableX: return TxCard.title
        case .tableY: return TyCard.title
        case .windowSeat: return WsCard.title
        }
    }

    var built: String {
        switch self {
        case .orbit: return "Oct 2026 · the first table"
        case .greyInvasion: return "Oct 2026 · table two"
        case .cthulhu: return "Oct 2026 · table three"
        case .monsoon: return "Oct 2026 · table four"
        case .lamplight: return "Oct 2026 · table five"
        case .grandTour: return "Nov 2026 · table six"
        case .chomp: return "Nov 2026 · table seven"
        case .neon: return "Nov 2026 · table eight"
        case .quest: return "Nov 2026 · table nine"
        case .alive: return "Nov 2026 · table ten"
        case .naturalist: return "Nov 2026 · table eleven"
        case .kaiju: return "Dec 2026 · table twelve · first Gemini-built table"
        case .kaijuCut: return "Dec 2026 · table thirteen · Table 12's brief, built by Claude"
        case .tableX: return "Dec 2026 · table fourteen · Claude's own table"
        case .tableY: return "Dec 2026 · table fifteen · Claude's second table"
        case .windowSeat: return "Dec 2026 · table sixteen · path traced"
        }
    }

    var blurb: String {
        switch self {
        case .orbit:
            return "Where it started: a one-screen space table with bumpers, slingshots, drop targets and a wormhole."
        case .greyInvasion:
            return "Grey aliens raid a farm town: two ramps, multiball, three waves and a Mothership, a camera that follows the ball."
        case .cthulhu:
            return "Research forbidden tomes, perform the ritual, then fight Cthulhu as he rises from the Lagoon. Every part modelled and rendered like a real table."
        case .monsoon:
            return "A desert sketched in pencil. Every goal brings the summer storm closer, and the rain washes watercolor into the table until the desert blooms."
        case .lamplight:
            return "A cozy bookshop-café on a rainy evening. Nothing to beat: every game fills the shelves, furnishes the shop and brings back the regulars."
        case .grandTour:
            return "Orbit grown up: count down to liftoff and fly a rocket tour of the planets, a timed mode at every stop, then slingshot round the Sun."
        case .chomp:
            return "A shark with an ego terrorizes Calamity Island, and the mayor won't close the beach. A summer-movie spoof on a real table's rules."
        case .neon:
            return "A program breaks into a neon maze of one-screen tables, a new maze every game. Crack each sector's room to find the way through to the Core."
        case .quest:
            return "A fantasy roguelite in a painted Haunted Forest. Fell the giant Treant, duel the Witch, search for loot and choose when to leave. Drains cost HP."
        case .alive:
            return "Goofy office zombies are climbing the tower. Solve each floor to reach the stairs and climb to the roof before the horde catches up."
        case .naturalist:
            return "A field station where four habitats meet. Lure strange creatures out, stun them and catch them for your field journal. Being built now."
        case .kaiju:
            return "The first Gemini-built table. Giant monsters stomp a neon-noir harbor skyline — smash skyscrapers, fire the sweeping Railgun, charge the Reactor Magnet, and defend the city."
        case .kaijuCut:
            return "Table 12's design brief, built again by Claude to show what we've learned. The city's skyline shields the monster: smash a tower to open its lane. Being built now."
        case .tableX: return TxCard.blurb
        case .tableY: return TyCard.blurb
        case .windowSeat: return WsCard.blurb
        }
    }

    /// Short tags for what this table added.
    var firsts: [String] {
        switch self {
        case .orbit: return ["Flippers", "Bumpers", "Wormhole", "Skill shot"]
        case .greyInvasion: return ["Ramps", "Multiball", "Waves", "Flying camera", "Robot-tested"]
        case .cthulhu: return ["Spinner", "Magnet", "Moving toy", "Up-kicker", "Real-table art"]
        case .monsoon: return ["Color as progress", "Habitrails", "Captive ball", "Dust devil", "Watercolor"]
        case .lamplight: return ["Cozy", "Collections", "The loft", "A cat", "Seasons"]
        case .grandTour: return ["Liftoff", "Planet window", "Timed tour", "Parallax ramps", "Pluto"]
        case .chomp: return ["Four flippers", "Roaming fin", "Shark in the boat", "Rules Lab", "Action button"]
        case .neon: return ["A maze of tables", "Twelve rooms", "A new maze every game", "Rules Lab"]
        case .quest: return ["Monsters with HP", "Drains cost HP", "Giant Treant", "Run map and loot", "Rules Lab"]
        case .alive: return ["A tower of tables", "Built on Neon's cells", "Ten shuffled floors", "Zombie horde", "Rules Lab"]
        case .naturalist: return ["24 creatures to net", "A pond with its own flippers", "Field journal", "Companions", "Day and night"]
        case .kaiju: return ["First Gemini table", "Destructible skyline", "Sweeping Railgun", "Reactor Magnet", "Upper mini-flipper", "Jaw Magnet"]
        case .kaijuCut: return ["Same brief as Table 12", "Built by Claude", "In progress"]
        case .tableX: return TxCard.firsts
        case .tableY: return TyCard.firsts
        case .windowSeat: return WsCard.firsts
        }
    }

    var accent: Color {
        switch self {
        case .orbit: return Color(red: 0.55, green: 0.45, blue: 1.0)
        case .greyInvasion: return Color(red: 0.35, green: 0.95, blue: 0.55)
        case .cthulhu: return Color(red: 0.30, green: 0.85, blue: 0.75)
        case .monsoon: return Color(red: 0.96, green: 0.78, blue: 0.45)
        case .lamplight: return Color(red: 1.0, green: 0.74, blue: 0.40)
        case .grandTour: return Color(red: 1.0, green: 0.70, blue: 0.32)
        case .chomp: return Color(red: 1.0, green: 0.82, blue: 0.30)
        case .neon: return Color(red: 0.10, green: 0.85, blue: 1.0)
        case .quest: return Color(red: 1.0, green: 0.72, blue: 0.30)
        case .alive: return Color(red: 0.65, green: 0.79, blue: 0.34)
        case .naturalist: return Color(red: 0.56, green: 0.80, blue: 0.46)
        case .kaiju: return Color(red: 1.0, green: 0.30, blue: 0.26)
        case .kaijuCut: return Color(red: 1.0, green: 0.66, blue: 0.20)
        case .tableX: return Color(red: 1.0, green: 0.80, blue: 0.45)
        case .tableY: return Color(red: 0.35, green: 0.80, blue: 0.68)
        case .windowSeat: return Color(red: 1.0, green: 0.66, blue: 0.30)
        }
    }

    /// Picture on the card (an image in the bundle), if there is one yet.
    var thumbnail: String? {
        switch self {
        case .orbit: return "orbit_lab_thumb"     // the whole table (tools/orbit_lab_thumb.py), was the nebula
        case .greyInvasion: return "howto_map"
        case .cthulhu: return "cth_lab_thumb"       // the rendered table with Cthulhu risen (art round 5b)
        case .monsoon: return "mon_lab_thumb"       // the finished table, half pencil, half watercolor (tools/mon_lab_thumb_table.py)
        case .lamplight: return "lmp_lab_thumb"     // the shop on a festival evening (tools/lmp_howto.py)
        case .grandTour: return "tour_lab_thumb"    // T6 M10 r4: the table mid-tour (Jupiter Storm), a posed TOP capture
        case .chomp: return "chomp_lab_thumb"       // T7 M9 v5: the postcard table, Kevin up in the boat (a Rules Lab capture)
        case .neon: return "neon_lab_thumb"        // T8 M9: the Core cell, from the -nlPose Core capture (build/nl_poses)
        case .quest: return "qf_lab_thumb"         // T9 M9 card: the redesigned table, from the -questPose map capture (build/qf_poses)
        case .alive: return "nta_lab_thumb"        // T10 C1: the Lobby with GARY and PAM, from the -ntaPose map capture (build/nta_poses)
        case .naturalist: return "nat_lab_thumb"    // the table during a Grove Expedition (tools/nat_howto.py)
        case .kaiju: return nil                     // grey box until the art milestone
        case .kaijuCut: return nil                  // grey box until the art milestone
        case .tableX: return TxCard.thumbnail
        case .tableY: return TyCard.thumbnail
        case .windowSeat: return WsCard.thumbnail
        }
    }

}

/// The app's root: the table list, or the table being played.
struct PinballLabRoot: View {
    @State private var playing: LabTable? = PinballLabRoot.launchTable

    /// Debug builds launched with `-playlab <table>` (or `-shotlab <table>`) open that table at once (its view starts
    /// the lab).
    private static var launchTable: LabTable? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "tableX") != nil { return .tableX }     // Table 14's own robot and poses
        if UserDefaults.standard.string(forKey: "tableY") != nil { return .tableY }     // and Table 15's
        if UserDefaults.standard.string(forKey: "tableWs") != nil { return .windowSeat }  // and Table 16's
        switch PlayLab.launchTable ?? ShotLab.launchTable {
        case "lamplight": return .lamplight
        case "greyinvasion": return .greyInvasion
        case "cthulhu": return .cthulhu
        case "monsoon": return .monsoon
        case "orbit": return .orbit
        case "grandtour": return .grandTour          // Table 06 (its view starts the Shot Lab on -shotlab grandtour)
        case "chomp": return .chomp                  // Table 07 (opens the table; no labs yet)
        case "neon": return .neon                    // Table 08 (opens the table; no labs yet)
        case "quest": return .quest                  // Table 09 (opens the table; no labs yet)
        case "alive": return .alive                  // Table 10 (opens the table; -playlab / -shotlab alive start the labs)
        case "naturalist": return .naturalist        // Table 11 (opens the table; no labs yet)
        case "kaiju": return .kaiju                  // Table 12 (Kaiju Protocol)
        case "kaijucut": return .kaijuCut            // Table 13 (Kaiju Protocol: Claude Cut)
        default: return nil
        }
        #else
        return nil
        #endif
    }

    var body: some View {
        Group {
            switch playing {
            case .some(.greyInvasion):
                ContentView(onExit: { playing = nil })
            case .some(.orbit):
                OrbitTableView(onExit: { playing = nil })
            case .some(.cthulhu):
                CthTableView(onExit: { playing = nil })
            case .some(.monsoon):
                MonTableView(onExit: { playing = nil })
            case .some(.lamplight):
                LmpTableView(onExit: { playing = nil })
            case .some(.grandTour):
                TourTableView(onExit: { playing = nil })
            case .some(.chomp):
                ChompTableView(onExit: { playing = nil })
            case .some(.neon):
                NlTableView(onExit: { playing = nil })
            case .some(.quest):
                QfTableView(onExit: { playing = nil })
            case .some(.alive):
                NtaTableView(onExit: { playing = nil })
            case .some(.naturalist):
                NatTableView(onExit: { playing = nil })
            case .some(.kaiju):
                KaijuTableView(onExit: { playing = nil })
            case .some(.kaijuCut):
                KcTableView(onExit: { playing = nil })
            case .some(.tableX):
                TxTableView(onExit: { playing = nil })
            case .some(.tableY):
                TyTableView(onExit: { playing = nil })
            case .some(.windowSeat):
                WsTableView(onExit: { playing = nil })
            case .none:
                LabHomeView { table in playing = table }
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

struct LabHomeView: View {
    let onPlay: (LabTable) -> Void
    @State private var story: LabTable?
    @State private var showCredits = false
    @State private var showSettings = false
    @State private var showImproveWelcome = ImproveWelcome.shouldShow   // once: the Improve mode welcome card

    private static let ink = Color(red: 0.04, green: 0.04, blue: 0.09)
    static let background = LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.20), ink],
                                           startPoint: .top, endPoint: .bottom)

    var body: some View {
        ZStack {
            Self.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center) {
                            Text("PINBALL LAB")
                                .font(.orbitron(34, .black))
                                .foregroundStyle(.white)
                                .shadow(color: Color(red: 0.55, green: 0.45, blue: 1.0).opacity(0.7), radius: 12)
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Button { showSettings = true } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Settings")
                        }
                        Text("Every table we've built, in order. Play them to see how they've evolved.")
                            .font(.system(.subheadline))
                            .foregroundStyle(.white.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 24)

                    ForEach(LabTable.allCases) { table in
                        tableCard(table)
                    }

                    Text("More tables to come.")
                        .font(.system(.footnote))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)

                    Button("Credits") { showCredits = true }
                        .font(.orbitron(13, .bold))
                        .foregroundStyle(Color(red: 0.55, green: 0.45, blue: 1.0))
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }

            if showImproveWelcome {
                ImproveWelcomeView { showImproveWelcome = false }
            }
        }
        .sheet(item: $story) { table in
            LabTableStoryView(table: table) { onPlay(table) }
        }
        .sheet(isPresented: $showCredits) { LabCreditsView() }
        .sheet(isPresented: $showSettings) { LabSettingsView() }
    }

    private func tableCard(_ table: LabTable) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Button { onPlay(table) } label: {
                LabThumbnail(table: table, width: 84, height: 150)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play \(table.title)")
            VStack(alignment: .leading, spacing: 6) {
                Text("TABLE \(String(format: "%02d", table.number))")
                    .font(.orbitron(11, .bold))
                    .tracking(2)
                    .foregroundStyle(table.accent)
                Text(table.title)
                    .font(.orbitron(19, .black))
                    .foregroundStyle(.white)
                Text(table.built)
                    .font(.system(.caption))
                    .foregroundStyle(.white.opacity(0.55))
                Text(table.blurb)
                    .font(.system(.footnote))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                tags(table)
                HStack(spacing: 8) {
                    Button { onPlay(table) } label: {
                        Text("PLAY ›")
                            .font(.orbitron(12, .black))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(table.accent, in: Capsule())
                    }
                    Button { story = table } label: {
                        Text("HOW IT EVOLVED")
                            .font(.orbitron(10, .bold))
                            .foregroundStyle(table.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .overlay(Capsule().stroke(table.accent.opacity(0.7), lineWidth: 1))
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(table.accent.opacity(0.35), lineWidth: 1))
    }

    private func tags(_ table: LabTable) -> some View {
        // Wraps by hand: two rows at most on a phone.
        let rows = table.firsts.count > 3 ? [Array(table.firsts.prefix(3)), Array(table.firsts.dropFirst(3))] : [table.firsts]
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 4) {
                    ForEach(rows[i], id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(table.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(table.accent.opacity(0.6), lineWidth: 1))
                    }
                }
            }
        }
        .padding(.top, 2)
    }
}
