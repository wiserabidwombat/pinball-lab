// Table X: How to Play. A numbered map, one picture per goal (tools/tx_howto.py makes them from the table itself), and
// the late part of the night folded away for anyone who would rather find out.
import SwiftUI

struct TxGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var spoil = false

    private typealias P = TxPoints
    private struct Shot: Identifiable { let id: Int; let part: TxPart?; let title: String; let text: String }
    private static let shots: [Shot] = [
        Shot(id: 1, part: .horn, title: "Left loop: Lou, trumpet", text: "He plays three shots. Make them in the order he calls."),
        Shot(id: 2, part: .bass, title: "Fire escape: Mr. Okafor, double bass", text: "Any three fire escapes or loops."),
        Shot(id: 3, part: .drums, title: "Trash cans: Theo, pots and pans", text: "Any twelve hits, on anything."),
        Shot(id: 4, part: .violin, title: "Middle window: Mr. Gale", text: "He would like you to stop."),
        Shot(id: 5, part: .bottles, title: "Alley: Ada and Bo, milk bottles", text: "Twelve hits on the roof. The alley and the dumbwaiter both go up there."),
        Shot(id: 6, part: .cello, title: "Dumbwaiter: Vera, cello", text: "Three long notes. Hold the ball still on a raised flipper until the ring closes, or send it up in the dumbwaiter."),
        Shot(id: 7, part: .piano, title: "Right loop: Ines, piano", text: "Spin the fan 24 times. A good hard loop is worth most of a verse."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Three in the morning", "Nobody in the building can sleep. Shoot a lit arrow to wake a neighbour. While they're awake the ball plays their instrument, and what it plays is recorded. Finish their part and they keep it going for the rest of the night.\n\nThe song is different every game, because you wrote it.", "take")
                    map
                    section("Your flips are on the clock too", "The dripping tap, the cat's tail and the lamps all keep the beat. Flip on it and that flip's shots count double.", nil)
                    section("Long notes", "For Vera, catch the ball on a raised flipper and hold it. She plays for as long as you do.", "cello")
                    section("Jam session", "With two neighbours playing, and again with four, the dumbwaiter lights for a second ball. Every lit arrow is then a solo: \(P.jackpot.formatted()), plus \(P.jackpotPerNeighbour.formatted()) for each neighbour playing.", "jam")
                    section("Up on the roof", "Light all three lanes to raise the multiplier, up to 5×. Flipping moves the lit lanes along. The multiplier starts again with each ball.", "roof")
                    VStack(alignment: .leading, spacing: 8) {
                        heading("Staying in")
                        bullet("moon.zzz.fill", "The first 18 seconds of every ball are safe.")
                        bullet("lamp.table.fill", "While the lamp by the left outlane is lit, the doorman sends the ball back up once. Knock down all three cans to call him back.")
                        bullet("hand.draw.fill", "Swipe to nudge. Do it too often and Mr. Gale gets out his broom, then the building goes quiet and the ball is gone.")
                        bullet("music.note", "When a ball ends you're paid \(P.note) for every note it played, times the neighbours playing.")
                        bullet("opticaldisc", "Every song goes on the Your songs shelf. Play one and the building performs it.")
                    }
                    Button { withAnimation { spoil.toggle() } } label: {
                        HStack { Text(spoil ? "The rest of the night" : "The rest of the night (spoilers)").font(TxTableView.serif(20, italic: true)); Spacer(); Image(systemName: spoil ? "chevron.up" : "chevron.down") }
                            .foregroundStyle(TxTableView.gold).padding(14).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    if spoil {
                        section("The fuse", "All six at once is more than the wiring can take. The lights go, and the only light left is the ball's. Follow the sparks to three fuses, \(P.fuse.formatted()) each.", "blackout")
                        section("3B", "When the lights come back there's a light on in the middle window too. Knock three times.", "knock")
                        section("Until sunrise", "Three balls and seven players. Every lit shot is \(P.sunShot.formatted()) and moves the sun; the last two you made rest. Ten shots bring the morning and \(P.sunrise.formatted()). If you're down to one ball first, knock again to pick it up where you left off.\n\nThen it's the next night, in a new key, and everything big is worth more.", "sunrise")
                    }
                }
                .padding(18).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "txGuideEnd") ? .bottom : .top)
            .onAppear { if UserDefaults.standard.bool(forKey: "txGuideEnd") { spoil = true } }
            .background(Color(red: 0.06, green: 0.06, blue: 0.12))
            .navigationTitle("How to Play").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark).tint(TxTableView.gold)
    }

    private func heading(_ t: String) -> some View { Text(t).font(TxTableView.serif(23, italic: true)).foregroundStyle(TxTableView.gold) }
    private func words(_ t: String) -> some View { Text(t).font(TxTableView.type(15)).foregroundStyle(TxTableView.paper).fixedSize(horizontal: false, vertical: true) }
    private func picture(_ n: String) -> some View {
        Image("tx_howto_\(n)").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.15), lineWidth: 1)).accessibilityHidden(true)
    }
    private func section(_ t: String, _ s: String, _ pic: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(t); words(s)
            if let pic { picture(pic) }
        }
    }
    private func bullet(_ icon: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: icon).foregroundStyle(TxTableView.gold).frame(width: 24); words(t) }
    }
    private var map: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("Who lives where")
            picture("map")
            ForEach(Self.shots) { s in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(s.id)").font(TxTableView.type(15, bold: true)).foregroundStyle(TxTableView.ink).frame(width: 27, height: 27)
                        .background(Color(TxLook.colors[s.part?.rawValue ?? 6]), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(TxTableView.type(15, bold: true)).foregroundStyle(TxTableView.paper)
                        words(s.text).opacity(0.85)
                    }
                }
            }
        }
    }
}
