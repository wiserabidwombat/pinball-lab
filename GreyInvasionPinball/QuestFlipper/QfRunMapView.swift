// Pinball Lab Table 09 (Quest & Flipper) T9 M5 v1: the run map screen. A grid of tiles under fog of war: tap a
// neighbouring tile to walk there (a day passes). On the Haunted Forest, Enter plays the table with the run's HP and
// gold; at the merchant gold buys potions and gear; a rest camp heals once. Grey-box symbols for now; pixel art later.
import SwiftUI

struct QfRunMapView: View {
    let map: QfRunMap
    let onEnterForest: () -> Void
    let onExit: () -> Void

    @State private var showShop = false

    private static let accent = QfTableView.accent
    private static let gold = Color(red: 1.0, green: 0.85, blue: 0.40)
    private static let fog = Color(red: 0.06, green: 0.05, blue: 0.10)
    private static let ground = Color(red: 0.13, green: 0.11, blue: 0.22)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.03, blue: 0.10), Color(red: 0.02, green: 0.07, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                header
                statusStrip
                grid
                    .padding(.horizontal, 16)
                hereCard
                    .padding(.horizontal, 16)
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            if showShop {
                shop
            }
        }
        .foregroundStyle(.white)
    }

    // MARK: - Top

    private var header: some View {
        HStack {
            Button(action: onExit) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Menu")
                }
                .font(.orbitron(14, .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.12), in: Capsule())
            }
            .accessibilityLabel("Back to the menu")
            Spacer()
            Text("THE JOURNEY")
                .font(.orbitron(16, .black))
                .tracking(2)
                .foregroundStyle(Self.accent)
            Spacer()
            Text("Day \(map.day)")
                .font(.orbitron(14, .bold))
                .monospacedDigit()
                .frame(minWidth: 70, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }

    private var statusStrip: some View {
        HStack(spacing: 14) {
            Label("\(map.run.hp)/\(map.run.maxHP)", systemImage: "heart.fill")
                .foregroundStyle(map.run.hp <= map.run.damagePerDrain ? Color(red: 1, green: 0.35, blue: 0.3) : Self.accent)
            Label("\(map.run.gold)", systemImage: "diamond.fill")
                .foregroundStyle(Self.gold)
            if map.run.armour > 0 {
                Label("−\(map.run.armour)", systemImage: "shield.fill")
                    .foregroundStyle(.white.opacity(0.8))
                    .accessibilityLabel("Armour \(map.run.armour)")
            }
            if map.run.lightBall {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(Self.gold)
                    .accessibilityLabel("Lantern Ball")
            }
            if map.run.loot.contains(QfLoot.ironRing) {                 // T9 M6 v1: gear found in the forest
                Image(systemName: "circle.circle.fill")
                    .foregroundStyle(.white.opacity(0.8))
                    .accessibilityLabel("Iron Ring")
            }
            if map.run.loot.contains(QfLoot.mothCharm) {
                Image(systemName: "moon.stars.fill")
                    .foregroundStyle(Color(red: 0.75, green: 0.65, blue: 1.0))
                    .accessibilityLabel("Moth Charm")
            }
            Spacer()
            Text(map.run.className)
                .font(.orbitron(12, .bold))
                .foregroundStyle(.white.opacity(0.6))
        }
        .font(.orbitron(14, .bold))
        .monospacedDigit()
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Self.accent.opacity(0.35), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    // MARK: - The map

    private var grid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: QfRunMap.columns)
        return LazyVGrid(columns: cols, spacing: 6) {
            ForEach(0..<(QfRunMap.columns * QfRunMap.rows), id: \.self) { i in
                tile(i)
            }
        }
        .frame(maxWidth: 420)
    }

    private func tile(_ i: Int) -> some View {
        let seen = map.isRevealed(i)
        let kind = map.tiles.indices.contains(i) ? map.tiles[i] : .wilds
        let isHere = i == map.position
        let reachable = map.canMove(to: i)
        return Button {
            map.move(to: i)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(seen ? Self.ground : Self.fog)
                if seen {
                    Image(systemName: Self.symbol(kind))
                        .font(.system(size: kind == .wilds ? 12 : 22, weight: .bold))
                        .foregroundStyle(Self.color(kind).opacity(map.used.contains(i) ? 0.35 : 1))
                } else {
                    Image(systemName: "cloud.fog.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.08))
                }
                if isHere {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Self.accent, in: Circle())
                        .offset(x: 14, y: 14)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(isHere ? Self.accent : (reachable ? .white.opacity(0.45) : .clear), lineWidth: isHere ? 2 : 1))
        }
        .buttonStyle(.plain)
        .disabled(!reachable)
        .accessibilityLabel(seen ? Self.name(kind) : "Unexplored")
    }

    private static func symbol(_ k: QfTileKind) -> String {
        switch k {
        case .camp: return "tent.fill"
        case .wilds: return "circle.fill"
        case .forest: return "tree.fill"
        case .merchant: return "bag.fill"
        case .rest: return "flame.fill"
        }
    }

    private static func color(_ k: QfTileKind) -> Color {
        switch k {
        case .camp: return .white.opacity(0.7)
        case .wilds: return .white.opacity(0.15)
        case .forest: return Color(red: 0.55, green: 0.42, blue: 0.95)
        case .merchant: return gold
        case .rest: return accent
        }
    }

    private static func name(_ k: QfTileKind) -> String {
        switch k {
        case .camp: return "Your camp"
        case .wilds: return "The wilds"
        case .forest: return "The Haunted Forest"
        case .merchant: return "A merchant"
        case .rest: return "A rest camp"
        }
    }

    // MARK: - Where you are

    private var hereCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if map.isOver {
                Text("YOUR RUN IS OVER")
                    .font(.orbitron(16, .black))
                    .foregroundStyle(Color(red: 1, green: 0.4, blue: 0.35))
                Text("\(map.lastVisit ?? "") \(map.visits) visit\(map.visits == 1 ? "" : "s"), \(map.run.gold) gold.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                actionButton("New Run", prominent: true) { map.newRun() }
            } else {
                Text(Self.name(map.here).uppercased())
                    .font(.orbitron(15, .black))
                    .foregroundStyle(map.here == .wilds ? Color.white : Self.color(map.here))
                Text(hereText)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                switch map.here {
                case .forest:
                    actionButton("Enter the Forest", prominent: true, action: onEnterForest)
                case .merchant:
                    actionButton("Trade", prominent: true) { showShop = true }
                case .rest:
                    if map.canRestHere {
                        actionButton("Rest (+\(QfRunMap.restHeal) HP)", prominent: true) { map.rest() }
                    }
                default:
                    EmptyView()
                }
                if let last = map.lastVisit {
                    Text(last)
                        .font(.footnote.italic())
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .frame(maxWidth: 420, alignment: .leading)
        .padding(14)
        .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private var hereText: String {
        switch map.here {
        case .camp: return "Tap a lit tile next to you to walk there. Every step takes a day. Find the Haunted Forest."
        case .wilds: return "Nothing here yet. Every step takes a day."
        case .forest: return "Fell the Treant to open the Forest Gate, and leave with your gold. Drains cost HP, and your HP comes with you."
        case .merchant: return "Gold buys potions and gear here."
        case .rest:
            return map.used.contains(map.position) ? "The fire has burned out." : "Rest by the fire once to heal \(QfRunMap.restHeal) HP."
        }
    }

    // MARK: - The merchant

    private var shop: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { showShop = false }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Merchant").font(.orbitron(22, .black))
                    Spacer()
                    Label("\(map.run.gold)", systemImage: "diamond.fill")
                        .font(.orbitron(15, .bold))
                        .foregroundStyle(Self.gold)
                }
                ForEach(QfShop.items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Self.gold)
                            .frame(width: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.orbitron(14, .bold))
                            Text(item.what)
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.75))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button {
                            map.buy(item)
                        } label: {
                            Text(item.once && map.owns(item) ? "Owned" : "\(item.price)")
                                .font(.orbitron(13, .bold))
                                .monospacedDigit()
                                .frame(minWidth: 56)
                                .padding(.vertical, 8)
                                .background(map.canBuy(item) ? Color(red: 0.22, green: 0.30, blue: 0.62) : .white.opacity(0.08),
                                            in: Capsule())
                        }
                        .disabled(!map.canBuy(item))
                        .accessibilityLabel("Buy \(item.name) for \(item.price) gold")
                    }
                }
                actionButton("Done") { showShop = false }
            }
            .padding(22)
            .frame(maxWidth: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .environment(\.colorScheme, .dark)
            .padding(.horizontal, 16)
        }
    }

    private func actionButton(_ title: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.orbitron(16, .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(prominent ? Color(red: 0.22, green: 0.30, blue: 0.62) : .white.opacity(0.12), in: Capsule())
        }
        .foregroundStyle(.white)
    }
}
