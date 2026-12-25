// Pinball Lab Table 11 (The Naturalist): the field journal's screens, and the paper, ink and lettering that every screen of
// this table uses.
import SwiftUI
import CoreText

/// The journal's lettering, registered when it's first needed. Fonts: SIL Open Font License (docs/CREDITS.md).
enum NatFont {
    private static let once: Void = {
        for n in ["nat_patrickhand", "nat_caveatbrush", "nat_fellitalic"] {
            if let u = Bundle.main.url(forResource: n, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
        }
    }()
    static func hand(_ s: CGFloat) -> Font { _ = once; return .custom("PatrickHand-Regular", size: s) }
    static func brush(_ s: CGFloat) -> Font { _ = once; return .custom("CaveatBrush-Regular", size: s) }
    static func italic(_ s: CGFloat) -> Font { _ = once; return .custom("IM_FELL_English_Italic", size: s) }
}

enum NatInk {
    static let paper = Color(red: 0.965, green: 0.925, blue: 0.835), paperEdge = Color(red: 0.82, green: 0.73, blue: 0.58)
    static let ink = Color(red: 0.17, green: 0.12, blue: 0.09), soft = Color(red: 0.36, green: 0.28, blue: 0.21)
    static let red = Color(red: 0.74, green: 0.17, blue: 0.13), brown = Color(red: 0.33, green: 0.20, blue: 0.12)
    static func habitat(_ h: Habitat) -> Color { Color(uiColor: NatLook.habitatColor[h]!) }
    /// The same color, dark enough to read as text on paper.
    static func habitatText(_ h: Habitat) -> Color {
        switch h {
        case .sky: return Color(red: 0.05, green: 0.33, blue: 0.62)
        case .cave: return Color(red: 0.42, green: 0.20, blue: 0.66)
        case .pond: return Color(red: 0.00, green: 0.40, blue: 0.38)
        case .grove: return Color(red: 0.19, green: 0.42, blue: 0.05)
        }
    }
    static func symbol(_ h: Habitat) -> String {
        switch h { case .sky: return "bird.fill"; case .cave: return "mountain.2.fill"; case .pond: return "water.waves"; case .grove: return "leaf.fill" }
    }
}

/// A sheet of the journal's paper.
struct NatPaper: ViewModifier {
    var radius: CGFloat = 14
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius).fill(NatInk.paper)
                .overlay(RoundedRectangle(cornerRadius: radius).stroke(NatInk.paperEdge, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
    }
}
extension View {
    func natPaper(_ radius: CGFloat = 14) -> some View { modifier(NatPaper(radius: radius)) }
}

struct NatButton: View {
    let title: String
    var symbol: String?
    var prominent = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)) }
                Text(title).font(NatFont.brush(prominent ? 26 : 21)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: prominent ? 54 : 46)
            .foregroundStyle(prominent ? NatInk.paper : NatInk.ink)
            .background(prominent ? NatInk.red : NatInk.paperEdge.opacity(0.38), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The bar at the top of a full-screen page: its title and Done.
struct NatPageBar: View {
    let title: String
    let done: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(NatFont.italic(26)).foregroundStyle(NatInk.ink)
            HStack {
                Spacer()
                Button(action: done) { Text("Done").font(NatFont.brush(21)).foregroundStyle(NatInk.red).frame(minWidth: 60, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }
}

// MARK: - The journal

struct NatJournalView: View {
    let journal: FieldJournal
    /// Companions are picked before a game, not in the middle of one.
    var canChoose = true
    var onDone: () -> Void = {}
    @State private var page: Page
    @State private var detail: Creature?

    enum Page: Hashable { case habitat(Habitat), research }

    init(journal: FieldJournal, canChoose: Bool = true, startOn page: Page = .habitat(.pond), detail: Creature? = nil, onDone: @escaping () -> Void = {}) {
        self.journal = journal
        self.canChoose = canChoose
        self.onDone = onDone
        _page = State(initialValue: page)
        _detail = State(initialValue: detail)
    }

    var body: some View {
        VStack(spacing: 10) {
            NatPageBar(title: "Field Journal", done: onDone)
            companionsRow
            tabs
            ScrollView {
                switch page {
                case .habitat(let h): habitatPage(h)
                case .research: researchPage
                }
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NatInk.paper.ignoresSafeArea())
        .foregroundStyle(NatInk.ink)
        .overlay {
            if let c = detail {
                NatCreatureCard(creature: c, journal: journal, canChoose: canChoose) { detail = nil }
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var companionsRow: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    let c = i < journal.companions.count ? journal.creature(journal.companions[i]) : nil
                    Button { if let c { detail = c } } label: {
                        VStack(spacing: 0) {
                            if let c {
                                Image("nat_c_\(c.id)").resizable().scaledToFit().frame(height: 46)
                                Text(c.name).font(NatFont.hand(14)).lineLimit(1).minimumScaleFactor(0.7)
                            } else if i < journal.companionSlots {
                                Image(systemName: "pawprint").font(.system(size: 22)).foregroundStyle(NatInk.soft).frame(height: 46)
                                Text("Free place").font(NatFont.hand(14)).foregroundStyle(NatInk.soft)
                            } else {
                                Image(systemName: "lock.fill").font(.system(size: 18)).foregroundStyle(NatInk.soft).frame(height: 46)
                                Text("Record \(i == 1 ? 10 : 18)").font(NatFont.hand(14)).foregroundStyle(NatInk.soft)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background { RoundedRectangle(cornerRadius: 10).strokeBorder(NatInk.paperEdge, style: StrokeStyle(lineWidth: 1.5, dash: c == nil ? [5, 4] : [])) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(c == nil)
                }
            }
            Text(journal.recorded == 0 ? "Net a creature and it can travel with you." : canChoose ? "Traveling with you. Tap a creature to bring it along." : "Traveling with you. Change companions between games.")
                .font(NatFont.hand(15)).foregroundStyle(NatInk.soft)
        }
        .padding(.horizontal, 16)
    }

    private var tabs: some View {
        HStack(spacing: 6) {
            ForEach(Habitat.allCases) { h in
                tab(.habitat(h), NatInk.symbol(h), h.title, "\(journal.recorded(in: h))/\(journal.creatures(in: h).count)", NatInk.habitatText(h))
            }
            tab(.research, "checklist", "Goals", "\(journal.goals.count)/\(ResearchGoal.allCases.count)", NatInk.red)
        }
        .padding(.horizontal, 12)
    }
    private func tab(_ p: Page, _ symbol: String, _ name: String, _ count: String, _ color: Color) -> some View {
        Button { page = p } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 17)).frame(height: 20)
                Text(name).font(NatFont.hand(16))
                Text(count).font(NatFont.hand(14)).opacity(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .foregroundStyle(page == p ? NatInk.paper : color)
            .background(page == p ? color : color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(count)")
        .accessibilityAddTraits(page == p ? .isSelected : [])
    }

    private func habitatPage(_ h: Habitat) -> some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
                ForEach(journal.creatures(in: h)) { cell($0) }
                if let l = journal.legendary(of: h) { cell(l) }
            }
            Text(journal.isPageFull(h) ? "This page is complete." : "Record all five and an expedition starts on the spot.")
                .font(NatFont.hand(17)).foregroundStyle(NatInk.soft)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }

    private func cell(_ c: Creature) -> some View {
        let known = journal.isCaught(c)
        return Button { detail = c } label: {
            VStack(spacing: 3) {
                NatPlate(creature: c, known: known).frame(height: 112)
                Text(known ? c.name : "?").font(NatFont.italic(19)).lineLimit(1).minimumScaleFactor(0.7)
                Text(known ? "Netted \(journal.caught[c.id] ?? 0)" : c.hint)
                    .font(NatFont.hand(15)).foregroundStyle(NatInk.soft)
                    .multilineTextAlignment(.center).lineLimit(2).frame(height: 42, alignment: .top)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background { RoundedRectangle(cornerRadius: 10).fill(.white.opacity(known ? 0.45 : 0.15)).strokeBorder(c.isLegendary ? NatInk.red.opacity(0.6) : NatInk.paperEdge, lineWidth: c.isLegendary ? 2 : 1) }
            .overlay(alignment: .topTrailing) {
                if journal.isCompanion(c) { Image(systemName: "pawprint.fill").font(.system(size: 15)).foregroundStyle(NatInk.red).padding(8) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(known ? c.name : "Not recorded yet. \(c.hint)")
    }

    private var researchPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ResearchGoal.allCases) { g in
                let done = journal.isDone(g)
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: done ? "checkmark.square.fill" : "square").font(.system(size: 22)).foregroundStyle(done ? NatInk.habitatText(.grove) : NatInk.soft)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(g.title).font(NatFont.hand(19))
                        Text(g.reward).font(NatFont.hand(16)).foregroundStyle(NatInk.soft)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(done ? "Done" : "Not done")
            }
            Text("Rewards last for every later game.").font(NatFont.hand(17)).foregroundStyle(NatInk.soft).padding(.top, 6)
        }
        .padding(16)
        .natPaper()
        .padding(16)
    }
}

/// A creature's drawing, or its shadow if it hasn't been recorded.
struct NatPlate: View {
    let creature: Creature
    let known: Bool
    var body: some View {
        Image("nat_b_\(creature.id)").resizable().renderingMode(known ? .original : .template).scaledToFit()
            .foregroundStyle(NatInk.brown).opacity(known ? 1 : 0.28).accessibilityHidden(true)
    }
}

/// One creature's page.
struct NatCreatureCard: View {
    let creature: Creature
    let journal: FieldJournal
    let canChoose: Bool
    let close: () -> Void

    var body: some View {
        let known = journal.isCaught(creature), h = creature.habitat
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            VStack(spacing: 10) {
                NatPlate(creature: creature, known: known).frame(maxHeight: 230)
                Text(known ? creature.name : "Not recorded yet").font(NatFont.italic(30)).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                Label("\(h.title) · \(creature.rarityName)", systemImage: NatInk.symbol(h)).font(NatFont.hand(18)).foregroundStyle(NatInk.habitatText(h))
                if known {
                    Text(creature.twist).font(NatFont.hand(20))
                    Text("“\(creature.note)”").font(NatFont.italic(18)).foregroundStyle(NatInk.soft)
                    if let d = journal.firstCaught[creature.id] {
                        Text("First netted \(d.formatted(date: .long, time: .omitted))").font(NatFont.hand(16)).foregroundStyle(NatInk.soft)
                    }
                    VStack(spacing: 2) {
                        Text("As a companion").font(NatFont.hand(16)).foregroundStyle(NatInk.soft)
                        Text(creature.abilityText).font(NatFont.hand(20))
                    }
                    .padding(10).frame(maxWidth: .infinity).background(NatInk.habitat(h).opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                    if canChoose {
                        NatButton(title: journal.isCompanion(creature) ? "Leave at the station" : "Bring it along", symbol: "pawprint.fill", prominent: !journal.isCompanion(creature)) { journal.toggleCompanion(creature) }
                    }
                } else {
                    Text(creature.hint).font(NatFont.hand(20))
                    if creature.when == "night" { Text("Out from 7 pm to 6 am.").font(NatFont.hand(18)).foregroundStyle(NatInk.soft) }
                    if creature.isLegendary {
                        Text(journal.isDone(.forHabitat(h)) ? "Hit three creatures in a \(h.title) Expedition and it comes out." : "Net 3 \(h.title.lowercased()) creatures first, in any number of games.")
                            .font(NatFont.hand(18)).foregroundStyle(NatInk.soft)
                    }
                }
                NatButton(title: "Close", action: close)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(NatInk.ink)
            .padding(20)
            .frame(maxWidth: 380)
            .natPaper(18)
            .padding(20)
        }
        .accessibilityAddTraits(.isModal)
    }
}
