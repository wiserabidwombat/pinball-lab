// Pinball Lab Table 11 (The Naturalist): How to Play, with a numbered map and a picture for every goal.
// The pictures (nat_howto_*) are the game itself, set up by NatPoses and marked by tools/nat_howto.py. The numbers in the text
// come from NatGame, so they can't drift from the rules.
import SwiftUI

struct NatGuideView: View {
    var onDone: () -> Void = {}

    private struct Goal: Identifiable { let id: String, title: String, text: String }
    private static func n(_ x: Int) -> String { x.formatted() }
    private static let goals: [Goal] = [
        .init(id: "skill", title: "Launch and skill shot", text: "Pull down on the plunger and let go. Hit the lit mushroom first for \(n(NatPoints.skill)) and a free Cave bait. Before you launch, the flippers choose which mushroom is lit."),
        .init(id: "bait", title: "1. Set bait", text: "Shoot a habitat's lane to set bait: Sky, Cave, Pond or Grove. Three baits bring a creature out. The first creature of a game needs only two."),
        .init(id: "hunt", title: "2. Hit the creature", text: "It has a red ring round it. Hit it with the ball. Red dots above it show how many hits it still takes. It stays for 45 seconds, then it wanders off and leaves one bait behind."),
        .init(id: "net", title: "3. Net it", text: "Stars mean it's stunned. Shoot the Station within 15 seconds to net it. A new creature goes in your journal and pays \(n(NatPoints.newCreature)) extra."),
        .init(id: "pond", title: "The pond", text: "The Pond lane is a boardwalk up to the pond, which has flippers of its own. A ball in the Reed Bed sets a Pond bait, or nets a stunned creature. Hit all three herons and the other habitats each get a bait. The ball comes back down the stream to your left flipper."),
        .init(id: "expedition", title: "Expedition (multiball)", text: "Net two creatures and the Station lights. Shoot it to start an expedition with two balls, or three once the station is a tower. Every creature you hit is a jackpot, and so is the expedition's own lane."),
        .init(id: "super", title: "Super jackpot and legendaries", text: "After \(NatGame.jackpotsNeeded) jackpots, shoot the Station for \(n(NatPoints.superJackpot)). If you have netted 3 creatures from that habitat, in any number of games, its legendary comes out instead. Stun and net it for \(n(NatPoints.legendary))."),
        .init(id: "migration", title: "The Great Migration", text: "Net one creature from every habitat in one game to light the whole compass, then shoot the Station. For 45 seconds every ball comes back. Hit everything: each hit is worth more than the last, and the Station pays three times as much."),
        .init(id: "station", title: "Your station grows", text: "New creatures in the journal build the station, and it stays built. 3 make it a cabin with shelves to hit, 8 a tower with a third expedition ball, 14 an observatory with double supplies, and 20 a grand station with a fourth ball in the Migration."),
        .init(id: "supplies", title: "Station supplies", text: "With nothing lit, the Station still pays \(n(NatPoints.supplies)) and gives you something, in this order: the net, bait for every habitat, a 10 second ball save (once per ball), and a \(n(25_000)) grant."),
        .init(id: "lanes", title: "N-O-T-E and your bonus", text: "Roll through the four lanes at the bottom. The flippers move the lit letters. All four raise your bonus multiplier, up to 6X. The bonus is \(n(NatPoints.bonusShot)) a shot and \(n(NatPoints.bonusCatch)) a creature, paid when the ball ends."),
        .init(id: "saves", title: "Ball saves", text: "While the ball save light is on, a lost ball comes straight back. The net over the left outlane throws one ball back. The Station and the herons set it again, and so does every new ball. Some companions guard an outlane too."),
        .init(id: "night", title: "Day and night", text: "The table follows your clock. From 7 pm to 6 am it's dark, and one creature only comes out then.")]

    private static let places: [(String, String)] = [
        ("Sky", "Left orbit. Shoot it from the right flipper."), ("Cave", "Behind the rocks. Right flipper."), ("Station", "The tent door. Either flipper."),
        ("Pond", "The boardwalk up to the pond. Left flipper."), ("Grove", "Right orbit. Left flipper."), ("The pond", "Raised, with its own two flippers."),
        ("Reed Bed", "Top left of the pond."), ("Herons", "Three targets at the pond's right edge."), ("Mushrooms", "Three bumpers under the pond."), ("The net", "Guards the left outlane.")]

    var body: some View {
        VStack(spacing: 6) {
            NatPageBar(title: "How to Play", done: onDone)
            ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text("You're a naturalist with a tent, a net and an empty journal. Lure creatures out, net them, and fill the book.")
                        .font(NatFont.hand(21))
                    VStack(alignment: .leading, spacing: 10) {
                        picture("map", "The table with its ten places numbered")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), alignment: .topLeading)], alignment: .leading, spacing: 6) {
                            ForEach(Array(Self.places.enumerated()), id: \.offset) { i, p in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(i + 1)").font(NatFont.brush(19)).foregroundStyle(NatInk.paper).frame(width: 26, height: 26).background(NatInk.red, in: Circle())
                                    Text("\(Text(p.0).foregroundStyle(NatInk.red)). \(p.1)").font(NatFont.hand(19))
                                }
                            }
                        }
                    }
                    ForEach(Self.goals) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(g.title).font(NatFont.italic(26))
                            picture(g.id, g.title)
                            Text(g.text).font(NatFont.hand(20))
                        }
                        .id(g.id)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Companions").font(NatFont.italic(26))
                        HStack { ForEach(["lanternFrog", "mossbackTurtle", "broodWren"], id: \.self) { Image("nat_c_\($0)").resizable().scaledToFit().frame(maxHeight: 110) } }.accessibilityHidden(true)
                        Text("Any creature in your journal can travel with you and help. Pick one in the Field Journal before you play. Recording 10 makes room for a second, and 18 for a third.").font(NatFont.hand(20))
                    }
                    Text("Flick a flipper finger to nudge the table. Three nudges in three seconds tilt it: the flippers stop and that ball's bonus is lost.").font(NatFont.hand(18)).foregroundStyle(NatInk.soft)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            #if DEBUG
            .onAppear { if let at = UserDefaults.standard.string(forKey: "natAt") { reader.scrollTo(at, anchor: .top) } }
            #endif
            }
        }
        .foregroundStyle(NatInk.ink)
        .background(NatInk.paper.ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }

    private func picture(_ id: String, _ label: String) -> some View {
        Image("nat_howto_\(id)").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(NatInk.brown, lineWidth: 2)).accessibilityLabel(label)
    }
}
