import Foundation
import Observation
import HydraData
import HydraModel
import HydraUI

struct LibraryUiState {
    var isLoading = true
    var me: UserSummary?
    var query = ""
    var category = LibraryCategory.all
    var consoles: Set<String> = []
    var sources: Set<LibrarySource> = []
    /// Consoles the classics in the library run on, A–Z.
    var availableConsoles: [String] = []
    var sort = LibrarySort.titleAsc
    var favoritesFirst = true
    var collectionFilter = CollectionFilter.all
    var viewMode = LibraryViewMode.compact
    /// Filtered and sorted games shown in the grid.
    var games: [LibraryGame] = []
    /// Every library game, used by sheets and collection counts.
    var allGames: [LibraryGame] = []
    var collections: [GameCollection] = []
    var recentSearches: [String] = []
    var isSyncing = false
    var hiddenAdultGames = 0

    var hasActiveFilters: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || category != .all || !consoles.isEmpty
            || !sources.isEmpty || collectionFilter != .all
    }

    var showConsoles: Bool { !availableConsoles.isEmpty && category.showsConsoles }
    var showSources: Bool { category.showsSources }

    /// A collection or console narrows the grid; the Sort & filter button shows a dot.
    var sheetFiltersActive: Bool { collectionFilter != .all || !consoles.isEmpty || !sources.isEmpty }
}

/// A toast line the screen shows: Android's `LibraryMessage`, with the text already resolved.
struct LibraryMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var style: Toast.Style = .info

    static func == (lhs: LibraryMessage, rhs: LibraryMessage) -> Bool { lhs.id == rhs.id }
}

/// The filters Android keeps in the view model's `SavedStateHandle`, so they come back when the
/// system ends the app in the background (`LibraryViewModel.kt:100`). The screen keeps them in
/// `@SceneStorage`, which iOS restores in the same case and drops when the person closes the app
/// from the app switcher, as Android drops saved state when the task is swiped away. Raw values,
/// so a renamed case falls back to its default instead of failing the whole decode.
struct LibrarySavedFilters: Codable, Equatable, Sendable {
    var query = ""
    var category = LibraryCategory.all.rawValue
    var consoles: [String] = []
    var sources: [String] = []
    var sort: String?
    var collection = "all"
    var viewMode: String?

    /// What `@SceneStorage` holds: JSON, or empty before anything was saved.
    var encoded: Data { (try? JSONEncoder().encode(self)) ?? Data() }

    static func decoded(_ data: Data) -> LibrarySavedFilters? {
        data.isEmpty ? nil : try? JSONDecoder().decode(LibrarySavedFilters.self, from: data)
    }
}

enum LibraryCopy {
    static let offline = String(localized: "You're offline. Try again once you're connected.", bundle: #bundle)
    static let hideFailed = String(localized: "Couldn't change that. Try again.", bundle: #bundle)
}

@MainActor @Observable
final class LibraryViewModel {
    private enum Input: CaseIterable { case games, collections, me, recent, preferences, hiddenAdultGames }

    private(set) var uiState = LibraryUiState()
    /// Toasts waiting to be shown; the screen drains them with `takeMessages()`.
    private(set) var messages: [LibraryMessage] = []

    private let library: any LibraryRepository
    private let searchHistory: any LibrarySearchHistoryRepository
    private let profile: any ProfileRepository
    private let networkMonitor: any NetworkMonitor
    private let displayPreferences: any DisplayPreferencesRepository
    private let showsGrid: Bool

    // What the screen is built from. Android keeps the filters in a `SavedStateHandle`; here they
    // live as long as this view model does.
    private var received: Set<Input> = []
    private var games: [LibraryGame] = []
    private var collections: [GameCollection] = []
    private var hiddenAdultGames = 0
    private var me: UserSummary?
    private var recent: [String] = []
    private var favoritesFirst = true
    private var syncing = false

    private var query = ""
    private var category = LibraryCategory.all
    private var consoles: Set<String> = []
    private var sources: Set<LibrarySource> = []
    private var sort: LibrarySort
    private var collectionKey = collectionAll
    private var viewMode: LibraryViewMode
    private var sorting: Task<Void, Never>?

    private struct EditKey: Hashable {
        let gameId: String
        let action: String
    }

    private var runningEdits: Set<EditKey> = []
    private var gameTails: [String: Task<Void, Never>] = [:]

    private static let collectionAll = "all"
    private static let collectionFavorites = "favorites"
    private static let searchMaxLength = 255
    private static let chipAnimation: Duration = .milliseconds(250)
    /// How long Undo stays possible: the toast holds 4 s from when it shows, which is a moment after
    /// `requestRemove`, so the removal waits a little longer than the toast and never runs while
    /// Undo is still on screen.
    static let undoWindow: Duration = .milliseconds(4_500)

    init(
        library: any LibraryRepository,
        searchHistory: any LibrarySearchHistoryRepository,
        profile: any ProfileRepository,
        networkMonitor: any NetworkMonitor,
        displayPreferences: any DisplayPreferencesRepository,
        showsGrid: Bool = true
    ) {
        self.library = library
        self.searchHistory = searchHistory
        self.profile = profile
        self.networkMonitor = networkMonitor
        self.displayPreferences = displayPreferences
        self.showsGrid = showsGrid
        let preferences = displayPreferences.currentPreferences
        sort = preferences.librarySort.flatMap(LibrarySort.init(rawValue:)) ?? .titleAsc
        viewMode = preferences.libraryView.flatMap(LibraryViewMode.init(rawValue:)) ?? .compact
        favoritesFirst = preferences.libraryFavoritesFirst
    }

    convenience init(dependencies: HydraDependencies, library: (any LibraryRepository)? = nil, showsGrid: Bool = true) {
        self.init(
            library: library ?? dependencies.library,
            searchHistory: dependencies.librarySearchHistory,
            profile: dependencies.profile,
            networkMonitor: dependencies.networkMonitor,
            displayPreferences: dependencies.displayPreferences,
            showsGrid: showsGrid
        )
    }

    /// Observes the library, collections, profile, search history and preferences until cancelled.
    func start() async {
        let games = library.games()
        let collections = library.collections()
        let me = profile.me()
        let recent = searchHistory.recentSearches
        let preferences = displayPreferences.preferences
        let hiddenAdultGames = library.hiddenAdultGames()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.observeGames(games) }
            group.addTask { await self.observeCollections(collections) }
            group.addTask { await self.observeMe(me) }
            group.addTask { await self.observeRecent(recent) }
            group.addTask { await self.observePreferences(preferences) }
            group.addTask { await self.observeHiddenAdultGames(hiddenAdultGames) }
        }
    }

    private func observeGames(_ stream: AsyncStream<[LibraryGame]>) async {
        for await value in stream { games = value; got(.games) }
    }

    private func observeHiddenAdultGames(_ stream: AsyncStream<Int>) async {
        for await value in stream { hiddenAdultGames = value; got(.hiddenAdultGames) }
    }

    private func observeCollections(_ stream: AsyncStream<[GameCollection]>) async {
        for await value in stream { collections = value; got(.collections) }
    }

    private func observeMe(_ stream: AsyncStream<UserProfile>) async {
        for await value in stream { me = value.user; got(.me) }
    }

    private func observeRecent(_ stream: AsyncStream<[String]>) async {
        for await value in stream { recent = value; got(.recent) }
    }

    private func observePreferences(_ stream: AsyncStream<DisplayPreferences>) async {
        for await value in stream where value.libraryFavoritesFirst != favoritesFirst || !received.contains(.preferences) {
            favoritesFirst = value.libraryFavoritesFirst
            got(.preferences)
        }
    }

    func takeMessages() -> [LibraryMessage] {
        defer { messages = [] }
        return messages
    }

    // MARK: Saved filters

    private var restored = false

    /// The filters as they'd be saved now; the screen writes this to scene storage on every change.
    var savedFilters: LibrarySavedFilters {
        LibrarySavedFilters(
            query: query,
            category: category.rawValue,
            consoles: consoles.sorted(),
            sources: LibrarySource.allCases.filter(sources.contains).map(\.rawValue),
            sort: sort.rawValue,
            collection: collectionKey,
            viewMode: viewMode.rawValue
        )
    }

    /// Puts back what `savedFilters` held when iOS ended the app. Only the first call counts: it
    /// runs before `start`, and the tab coming back on screen must not undo later changes. An
    /// unknown value keeps its default (sort and view mode: the saved display preference).
    func restore(_ saved: LibrarySavedFilters?) {
        guard !restored else { return }
        restored = true
        guard let saved else { return }
        query = String(saved.query.prefix(Self.searchMaxLength))
        category = LibraryCategory(rawValue: saved.category) ?? .all
        consoles = category.showsConsoles ? Set(saved.consoles) : []
        sources = category.showsSources ? Set(saved.sources.compactMap(LibrarySource.init(rawValue:))) : []
        if let restoredSort = saved.sort.flatMap(LibrarySort.init(rawValue:)) { sort = restoredSort }
        collectionKey = saved.collection
        if let mode = saved.viewMode.flatMap(LibraryViewMode.init(rawValue:)) { viewMode = mode }
        recompute()
    }

    // MARK: Search and filters

    func onQueryChange(_ query: String) {
        self.query = String(query.prefix(Self.searchMaxLength))
        recompute()
    }

    /// Remembers a search once it's submitted or a suggestion is picked.
    func rememberSearch(_ query: String) async { await searchHistory.add(query) }
    func forgetSearch(_ query: String) async { await searchHistory.remove(query) }
    func clearSearchHistory() async { await searchHistory.clear() }

    func onCategorySelect(_ category: LibraryCategory) {
        self.category = category
        if !category.showsConsoles { consoles = [] }
        if !category.showsSources { sources = [] }
        recompute()
    }

    func onSourcesChange(_ sources: Set<LibrarySource>) {
        self.sources = sources
        recompute()
    }

    func onConsolesChange(_ consoles: Set<String>) {
        self.consoles = consoles
        recompute()
    }

    func onSortSelect(_ sort: LibrarySort) {
        self.sort = sort
        if sort != .custom { displayPreferences.setLibrarySort(sort.rawValue) }
        let filters = currentFilters()
        uiState.sort = filters.sort
        guard showsGrid else { return }
        sorting?.cancel()
        sorting = Task { [games] in
            async let sorted = Self.sorted(games, by: filters)
            try? await Task.sleep(for: Self.chipAnimation)
            let games = await sorted
            guard !Task.isCancelled else { return }
            uiState.games = games
        }
    }

    @concurrent
    private nonisolated static func sorted(_ games: [LibraryGame], by filters: LibraryFilters) async -> [LibraryGame] {
        games.filterAndSort(filters)
    }

    func onFavoritesFirstToggle() {
        displayPreferences.setLibraryFavoritesFirst(!displayPreferences.currentPreferences.libraryFavoritesFirst)
    }

    func onCollectionSelect(_ filter: CollectionFilter) {
        collectionKey = switch filter {
        case .all: Self.collectionAll
        case .favorites: Self.collectionFavorites
        case let .custom(id, _): id
        }
        recompute()
    }

    func onViewModeSelect(_ mode: LibraryViewMode) {
        viewMode = mode
        displayPreferences.setLibraryView(mode.rawValue)
        recompute()
    }

    /// The Sort & filter sheet's Reset. The view mode is a display preference, so it stays.
    func resetSortAndFilters() {
        sort = .titleAsc
        displayPreferences.setLibrarySort(LibrarySort.titleAsc.rawValue)
        displayPreferences.setLibraryFavoritesFirst(true)
        collectionKey = Self.collectionAll
        consoles = []
        sources = []
        recompute()
    }

    func clearFilters() {
        query = ""
        category = .all
        consoles = []
        sources = []
        collectionKey = Self.collectionAll
        recompute()
    }

    // MARK: Sync and edits

    /// Reloads from the API (pull to refresh). Runs on its own task so a cancelled refresh gesture
    /// doesn't abandon the request.
    func sync() async {
        if syncing { return }
        if isOffline {
            send(LibraryCopy.offline)
            return
        }
        syncing = true
        recompute()
        let task = Task { @MainActor in
            let synced: Bool?
            do {
                synced = try await library.sync()
            } catch is CancellationError {
                synced = nil
            } catch {
                synced = false
            }
            syncing = false
            recompute()
            if let synced {
                if synced { send(String(localized: "Library synced", bundle: #bundle), style: .success) } else { send(String(localized: "Failed to sync library", bundle: #bundle), style: .failure) }
            }
        }
        await task.value
    }

    @discardableResult
    func toggleFavorite(_ gameId: String) -> Task<Void, Never>? {
        guard let wasFavorite = gameFor(gameId)?.isFavorite else { return nil }
        return launchEdit(
            ok: wasFavorite ? String(localized: "Game removed from favorites", bundle: #bundle) : String(localized: "Game added to favorites", bundle: #bundle),
            failed: String(localized: "Failed to update favorites", bundle: #bundle),
            edit: EditKey(gameId: gameId, action: "favorite")
        ) { [library] in try await library.toggleFavorite(gameId: gameId) }
    }

    @discardableResult
    func toggleCollection(gameId: String, collectionId: String) -> Task<Void, Never>? {
        guard gameFor(gameId) != nil else { return nil }
        return launchEdit(
            ok: String(localized: "Collection updated", bundle: #bundle),
            failed: String(localized: "Failed to update collection", bundle: #bundle),
            edit: EditKey(gameId: gameId, action: "collection:\(collectionId)")
        ) { [weak self, library] in
            guard let current = await self?.gameFor(gameId)?.collectionIds else { return false }
            var next = current
            if next.contains(collectionId) { next.remove(collectionId) } else { next.insert(collectionId) }
            return try await library.setCollections(gameId: gameId, collectionIds: next)
        }
    }

    @discardableResult
    func togglePin(_ gameId: String) -> Task<Void, Never>? {
        guard let pinned = gameFor(gameId)?.isPinned else { return nil }
        return launchEdit(
            ok: pinned ? String(localized: "Game removed from pinned", bundle: #bundle) : String(localized: "Game added to pinned", bundle: #bundle),
            failed: String(localized: "Failed to update pin", bundle: #bundle),
            edit: EditKey(gameId: gameId, action: "pin")
        ) { [library] in try await library.setPinned(gameId: gameId, pinned: !pinned) }
    }

    /// Creates a collection; `addGameId`, when set, goes straight into it. The result says whether
    /// to show "name in use" inline; the rest become toasts.
    func createCollection(name: String, addGameId: String?) async -> CollectionResult {
        if isOffline {
            send(LibraryCopy.offline)
            return .failed
        }
        let result = await collectionResult { try await self.library.createCollection(name: name) }
        switch result {
        case let .saved(collection):
            if let addGameId, let game = gameFor(addGameId) {
                var ids = game.collectionIds
                ids.insert(collection.id)
                _ = try? await library.setCollections(gameId: addGameId, collectionIds: ids)
            }
            send(String(localized: "Collection created", bundle: #bundle), style: .success)
        case .limitReached: send(String(localized: "Collection limit reached", bundle: #bundle), style: .failure)
        case .failed: send(String(localized: "Failed to create collection", bundle: #bundle), style: .failure)
        case .nameInUse: break
        }
        return result
    }

    func renameCollection(collectionId: String, name: String) async -> CollectionResult {
        if isOffline {
            send(LibraryCopy.offline)
            return .failed
        }
        let result = await collectionResult { try await self.library.renameCollection(collectionId: collectionId, name: name) }
        switch result {
        case .saved: send(String(localized: "Collection renamed", bundle: #bundle), style: .success)
        case .nameInUse: break
        case .limitReached, .failed: send(String(localized: "Failed to rename collection", bundle: #bundle), style: .failure)
        }
        return result
    }

    @discardableResult
    func deleteCollection(_ collectionId: String) -> Task<Void, Never> {
        launchEdit(ok: String(localized: "Collection deleted", bundle: #bundle), failed: String(localized: "Failed to delete collection", bundle: #bundle)) { [library] in
            try await library.deleteCollection(collectionId: collectionId)
        }
    }

    @discardableResult
    func saveCollectionOrder(collectionId: String, gameIds: [String]) -> Task<Void, Never> {
        if uiState.collectionFilter.customID == collectionId { onSortSelect(.custom) }
        return launchEdit(ok: String(localized: "Order saved", bundle: #bundle), failed: String(localized: "Couldn't save the new order", bundle: #bundle)) { [library] in
            try await library.setCollectionOrder(collectionId: collectionId, gameIds: gameIds)
        }
    }

    @discardableResult
    func resetCollectionOrder(_ collectionId: String) -> Task<Void, Never> {
        launchEdit(ok: String(localized: "Custom order reset", bundle: #bundle), failed: String(localized: "Couldn't save the new order", bundle: #bundle)) { [library] in
            try await library.setCollectionOrder(collectionId: collectionId, gameIds: [])
        }
    }

    @discardableResult
    func updatePlaytime(gameId: String, hydraMinutes: Int) -> Task<Void, Never> {
        launchEdit(ok: String(localized: "Playtime updated successfully", bundle: #bundle), failed: String(localized: "Failed to update playtime", bundle: #bundle)) { [library] in
            try await library.updatePlaytime(gameId: gameId, hydraMinutes: hydraMinutes)
        }
    }

    @discardableResult
    func resetPlaytime(_ gameId: String) -> Task<Void, Never> {
        launchEdit(ok: String(localized: "Playtime reset successfully", bundle: #bundle), failed: String(localized: "Failed to reset playtime", bundle: #bundle)) { [library] in
            try await library.resetPlaytime(gameId: gameId)
        }
    }

    @discardableResult
    func resetAchievements(_ gameId: String) -> Task<Void, Never> {
        launchEdit(ok: String(localized: "Achievements successfully reset", bundle: #bundle), failed: String(localized: "Failed to reset achievements", bundle: #bundle)) { [library] in
            try await library.resetAchievements(gameId: gameId)
        }
    }

    /// Hides the game at once and removes it for real once the Undo window passes, even if the
    /// screen has gone by then (Android commits in a `finally`).
    func requestRemove(_ gameId: String) -> (any PendingRemoval)? {
        guard let removal = library.beginRemove(gameId: gameId) else { return nil }
        Task { @MainActor in
            try? await Task.sleep(for: Self.undoWindow)
            await commitRemove(removal)
        }
        return removal
    }

    func commitRemove(_ removal: any PendingRemoval) async {
        if isOffline {
            if removal.undo() { send(LibraryCopy.offline, style: .failure) }
        } else if await !removal.commit() {
            send(String(localized: "Failed to remove from library", bundle: #bundle), style: .failure)
        }
    }

    @discardableResult
    func toggleHiddenFromOthers(_ gameId: String) -> Task<Void, Never>? {
        guard let hidden = gameFor(gameId)?.isHiddenFromOthers else { return nil }
        return launchEdit(
            ok: hidden ? String(localized: "Visible to other people again", bundle: #bundle) : String(localized: "Hidden from other people", bundle: #bundle),
            failed: LibraryCopy.hideFailed,
            edit: EditKey(gameId: gameId, action: "hide-from-others")
        ) { [library] in try await library.setHiddenFromOthers(gameId: gameId, hidden: !hidden) }
    }

    @discardableResult
    func moveToHiddenGames(_ gameId: String) -> Task<Void, Never> {
        launchEdit(
            ok: String(localized: "Moved to Hidden games", bundle: #bundle),
            failed: LibraryCopy.hideFailed,
            edit: EditKey(gameId: gameId, action: "move-to-hidden")
        ) { [library] in try await library.moveToHiddenGames(gameId: gameId) }
    }

    // MARK: Internals

    private var isOffline: Bool { !networkMonitor.currentIsOnline }

    func gameFor(_ gameId: String) -> LibraryGame? {
        uiState.allGames.first { $0.includes(gameId: gameId) }
    }

    private func send(_ text: String, style: Toast.Style = .info) {
        messages.append(LibraryMessage(text: text, style: style))
    }

    private func collectionResult(_ request: () async throws -> CollectionResult) async -> CollectionResult {
        (try? await request()) ?? .failed
    }

    /// Offline, edits aren't tried: they'd only show and then roll back. Edits to one game run one
    /// after another so a quick second tap can't overwrite the first with stale data.
    private func launchEdit(
        ok: String,
        failed: String,
        edit: EditKey? = nil,
        change: @escaping @Sendable () async throws -> Bool
    ) -> Task<Void, Never> {
        if let edit, !runningEdits.insert(edit).inserted { return Task {} }
        let previous = edit.flatMap { gameTails[$0.gameId] }
        let task = Task { @MainActor in
            defer { if let edit { runningEdits.remove(edit) } }
            await previous?.value
            let result: Bool?
            if isOffline {
                result = nil
            } else {
                do { result = try await change() } catch is CancellationError { return } catch { result = false }
            }
            switch result {
            case nil: send(LibraryCopy.offline, style: .failure)
            case true?: send(ok, style: .success)
            case false?: send(failed, style: .failure)
            }
        }
        if let edit { gameTails[edit.gameId] = task }
        return task
    }

    private func got(_ input: Input) {
        received.insert(input)
        recompute()
    }

    /// A collection that no longer exists (deleted elsewhere) falls back to all games.
    private func resolveCollection(_ key: String, _ collections: [GameCollection]) -> CollectionFilter {
        switch key {
        case Self.collectionAll: .all
        case Self.collectionFavorites: .favorites
        default: collections.first { $0.id == key }.map { .custom(id: $0.id, name: $0.name) } ?? .all
        }
    }

    private func currentFilters() -> LibraryFilters {
        let collection = resolveCollection(collectionKey, collections)
        let shownSort = sort == .custom && collection.customID == nil ? LibrarySort.titleAsc : sort
        return LibraryFilters(
            query: query,
            category: category,
            consoles: consoles.intersection(games.consoles()),
            sources: sources,
            collection: collection,
            sort: shownSort,
            favoritesFirst: favoritesFirst && shownSort != .custom
        )
    }

    private func recompute() {
        sorting?.cancel()
        let filters = currentFilters()
        uiState = LibraryUiState(
            isLoading: received.count < Input.allCases.count,
            me: me,
            query: query,
            category: category,
            consoles: filters.consoles,
            sources: sources,
            availableConsoles: games.consoles(),
            sort: filters.sort,
            favoritesFirst: favoritesFirst,
            collectionFilter: filters.collection,
            viewMode: viewMode,
            games: showsGrid ? games.filterAndSort(filters) : [],
            allGames: games,
            collections: collections,
            recentSearches: recent,
            isSyncing: syncing,
            hiddenAdultGames: hiddenAdultGames
        )
    }
}
