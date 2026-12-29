import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Catalogue backed by the public Hydra API, with Steam store details (Hydra's Epic store pages for
/// Epic games, LaunchBox shop details for classics) for text and media, like the desktop's game
/// page. Ownership, friends and your achievement unlocks come from your account when signed in.
///
/// Port of Android's `NetworkCatalogueRepository`; split over `+Details` (the game page) and
/// `+Reviews` (reviews, replies and their local state).
public final class NetworkCatalogueRepository: CatalogueRepository, Sendable {
    let api: HydraAPI
    let steam: SteamStoreAPI
    let steamWeb: SteamWebAPI
    let steam250: Steam250API
    let library: any LibraryRepository
    let friends: any FriendsRepository
    let account: AccountRepository
    let offline: OfflineStore
    /// The device language (`Locale.getDefault().language`).
    let language: String
    /// The desktop asks for Steam metadata in these languages and falls back to English.
    let steamMetadataLanguage: String
    /// The device locale; Android reads `Locale.getDefault()` wherever it needs it.
    let locale: Locale
    let languageTag: String
    let now: @Sendable () -> Int64
    let state = CatalogueState()
    private let observers: [Task<Void, Never>]

    /// `language` is the device's language code (`pt`); `steamMetadataLanguage` is the one Steam metadata is asked in
    /// (`NetworkCatalogueRepository.steamMetadataLanguage(for:)`).
    public init(
        api: HydraAPI,
        steam: SteamStoreAPI,
        steamWeb: SteamWebAPI,
        steam250: Steam250API,
        library: any LibraryRepository,
        friends: any FriendsRepository,
        account: AccountRepository,
        offline: OfflineStore,
        language: String,
        steamMetadataLanguage: String,
        locale: Locale = DeviceLocale.current,
        now: (@Sendable () -> Int64)? = nil
    ) {
        self.api = api
        self.steam = steam
        self.steamWeb = steamWeb
        self.steam250 = steam250
        self.library = library
        self.friends = friends
        self.account = account
        self.offline = offline
        self.language = language
        self.steamMetadataLanguage = steamMetadataLanguage
        self.locale = locale
        languageTag = locale.identifier(.bcp47)
        self.now = now ?? { currentTimeMillis() }

        // Signing out, or into another account, drops everything tied to the old one. The streams
        // are made here, not in the tasks, so a change right after init isn't taken for the first value.
        let state = state
        let signedIn = account.signedIn
        let me = account.me
        let showsAdultGames = account.showsAdultGames
        observers = [
            Task {
                var first = true
                for await _ in signedIn {
                    if first {
                        first = false
                        continue
                    }
                    state.forgetAccount()
                }
            },
            Task {
                for await _ in showsAdultGames.dropFirst() {
                    state.forgetGames()
                }
            },
            Task {
                var previous: String?
                var first = true
                for await me in me {
                    guard let id = me?.id, id != previous else { continue }
                    previous = id
                    if first {
                        first = false
                        continue
                    }
                    state.forgetAccount()
                }
            },
        ]
    }

    deinit {
        for observer in observers { observer.cancel() }
    }

    // MARK: Surprise me

    public func surpriseGameId() async throws -> String? {
        let year = String(Calendar.current.component(.year, from: Date()))
        let lists = ["hidden_gems", year, "top250", "most_played"]
        let steam250 = steam250
        return try await state.surprise.next(accepting: { [self] objectId in
            if account.currentShowsAdultGames == true { return true }
            return try await !isHiddenOnSteam(objectId)
        }) {
            try await withThrowingTaskGroup(of: (Int, [String]?).self) { group in
                for (index, list) in lists.enumerated() {
                    group.addTask { (index, try await attempt { steam250AppIds(try await steam250.list(list: list)) }) }
                }
                var loaded = [[String]?](repeating: nil, count: lists.count)
                for try await (index, ids) in group { loaded[index] = ids }
                return loaded
            }
        }
    }

    private func isHiddenOnSteam(_ objectId: String) async throws -> Bool {
        switch try await attemptResult({ try await api.assets(shop: "steam", objectId: objectId) }) {
        case .success(.some): return false
        case let .failure(error) where error.isAdultContentHidden: return true
        default: break
        }
        let details = try await attempt {
            try await steam.appDetails(appId: objectId, language: steamLanguage(locale: locale))[objectId]?.data
        }
        return details??.isAdult == true
    }

    // MARK: Card stats

    public func cardStats(gameId: String) async throws -> GameStats? {
        let shop = gameId.catalogueShop
        let objectId = gameId.catalogueObjectId
        if shop == "custom" { return nil }
        let api = api
        let entry = state.cardStats.withLock { cache -> CatalogueCardStatsEntry in
            let now = now()
            if let cached = cache.get(gameId), now < cached.expiresAt { return cached }
            let fresh = CatalogueCardStatsEntry(
                expiresAt: now + catalogueCardStatsTTLMillis,
                stats: Task {
                    do {
                        return .success(try await api.stats(shop: shop, objectId: objectId).toModel())
                    } catch {
                        return .failure(error)
                    }
                }
            )
            cache.put(gameId, fresh)
            return fresh
        }
        let result = await entry.stats.value
        try Task.checkCancellation()
        if case let .failure(failure) = result, !entry.backedOff {
            let status = (failure as? APIError)?.status
            let throttled = status.map(catalogueTransientHTTPCodes.contains) == true
            state.cardStats.withLock { cache in
                guard cache.get(gameId) === entry else { return }
                if throttled {
                    cache.put(gameId, CatalogueCardStatsEntry(
                        expiresAt: now() + retryAfterMillis(failure),
                        stats: entry.stats,
                        backedOff: true
                    ))
                } else if status == nil || status! >= 500 {
                    cache.remove(gameId)
                }
            }
        }
        if case let .success(stats) = result { return stats }
        return nil
    }

    /// How long to leave a throttled game alone: the server's `Retry-After` in seconds, kept between
    /// a second and the cache's lifetime, or a minute without one.
    private func retryAfterMillis(_ failure: any Error) -> Int64 {
        catalogueCardStatsBackoffMillis(retryAfter: (failure as? APIError)?.retryAfter)
    }

    // MARK: Browse

    public func featured() -> AsyncThrowingStream<Game?, any Error> {
        catalogueStream { [self] continuation in
            let locale = language
            let featured = try await offline.fetch(.browse, key: "featured-\(locale)") {
                try await api.featured(language: locale)
            }
            continuation.yield(featured.first?.toGame())
        }
    }

    public func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        catalogueStream { [self] continuation in
            // The API rejects pages smaller than five.
            let size = max(take, 5)
            let path = category.apiPath
            let games = try await offline.fetch(.browse, key: "catalogue-\(path)-\(size)") {
                try await api.catalogue(category: path, take: size, skip: 0)
            }.map { $0.toGame() }
            // Ownership follows the library: each change of it re-emits the list.
            for await owned in library.games() {
                let ids = Set(owned.flatMap(\.memberIds))
                continuation.yield(games.map { CatalogueEntry(game: $0, inLibrary: ids.contains($0.id)) })
            }
        }
    }

    public func searchPage(
        query: String,
        mode: CatalogueMode,
        filters: CatalogueFilters,
        skip: Int,
        take: Int
    ) async throws -> CatalogueSearchPage {
        let classics = mode == .classics
        func picked(_ filter: CatalogueFilter) -> [String] {
            filters[filter].sorted { $0.kotlinLess(than: $1) }
        }
        let request = CatalogueSearchRequestDTO(
            title: query.trimmed,
            sortBy: filters.sort.apiValue,
            sortOrder: filters.sort.ascending ? "asc" : "desc",
            // Tags are Steam's; the desktop sends none in Classics mode.
            tags: classics ? [] : picked(.tags).compactMap { Int($0) },
            publishers: picked(.publishers),
            genres: picked(.genres),
            developers: picked(.developers),
            // Without shops the API searches PC games only; classics are asked for apart, as on desktop.
            shops: classics ? [LibraryGame.classicsShop] : nil,
            platforms: classics ? picked(.platforms) : nil,
            take: max(take, catalogueMinPageSize),
            skip: skip,
            releaseYear: filters.releaseYears.map { ReleaseYearRangeDTO(gte: $0.lowerBound, lte: $0.upperBound) },
            recompilation: classics && filters.onlyRecompilations ? catalogueRecompilationFilter : nil
        )
        async let labels = classics ? [:] : localGenreLabels()
        let response = try await api.search(request: request)
        let games = (response.edges ?? []).map { $0.toGame() }
        let local = try await labels
        return CatalogueSearchPage(
            games: local.isEmpty ? games : games.map { game in
                var game = game
                game.genres = game.genres.map { local[$0] ?? $0 }
                return game
            },
            total: response.count ?? 0
        )
    }

    private func localGenreLabels() async throws -> [String: String] {
        if steamMetadataLanguage == "en" { return [:] }
        do {
            let options = try await filterOptions(mode: .modern, filter: .genres)
            return Dictionary(options.map { ($0.value, $0.label) }, uniquingKeysWith: { _, new in new })
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return [:]
        }
    }

    public func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        let language = steamMetadataLanguage
        let key = "\(mode.rawValue)-\(filter.rawValue)-\(language)"
        if let cached = state.filterOptions.withLock({ $0[key] }) { return cached }
        let options: [CatalogueFilterOption]
        switch mode {
        case .classics:
            let lists = try await classicsFilterLists()
            switch filter {
            case .platforms: options = (lists.platforms ?? []).compactMap(platformOption)
            case .genres: options = (lists.genres ?? []).asOptions()
            case .developers: options = (lists.developers ?? []).asOptions()
            case .publishers: options = (lists.publishers ?? []).asOptions()
            case .tags: options = []
            }
        case .modern:
            switch filter {
            case .genres:
                options = try await steamGenres(language: language)
            case .tags:
                options = sortedByLabel(
                    try await api.steamTags(language: language).map { CatalogueFilterOption(value: String($0.value), label: $0.key) }
                )
            case .developers:
                options = try await api.steamDevelopers().asOptions()
            case .publishers:
                options = try await api.steamPublishers().asOptions()
            case .platforms:
                options = []
            }
        }
        // Lists can repeat a name; one row each keeps the picker's keys unique.
        var seen = Set<String>()
        let unique = options.filter { seen.insert($0.value).inserted }
        state.filterOptions.withLock { $0[key] = unique }
        return unique
    }

    private func classicsFilterLists() async throws -> CatalogueFiltersDTO {
        if let cached = state.classicsFilters.withLock({ $0 }) { return cached }
        let lists = try await api.catalogueFilters(shop: LibraryGame.classicsShop) ?? CatalogueFiltersDTO()
        state.classicsFilters.withLock { $0 = lists }
        return lists
    }

    /// Steam genre names in the device language, filtering on the English ones: every language
    /// lists them in the same order, so the desktop pairs them by position too.
    private func steamGenres(language: String) async throws -> [CatalogueFilterOption] {
        async let english = api.steamGenres(language: "en")
        async let other: [String]? = language == "en" ? nil : api.steamGenres(language: language)
        let values = try await english
        let labels = try await other ?? values
        return sortedByLabel(values.enumerated().map { index, value in
            CatalogueFilterOption(value: value, label: labels.indices.contains(index) ? labels[index] : value)
        })
    }

    /// Kotlin's `sortedWith(compareBy(Collator.getInstance()) { it.label })`: by the device's collation, stably.
    private func sortedByLabel(_ options: [CatalogueFilterOption]) -> [CatalogueFilterOption] {
        let locale = locale
        return options.enumerated().sorted { lhs, rhs in
            let order = lhs.element.label.compare(rhs.element.label, locale: locale)
            return order == .orderedSame ? lhs.offset < rhs.offset : order == .orderedAscending
        }.map(\.element)
    }

    private func platformOption(_ value: JSONValue) -> CatalogueFilterOption? {
        switch value {
        case let .object(fields):
            guard let key = fields["key"]?.content else { return nil }
            return CatalogueFilterOption(value: key, label: fields["name"]?.content ?? key)
        case .null, .array:
            return nil
        default:
            return value.content.map { CatalogueFilterOption(value: $0, label: $0) }
        }
    }

    func split(_ gameId: String) throws -> (shop: String, objectId: String) {
        let colon = gameId.firstIndex(of: ":")
        let shop = colon.map { String(gameId[..<$0]) } ?? ""
        let objectId = colon.map { String(gameId[gameId.index(after: $0)...]) } ?? ""
        if shop.isEmpty || objectId.isEmpty { throw NotFoundError("Malformed game id \(gameId)") }
        return (shop, objectId)
    }
}

extension CatalogueCategory {
    fileprivate var apiPath: String {
        switch self {
        case .hotNow: "hot"
        case .topOfTheWeek: "weekly"
        case .gamesToBeat: "achievements"
        }
    }
}

extension [String] {
    /// Names as filter options. A few Steam names come HTML-escaped ("Alice &amp; Smith"); the desktop unescapes them for display.
    fileprivate func asOptions() -> [CatalogueFilterOption] {
        map {
            CatalogueFilterOption(
                value: $0,
                label: $0.replacingOccurrences(of: "&amp;", with: "&")
                    .replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">")
            )
        }
    }
}

extension NetworkCatalogueRepository {
    /// The language Steam metadata is asked in for a device `language`: the desktop's supported
    /// ones, English otherwise.
    public static func steamMetadataLanguage(for language: String) -> String {
        catalogueSteamMetadataLanguages.contains(language) ? language : "en"
    }
}
