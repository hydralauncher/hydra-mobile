import Foundation
import Observation
import HydraData
import HydraModel

// Android's AchievementsViewModel.kt: the game's achievements split into unlocked and locked
// sections (one list for games outside the library), each with its own sort, plus search,
// achievement sets and spoiler reveals.

enum AchievementFilter: String, Sendable, CaseIterable {
    case all, unlocked, locked
}

enum AchievementSort: String, Sendable, CaseIterable {
    case recent, gameOrder, mostPoints, fewestPoints, mostCommon, mostRare
}

enum AchievementSectionKind: String, Sendable, CaseIterable {
    case unlocked
    /// Easiest first: Hydra points grow with rarity.
    case locked
    /// The only section when the game isn't in the library, so there's no progress to split by.
    case all

    /// The sorts this section offers, its default first.
    var sorts: [AchievementSort] {
        switch self {
        case .unlocked: [.recent, .mostRare, .mostCommon, .mostPoints, .fewestPoints, .gameOrder]
        case .locked: [.fewestPoints, .mostCommon, .mostRare, .mostPoints, .gameOrder]
        case .all: [.gameOrder, .mostCommon, .mostRare, .mostPoints, .fewestPoints]
        }
    }
}

struct AchievementSetGroup: Sendable, Hashable {
    var set: AchievementSet?
    var unlocked: Int
    var total: Int
}

struct AchievementSection: Sendable, Hashable {
    var kind: AchievementSectionKind
    var sort: AchievementSort
    var achievements: [Achievement]
}

struct AchievementProgress: Sendable, Hashable {
    var total: Int
    var unlocked: Int
    var hidden: Int
    var points: Int
    var maxPoints: Int
    var latest: Achievement?

    var fraction: Double { total == 0 ? 0 : Double(unlocked) / Double(total) }
}

enum AchievementsUiState: Sendable, Hashable {
    case loading
    case notFound
    case adultContentHidden
    case error
    case success(AchievementsPage)
}

/// `AchievementsUiState.Success`.
struct AchievementsPage: Sendable, Hashable {
    var game: Game
    var inLibrary: Bool
    var progress: AchievementProgress
    /// Only offered for owned games; unowned ones show a single `AchievementSectionKind.all` list.
    var filter: AchievementFilter
    var sections: [AchievementSection]
    var revealed: Set<String>
    var query = ""
    var sets: [AchievementSetGroup] = []
    /// Display preference: spoiler achievements show their text without a tap.
    var showHidden = false
    var showCloudNote = false

    var grouped: Bool { sets.count { $0.set != nil } >= 2 }

    /// A spoiler still hidden behind its blurred icon.
    func covered(_ achievement: Achievement) -> Bool {
        achievement.hidden && !achievement.isUnlocked && !showHidden && !revealed.contains(achievement.id)
    }
}

/// What Android keeps in the screen's `SavedStateHandle` under `filter`, `sort_<Kind>`, `revealed`
/// and `query` (`AchievementsViewModel.kt:119-129`), so it comes back with the screen when iOS
/// ends the app in the background (`@RouteSaved`). Raw values, so a renamed case keeps its default.
struct AchievementsSavedState: Codable, Equatable, Sendable {
    var filter = AchievementFilter.all.rawValue
    /// Section kind → sort.
    var sorts: [String: String] = [:]
    var revealed: [String] = []
    var query = ""
}

@MainActor @Observable
final class AchievementsViewModel {
    let gameId: String
    /// Bumped by `retry()`; the screen reloads the details whenever it changes.
    private(set) var attempt = 0

    private var details: LoadState<GameDetails> = .loading
    private var filter = AchievementFilter.all
    private var sorts: [AchievementSectionKind: AchievementSort] = [:]
    private var revealed: [String] = []
    private(set) var query = ""
    private var showHidden = false
    private var cloudMember: Bool?

    @ObservationIgnored private let catalogue: any CatalogueRepository
    @ObservationIgnored private let library: any LibraryRepository
    @ObservationIgnored private let displayPreferences: any DisplayPreferencesRepository
    @ObservationIgnored private let cloud: any CloudRepository
    @ObservationIgnored private let tasks = ViewModelTasks()
    @ObservationIgnored private var followsMembership = false
    /// The attempt `loadDetails` last started, so coming back to the screen follows the details
    /// again without blanking the page.
    @ObservationIgnored private var collectedAttempt: Int?
    @ObservationIgnored private var restored = false

    init(
        gameId: String,
        catalogue: any CatalogueRepository,
        library: any LibraryRepository,
        displayPreferences: any DisplayPreferencesRepository,
        cloud: any CloudRepository
    ) {
        self.gameId = gameId
        self.catalogue = catalogue
        self.library = library
        self.displayPreferences = displayPreferences
        self.cloud = cloud
    }

    var uiState: AchievementsUiState {
        switch details {
        case .loading:
            return .loading
        case .failed:
            return details.isAdultContentHidden ? .adultContentHidden : details.isNotFound ? .notFound : .error
        case let .loaded(data):
            let activeFilter = data.inLibrary ? filter : .all
            let revealedSet = Set(revealed)
            let matching = data.achievements.filter { achievement in
                let concealed = achievement.hidden && !achievement.isUnlocked && !showHidden && !revealedSet.contains(achievement.id)
                return achievement.matches(query, concealed: concealed)
            }
            return .success(AchievementsPage(
                game: data.game,
                inLibrary: data.inLibrary,
                progress: progressOf(data.achievements),
                filter: activeFilter,
                sections: sectionsOf(matching, inLibrary: data.inLibrary, filter: activeFilter, sorts: sorts, gameOrder: data.achievements),
                revealed: revealedSet,
                query: query,
                sets: setsOf(data.achievements),
                showHidden: showHidden,
                showCloudNote: showsCloudNote(inLibrary: data.inLibrary, achievements: data.achievements.count, cloudMember: cloudMember)
            ))
        }
    }

    /// The game's details, until the screen goes away or `retry()` asks again. SwiftUI cancels this
    /// when another screen covers this one (Android's view model keeps collecting), so on the way
    /// back it picks the stream up again quietly: what's shown stays, with its scroll position.
    func loadDetails() async {
        let fresh = collectedAttempt != attempt
        collectedAttempt = attempt
        if fresh { details = .loading }
        do {
            for try await value in catalogue.gameDetails(gameId: gameId) {
                details = .loaded(value)
            }
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled, fresh || details.value == nil { details = .failed(error) }
        }
    }

    func observePreferences() async {
        for await preferences in displayPreferences.preferences {
            showHidden = preferences.showHiddenAchievementDescriptions
        }
    }

    func followMembership() {
        guard !followsMembership else { return }
        followsMembership = true
        let membership = cloud.confirmedMembership
        tasks.add(Task { [weak self] in
            for await member in membership {
                guard let self else { return }
                self.cloudMember = member
            }
        })
    }

    func retry() {
        attempt += 1
    }

    /// What the screen saves on every change.
    var savedState: AchievementsSavedState {
        AchievementsSavedState(
            filter: filter.rawValue,
            sorts: Dictionary(uniqueKeysWithValues: sorts.map { ($0.key.rawValue, $0.value.rawValue) }),
            revealed: revealed,
            query: query
        )
    }

    /// Puts back what `savedState` held when iOS ended the app. Only the first call counts, so
    /// coming back to the screen doesn't undo later changes. A sort a section no longer offers
    /// falls back to its default when the sections are built.
    func restore(_ saved: AchievementsSavedState?) {
        guard !restored else { return }
        restored = true
        guard let saved else { return }
        filter = AchievementFilter(rawValue: saved.filter) ?? .all
        sorts = [:]
        for (kind, sort) in saved.sorts {
            if let kind = AchievementSectionKind(rawValue: kind), let sort = AchievementSort(rawValue: sort) { sorts[kind] = sort }
        }
        revealed = saved.revealed
        query = saved.query
    }

    func setQuery(_ value: String) {
        query = value
    }

    func setFilter(_ value: AchievementFilter) {
        filter = value
    }

    func setSort(_ kind: AchievementSectionKind, _ sort: AchievementSort) {
        sorts[kind] = sort
    }

    func reveal(_ achievementId: String) {
        if !revealed.contains(achievementId) { revealed.append(achievementId) }
    }

    func addToLibrary() {
        guard case let .success(page) = uiState else { return }
        let game = page.game
        let library = library
        Task { _ = try? await library.addToLibrary(game: game) }
    }

    func removeFromLibrary() {
        let library = library
        let gameId = gameId
        Task { _ = try? await library.removeFromLibrary(gameId: gameId) }
    }
}

// MARK: - Sections

func showsCloudNote(inLibrary: Bool, achievements: Int, cloudMember: Bool?) -> Bool {
    inLibrary && achievements > 0 && cloudMember == false
}

func progressOf(_ achievements: [Achievement]) -> AchievementProgress {
    let unlocked = achievements.filter(\.isUnlocked)
    let dated = unlocked.filter { $0.unlockedAt != nil }
    // Kotlin's maxByOrNull keeps the first of equal maxima.
    let latest = dated.reduce(nil as Achievement?) { best, next in
        guard let best else { return next }
        return (next.unlockedAt ?? 0) > (best.unlockedAt ?? 0) ? next : best
    }
    return AchievementProgress(
        total: achievements.count,
        unlocked: unlocked.count,
        hidden: achievements.count { $0.hidden },
        points: unlocked.reduce(0) { $0 + ($1.points ?? 0) },
        maxPoints: achievements.reduce(0) { $0 + ($1.points ?? 0) },
        latest: latest
    )
}

/// Lowercased with the accents taken off, so "pokemon" finds "Pokémon".
private func fold(_ text: String) -> String {
    let scalars = text.decomposedStringWithCanonicalMapping.unicodeScalars.filter { $0.properties.generalCategory != .nonspacingMark }
    return String(String.UnicodeScalarView(scalars)).lowercased()
}

extension Achievement {
    func matches(_ query: String, concealed: Bool) -> Bool {
        matchesSearch(query, name: name, description: description, concealed: concealed)
    }
}

/// Whether `query` is in the name or the description. A concealed spoiler matches only the empty query.
func matchesSearch(_ query: String, name: String, description: String?, concealed: Bool) -> Bool {
    let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
    if needle.isEmpty { return true }
    if concealed { return false }
    return fold(name).contains(needle) || description.map { fold($0).contains(needle) } == true
}

func setsOf(_ achievements: [Achievement]) -> [AchievementSetGroup] {
    var order: [Int64?] = []
    var groups: [Int64?: [Achievement]] = [:]
    for achievement in achievements {
        let id = achievement.set?.id
        if groups[id] == nil { order.append(id) }
        groups[id, default: []].append(achievement)
    }
    let unsorted = order.map { id in
        let items = groups[id] ?? []
        return AchievementSetGroup(set: items.first?.set, unlocked: items.count { $0.isUnlocked }, total: items.count)
    }
    return unsorted.enumerated().sorted { lhs, rhs in
        let a = lhs.element, b = rhs.element
        if (a.set == nil) != (b.set == nil) { return a.set != nil }
        if (a.set?.order ?? 0) != (b.set?.order ?? 0) { return (a.set?.order ?? 0) < (b.set?.order ?? 0) }
        if (a.set?.id ?? 0) != (b.set?.id ?? 0) { return (a.set?.id ?? 0) < (b.set?.id ?? 0) }
        return lhs.offset < rhs.offset
    }
    .map(\.element)
}

func sectionsOf(
    _ achievements: [Achievement],
    inLibrary: Bool,
    filter: AchievementFilter,
    sorts: [AchievementSectionKind: AchievementSort],
    gameOrder: [Achievement]? = nil
) -> [AchievementSection] {
    let order = gameOrder ?? achievements
    func section(_ kind: AchievementSectionKind, _ items: [Achievement]) -> AchievementSection {
        let sort = sorts[kind].flatMap { kind.sorts.contains($0) ? $0 : nil } ?? kind.sorts[0]
        return AchievementSection(kind: kind, sort: sort, achievements: sorted(items, by: sort, gameOrder: order))
    }
    if !inLibrary { return [section(.all, achievements)] }
    let unlocked = achievements.filter(\.isUnlocked)
    let locked = achievements.filter { !$0.isUnlocked }
    var sections: [AchievementSection] = []
    if filter != .locked { sections.append(section(.unlocked, unlocked)) }
    if filter != .unlocked { sections.append(section(.locked, locked)) }
    return sections.filter { !$0.achievements.isEmpty || filter != .all }
}

/// Kotlin's `compareValues`: nil sorts first.
func compareOptional<T: Comparable>(_ a: T?, _ b: T?) -> Int {
    switch (a, b) {
    case (nil, nil): 0
    case (nil, _): -1
    case (_, nil): 1
    case let (a?, b?): a < b ? -1 : (a > b ? 1 : 0)
    }
}

/// Ties keep the game's own order.
private func sorted(_ items: [Achievement], by sort: AchievementSort, gameOrder: [Achievement]) -> [Achievement] {
    var position: [String: Int] = [:]
    for (index, achievement) in gameOrder.enumerated() { position[achievement.id] = index }
    func byGameOrder(_ a: Achievement, _ b: Achievement) -> Int {
        compareOptional(position[a.id] ?? Int.max, position[b.id] ?? Int.max)
    }
    let compare: (Achievement, Achievement) -> Int
    switch sort {
    case .gameOrder:
        compare = byGameOrder
    case .recent:
        compare = { a, b in
            let order = compareOptional(b.unlockedAt ?? Int64.min, a.unlockedAt ?? Int64.min)
            return order != 0 ? order : byGameOrder(a, b)
        }
    case .mostPoints:
        compare = { a, b in
            let order = compareOptional(b.points ?? Int.min, a.points ?? Int.min)
            return order != 0 ? order : byGameOrder(a, b)
        }
    case .fewestPoints:
        compare = { a, b in
            let order = compareOptional(a.points ?? Int.max, b.points ?? Int.max)
            return order != 0 ? order : byGameOrder(a, b)
        }
    case .mostCommon, .mostRare:
        let byRarity = gameOrder.contains { $0.rarityPercent != nil }
        let score: (Achievement) -> Double? = { achievement in
            byRarity ? achievement.rarityPercent.map { 100 - $0 } : achievement.points.map(Double.init)
        }
        let sign = sort == .mostRare ? -1 : 1
        compare = { a, b in
            let missing = compareOptional(score(a) == nil ? 1 : 0, score(b) == nil ? 1 : 0)
            if missing != 0 { return missing }
            let byScore = compareOptional(score(a), score(b)) * sign
            if byScore != 0 { return byScore }
            let byPoints = compareOptional(a.points, b.points) * sign
            return byPoints != 0 ? byPoints : byGameOrder(a, b)
        }
    }
    return items.sorted { compare($0, $1) < 0 }
}
