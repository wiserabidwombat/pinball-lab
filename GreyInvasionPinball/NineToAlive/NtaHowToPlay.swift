import SwiftUI
import UIKit

/// Table 10's How to Play (T10 H1): the building, the horde, every floor's goal, the Roof and the escape. Opens from the
/// menu and the pause card. Each picture (nta_goal_<goal>.jpg) is a `-ntaPose <goal>` capture (tools/nta_pose_shots.sh)
/// with the shots drawn on in gold by tools/nta_howto_goals.py. Every number here comes from the rooms' constants,
/// NtaPoints, NtaHorde and NtaColumn; update this screen if a rule changes.
struct NtaHowToPlayView: View {
    let onClose: () -> Void

    private static let green = NtaTableView.accent                              // the table's zombie green
    private static let amber = Color(red: 1.0, green: 0.74, blue: 0.24)         // floor names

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
                        para("It's 9 a.m. and the office is full of zombies. Climb the tower floor by floor, call a helicopter from the roof and get out alive, before the horde climbing up from the basement catches you.")
                        section("THE BUILDING") {
                            para("A building has \(NtaColumn.floorCount) floors: the Lobby, \(NtaColumn.middleCount) office floors shuffled new every game, and the Roof. Every floor's only way up is the stairs up the middle, and every floor has its own goal that opens them.")
                            picture("nta_goal_map", "The Lobby. Spin the revolving door (1) to open the stairs (2). The reception desk (3) is a barricade.")
                            step(1, "Revolving door", "The right flipper's shot up the left lane: \(NtaPoints.spin) a spin. One shot counts up to \(NtaLobbyRoom.spinsPerShot) spins, and \(NtaLobbyRoom.spinsToOpen) open the Lobby's stairs (\(NtaPoints.stairsOpen.formatted())).")
                            step(2, "The stairs", "Shut, a shot rolls back out. Open, the ball rides up and out the top (\(NtaPoints.upstairs.formatted())) and comes up from below on the next floor.")
                            step(3, "B · A · R", "Most floors have three B · A · R targets. All three board up the stairwell (\(NtaPoints.barricade.formatted())): the horde stops for \(Int(NtaHorde.barricadeSeconds)) s, up to \(Int(NtaHorde.barricadeMaxSeconds)) s.")
                        }
                        section("THE HORDE") {
                            para("The meter on the left shows the horde climbing from the basement. It speeds up the longer you stay on one floor: the first floor takes it about 52 s. Climb and it starts over.")
                            tip("Drains", "A drain drops the ball to the floor below, and that costs nothing. But a drain on the Lobby, or onto the horde right below you, costs a ball. The next ball comes up on the same floor and knocks the horde back a floor.")
                            tip("Kickback", "Every ball starts with the left outlane's kickback lit.")
                            tip("Outlane save", "Hit every target on a floor to light its right outlane save.")
                            floor("GARY and PAM", "The Lobby's zombies (\(NtaPoints.zombie.formatted()) a bonk). From the second building on, GARY shambles out across the door lane and PAM in front of the stairs. Bonk them home for \(NtaPoints.zombieClear.formatted()) more.", "nta_goal_zombies")
                        }
                        section("THE FLOORS") {
                            floor("Cubicle Farm", "Knock down the three cubicle walls in front of the stairs (\(NtaCubicleRoom.wallPoints.formatted()) each). Each time the conga line dances past the stairs, a wall pops back up. Bonk the line to scatter it for \(Int(NtaCubicleRoom.scatterSeconds)) s, or pull the fire alarm on the right wall (\(NtaCubicleRoom.alarmPoints.formatted())): the sprinklers knock every wall down.", "nta_goal_cubicle")
                            floor("Server Room", "Hit the door lock \(NtaServerRoom.lockHitsNeeded) times (\(NtaServerRoom.lockPoints.formatted()) each). A security laser crosses it, on and off every \(NtaServerRoom.laserOn.formatted()) s: wait for it to go off.", "nta_goal_server")
                            floor("Conference Room", "A meeting blocks the stairs. \(NtaConferenceRoom.slidesNeeded) projector hits (\(NtaConferenceRoom.slidePoints.formatted()) a slide) adjourn it, but only for a while: go up before the meeting comes back.", "nta_goal_conference")
                            floor("Break Room", "Every water-cooler pop (\(NtaBreakRoom.popPoints)) charges the vending machine. \(NtaBreakRoom.popsForKey) pops drop the stairwell key.", "nta_goal_break")
                            floor("Copy Room", "Shoot up the copier lane to make a copy (\(NtaCopyRoom.copyPoints.formatted())). The \(NtaCopyRoom.jamOnCopy == 2 ? "second" : "next") copy jams it: hit the panel's lit buttons 1 · 2 · 3 in order (a wrong one takes back a press). Cleared, it prints your exit pass.", "nta_goal_copy")
                            floor("HR Office", "The three walls spell a short word, shuffled (FAX, PEN, INK …). Hit the letters in order (\(NtaHrRoom.letterPoints.formatted()) each); a wrong letter pops the last one back up.", "nta_goal_hr")
                            floor("Mailroom", "A package comes down the conveyor, addressed LEFT or RIGHT. Shoot it up that side's chute (\(NtaMailroomRoom.sortPoints.formatted())). \(NtaMailroomRoom.packagesNeeded) sorted open the freight lift.", "nta_goal_mail")
                            floor("Cafeteria", "\(NtaCafeteriaRoom.lineLength) zombies queue across the stairs. Each tray hit (\(NtaCafeteriaRoom.splatPoints.formatted())) sends one off, but one shuffles back every \(Int(NtaCafeteriaRoom.backEvery)) s until the line is gone.", "nta_goal_cafeteria")
                            floor("Gym", "A treadmill at the climbing wall's foot throws shots back while it runs. The cool-down lane (\(NtaGymRoom.coolDownPoints.formatted())) stops it for \(Int(NtaGymRoom.coolDown)) s: then shoot the stairs.", "nta_goal_gym")
                            floor("Executive Suite", "When it's picked, it's always the floor under the Roof. Crack the safe: hit the \(NtaExecRoom.comboLength) blinking dial numbers in order (\(NtaExecRoom.dialPoints.formatted()) a click, \(NtaExecRoom.crackPoints.formatted()) cracked). A wrong number takes back a click.", "nta_goal_exec")
                        }
                        section("THE ROOF") {
                            floor("H · E · L · P", "Light all four flares (\(NtaRoofRoom.flarePoints.formatted()) each; each one stalls the horde for \(Int(NtaHorde.flareSeconds)) s) to call the helicopter.", "nta_goal_roof")
                            floor("The escape", "The helicopter lowers a swinging rope ladder. Shoot the ball up through its bottom rung: ESCAPE (\(NtaRoofRoom.escapePoints.formatted())) and a \(NtaRoofRoom.extraBalls + 1)-ball multiball. The flares are jackpots (\(NtaRoofRoom.jackpotPoints.formatted()), \(NtaRoofRoom.jackpotStep.formatted()) higher each round), and no drain costs a ball.", "nta_goal_escape")
                            para("When the multiball ends you get the NEXT BUILDING bonus (\(NtaRoofRoom.buildingBonus.formatted()) × the building's number) and start again in a new building's Lobby, where the horde climbs \(Int(NtaHorde.buildingSpeedUp)) s a floor faster.")
                        }
                        section("CONTROLS") {
                            tip("Flippers", "Touch the left or right half of the screen.")
                            tip("Nudge", "Flick a finger up, left or right to nudge. Too many and the table tilts: dead flippers, and the floor's goals stop counting.")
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

    private func floor(_ name: String, _ text: String, _ image: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.orbitron(14, .bold)).foregroundStyle(Self.amber)
            para(text)
            picture(image, nil)
        }
    }

    @ViewBuilder
    private func picture(_ name: String, _ caption: String?) -> some View {
        if let art = UIImage(named: name + ".jpg") {
            VStack(alignment: .leading, spacing: 6) {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.green.opacity(0.5), lineWidth: 1))
                if let caption {
                    Text(caption)
                        .font(.system(.footnote).italic())
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.orbitron(15, .bold))
                .tracking(2)
                .foregroundStyle(Self.green)
            content()
        }
    }

    private func para(_ text: String) -> some View {
        Text(text)
            .font(.system(.subheadline))
            .foregroundStyle(.white.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.orbitron(13, .black))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Self.green, in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.orbitron(14, .bold))
                para(text)
            }
        }
    }

    private func tip(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.orbitron(13, .bold)).foregroundStyle(Self.green)
            para(text)
        }
    }
}
