import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// Debug states (`-HydraOpen search.<state>`, see `SearchDebug.swift`): `filter` (Genres sheet),
/// `platforms` (Classics' grouped Platforms sheet), `year` (release-year sheet), `sort` (results
/// and the sort sheet), `results` (a submitted search that pages), `loadMoreFailed`, `error`,
/// `loading`, `tooShort`, `suggest` (typing, with matching recents), `recents` (history while
/// browsing), `recomp` (Classics with the Recomps chip on and badges), `filtersOnly` (a filter
/// browsing without a query).
public struct SearchScreen: View {
    @State private var model: SearchViewModel
    /// The query, its submit and the mode, kept when iOS ends the app (Android's `SavedStateHandle`).
    @RouteSaved("search") private var saved: SearchSavedState?

    public init(dependencies: HydraDependencies) {
        #if DEBUG
        _model = State(initialValue: SearchViewModel(
            catalogue: SearchDebug.catalogue(RepositoryCatalogueSearching(repository: dependencies.catalogue)),
            searchHistory: dependencies.searchHistory,
            library: dependencies.library,
            recompilations: dependencies.recompilations
        ))
        #else
        _model = State(initialValue: SearchViewModel(dependencies: dependencies))
        #endif
    }

    public var body: some View {
        SearchContent(model: model)
            .task {
                model.restore(saved)
                await model.start()
            }
            .onChange(of: model.savedState) { _, state in saved = state }
    }
}

/// The sheets the screen opens: one filter's choices, the sort order, or the release-year range.
enum SearchSheet: Identifiable, Hashable {
    case filter(CatalogueFilter)
    case sort
    case releaseYear

    var id: String {
        switch self {
        case let .filter(filter): "filter-\(filter.rawValue)"
        case .sort: "sort"
        case .releaseYear: "release-year"
        }
    }

    /// Whether the sheet still applies in `mode`: a filter the mode doesn't have (Tags in Classics,
    /// Platforms in Modern) closes, as Android drops it.
    func exists(in mode: CatalogueMode) -> Bool {
        guard case let .filter(filter) = self else { return true }
        return CatalogueFilter.of(mode: mode).contains(filter)
    }
}

struct SearchContent: View {
    let model: SearchViewModel

    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @Environment(\.account) private var account
    @Environment(\.signInSnackbar) private var promptSignIn
    @State private var sheet: SearchSheet?
    @State private var surprising = false
    @State private var surpriseTask: Task<Void, Never>?
    @State private var arrived = false
    @State private var searchFocused = false
    @State private var searchFocusedBeforeSwipe = false

    private static let suggestionCount = 3
    private static let topMatchCount = 2
    private static let trendingCount = 3

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                list
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(InteractivePopObserver(
            onArrive: {
                arrived = true
                searchFocused = true
            },
            onStart: { searchFocusedBeforeSwipe = searchFocused },
            onCancel: { searchFocused = searchFocusedBeforeSwipe }
        ))
        .background(HydraColors.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HydraSearchField(
                    text: Binding(get: { model.query }, set: model.onSearchFieldChange),
                    prompt: String(localized: "Search the catalogue", bundle: #bundle),
                    toolbarFocus: $searchFocused,
                    onSubmit: { _ in model.onSubmit() }
                )
            }
        }
        #if DEBUG
        .task {
            guard SearchDebug.state != nil else { return }
            // Act once the field has focus and the keyboard is up, as a person's tap would.
            try? await Task.sleep(for: .milliseconds(900))
            await SearchDebug.open(model, history: model.debugSearchHistory) { present($0) }
            if model.submitted { searchFocused = false }
        }
        #endif
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet)
        }
        .onChange(of: model.mode) { _, mode in
            if let sheet, !sheet.exists(in: mode) { self.sheet = nil }
        }
        // A surprise still loading when the screen goes doesn't push a game onto whatever is left.
        .onDisappear { surpriseTask?.cancel() }
    }

    // MARK: Layout

    @ViewBuilder private var list: some View {
        let results = arrived ? model.results : .loading
        let entries = successEntries(results)
        if model.suggesting {
            if !model.filters.isEmpty { filterChips }
            ForEach(model.recentSearches, id: \.self) { recent in
                RecentSearchRow(
                    text: recent,
                    onPick: { searchFocused = false; model.onRecentSearchPick(recent) },
                    onForget: { model.forgetRecentSearch(recent) }
                )
            }
            let titles = Array(
                titleSuggestions(entries, query: model.query, exclude: model.recentSearches)
                    .prefix(max(Self.suggestionCount - model.recentSearches.count, 0))
            )
            ForEach(titles, id: \.self) { title in
                SuggestionRow(
                    text: title,
                    query: model.query,
                    onPick: { searchFocused = false; model.onRecentSearchPick(title) },
                    onFill: { model.onQueryChange(title) }
                )
            }
        } else if model.hasQuery {
            ForEach(model.recentSearches, id: \.self) { recent in
                RecentSearchRow(text: recent, onPick: { model.onRecentSearchPick(recent) }, onForget: { model.forgetRecentSearch(recent) })
            }
            if !model.recentSearches.isEmpty {
                Divider().overlay(HydraColors.border).padding(.horizontal, 16).padding(.vertical, 4)
            }
            filterChips
        } else {
            filterChips
            if model.browsing {
                SurpriseCard(busy: surprising, onClick: surprise)
            }
            if !model.recentSearches.isEmpty {
                HStack {
                    Overline(String(localized: "Recent searches", bundle: #bundle)).frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Clear all", bundle: #bundle)) { model.clearRecentSearches() }
                        .hydraButton(.text(), size: .regular)
                }
                .padding(.leading, 16).padding(.trailing, 4).padding(.top, 8)
                .frame(minHeight: 48)
                ForEach(model.recentSearches, id: \.self) { recent in
                    RecentSearchRow(text: recent, onPick: { model.onRecentSearchPick(recent) }, onForget: { model.forgetRecentSearch(recent) })
                }
            }
            if model.browsing && model.mode == .modern {
                GenreShortcuts { model.toggleFilter(.genres, $0) }
            }
        }
        resultsSection(results, entries: entries)
    }

    private func successEntries(_ results: SearchResults) -> [CatalogueEntry] {
        if case let .success(entries, _, _, _) = results { entries } else { [] }
    }

    private var filterChips: some View {
        FilterChips(
            mode: Binding(get: { model.mode }, set: { model.onModeChange($0) }),
            filters: model.filters,
            showRecompilations: model.recompilationsEnabled && model.mode == .classics,
            onToggleRecompilations: model.toggleRecompilations,
            onFilterClick: { present(.filter($0)) },
            onReleaseYearClick: { present(.releaseYear) },
            onClearFilters: model.clearFilters
        )
    }

    @ViewBuilder private func resultsSection(_ results: SearchResults, entries: [CatalogueEntry]) -> some View {
        if model.browsing, case .success = results {
            let trending = Array(entries.prefix(Self.trendingCount))
            if !trending.isEmpty {
                Overline(String(localized: "Trending in the catalogue", bundle: #bundle))
                    .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
                ForEach(trending, id: \.game.id) { entry in
                    TrendingRow(entry: entry) { open(entry) }
                }
            }
        } else {
            switch results {
            case .idle:
                EmptyView()
            case .tooShort:
                Text("Type at least \(SearchViewModel.minQueryLength) characters to search", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.horizontal, 16).padding(.top, 16)
            case .loading:
                ProgressView()
                    .tint(HydraColors.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
            case .error:
                EmptyState(icon: .info, title: String(localized: "Search is unavailable", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button { model.retry() } label: { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                        .hydraButton(.outline)
                }
            case let .success(entries, total, hasMore, loadMoreFailed):
                if entries.isEmpty {
                    EmptyState(icon: .search, title: String(localized: "No results found", bundle: #bundle), message: String(localized: "Try another name or remove a filter.", bundle: #bundle))
                } else if model.suggesting {
                    Overline(String(localized: "Games", bundle: #bundle))
                        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
                    ForEach(entries.prefix(Self.topMatchCount), id: \.game.id) { entry in
                        resultRow(entry, compact: true)
                    }
                    SeeAllResultsRow(total: total) {
                        searchFocused = false
                        model.onSubmit()
                    }
                } else {
                    ResultsHeader(total: total, sort: model.filters.sort) { present(.sort) }
                    ForEach(entries, id: \.game.id) { entry in
                        resultRow(entry, compact: false)
                    }
                    if hasMore {
                        LoadMoreFooter(failed: loadMoreFailed, loaded: entries.count, onLoadMore: model.loadMore)
                    }
                }
            }
        }
    }

    private func resultRow(_ entry: CatalogueEntry, compact: Bool) -> some View {
        SearchResultRow(
            entry: entry,
            query: model.resultsQuery,
            showRecompBadge: model.recompilationsEnabled,
            compact: compact,
            onClick: { open(entry) },
            onAdd: { add(entry) }
        )
    }

    // MARK: Actions

    /// Opens a sheet with the keyboard down: Android's sheet takes the focus from the field, and a
    /// keyboard left up would cover the sheet.
    private func present(_ next: SearchSheet) {
        searchFocused = false
        sheet = next
    }

    private func open(_ entry: CatalogueEntry) {
        model.onResultOpened()
        navigate(.game(gameId: entry.game.id))
    }

    private func add(_ entry: CatalogueEntry) {
        guard account.signedIn else { return promptSignIn(String(localized: "Sign in to add games to your library", bundle: #bundle)) }
        Task {
            let added = await model.addToLibrary(entry.game)
            if added { HydraHaptics.success() } else { HydraHaptics.error() }
            toast(Toast(added
                ? String(localized: "Added \(entry.game.title) to your library", bundle: #bundle)
                : String(localized: "Couldn't add \(entry.game.title) to your library. Try again.", bundle: #bundle)))
        }
    }

    private func surprise() {
        guard !surprising else { return }
        surprising = true
        surpriseTask = Task {
            let gameId = await model.surpriseGameId()
            surprising = false
            guard !Task.isCancelled else { return }
            if let gameId {
                navigate(.game(gameId: gameId, fromSurprise: true))
            } else {
                toast(Toast(String(localized: "Couldn't pick a game. Try again.", bundle: #bundle)))
            }
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: SearchSheet) -> some View {
        switch sheet {
        case let .filter(filter):
            FilterSheet(
                filter: filter,
                options: model.filterOptions,
                selected: model.filters[filter],
                onToggle: { model.toggleFilter(filter, $0) },
                onClear: { model.clearFilter(filter) },
                onRetry: model.retryFilterOptions
            )
            .onAppear { model.openFilter(filter) }
            .onDisappear { model.openFilter(nil) }
        case .sort:
            SortSheet(selected: model.filters.sort, onSelect: model.setSort)
        case .releaseYear:
            ReleaseYearSheet(selected: model.filters.releaseYears, onChange: model.setReleaseYears)
        }
    }
}

// MARK: - Previews

#Preview("Search, idle") {
    NavigationStack { SearchScreen(dependencies: .fake()) }
        .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
        .preferredColorScheme(.dark)
}
