import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// Debug states (`-HydraOpen library.<state>`, see `LibraryDebug.swift`): `sortFilter`,
/// `sortFilterCustom` (a custom collection selected: Custom sort, Reorder),
/// `gameCollection`, `collectionOptions`, `reorder`, `createCollection`, `renameCollection`,
/// `deleteCollection`, `resetOrder`, `removeGame`, `removed` (the Undo toast), `properties`,
/// `properties.<cover|hero|logo|icon>`, `updatePlaytime`, `resetPlaytime`, `resetAchievements`,
/// `resetAchievementsRA` (a classic), `propertiesRemove`, `search`, `suggestions`, `searchSubmitted` (a recent search picked), `noResults`,
/// `emptyCollection` (Backlog, which holds no games), `restored` (filters and a query brought back
/// after iOS ended the app). Hidden games: `-HydraOpen hiddenGames.<loading|error>`.
public struct LibraryScreen: View {
    @State private var model: LibraryViewModel
    @State private var nav = LibraryNav()
    /// The filters, kept when iOS ends the app in the background (Android's `SavedStateHandle`).
    @SceneStorage("library.filters") private var savedFilters = Data()
    private let dependencies: HydraDependencies

    public init(dependencies: HydraDependencies) {
        self.init(dependencies: dependencies, library: dependencies.library)
    }

    /// `library` is swappable so previews can show an empty library.
    init(dependencies: HydraDependencies, library: any LibraryRepository) {
        self.dependencies = dependencies
        _model = State(initialValue: LibraryViewModel(dependencies: dependencies, library: library))
    }

    public var body: some View {
        LibraryRoot(model: model, nav: nav, dependencies: dependencies)
            .task {
                model.restore(restoredFilters)
                await model.start()
            }
            .onChange(of: model.savedFilters) { _, filters in savedFilters = filters.encoded }
    }

    private var restoredFilters: LibrarySavedFilters? {
        #if DEBUG
        if let filters = LibraryDebug.restoredFilters { return filters }
        #endif
        return LibrarySavedFilters.decoded(savedFilters)
    }
}

/// The tab's content plus everything it presents.
struct LibraryRoot: View {
    let model: LibraryViewModel
    let nav: LibraryNav
    let dependencies: HydraDependencies

    var body: some View {
        LibraryContent(model: model, nav: nav)
            .gameMenuHost(model: model, nav: nav, dependencies: dependencies)
    }
}

// MARK: - Content

struct LibraryContent: View {
    let model: LibraryViewModel
    let nav: LibraryNav
    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @State private var searchOpen = false
    @State private var searchFocused = false
    @State private var gridWidth: CGFloat = 390
    @State private var position = ScrollPosition(edge: .top)

    private static let reservedSubtitleLine = " "

    private var state: LibraryUiState { model.uiState }
    private var ready: Bool { account.signedIn && !state.isLoading }
    private var showSearch: Bool { ready && (searchOpen || !state.query.isEmpty) }

    var body: some View {
        Group {
            if !account.signedIn {
                SignInPrompt(icon: .library, title: String(localized: "Sign in to see your library", bundle: #bundle), message: String(localized: "Your games, favorites and collections from Hydra show up here.", bundle: #bundle))
            } else if state.isLoading {
                ProgressView().tint(HydraColors.body).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
            } else {
                let suggestions = LibrarySuggestions(state: state)
                let showsSuggestions = searchFocused && !suggestions.isEmpty
                VStack(spacing: 0) {
                    if showSearch { searchSubtitle }
                    VStack(spacing: 0) {
                        categoryTabs
                        grid
                    }
                    .accessibilityHidden(showsSuggestions)
                    .overlay {
                        if showsSuggestions { suggestionList(suggestions) }
                    }
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Library", bundle: #bundle))
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(showSearch ? .inline : .automatic)
        .toolbar {
            // Android's order: Search, Sort & filter, then the avatar, which sits apart.
            if showSearch {
                ToolbarItem(placement: .principal) {
                    HydraSearchField(
                        text: Binding(get: { state.query }, set: model.onQueryChange),
                        prompt: String(localized: "Search library", bundle: #bundle),
                        toolbarFocus: $searchFocused,
                        onSubmit: submit,
                        onClose: closeSearch
                    )
                }
            } else if ready {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: openSearch) {
                        Label(String(localized: "Search library", bundle: #bundle), hydraIcon: .search)
                    }
                    .hydraIconButton(.plain, tint: HydraColors.muted)
                }
            }
            if ready {
                ToolbarItem(placement: .topBarTrailing) {
                    SortFilterAction(active: state.sheetFiltersActive, onClick: openSortFilter)
                }
            }
            if account.signedIn, let me = state.me {
                MyAvatarToolbarItem(me)
            }
        }
        .onChange(of: searchFocused) { _, focused in
            if focused { searchOpen = true }
        }
        #if DEBUG
        .task {
            await LibraryDebug.open(model: model, nav: nav, search: { query in
                model.onQueryChange(query)
                openSearch()
            }, toast: toast)
            guard LibraryDebug.state == "searchSubmitted" else { return }
            try? await Task.sleep(for: .milliseconds(2_000))
            submit("elden")
        }
        #endif
    }

    private var subtitle: String {
        if showSearch { return "" }
        guard ready else { return account.signedIn ? Self.reservedSubtitleLine : "" }
        return countAndSort
    }

    private var countAndSort: String {
        "\(String(localized: "\(state.games.count) games", bundle: #bundle)) · \(state.sort.label)"
    }

    private var searchSubtitle: some View {
        Text(countAndSort)
            .font(.caption)
            .foregroundStyle(HydraColors.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
    }

    // MARK: Search

    private func openSearch() {
        searchOpen = true
        searchFocused = true
    }

    private func closeSearch() {
        searchFocused = false
        searchOpen = false
        model.onQueryChange("")
    }

    /// Android's `submit`: search for `text`, remember it, and drop the keyboard so the
    /// suggestions give way to the results.
    private func submit(_ text: String) {
        searchFocused = false
        model.onQueryChange(text)
        Task { await model.rememberSearch(text) }
    }

    private func openSortFilter() {
        HydraKeyboard.dismiss()
        nav.sheet = .sortFilter
    }

    private func suggestionList(_ suggestions: LibrarySuggestions) -> some View {
        LibrarySuggestionList(
            suggestions: suggestions,
            onPick: submit,
            onForget: { recent in Task { await model.forgetSearch(recent) } },
            onClearHistory: { Task { await model.clearSearchHistory() } },
            onOpenGame: { gameId in
                submit(state.query)
                navigate(.game(gameId: gameId))
            }
        )
    }

    // MARK: Tabs

    private var categoryTabs: some View {
        HydraTabRow(
            tabs: LibraryCategory.allCases.map { HydraTab($0.label) },
            selectedIndex: LibraryCategory.allCases.firstIndex(of: state.category) ?? 0,
            scrollable: gridWidth >= AdaptiveLayout.wideLayoutMinWidth
        ) { model.onCategorySelect(LibraryCategory.allCases[$0]) }
    }

    // MARK: Grid

    private var grid: some View {
        let mode = state.viewMode
        let gap: CGFloat = mode == .compact ? 10 : 12
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: libraryColumns(mode, width: gridWidth))
        return ScrollView {
            if state.games.isEmpty {
                LibraryEmptyState(state: state, onClearFilters: model.clearFilters)
            } else {
                LazyVGrid(columns: columns, spacing: gap) {
                    // Android animates placement only (no fade in or out): cards slide to their new
                    // slots, and one that leaves or arrives does so at once.
                    ForEach(state.games, id: \.game.id) { entry in card(entry, mode: mode).transition(.identity) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .animation(HydraMotion.standard, value: state.games.map(\.game.id))
            }
            if state.hiddenAdultGames > 0 {
                HiddenAdultGamesNote(count: state.hiddenAdultGames)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
            }
        }
        .scrollPosition($position)
        .scrollToTopOnTabReselect($position)
        .onChange(of: state.category) { position.scrollTo(edge: .top) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
        .refreshable { await model.sync() }
    }

    @ViewBuilder
    private func card(_ entry: LibraryGame, mode: LibraryViewMode) -> some View {
        let open: @MainActor @Sendable () -> Void = { [navigate] in navigate(.game(gameId: entry.game.id)) }
        HeldWhileMenuIsOpen(value: GameMenuInfo(entry, in: model)) { info in
            Group {
                if mode == .large {
                    LibraryGameLargeCard(entry: entry, onClick: open, height: gridWidth >= 900 ? 300 : 188)
                } else {
                    LibraryGameCard(entry: entry, onClick: open, onLongClick: nil)
                }
            }
            .contextMenu { GameMenuItems(info: info, model: model, nav: nav) }
            .accessibilityActions { GameMenuItems(info: info, model: model, nav: nav, showsMembership: false) }
        }
        // VoiceOver can't pull to refresh, so each card offers the sync as an action too.
        .accessibilityAction(named: Text("Sync library", bundle: #bundle)) { Task { await model.sync() } }
    }
}

/// The desktop's empty states: no games, no favorites, an empty collection, or nothing matching.
struct LibraryEmptyState: View {
    let state: LibraryUiState
    let onClearFilters: () -> Void

    var body: some View {
        let (icon, title, message) = content
        EmptyState(icon: icon, title: title, message: message) {
            if icon == .search && state.hasActiveFilters {
                Button(String(localized: "Clear filters", bundle: #bundle), action: onClearFilters).hydraButton(.outline, size: .regular)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }

    private var content: (HydraIcon, String, String) {
        let filter = state.collectionFilter
        if state.allGames.isEmpty {
            return (.library, String(localized: "Your library is empty", bundle: #bundle), String(localized: "Add games from the catalogue to get started", bundle: #bundle))
        }
        if filter == .favorites, !state.allGames.contains(where: \.isFavorite) {
            return (.heart, String(localized: "No favorite games", bundle: #bundle), String(localized: "Mark games as favorites to keep them handy here.", bundle: #bundle))
        }
        if let id = filter.customID, !state.allGames.contains(where: { $0.collectionIds.contains(id) }) {
            return (.folder, String(localized: "This collection is empty", bundle: #bundle), String(localized: "Long-press any game, open Collection, and add it here.", bundle: #bundle))
        }
        return (.search, String(localized: "No results found", bundle: #bundle), String(localized: "Try a different search or adjust your filters.", bundle: #bundle))
    }
}

// MARK: - Search

/// The desktop's library search: up to 3 recent searches and, from 2 characters, up to 3 of your
/// games as suggestions.
struct LibrarySuggestions {
    private static let maxRows = 3
    private static let minQueryLength = 2

    let recents: [String]
    let games: [LibraryGame]

    var isEmpty: Bool { recents.isEmpty && games.isEmpty }

    init(state: LibraryUiState) {
        let query = state.query.trimmingCharacters(in: .whitespacesAndNewlines)
        recents = Array(state.recentSearches
            .filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
            .prefix(Self.maxRows))
        games = query.count >= Self.minQueryLength
            ? Array(state.allGames.filter { fuzzyMatches($0.game.title, query) }.sorted(by: areInOrder(state.sort)).prefix(Self.maxRows))
            : []
    }
}

private struct LibrarySuggestionList: View {
    let suggestions: LibrarySuggestions
    let onPick: (String) -> Void
    let onForget: (String) -> Void
    let onClearHistory: () -> Void
    let onOpenGame: (String) -> Void

    private static let minTarget: CGFloat = 44
    private static let rowInset: CGFloat = 4

    var body: some View {
        List {
            if !suggestions.recents.isEmpty {
                Section {
                    ForEach(suggestions.recents, id: \.self) { recent in
                        HStack {
                            Button { onPick(recent) } label: {
                                Label(recent, hydraIcon: .history)
                                    .frame(maxWidth: .infinity, minHeight: Self.minTarget, alignment: .leading)
                                    .contentShape(.rect)
                            }
                            Button { onForget(recent) } label: {
                                Label(String(localized: "Remove from history", bundle: #bundle), hydraIcon: .close)
                                    .labelStyle(.iconOnly)
                                    .frame(minWidth: Self.minTarget, minHeight: Self.minTarget, alignment: .trailing)
                                    .contentShape(.rect)
                            }
                            .foregroundStyle(HydraColors.placeholder)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(.vertical, Self.rowInset)
                        .listRowBackground(HydraColors.background)
                    }
                } header: {
                    HStack {
                        Text("Recent searches", bundle: #bundle)
                        Spacer()
                        Button(action: onClearHistory) {
                            Text("Clear", bundle: #bundle)
                                .frame(minWidth: Self.minTarget, minHeight: Self.minTarget, alignment: .trailing)
                                .contentShape(.rect)
                        }
                    }
                    .listRowInsets(.vertical, 0)
                }
            }
            if !suggestions.games.isEmpty {
                Section(String(localized: "Suggestions", bundle: #bundle)) {
                    ForEach(suggestions.games, id: \.game.id) { entry in
                        Button { onOpenGame(entry.game.id) } label: {
                            HStack(spacing: 12) {
                                GameCover(url: entry.game.coverUrl, width: 26, cornerRadius: 3, classic: entry.hasClassicCover)
                                Text(entry.game.title).font(HydraFont.body.weight(.medium)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(HydraColors.background)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.never)
        .background(HydraColors.background)
    }
}

// MARK: - Previews

extension HydraIcon {
    /// The SF Symbol for icons that have one (custom glyphs use `HydraIconImage`).
    var symbol: String { systemName ?? "circle" }
}

private struct LibraryPreviewHost: View {
    var dependencies = HydraDependencies.fake()
    var library: (any LibraryRepository)?
    var signedIn = true

    var body: some View {
        NavigationStack { LibraryScreen(dependencies: dependencies, library: library ?? dependencies.library) }
            .environment(\.account, AccountAccess(signedIn: signedIn, requestSignIn: {}))
            .tint(HydraColors.muted)
            .preferredColorScheme(.dark)
    }
}

#Preview("Loaded") {
    LibraryPreviewHost()
}

#Preview("Signed out") {
    LibraryPreviewHost(dependencies: .fake(signedIn: false), signedIn: false)
}

#Preview("Empty library") {
    LibraryPreviewHost(library: FakeLibraryRepository(games: [], collections: []))
}
