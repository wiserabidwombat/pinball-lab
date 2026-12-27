import SwiftUI
import UIKit
import Foundation
import Observation

// The home screen's data (Dec 2026): what each table is about in one line, the group it's filed under, the player's
// favorites and the last table played.

/// The groups the "All tables" wall can be filtered by.
enum LabGroup: String, CaseIterable, Identifiable {
    case space = "Space", monsters = "Monsters", cozy = "Cozy", mystery = "Mystery"
    var id: String { rawValue }
}

extension LabTable {
    /// Tables 14 and 15 keep their secret until they've been played once.
    var isSecret: Bool {
        switch self {
        case .tableX: return !TxCard.opened
        case .tableY: return !TyCard.opened
        default: return false
        }
    }

    var group: LabGroup? {
        if isSecret { return nil }
        switch self {
        case .orbit, .greyInvasion, .grandTour: return .space
        case .cthulhu, .chomp, .quest, .alive, .kaiju, .kaijuCut: return .monsters
        case .monsoon, .lamplight, .naturalist, .tableX: return .cozy
        case .neon, .tableY, .windowSeat: return .mystery
        }
    }

    /// One short line, for the arcade room and for search.
    var hook: String {
        if isSecret { return "No description, on purpose" }
        switch self {
        case .orbit: return "The first table: bumpers and a wormhole"
        case .greyInvasion: return "Defend a farm town from grey aliens"
        case .cthulhu: return "Read the tomes, then banish Cthulhu"
        case .monsoon: return "Rain paints a pencil-sketch desert"
        case .lamplight: return "Fill a bookshop café on a rainy night"
        case .grandTour: return "Fly a rocket tour of the planets"
        case .chomp: return "A shark with an ego and a stubborn mayor"
        case .neon: return "Break through a maze of small tables"
        case .quest: return "Fell the Treant and duel the Witch"
        case .alive: return "Climb the tower ahead of office zombies"
        case .naturalist: return "Net strange creatures for your journal"
        case .kaiju: return "Defend the harbor with a Railgun"
        case .kaijuCut: return "Smash a tower to reach the monster"
        case .tableX: return "Wake the neighbours and write a song"
        case .tableY: return "Rob a clock museum with your past balls"
        case .windowSeat: return "Six windows, and somebody did it"
        }
    }

    /// The table's picture, whichever way it's made.
    var picture: UIImage? {
        if self == .kaiju { return KaijuArtwork.labThumbnail }
        return thumbnail.flatMap { UIImage(named: $0) }
    }

    /// Orbit and CHOMP! have no How to Play yet, and a secret table doesn't give itself away.
    var hasGuide: Bool { self != .orbit && self != .chomp && !isSecret }

    func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = ([title, hook, blurb, group?.rawValue ?? "", "table \(number)"] + firsts).joined(separator: " ")
        return words.allSatisfy { text.localizedStandardContains(String($0)) }
    }
}

/// Favorites (in the order they were added) and the last table played, saved in UserDefaults.
@MainActor
@Observable
final class LabLibrary {
    static let shared = LabLibrary()

    private static let favoritesKey = "labFavorites"
    private static let lastPlayedKey = "labLastPlayed"

    private(set) var favorites: [LabTable]
    private(set) var lastPlayed: LabTable?

    private init() {
        let d = UserDefaults.standard
        favorites = (d.string(forKey: Self.favoritesKey) ?? "").split(separator: ",")
            .compactMap { LabTable(rawValue: String($0)) }
        lastPlayed = d.string(forKey: Self.lastPlayedKey).flatMap(LabTable.init(rawValue:))
    }

    func isFavorite(_ table: LabTable) -> Bool { favorites.contains(table) }

    func toggleFavorite(_ table: LabTable) {
        if let i = favorites.firstIndex(of: table) { favorites.remove(at: i) } else { favorites.append(table) }
        UserDefaults.standard.set(favorites.map(\.rawValue).joined(separator: ","), forKey: Self.favoritesKey)
    }

    func played(_ table: LabTable) {
        lastPlayed = table
        UserDefaults.standard.set(table.rawValue, forKey: Self.lastPlayedKey)
    }
}

/// The heart that adds a table to the favorites.
struct LabHeart: View {
    let table: LabTable
    private var library: LabLibrary { .shared }

    init(table: LabTable) { self.table = table }

    var body: some View {
        let on = library.isFavorite(table)
        Button { library.toggleFavorite(table) } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(on ? Color(red: 1.0, green: 0.42, blue: 0.55) : .white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Remove \(table.title) from favorites" : "Add \(table.title) to favorites")
    }
}

/// The big colored PLAY button.
struct LabPlayButton: View {
    let table: LabTable
    var wide = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("PLAY")
                .font(.orbitron(wide ? 18 : 15, .black))
                .foregroundStyle(.black)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(minHeight: wide ? 52 : 44)
                .padding(.horizontal, 20)
                .background(table.accent, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(table.title)")
    }
}

/// An outlined button beside PLAY.
struct LabOutlineButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(.callout, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 46)
                .padding(.horizontal, 8)
                .overlay(Capsule().stroke(.white.opacity(0.45), lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A table's own How to Play, opened from the home screen.
struct LabGuideView: View {
    let table: LabTable
    let onClose: () -> Void

    var body: some View {
        switch table {
        case .orbit, .chomp: EmptyView()
        case .greyInvasion: HowToPlayView(onClose: onClose)
        case .cthulhu: CthHowToPlayView(onClose: onClose)
        case .monsoon: MonHowToPlayView(onClose: onClose)
        case .lamplight: LmpHowToPlayView(onClose: onClose)
        case .grandTour: TourHowToPlayView(onClose: onClose)
        case .neon: NlHowToPlayView(onClose: onClose)
        case .quest: QfHowToPlayView(onClose: onClose)
        case .alive: NtaHowToPlayView(onClose: onClose)
        case .naturalist: NatGuideView(onDone: onClose)
        case .kaiju: KaijuHowToPlayView(onClose: onClose)
        case .kaijuCut: KcHowToPlayView(onClose: onClose)
        case .tableX: TxGuideView()
        case .tableY: TyGuideView()
        case .windowSeat: WsGuideView()
        }
    }
}

/// "How to play" and "How it evolved", side by side, with the screens they open.
struct LabTableLinks: View {
    let table: LabTable
    let onPlay: () -> Void
    @State private var showGuide = false
    @State private var showStory = false

    var body: some View {
        HStack(spacing: 10) {
            if table.hasGuide { LabOutlineButton(title: "How to play") { showGuide = true } }
            LabOutlineButton(title: "How it evolved") { showStory = true }
        }
        .fullScreenCover(isPresented: $showGuide) {
            LabGuideView(table: table) { showGuide = false }
                .foregroundStyle(.white)
                .presentationBackground(.black)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showStory) { LabTableStoryView(table: table, onPlay: onPlay) }
    }
}
