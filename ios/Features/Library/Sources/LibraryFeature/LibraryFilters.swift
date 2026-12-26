import CoreGraphics
import Foundation
import HydraModel

// The desktop library's filters and sorts (pages/library), kept free of SwiftUI:
// category, collection, consoles and search all narrow the list together.

enum LibraryCategory: String, CaseIterable, Sendable {
    case all, pc, classics

    var showsSources: Bool { self != .classics }
    var showsConsoles: Bool { self != .pc }

    var label: String {
        switch self {
        case .all: String(localized: "All", bundle: #bundle)
        case .pc: String(localized: "PC", bundle: #bundle)
        case .classics: String(localized: "Classics", bundle: #bundle)
        }
    }

    func includes(_ game: LibraryGame) -> Bool {
        switch self {
        case .all: true
        case .pc: !game.isClassic
        case .classics: game.isClassic
        }
    }
}

enum LibrarySource: String, CaseIterable, Sendable {
    case steam, epic

    var label: String {
        switch self {
        case .steam: String(localized: "Steam", bundle: #bundle)
        case .epic: String(localized: "Epic", bundle: #bundle)
        }
    }
}

/// Compact is the desktop's default; compact and grid share a card and differ in columns.
enum LibraryViewMode: String, CaseIterable, Sendable {
    case compact, grid, large

    var label: String {
        switch self {
        case .compact: String(localized: "Compact", bundle: #bundle)
        case .grid: String(localized: "Grid", bundle: #bundle)
        case .large: String(localized: "Large", bundle: #bundle)
        }
    }
}

/// Which collection the grid shows; Favorites is a built-in one that can't be renamed.
enum CollectionFilter: Hashable, Sendable {
    case all
    case favorites
    case custom(id: String, name: String)

    var customID: String? {
        if case let .custom(id, _) = self { id } else { nil }
    }
}

struct LibraryFilters: Sendable {
    var query = ""
    var category = LibraryCategory.all
    var consoles: Set<String> = []
    var sources: Set<LibrarySource> = []
    var collection = CollectionFilter.all
    var sort = LibrarySort.titleAsc
    var favoritesFirst = false
}

extension LibrarySort {
    var label: String {
        switch self {
        case .titleAsc: String(localized: "Title (A-Z)", bundle: #bundle)
        case .recentlyPlayed: String(localized: "Recently Played", bundle: #bundle)
        case .mostPlayed: String(localized: "Most played", bundle: #bundle)
        case .achievements: String(localized: "Achievements", bundle: #bundle)
        case .titleDesc: String(localized: "Title (Z-A)", bundle: #bundle)
        case .custom: String(localized: "Custom", bundle: #bundle)
        }
    }
}

extension [LibraryGame] {
    func filterAndSort(_ filters: LibraryFilters) -> [LibraryGame] {
        let query = filters.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : filters.query
        let sources = filters.category.showsSources ? filters.sources : []
        let sorted = self
            .filter { filters.category.includes($0) }
            .filter { inConsoles($0, filters.consoles) }
            .filter { inSources($0, sources) }
            .filter { inCollection($0, filters.collection) }
            .filter { query == nil || fuzzyMatches($0.game.title, query ?? "") }
            .sorted(by: areInOrder(filters.sort, collection: filters.collection))
        guard filters.favoritesFirst else { return sorted }
        return sorted.filter(\.isFavorite) + sorted.filter { !$0.isFavorite }
    }

    /// The classics' consoles, A–Z; the consoles filter offers these.
    func consoles() -> [String] {
        var seen = Set<String>()
        return compactMap { $0.isClassic ? $0.platform : nil }
            .filter { seen.insert($0).inserted }
            .sorted { compareTitles($0, $1) == .orderedAscending }
    }
}

private func inSources(_ game: LibraryGame, _ sources: Set<LibrarySource>) -> Bool {
    sources.isEmpty || game.isClassic
        || (sources.contains(.steam) && game.hasSteamImport)
        || (sources.contains(.epic) && game.hasEpicImport)
}

/// Only classics have a console, so in "All" the picked consoles narrow classics and PC games stay.
private func inConsoles(_ game: LibraryGame, _ consoles: Set<String>) -> Bool {
    consoles.isEmpty || !game.isClassic || game.platform.map(consoles.contains) == true
}

private func inCollection(_ game: LibraryGame, _ collection: CollectionFilter) -> Bool {
    switch collection {
    case .all: true
    case .favorites: game.isFavorite
    case let .custom(id, _): game.collectionIds.contains(id)
    }
}

/// The desktop's library search: accents and case don't matter, and the query's characters only
/// need to appear in the title in order ("hk" finds "Hollow Knight").
func fuzzyMatches(_ title: String, _ query: String) -> Bool {
    let t = fold(title)
    let q = Array(fold(query))
    var matched = 0
    for character in t {
        if matched == q.count { break }
        if character == q[matched] { matched += 1 }
    }
    return matched == q.count
}

private func fold(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
}

/// Locale order that ignores case, like the desktop's `localeCompare`.
private func compareTitles(_ a: String, _ b: String) -> Foundation.ComparisonResult {
    a.compare(b, options: [.caseInsensitive], range: nil, locale: .current)
}

/// The desktop's sorts; every one but the title sorts falls back to A–Z on ties.
func areInOrder(_ sort: LibrarySort, collection: CollectionFilter = .all) -> (LibraryGame, LibraryGame) -> Bool {
    func byTitle(_ a: LibraryGame, _ b: LibraryGame) -> Foundation.ComparisonResult { compareTitles(a.game.title, b.game.title) }
    /// Compares by `key` ascending, falling through to the title when equal.
    func ordered<Key: Comparable>(_ key: @escaping (LibraryGame) -> Key) -> (LibraryGame, LibraryGame) -> Bool {
        { a, b in
            let (ka, kb) = (key(a), key(b))
            if ka != kb { return ka < kb }
            return byTitle(a, b) == .orderedAscending
        }
    }
    switch sort {
    case .titleAsc:
        return { byTitle($0, $1) == .orderedAscending }
    case .titleDesc:
        return { byTitle($0, $1) == .orderedDescending }
    case .recentlyPlayed:
        // Latest first, never played last.
        return { a, b in
            switch (a.lastPlayedAt, b.lastPlayedAt) {
            case let (x?, y?) where x != y: return x > y
            case (nil, .some): return false
            case (.some, nil): return true
            default: return byTitle(a, b) == .orderedAscending
            }
        }
    case .mostPlayed:
        return ordered { -$0.playtimeMinutes }
    case .custom:
        guard let id = collection.customID else { return { byTitle($0, $1) == .orderedAscending } }
        return ordered { $0.collectionPositions[id] ?? Int.max }
    case .achievements:
        // Highest ratio first; games without achievements go last.
        return { a, b in
            let aNone = a.achievementsTotal == 0, bNone = b.achievementsTotal == 0
            if aNone != bNone { return !aNone }
            if a.achievementProgress != b.achievementProgress { return a.achievementProgress > b.achievementProgress }
            if a.achievementsUnlocked != b.achievementsUnlocked { return a.achievementsUnlocked > b.achievementsUnlocked }
            return byTitle(a, b) == .orderedAscending
        }
    }
}

/// The desktop's column counts by the list's width; phones get 3 compact, 2 grid or 1 large.
func libraryColumns(_ mode: LibraryViewMode, width: CGFloat) -> Int {
    let breakpoints: [CGFloat] = [3000, 2600, 2000, 1300, 900]
    let tier = breakpoints.firstIndex { width >= $0 } ?? breakpoints.count
    switch mode {
    case .grid: return [12, 8, 6, 5, 4, 2][tier]
    case .compact: return [14, 12, 9, 7, 5, 3][tier]
    case .large: return width >= 900 ? 2 : 1
    }
}

/// Collection names cap at the desktop's 60 characters.
let collectionNameMaxLength = 60
