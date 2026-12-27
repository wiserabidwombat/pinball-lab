import SwiftUI
import UIKit
import Foundation

// Pinball Lab's home (Dec 2026): the arcade room with your favorites (LabArcade.swift), and "All tables", a wall of
// posters with search and filters. It replaced the list of cards.

struct LabHomeView: View {
    let onPlay: (LabTable) -> Void
    /// "arcade" or "wall": the app opens where you left it.
    @AppStorage("labHomeMode") private var mode = "arcade"
    @State private var showCredits = false
    @State private var showSettings = false
    @State private var showImproveWelcome = ImproveWelcome.shouldShow   // once: the Improve mode welcome card

    static let ink = Color(red: 0.043, green: 0.039, blue: 0.094)
    /// Behind the story pages (LabStory.swift).
    static let background = LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.20), ink], startPoint: .top, endPoint: .bottom)
    static let panel = Color(red: 0.118, green: 0.106, blue: 0.212)

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 700
            ZStack {
                Self.ink.ignoresSafeArea()
                if mode == "wall" {
                    LabWallView(wide: wide, onPlay: onPlay, onCredits: { showCredits = true }) { header(wide: wide, wall: true) }
                } else {
                    LabArcadeView(wide: wide, onPlay: onPlay) { header(wide: wide, wall: false) }
                }
                if showImproveWelcome {
                    ImproveWelcomeView { showImproveWelcome = false }
                }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCredits) { LabCreditsView() }
        .sheet(isPresented: $showSettings) { LabSettingsView() }
    }

    @ViewBuilder private func header(wide: Bool, wall: Bool) -> some View {
        if wide {
            ZStack {
                modeSwitch
                HStack {
                    // In the arcade the neon sign on the wall says it.
                    if wall { title(24) }
                    Spacer()
                    gear
                }
            }
        } else {
            VStack(spacing: 10) {
                HStack { title(30); Spacer(minLength: 8); gear }
                modeSwitch
            }
        }
    }

    private func title(_ size: CGFloat) -> some View {
        Text("PINBALL LAB")
            .font(.orbitron(size, .black))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .shadow(color: Color(red: 0.55, green: 0.45, blue: 1.0).opacity(0.7), radius: 12)
            .accessibilityAddTraits(.isHeader)
    }

    private var gear: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }

    private var modeSwitch: some View {
        HStack(spacing: 0) {
            modeButton("Arcade", "arcade")
            modeButton("All tables", "wall")
        }
        .padding(4)
        .background(Self.ink.opacity(0.88), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
    }

    private func modeButton(_ name: String, _ value: String) -> some View {
        let on = (mode == "wall") == (value == "wall")
        return Button { mode = value } label: {
            Text(name)
                .font(.system(.callout, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(on ? Self.ink : .white)
                .padding(.horizontal, 12)
                .frame(minWidth: 124, minHeight: 44)
                .background(on ? Color.white : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - All tables

/// What the wall is showing.
private enum LabFilter: Hashable {
    case all, favorites, group(LabGroup)
    var name: String {
        switch self {
        case .all: return "All"
        case .favorites: return "Favorites"
        case .group(let g): return g.rawValue
        }
    }
    static let every: [LabFilter] = [.all, .favorites] + LabGroup.allCases.map { .group($0) }
}

struct LabWallView<Header: View>: View {
    let wide: Bool
    let onPlay: (LabTable) -> Void
    let onCredits: () -> Void
    @ViewBuilder let header: () -> Header

    @State private var query = LabWallView.launchQuery
    @State private var filter: LabFilter = .all
    @State private var open: LabTable? = LabWallView.launchPage
    @FocusState private var searching: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    private var library: LabLibrary { .shared }

    /// DEBUG: `-labSearch <words>` and `-labPage <table>` open the wall ready for a screenshot.
    private static var launchQuery: String {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "labSearch") ?? ""
        #else
        return ""
        #endif
    }
    private static var launchPage: LabTable? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "labPage").flatMap(LabTable.init(rawValue:))
        #else
        return nil
        #endif
    }

    private var tables: [LabTable] {
        LabTable.allCases.reversed().filter { table in
            let filed: Bool
            switch filter {
            case .all: filed = true
            case .favorites: filed = library.isFavorite(table)
            case .group(let g): filed = table.group == g
            }
            return filed && table.matches(query)
        }
    }

    private var isPlain: Bool { filter == .all && query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let shown = tables
        GeometryReader { geo in
            VStack(spacing: 14) {
                header().padding(.horizontal, margin)
                search.padding(.horizontal, margin)
                filters
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if isPlain, let last = library.lastPlayed { jumpBackIn(last) }
                        HStack(alignment: .firstTextBaseline) {
                            Text(isPlain ? "All tables, newest first" : filter == .all ? "Results" : filter.name)
                                .font(.system(.headline))
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Text(shown.count == 1 ? "1 table" : "\(shown.count) tables")
                                .font(.system(.subheadline))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        if shown.isEmpty { nothing } else {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns(geo.size.width)),
                                      spacing: 18) {
                                ForEach(shown) { poster($0) }
                            }
                        }
                        VStack(spacing: 4) {
                            Text("More tables to come.")
                                .font(.system(.footnote))
                                .foregroundStyle(.white.opacity(0.7))
                            Button("Credits", action: onCredits)
                                .font(.orbitron(14, .bold))
                                .foregroundStyle(Color(red: 0.72, green: 0.65, blue: 1.0))
                                .frame(minWidth: 88, minHeight: 44)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    }
                    .padding(.horizontal, margin)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(.top, 8)
        }
        .fullScreenCover(item: $open) { table in
            LabTablePage(table: table, wide: wide, onClose: { open = nil }) { play(table) }
        }
    }

    private var margin: CGFloat { wide ? 32 : 18 }

    private func columns(_ width: CGFloat) -> Int {
        if typeSize.isAccessibilitySize { return max(1, Int(width / 220)) }
        return width < 600 ? 3 : max(4, Int(width / 185))
    }

    private func play(_ table: LabTable) {
        open = nil
        onPlay(table)
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.75))
            TextField("", text: $query, prompt: Text("Search tables").foregroundStyle(.white.opacity(0.75)))
                .focused($searching)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityLabel("Search tables")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.75)).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(.system(.body))
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 2)
        .frame(minHeight: 46)
        .background(LabHomeView.panel, in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { searching = true }
        .frame(maxWidth: wide ? 520 : .infinity)
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(LabFilter.every, id: \.self) { f in
                    let on = f == filter
                    Button { filter = f; searching = false } label: {
                        Text(f.name)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(on ? LabHomeView.ink : .white)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(on ? Color.white : LabHomeView.panel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, margin)
            .frame(minWidth: wide ? nil : 0)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var nothing: some View {
        VStack(spacing: 14) {
            Text(filter == .favorites && query.isEmpty ? "No favorites yet. Tap the heart on a table to add it." : "No tables match.")
                .multilineTextAlignment(.center)
            Button {
                filter = .all
                query = ""
                searching = false
            } label: {
                Text("Show all tables")
                    .font(.system(.callout, weight: .bold))
                    .foregroundStyle(LabHomeView.ink)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func jumpBackIn(_ table: LabTable) -> some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: 148)
            .overlay {
                LabPicture(table: table)
            }
            .overlay(Color.black.opacity(0.5))
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Jump back in").font(.system(.subheadline, weight: .semibold))
                        Text(table.title).font(.orbitron(22, .black)).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                    LabPlayButton(table: table) { onPlay(table) }
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private func poster(_ table: LabTable) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Button { open = table } label: {
                VStack(alignment: .leading, spacing: 7) {
                    Color.clear
                        .aspectRatio(84.0 / 128.0, contentMode: .fit)
                        .overlay(alignment: .top) { LabPicture(table: table) }
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.12), lineWidth: 1))
                    Text(table.title)
                        .font(.system(.subheadline, weight: .bold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(table.title). \(table.hook)")
        }
        .overlay(alignment: .topTrailing) {
            LabHeart(table: table)
                .background(LabHomeView.ink.opacity(0.7), in: Circle())
                .padding(4)
        }
    }
}

/// A table's picture filling whatever it's put in, or its number if it has none.
struct LabPicture: View {
    let table: LabTable

    var body: some View {
        if let image = table.picture {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            LinearGradient(colors: [table.accent.opacity(0.5), .black], startPoint: .top, endPoint: .bottom)
                .overlay(Text("\(table.number)").font(.orbitron(40, .black)).foregroundStyle(.white.opacity(0.85)))
        }
    }
}

// MARK: - One table

struct LabTablePage: View {
    let table: LabTable
    let wide: Bool
    let onClose: () -> Void
    let onPlay: () -> Void

    var body: some View {
        Group {
            if wide {
                HStack(spacing: 44) {
                    Color.clear
                        .aspectRatio(84.0 / 150.0, contentMode: .fit)
                        .overlay { LabPicture(table: table) }
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                    details.frame(maxWidth: 400)
                }
                .padding(56)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let full = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
                    ScrollView {
                        VStack(spacing: -30) {
                            Color.clear
                                .frame(height: full * 0.62)
                                .overlay(alignment: .top) { LabPicture(table: table) }
                                .clipped()
                            details
                                .padding(.horizontal, 22)
                                .padding(.top, 24)
                                .padding(.bottom, 40)
                                .frame(maxWidth: .infinity, minHeight: full * 0.38 + 30, alignment: .top)
                                .background(LabHomeView.ink, in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .ignoresSafeArea()
                }
            }
        }
        .background(LabHomeView.ink.ignoresSafeArea())
        .overlay(alignment: .topLeading) { LabBackButton(label: "Back to all tables", action: onClose).padding(.leading, 16).padding(.top, 6) }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TABLE \(String(format: "%02d", table.number))" + (table.group.map { " · \($0.rawValue)" } ?? ""))
                        .font(.system(.footnote, weight: .bold))
                        .foregroundStyle(table.accent)
                    Text(table.title)
                        .font(.orbitron(27, .black))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                LabHeart(table: table)
            }
            Text(table.blurb)
                .font(.system(.body))
                .foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            LabPlayButton(table: table, wide: true, action: onPlay)
            LabTableLinks(table: table, onPlay: onPlay)
        }
    }
}

struct LabBackButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(LabHomeView.ink.opacity(0.88), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
