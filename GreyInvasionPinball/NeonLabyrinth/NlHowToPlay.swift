import SwiftUI
import UIKit

/// Table 08's How to Play (T8 M9): the maze, the cell, every room, the Core and the scoring. Opens from the menu and the
/// pause card. The maze picture (nl_howto_maze.jpg) is drawn by tools/nl_howto_goals.py; each room's picture
/// (nl_goal_<room>.jpg) is a `-nlPose <Room>` capture (tools/nl_pose_shots.sh) with the shots drawn on in gold by the
/// same script. Every number here comes from the rooms' constants, NlPoints and NlTableScene; update this screen if a
/// rule changes.
struct NlHowToPlayView: View {
    let onClose: () -> Void

    private static let cyan = NlTableView.accent
    private static let magenta = Color(red: 1.0, green: 0.18, blue: 0.86)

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
                        para("You're a program breaking into a neon grid. Every game builds a new maze of single-screen tables, called sectors. Solve each sector's lock to open an exit, climb to the top row and breach the Core.")
                        section("THE MAZE") {
                            picture("nl_howto_maze", "A 3 × 3 maze. You start bottom left (1). Exits lead left, right or up (2); the Core (3) sits in the top row. Some sectors are dead ends (4).")
                            step(1, "Exits", "Solving a sector lights an exit. Go through it for \(NlPoints.exit.formatted()) and the ball comes into the next sector from that side, or up from below.")
                            step(2, "Drains drop a row", "A drain drops the ball into the sector below. That's a setback, not a lost ball. Only a drain on the bottom row costs a ball, and solved sectors stay solved.")
                            step(3, "Dead ends", "Some sectors lead nowhere: ACCESS DENIED. Drain out of them on purpose to get back on the route.")
                            step(4, "The minimap", "Top right: where you've been, where you are, and the dead ends you've found.")
                        }
                        section("EVERY SECTOR") {
                            tip("Flippers", "Touch the left or right half of the screen.")
                            tip("Kickback", "Each sector's left outlane kickback is lit at the start of every ball.")
                            tip("Outlane save", "Hit every target in a sector to light its outlane save.")
                            tip("Corridors and junctions", "A corridor sector opens its way on: the open exit you didn't come in by (up first, then right, then left). A junction lets you choose the exit.")
                        }
                        section("CORRIDORS") {
                            room("Data Vault", "Knock down all four data blocks (\(NlVaultRoom.breachPoints.formatted()) for the breach), then shoot the uplink behind them to ride out.", "nl_goal_vault")
                            room("Word", "Roll down through the four lanes to light H-A-C-K (\(NlWordRoom.letterPoints.formatted()) a letter). A flipper press shifts the lit letters one lane that way. Spell it (\(NlWordRoom.wordPoints.formatted())) and the next lane carries you out.", "nl_goal_word")
                            room("Toll Gate", "Every exit you take earns a token. Shoot the booth with \(NlTollRoom.price) tokens to pay and ride out (\(NlTollRoom.paidPoints.formatted())). Short? The booth throws the ball back, and the two TOKEN targets earn one each.", "nl_goal_toll")
                            room("Power Ring", "Spin the spinners in the two side lanes to charge the ring: \(NlPowerRingRoom.spinsToCharge) spins, but one shot gives at most \(NlPowerRingRoom.chargePerShot), and it leaks when you stop. Full ring (\(NlPowerRingRoom.chargePoints.formatted())): the next lane made rides out.", "nl_goal_powerring")
                            room("Sentinel", "Shoot the ramp to fire at the sentinel sweeping across the top. \(NlSentinelRoom.hitsToClear) hits (\(NlSentinelRoom.hitPoints.formatted()) each) take it down, and the next ramp shot rides out.", "nl_goal_sentinel")
                            room("Bumper Cluster", "Every pop charges the cluster. \(NlBumperRoom.popsToOverload) pops overload it (\(NlBumperRoom.overloadPoints.formatted())), and the next pop throws the ball out.", "nl_goal_bumper")
                            room("Whack-a-Mole", "One light pillar rises at a time (\(NlWhackRoom.hitPoints.formatted()) a hit). Hit \(NlWhackRoom.hitsToClear) within \(Int(NlWhackRoom.timeLimit)) seconds of the first and the uplink carries you out. Run out of time and the sector purges the ball down a row.", "nl_goal_whack")
                        }
                        section("JUNCTIONS") {
                            room("Switchyard", "SWITCH ◄ and ► turn the turntable, RAILS steps the bridge. Line a rail up with the exit you want, then shoot the ramp to ride it.", "nl_goal_switchyard")
                            room("Lock", "A pointer sweeps the open exits. Hit a LOCK target to lock the one it shows (\(NlLockRoom.lockPoints.formatted())), then shoot the ramp to leave that way.", "nl_goal_lock")
                            room("Data Stream", "A current flows out along one exit's rail. FLOW ◄ and ► turn it one exit that way, and a ramp shot rides the current out.", "nl_goal_stream")
                            room("Gravity Well", "Hit the three coils to power the well (\(NlGravityWellRoom.powerPoints.formatted())). It catches the ball and an aim beam sweeps the exits: press a flipper to fling it out the way the beam points.", "nl_goal_gravitywell")
                        }
                        section("THE CORE") {
                            para("Reaching the Core pays \(NlPoints.core.formatted()). Shoot through the gaps in its spinning firewalls: \(NlCoreRoom.hitsToBreach) hits (\(NlCoreRoom.hitPoints.formatted()) each) breach it for \(NlCoreRoom.breachPoints.formatted()) and a second ball. When the multiball ends the Core reboots with a new firewall, then faster ones.")
                            picture("nl_goal_core", "Shoot through both firewall gaps to hit the Core.")
                            tip("4 × 4 mazes", "Breach the Core on a 3 × 3 maze to unlock 4 × 4 mazes. Choose the size on the menu.")
                        }
                        section("SCORING") {
                            tip("Multiplier", "Every new row the ball reaches raises the multiplier by one, one for each row. It resets when you lose a ball.")
                            tip("Ball save", "For the first \(Int(NlTableScene.ballSaveSeconds)) seconds of every ball, a drain that would lose it brings it straight back up, once.")
                            tip("Bonus", "A lost ball pays \(NlTableScene.bonusPerSector.formatted()) for every sector breached that ball, at its multiplier.")
                            tip("Nudge", "Flick a finger up, left or right to nudge. Too many and the table tilts: dead flippers and no scoring until the ball reaches another sector, and no bonus or multiplier for the rest of that ball.")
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

    private func room(_ name: String, _ text: String, _ image: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.orbitron(14, .bold)).foregroundStyle(Self.magenta)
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
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.cyan.opacity(0.5), lineWidth: 1))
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
                .foregroundStyle(Self.cyan)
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
                .background(Self.cyan, in: RoundedRectangle(cornerRadius: 6))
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
