// Window Seat: How to Play, with a picture for every goal (tools/ws_howto.py).
import SwiftUI

struct WsGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var spoil = false
    private typealias P = WsPoints

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    section("Somebody did it", "Six neighbours, six windows. Whoever's light is on could be the one. Every shot on the table looks in on somebody: shoot the arrow in a window's colour to watch it.\n\nEach time you watch, you learn one thing, and anyone it doesn't fit turns out their light. Keep going until you're sure.", "watch")
                    map
                    section("Don't stare", "Watch the same window twice running and the blind is already down. Look in on somebody else first.", "blind")
                    section("They can see you too", "Every look brings red footprints your way. Two, usually. If it's three, that's somebody with something to hide.\n\nHit S, H and H on the left to pull your blinds and send four footprints away. It also relights both ways back from the outlanes.", "hide")
                    section("Call it in", "With three windows left or fewer, shoot the telephone.", "call")
                    section("Name them", "Then you have 25 seconds to shoot the window of whoever did it. Call early and be right, and it pays \(P.solve.formatted()) for every window still lit. Get it wrong and that neighbour is in the clear, and furious.", "name")
                    section("The arrest", "Name the right one for a three-ball multiball. Every lit window is a jackpot, each worth more than the last, and after three the telephone is worth \(P.superJackpot.formatted()).", "arrest")
                    section("The visitor", "If all eight footprints light, somebody comes up the stairs. Every lamp goes out except your torch. Shoot three lit arrows to get the lights back on before the time runs out, and they'll drop a clue on the way out. If they reach you, they take your notes.", "visitor")
                    section("Heat wave", "The bumpers push the temperature up. At a hundred the storm breaks: two balls, and nobody can see out, so watch as much as you like.", "storm")
                    section("E, Y, E", "Light the three lanes over the bumpers to raise the end-of-ball bonus, up to 5X. A flip moves the lit ones along. The lane that's flashing when you launch is worth \(P.skill.formatted()).", "lanes")
                    VStack(alignment: .leading, spacing: 9) {
                        heading("Worth knowing")
                        bullet("phone.fill", "Before you have anyone to report, the telephone gives you the operator, who hears things. After that she's busy until you've watched three more windows.")
                        bullet("arrow.up", "While FIRE ESCAPE or BACK STAIRS is lit, that outlane throws the ball back.")
                        bullet("arrow.counterclockwise", "Lose the ball while SAME BALL AGAIN is flashing and it doesn't count.")
                        bullet("bolt.horizontal.fill", "Make different shots quickly, one after another, and each is worth more than the last.")
                        bullet("pause.fill", "Pause to read your notes.")
                        bullet("hand.draw.fill", "Swipe to nudge. Too much of it tilts, and there goes the bonus.")
                    }
                    Button { withAnimation { spoil.toggle() } } label: {
                        HStack { Text(spoil ? "Three cases later " : "Three cases later (spoiler) ").font(WsFont.sign(25)); Spacer(); Image(systemName: spoil ? "chevron.up" : "chevron.down") }
                            .foregroundStyle(WsTableView.gold).padding(14).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if spoil {
                        section("The whole block", "Close three cases and it turns out they were all in on something. Four balls. Shoot all six windows, then call it in for \(P.block.formatted()).\n\nThen the neighbours change, and the new ones have sharper eyes.", "block")
                    }
                }
                .padding(18).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .onAppear { if UserDefaults.standard.bool(forKey: "wsGuideEnd") { spoil = true } }
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "wsGuideEnd") ? .bottom : .top)
            .background(WsTableView.night)
            .navigationTitle("How to Play").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark).tint(WsTableView.gold)
    }

    private func heading(_ t: String) -> some View { Text(t + " ").font(WsFont.sign(30)).foregroundStyle(WsTableView.gold) }
    private func words(_ t: String) -> some View { Text(t).font(.system(size: 16)).foregroundStyle(WsTableView.paper).fixedSize(horizontal: false, vertical: true) }
    private func picture(_ n: String) -> some View {
        Image("ws_howto_\(n)").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.15), lineWidth: 1)).accessibilityHidden(true)
    }
    private func section(_ t: String, _ s: String, _ pic: String) -> some View { VStack(alignment: .leading, spacing: 9) { heading(t); words(s); picture(pic) } }
    private func bullet(_ icon: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: icon).foregroundStyle(WsTableView.gold).frame(width: 24); words(t) }
    }
    private static let shots: [(WsShot, String)] = [
        (.loopL, "left loop"), (.rampL, "left ramp, back to the left flipper"), (.alleyL, "left of the telephone, up to the bumpers"), (.phone, "the telephone"),
        (.alleyR, "right of the telephone, up to the bumpers"), (.rampR, "right ramp, back to the right flipper"), (.loopR, "right loop, through the spinner")]
    private var map: some View {
        VStack(alignment: .leading, spacing: 11) {
            heading("Who lives where")
            picture("map")
            ForEach(Self.shots, id: \.0) { s, t in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    let c = s.window.map { WsLights.hue[$0] } ?? WsLights.white
                    Text("\(s.rawValue + 1)").font(WsFont.caps(15)).foregroundStyle(WsTableView.ink).frame(width: 27, height: 27)
                        .background(Color(red: Double(c.x), green: Double(c.y) * 0.8 + 0.2, blue: Double(c.z) * 0.8 + 0.2), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.window.map { WsNeighbour.all[$0].name } ?? "The telephone").font(.system(size: 16, weight: .bold)).foregroundStyle(WsTableView.paper)
                        words(s.window.map { "\(t.prefix(1).uppercased() + t.dropFirst()). \(WsNeighbour.all[$0].job.prefix(1).uppercased() + WsNeighbour.all[$0].job.dropFirst())" } ?? "The middle shot. For calling it in").opacity(0.85)
                    }
                }
            }
        }
    }
}
