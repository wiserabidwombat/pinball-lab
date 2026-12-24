// Table Y: How to Play.
import SwiftUI

struct TyGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var spoil = false
    private typealias P = TyPoints

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("One minute, over and over", "You have a stolen watch that can take back a minute. Play for sixty seconds, or until you lose the ball, and the watch rewinds. Then you go again, and the ball you just played goes in with you and does everything it did before.\n\nEverything it hits still counts. After a few minutes there's a whole crew in the building, and all of them are you.", "crew")
                    map
                    section("Tonight's jobs", "The strip under the score is the plan. A night is won when every job on it is done inside the same minute, by any of you, and then you put a ball through the vault door in the middle. That last shot has to be your own.\n\nPause to read the jobs in words.", "vault")
                    section("Two keys", "A job with a key on it is two locks. They have to be turned within a few seconds of each other by two different balls, so the first time through you can only turn one. Next time round, watch for your partner's shot and make the other one before the red ring runs out.", "lock")
                    section("Read the clock", "The hand in the floor is the minute you're playing. The marks round the edge are the shots your crew is going to make, each in that ball's colour. Long marks are keys. A room with its lamp blinking white is about to need you.", nil)
                    VStack(alignment: .leading, spacing: 8) {
                        heading("Worth knowing")
                        bullet("stopwatch", "The number by the stopwatch is how many minutes are left on the watch. At none, the game is over. Each new night adds \(TyGame.nightTries), and light all three lanes over the gears in one minute for one more, once a night. Your crew's lanes count.")
                        bullet("arrow.counterclockwise", "Lose the ball in the first ten seconds and that never happened. It doesn't cost a minute, and it works twice in a row.")
                        bullet("arrow.up", "Each outlane sends the ball back up once a minute while its lamp is lit.")
                        bullet("figure.2", "Make a shot within a second and a half of one of the others and it counts double.")
                        bullet("hand.wave.fill", "Bump into one of the others in passing for \(P.handshake.formatted()), and more for each one you meet in the same minute.")
                        bullet("hand.draw.fill", "Swipe to nudge. Too much of it tilts, and that ends the minute.")
                    }
                    Button { withAnimation { spoil.toggle() } } label: {
                        HStack { Text(spoil ? "Later nights" : "Later nights (spoilers)").font(TyTableView.serif(20, italic: true)); Spacer(); Image(systemName: spoil ? "chevron.up" : "chevron.down") }
                            .foregroundStyle(TyTableView.gold).padding(14).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    if spoil {
                        section("The watchman", "From the second night a watchman walks the rooms with a lantern. A shot at a room he's standing in doesn't count toward a job. His round is the same every minute, so learn it.", "watchman")
                        section("Make a noise", "Hit the gears three times within four seconds and he goes up to look, and leaves the rooms alone for nine. Your crew's hits count toward the noise.", "gears")
                        section("The right time", "A job with a clock on it only counts in part of the minute, shown as a green band in the floor. A job with two people on it needs that many different balls.", "window")
                        section("The Thirteenth Hour", "After the third night the jobs stop. Three balls, one last minute, and everyone who ever helped comes back at once. Strike the clock thirteen times: any lit room is a strike, each one is worth \(P.strike.formatted()) more than the last, and the last two rooms you hit rest. Thirteen strikes pay \(P.thirteen.formatted()).\n\nThen the house changes its locks and it starts again, harder and worth more.", "thirteen")
                    }
                }
                .padding(18).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "tyGuideEnd") ? .bottom : .top)
            .onAppear { if UserDefaults.standard.bool(forKey: "tyGuideEnd") { spoil = true } }
            .background(Color(red: 0.02, green: 0.08, blue: 0.075))
            .navigationTitle("How to Play").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark).tint(TyTableView.gold)
    }

    private func heading(_ t: String) -> some View { Text(t).font(TyTableView.serif(23, italic: true)).foregroundStyle(TyTableView.gold) }
    private func words(_ t: String) -> some View { Text(t).font(TyTableView.type(15)).foregroundStyle(TyTableView.paper).fixedSize(horizontal: false, vertical: true) }
    private func picture(_ n: String) -> some View {
        Image("ty_howto_\(n)").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.15), lineWidth: 1)).accessibilityHidden(true)
    }
    private func section(_ t: String, _ s: String, _ pic: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(t); words(s)
            if let pic { picture(pic) }
        }
    }
    private func bullet(_ icon: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: icon).foregroundStyle(TyTableView.gold).frame(width: 24); words(t) }
    }
    private static let rooms: [(TyShot, String)] = [
        (.loopL, "Left loop"), (.rampL, "Left ramp. Comes back to the left flipper"), (.alleyL, "Left of the vault, up to the gears"), (.vault, "Locked until the jobs are done"),
        (.alleyR, "Right of the vault, up to the gears"), (.rampR, "Right ramp. Comes back to the right flipper"), (.loopR, "Right loop, through the water wheel")]
    private var map: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("The rooms")
            picture("map")
            ForEach(Self.rooms, id: \.0) { s, t in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(s.rawValue + 1)").font(TyTableView.type(15, bold: true)).foregroundStyle(TyTableView.ink).frame(width: 27, height: 27).background(TyTableView.gold, in: Circle())
                    Image(systemName: TyTableView.icon(s)).foregroundStyle(TyTableView.gold).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.room).font(TyTableView.type(15, bold: true)).foregroundStyle(TyTableView.paper)
                        words(t).opacity(0.85)
                    }
                }
            }
        }
    }
}
