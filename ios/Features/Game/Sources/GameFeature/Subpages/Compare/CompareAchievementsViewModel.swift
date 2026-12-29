import Foundation
import Observation
import HydraData
import HydraModel

// Android's CompareAchievementsViewModel.kt.

enum CompareFilter: String, CaseIterable, Sendable, Hashable {
    case all, both, neither, mine, theirs
}

enum CompareSort: String, CaseIterable, Sendable, Hashable {
    case mostCommon, mostRare, recent
}

/// What Android keeps in the screen's `SavedStateHandle` under `filter`, `sort`,
/// `query` and `revealed` (`CompareAchievementsViewModel.kt:103-121`), so it comes back with the
/// screen when iOS ends the app in the background (`@RouteSaved`). Raw values, so a renamed case
/// keeps its default.
struct CompareSavedState: Codable, Equatable, Sendable {
    var filter = CompareFilter.all.rawValue
    var sort = CompareSort.mostCommon.rawValue
    var query = ""
    var revealed: [String] = []
}

enum CompareEntry: Sendable, Hashable, Identifiable {
    /// `mine` is your own count, only while comparing.
    case setHeader(set: AchievementSet?, unlocked: Int, total: Int, mine: Int?)
    case row(ComparedAchievement, concealed: Bool)

    var id: String {
        switch self {
        case let .setHeader(set, _, _, _): "set-\(set.map { String($0.id) } ?? "nil")"
        case let .row(achievement, _): achievement.key
        }
    }
}

struct CompareFilterCount: Sendable, Hashable {
    var filter: CompareFilter
    var count: Int
}

struct CompareReady: Sendable, Hashable {
    var game: Game?
    var comparison: AchievementComparison
    var filter: CompareFilter
    var sort: CompareSort
    var query: String
    var filters: [CompareFilterCount]
    var entries: [CompareEntry]

    /// You have a Hydra Cloud of your own to compare with.
    var comparing: Bool { comparison.owner != nil }
}

enum CompareUiState: Sendable, Hashable {
    case loading
    case error
    case needsCloud
    case profileHidden
    case gameHidden
    case adultContentHidden
    case ready(CompareReady)
}

private enum CompareLoad {
    case loading
    case failed
    case adultContentHidden
    case done(HydraModel.ComparisonResult)
}

@MainActor @Observable
final class CompareAchievementsViewModel {
    let gameId: String
    let userId: String
    /// Bumped by `retry()`; the screen reloads on change.
    private(set) var attempt = 0

    private var load = CompareLoad.loading
    private var game: Game?
    private var filter = CompareFilter.all
    private var sort = CompareSort.mostCommon
    private(set) var query = ""
    private var revealed: [String] = []
    private var showHidden = false

    @ObservationIgnored private let catalogue: any CatalogueRepository
    @ObservationIgnored private let displayPreferences: any DisplayPreferencesRepository
    /// The attempt whose comparison is in, so coming back to the screen doesn't ask again.
    @ObservationIgnored private var resolvedAttempt: Int?
    @ObservationIgnored private var restored = false

    init(gameId: String, userId: String, catalogue: any CatalogueRepository, displayPreferences: any DisplayPreferencesRepository) {
        self.gameId = gameId
        self.userId = userId
        self.catalogue = catalogue
        self.displayPreferences = displayPreferences
    }

    var uiState: CompareUiState {
        switch load {
        case .loading: .loading
        case .failed: .error
        case .adultContentHidden: .adultContentHidden
        case let .done(result):
            switch result {
            case .gameHidden: .gameHidden
            case .needsCloud: .needsCloud
            case .profileHidden: .profileHidden
            case let .ready(comparison): .ready(readyState(comparison))
            }
        }
    }

    /// The comparison, once per `retry()` like Android's view model. SwiftUI runs this again when
    /// the screen comes back from one it pushed (the game page); that keeps what's shown.
    func loadComparison() async {
        let attempt = attempt
        guard resolvedAttempt != attempt else { return }
        load = .loading
        do {
            let result = try await catalogue.compareAchievements(gameId: gameId, userId: userId)
            load = .done(result)
            resolvedAttempt = attempt
        } catch {
            guard !Task.isCancelled else { return }
            load = error.isAdultContentHidden ? .adultContentHidden : .failed
            resolvedAttempt = attempt
        }
    }

    /// The game's artwork for the hero; the list works without it.
    func loadGame() async {
        do {
            for try await details in catalogue.gameDetails(gameId: gameId) {
                game = details.game
            }
        } catch {
            // The hero falls back to the overline alone.
        }
    }

    func observePreferences() async {
        for await preferences in displayPreferences.preferences {
            showHidden = preferences.showHiddenAchievementDescriptions
        }
    }

    func retry() {
        attempt += 1
    }

    /// What the screen saves on every change.
    var savedState: CompareSavedState {
        CompareSavedState(filter: filter.rawValue, sort: sort.rawValue, query: query, revealed: revealed)
    }

    /// Puts back what `savedState` held when iOS ended the app. Only the first call counts, so
    /// coming back to the screen doesn't undo later changes. A filter that needs your own progress
    /// shows as All when there is none to compare with.
    func restore(_ saved: CompareSavedState?) {
        guard !restored else { return }
        restored = true
        guard let saved else { return }
        filter = CompareFilter(rawValue: saved.filter) ?? .all
        sort = CompareSort(rawValue: saved.sort) ?? .mostCommon
        query = saved.query
        revealed = saved.revealed
    }

    func setFilter(_ value: CompareFilter) {
        filter = value
    }

    func setSort(_ value: CompareSort) {
        sort = value
    }

    func setQuery(_ value: String) {
        query = value
    }

    func reveal(_ key: String) {
        if !revealed.contains(key) { revealed.append(key) }
    }

    private func readyState(_ comparison: AchievementComparison) -> CompareReady {
        let comparing = comparison.owner != nil
        let available: [CompareFilter] = comparing ? CompareFilter.allCases : [.all, .theirs, .neither]
        let filter = available.contains(filter) ? filter : .all
        let revealed = Set(revealed)
        let showHidden = showHidden
        let concealed: (ComparedAchievement) -> Bool = { item in
            item.hidden && item.mine?.unlocked != true && !showHidden && !revealed.contains(item.key)
        }
        let all = comparison.achievements
        let shown = sortedComparison(
            all.filter { $0.passes(filter, comparing: comparing) && $0.matches(query, concealed: concealed($0)) },
            by: sort,
            comparing: comparing
        )
        return CompareReady(
            game: game,
            comparison: comparison,
            filter: filter,
            sort: sort,
            query: query,
            filters: available.map { option in CompareFilterCount(filter: option, count: all.count { $0.passes(option, comparing: comparing) }) },
            entries: entriesOf(all, shown: shown, comparing: comparing, concealed: concealed)
        )
    }
}

extension ComparedAchievement {
    func passes(_ filter: CompareFilter, comparing: Bool) -> Bool {
        let mineUnlocked = comparing && mine?.unlocked == true
        switch filter {
        case .all: return true
        case .both: return mineUnlocked && theirs.unlocked
        case .neither: return !mineUnlocked && !theirs.unlocked
        case .mine: return mineUnlocked
        case .theirs: return theirs.unlocked
        }
    }

    func matches(_ query: String, concealed: Bool) -> Bool {
        matchesSearch(query, name: name, description: description, concealed: concealed)
    }
}

/// Kotlin's `CompareSort.comparator`, kept stable: ties stay in the comparison's order.
func sortedComparison(_ items: [ComparedAchievement], by sort: CompareSort, comparing: Bool) -> [ComparedAchievement] {
    func latest(_ item: ComparedAchievement) -> Int64? {
        [item.theirs.at, comparing ? item.mine?.at : nil].compactMap { $0 }.max()
    }
    func compare(_ a: ComparedAchievement, _ b: ComparedAchievement) -> Int {
        switch sort {
        case .mostCommon:
            let missing = compareOptional(a.rarityPercent == nil ? 1 : 0, b.rarityPercent == nil ? 1 : 0)
            if missing != 0 { return missing }
            let rarity = compareOptional(b.rarityPercent, a.rarityPercent)
            if rarity != 0 { return rarity }
            return compareOptional(a.points ?? Int.max, b.points ?? Int.max)
        case .mostRare:
            let missing = compareOptional(a.rarityPercent == nil ? 1 : 0, b.rarityPercent == nil ? 1 : 0)
            if missing != 0 { return missing }
            let rarity = compareOptional(a.rarityPercent, b.rarityPercent)
            if rarity != 0 { return rarity }
            return compareOptional(b.points ?? Int.min, a.points ?? Int.min)
        case .recent:
            let missing = compareOptional(latest(a) == nil ? 1 : 0, latest(b) == nil ? 1 : 0)
            if missing != 0 { return missing }
            return compareOptional(latest(b), latest(a))
        }
    }
    return items.enumerated()
        .sorted { lhs, rhs in
            let order = compare(lhs.element, rhs.element)
            return order != 0 ? order < 0 : lhs.offset < rhs.offset
        }
        .map(\.element)
}

/// The shown rows, under set headers when the game has two sets or more. A header counts the whole
/// set, not only the rows the filter or search left.
func entriesOf(
    _ all: [ComparedAchievement],
    shown: [ComparedAchievement],
    comparing: Bool,
    concealed: (ComparedAchievement) -> Bool
) -> [CompareEntry] {
    var keys: [Int64?] = []
    var groups: [Int64?: [ComparedAchievement]] = [:]
    for item in all {
        let id = item.set?.id
        if groups[id] == nil { keys.append(id) }
        groups[id, default: []].append(item)
    }
    let grouped = keys.count { $0 != nil } >= 2
    guard grouped else { return shown.map { .row($0, concealed: concealed($0)) } }
    let sets = keys.map { groups[$0]?.first?.set }.enumerated().sorted { lhs, rhs in
        let a = lhs.element, b = rhs.element
        if (a == nil) != (b == nil) { return a != nil }
        if (a?.order ?? 0) != (b?.order ?? 0) { return (a?.order ?? 0) < (b?.order ?? 0) }
        if (a?.id ?? 0) != (b?.id ?? 0) { return (a?.id ?? 0) < (b?.id ?? 0) }
        return lhs.offset < rhs.offset
    }
    .map(\.element)
    return sets.flatMap { set -> [CompareEntry] in
        let rows = shown.filter { $0.set?.id == set?.id }
        guard !rows.isEmpty else { return [] }
        let members = groups[set?.id] ?? []
        let header = CompareEntry.setHeader(
            set: set,
            unlocked: members.count { $0.theirs.unlocked },
            total: members.count,
            mine: comparing ? members.count { $0.mine?.unlocked == true } : nil
        )
        return [header] + rows.map { .row($0, concealed: concealed($0)) }
    }
}
