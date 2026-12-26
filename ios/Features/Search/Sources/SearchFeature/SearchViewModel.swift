import Foundation
import HydraData
import HydraModel
import Observation

/// What the results area shows for the current query and filters.
enum SearchResults: Equatable {
    /// No query and no filters: recent searches take the whole screen.
    case idle
    /// Fewer than `SearchViewModel.minQueryLength` characters; the API isn't queried yet.
    case tooShort
    case loading
    case error
    /// The pages loaded so far; `total` counts every match in the catalogue.
    case success(entries: [CatalogueEntry], total: Int, hasMore: Bool = false, loadMoreFailed: Bool = false)
}

/// The slice of `CatalogueRepository` that search uses.
protocol CatalogueSearching: Sendable {
    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int) async throws -> CatalogueSearchPage
    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption]
    func surpriseGameId() async throws -> String?
}

struct RepositoryCatalogueSearching: CatalogueSearching {
    let repository: any CatalogueRepository

    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int) async throws -> CatalogueSearchPage {
        try await repository.searchPage(query: query, mode: mode, filters: filters, skip: skip)
    }

    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        try await repository.filterOptions(mode: mode, filter: filter)
    }

    func surpriseGameId() async throws -> String? { try await repository.surpriseGameId() }
}

/// What one search covers.
struct SearchKey: Hashable {
    var query: String
    var mode: CatalogueMode
    var filters: CatalogueFilters
}

/// The games loaded for a search so far, before ownership is known.
private enum Pages {
    case loading
    case error
    case tooShort
    case loaded(games: [Game], total: Int, hasMore: Bool, loadMoreFailed: Bool)
}

private struct Answer {
    var key: SearchKey
    var pages: Pages
}

/// What Android keeps in the search's `SavedStateHandle` (`SearchViewModel.kt:105-107`), so it
/// comes back with the screen when iOS ends the app in the background (`@RouteSaved`): the query,
/// whether it was submitted, and the mode. Each mode's filters stay in memory, as on Android.
struct SearchSavedState: Codable, Equatable, Sendable {
    var query = ""
    var submitted = false
    /// `CatalogueMode`'s raw value, so an unknown one falls back to Modern.
    var mode = CatalogueMode.modern.rawValue
}

/// Android's `SearchViewModel` and `SearchUiState` in one: the same state, the same intents.
@MainActor @Observable
final class SearchViewModel {
    static let minQueryLength = 2
    private static let matchingRecents = 3

    // MARK: State

    private(set) var query = ""
    private(set) var submitted = false
    private(set) var mode: CatalogueMode = .modern
    /// Whole history when there's no query or filter; with a query, the few entries matching it.
    private var history: [String] = []
    private(set) var recompilationsEnabled = false
    private var filtersByMode: [CatalogueMode: CatalogueFilters] = [:]
    private var ownedIds: Set<String> = []
    private var answer: Answer?

    /// The filter whose picker is open; its choices load when it opens.
    private(set) var openFilter: CatalogueFilter?
    private(set) var filterOptions: LoadState<[CatalogueFilterOption]> = .loading

    // MARK: Plumbing

    @ObservationIgnored private let catalogue: any CatalogueSearching
    @ObservationIgnored private let searchHistory: any SearchHistoryRepository
    @ObservationIgnored private let library: any LibraryRepository
    @ObservationIgnored private let recompilations: any RecompilationsRepository
    @ObservationIgnored private let debounce: Duration

    /// The query the search runs for: `query` after a pause in typing, trimmed.
    @ObservationIgnored private var debouncedQuery = ""
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    /// Bumped by "Retry" so the same search runs again.
    @ObservationIgnored private var retryCount = 0
    @ObservationIgnored private var runningSearch: (key: SearchKey, retry: Int)?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var loadMoreTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var optionsTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var restored = false

    init(
        catalogue: any CatalogueSearching,
        searchHistory: any SearchHistoryRepository,
        library: any LibraryRepository,
        recompilations: any RecompilationsRepository,
        debounce: Duration = .milliseconds(300)
    ) {
        self.catalogue = catalogue
        self.searchHistory = searchHistory
        self.library = library
        self.recompilations = recompilations
        self.debounce = debounce
    }

    convenience init(dependencies: HydraDependencies) {
        self.init(
            catalogue: RepositoryCatalogueSearching(repository: dependencies.catalogue),
            searchHistory: dependencies.searchHistory,
            library: dependencies.library,
            recompilations: dependencies.recompilations
        )
    }

    #if DEBUG
    /// `SearchDebug` seeds history through this.
    var debugSearchHistory: any SearchHistoryRepository { searchHistory }
    #endif

    // MARK: Derived state (Android's SearchUiState)

    var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var suggesting: Bool { hasQuery && !submitted }
    var browsing: Bool { !hasQuery && filters.isEmpty }

    /// The current mode's filters; each mode keeps its own.
    var filters: CatalogueFilters {
        let picked = filtersByMode[mode] ?? CatalogueFilters()
        return recompilationsEnabled ? picked : picked.withOnlyRecompilations(only: false)
    }

    private var trimmedLowercased: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var recentSearches: [String] {
        let q = trimmedLowercased
        if !q.isEmpty { return Array(history.filter { $0.contains(q) && $0 != q }.prefix(Self.matchingRecents)) }
        // Filters alone show results, so the history steps aside.
        return filters.isEmpty ? history : []
    }

    var results: SearchResults {
        let q = trimmedLowercased
        if !q.isEmpty && q.count < Self.minQueryLength { return .tooShort }
        guard let answer else { return hasQuery || !filters.isEmpty ? .loading : .idle }
        // Debounce pending for a new query, mode or filter: show loading rather than stale results.
        if answer.key.query.lowercased() != q || answer.key.mode != mode || answer.key.filters != filters {
            return .loading
        }
        switch answer.pages {
        case .loading: return .loading
        case .error: return .error
        case .tooShort: return .tooShort
        case let .loaded(games, total, hasMore, failed):
            return .success(
                entries: games.map { CatalogueEntry(game: $0, inLibrary: ownedIds.contains($0.id)) },
                total: total, hasMore: hasMore, loadMoreFailed: failed
            )
        }
    }

    /// The query `results` belong to; used to highlight matches.
    var resultsQuery: String { answer?.key.query ?? "" }

    // MARK: Saved state

    /// What the screen saves on every change.
    var savedState: SearchSavedState {
        SearchSavedState(query: query, submitted: submitted, mode: mode.rawValue)
    }

    /// Puts back what `savedState` held when iOS ended the app, before `start` runs the first
    /// search, which then searches for the restored query at once. Only the first call counts.
    func restore(_ saved: SearchSavedState?) {
        guard !restored else { return }
        restored = true
        guard let saved, !started else { return }
        query = saved.query
        submitted = saved.submitted
        mode = CatalogueMode(rawValue: saved.mode) ?? .modern
        debouncedQuery = saved.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Observation

    /// Starts the search and keeps history, ownership and the recompilations switch up to date.
    /// Runs until the screen goes away.
    func start() async {
        if !started {
            started = true
            refreshSearch()
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [searchHistory, weak self] in
                for await value in searchHistory.recentSearches { await self?.setHistory(value) }
            }
            group.addTask { [library, weak self] in
                for await games in library.games() {
                    await self?.setOwned(Set(games.flatMap(\.memberIds)))
                }
            }
            group.addTask { [recompilations, weak self] in
                for await enabled in recompilations.enabled { await self?.setRecompilations(enabled) }
            }
        }
    }

    private func setHistory(_ value: [String]) { history = value }
    private func setOwned(_ value: Set<String>) { ownedIds = value }
    private func setRecompilations(_ value: Bool) {
        guard value != recompilationsEnabled else { return }
        recompilationsEnabled = value
        refreshSearch()
    }

    // MARK: Intents

    func onQueryChange(_ value: String) {
        query = value
        submitted = false
        debounceTask?.cancel()
        let pause = debounce
        debounceTask = Task { [weak self] in
            // Same rules as the desktop search box: wait for a pause in typing, need 2+ characters.
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.debounced(value)
        }
    }

    private func debounced(_ value: String) {
        debouncedQuery = value.trimmingCharacters(in: .whitespacesAndNewlines)
        refreshSearch()
    }

    func onModeChange(_ value: CatalogueMode) {
        guard value != mode else { return }
        mode = value
        refreshSearch()
    }

    /// Loads `filter`'s choices for its picker; nil when the picker closes.
    func openFilter(_ filter: CatalogueFilter?) {
        openFilter = filter
        loadFilterOptions()
    }

    func retryFilterOptions() { loadFilterOptions() }

    private func loadFilterOptions() {
        optionsTask?.cancel()
        filterOptions = .loading
        guard let filter = openFilter else { return }
        let mode = mode
        optionsTask = Task { [catalogue, weak self] in
            let result: LoadState<[CatalogueFilterOption]>
            do {
                result = .loaded(try await catalogue.filterOptions(mode: mode, filter: filter))
            } catch is CancellationError {
                return
            } catch {
                result = .failed(error)
            }
            guard !Task.isCancelled else { return }
            self?.filterOptions = result
        }
    }

    func toggleFilter(_ filter: CatalogueFilter, _ value: String) { updateFilters { $0.toggle(filter: filter, value: value) } }
    func clearFilter(_ filter: CatalogueFilter) { updateFilters { $0.with(filter: filter, values: []) } }
    func clearFilters() { updateFilters { _ in CatalogueFilters() } }
    func setSort(_ sort: CatalogueSort) { updateFilters { $0.withSort(sort: sort) } }
    func setReleaseYears(_ years: ClosedRange<Int>?) { updateFilters { $0.withReleaseYears(years: years) } }
    func toggleRecompilations() { updateFilters { $0.withOnlyRecompilations(only: !$0.onlyRecompilations) } }

    private func updateFilters(_ change: (CatalogueFilters) -> CatalogueFilters) {
        filtersByMode[mode] = change(filtersByMode[mode] ?? CatalogueFilters())
        refreshSearch()
    }

    func clearQuery() { onQueryChange("") }

    /// Picking a recent search fills the field and bumps it to the top of history.
    /// The search field's text binding. The field writes its text back when focus moves (picking
    /// a recent search drops the keyboard), and that echo must not undo the submit. Compose's
    /// `onValueChange` only fires on a real edit.
    func onSearchFieldChange(_ value: String) {
        guard value != query else { return }
        onQueryChange(value)
    }

    func onRecentSearchPick(_ value: String) {
        onQueryChange(value)
        onSubmit()
    }

    func onSubmit() {
        submitted = true
        rememberQuery(query)
    }

    func onResultOpened() { rememberQuery(query) }

    func retry() {
        retryCount += 1
        refreshSearch()
    }

    func forgetRecentSearch(_ value: String) {
        Task { [searchHistory] in await searchHistory.remove(value) }
    }

    func clearRecentSearches() {
        Task { [searchHistory] in await searchHistory.clear() }
    }

    func surpriseGameId() async -> String? {
        try? await catalogue.surpriseGameId()
    }

    func addToLibrary(_ game: Game) async -> Bool {
        rememberQuery(query)
        return (try? await library.addToLibrary(game: game)) ?? false
    }

    private func rememberQuery(_ value: String) {
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        Task { [searchHistory] in await searchHistory.add(value) }
    }

    // MARK: Searching

    /// Runs the search again when what it covers changed.
    private func refreshSearch() {
        guard started else { return }
        let key = SearchKey(query: debouncedQuery, mode: mode, filters: filters)
        if let runningSearch, runningSearch.key == key, runningSearch.retry == retryCount { return }
        runningSearch = (key, retryCount)
        searchTask?.cancel()
        loadMoreTask?.cancel()
        loadMoreTask = nil
        generation += 1
        if !key.query.isEmpty && key.query.count < Self.minQueryLength {
            answer = Answer(key: key, pages: .tooShort)
            return
        }
        let token = generation
        answer = Answer(key: key, pages: .loading)
        searchTask = Task { [catalogue, weak self] in
            let page: CatalogueSearchPage
            do {
                page = try await catalogue.searchPage(query: key.query, mode: key.mode, filters: key.filters, skip: 0)
            } catch is CancellationError {
                return
            } catch {
                self?.finish(token, key, .error)
                return
            }
            let games = page.games.uniqued()
            self?.finish(token, key, .loaded(
                games: games, total: page.total, hasMore: !page.games.isEmpty && games.count < page.total, loadMoreFailed: false
            ))
        }
    }

    private func finish(_ token: Int, _ key: SearchKey, _ pages: Pages) {
        guard token == generation else { return }
        answer = Answer(key: key, pages: pages)
    }

    /// Asks the current search for its next page; the list's footer sends it when it shows.
    func loadMore() {
        guard loadMoreTask == nil, let answer, case let .loaded(games, _, hasMore, _) = answer.pages, hasMore else { return }
        let key = answer.key
        let token = generation
        loadMoreTask = Task { [catalogue, weak self] in
            let next: CatalogueSearchPage
            do {
                next = try await catalogue.searchPage(query: key.query, mode: key.mode, filters: key.filters, skip: games.count)
            } catch is CancellationError {
                return
            } catch {
                self?.finishLoadMore(token) { pages in
                    guard case let .loaded(games, total, hasMore, _) = pages else { return pages }
                    return .loaded(games: games, total: total, hasMore: hasMore, loadMoreFailed: true)
                }
                return
            }
            self?.finishLoadMore(token) { pages in
                guard case let .loaded(games, _, _, _) = pages else { return pages }
                // Popularity can shift between pages; a game already listed isn't listed twice.
                let all = (games + next.games).uniqued()
                return .loaded(games: all, total: next.total, hasMore: !next.games.isEmpty && all.count < next.total, loadMoreFailed: false)
            }
        }
    }

    private func finishLoadMore(_ token: Int, _ change: (Pages) -> Pages) {
        guard token == generation, let current = answer else { return }
        loadMoreTask = nil
        answer = Answer(key: current.key, pages: change(current.pages))
    }
}

private extension Array where Element == Game {
    func uniqued() -> [Game] {
        var seen = Set<String>()
        return filter { seen.insert($0.id).inserted }
    }
}

/// Title suggestions drawn from the loaded results, as Android's `titleSuggestions`.
func titleSuggestions(_ entries: [CatalogueEntry], query: String, exclude: [String]) -> [String] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var seen = Set<String>()
    return entries.map { $0.game.title.lowercased() }.filter {
        $0.contains(q) && $0 != q && !exclude.contains($0) && seen.insert($0).inserted
    }
}
