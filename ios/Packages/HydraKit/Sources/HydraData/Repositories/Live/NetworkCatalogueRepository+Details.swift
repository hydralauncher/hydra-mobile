import Foundation
import HydraModel
import HydraNetwork
import Synchronization

// The game page: `gameDetails` and the pieces it combines.

/// What `gameDetails` has heard from each of its sources so far. Like Kotlin's `combine`, nothing
/// is emitted until every source has spoken, then each change of any of them emits again.
private struct DetailsInputs: Sendable {
    var remote: CatalogueRemoteDetails?
    var owned: [LibraryGame]?
    var friends: [Friend]?
    var unlocks: [String: CatalogueUnlock]?
    var updated: [String: Review]?
    var removed: Set<String>?
}

/// Collects what the sources say and emits the page each time one of them speaks.
private final class DetailsMerger: Sendable {
    let repository: NetworkCatalogueRepository
    let gameId: String
    let continuation: AsyncThrowingStream<GameDetails, any Error>.Continuation
    private let inputs = Mutex(DetailsInputs())

    init(
        repository: NetworkCatalogueRepository,
        gameId: String,
        continuation: AsyncThrowingStream<GameDetails, any Error>.Continuation
    ) {
        self.repository = repository
        self.gameId = gameId
        self.continuation = continuation
    }

    @Sendable func push(_ change: (inout DetailsInputs) -> Void) {
        inputs.withLock { inputs in
            change(&inputs)
            if let details = repository.compose(gameId, inputs) { continuation.yield(details) }
        }
    }
}

extension NetworkCatalogueRepository {
    public func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        catalogueStream { [self] continuation in
            let merger = DetailsMerger(repository: self, gameId: gameId, continuation: continuation)
            let push = merger.push
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    let remote = try await self.remoteDetails(gameId)
                    push { $0.remote = remote }
                }
                group.addTask {
                    for await owned in self.library.games() { push { $0.owned = owned } }
                }
                group.addTask {
                    for await friends in self.friends.friends() { push { $0.friends = friends } }
                }
                group.addTask {
                    try await self.unlocks(gameId) { unlocks in push { $0.unlocks = unlocks } }
                }
                group.addTask {
                    for await updated in self.state.updatedReviews.stream() { push { $0.updated = updated } }
                }
                group.addTask {
                    for await removed in self.state.removedReviews.stream() { push { $0.removed = removed } }
                }
                // The first failure ends the page and stops the sources that never finish on their own.
                do {
                    while try await group.next() != nil {}
                } catch {
                    group.cancelAll()
                    throw error
                }
            }
        }
    }

    fileprivate func compose(_ gameId: String, _ inputs: DetailsInputs) -> GameDetails? {
        guard let remote = inputs.remote, let owned = inputs.owned, inputs.friends != nil,
              let unlocked = inputs.unlocks, let updated = inputs.updated, let removed = inputs.removed
        else { return nil }
        let entry = owned.first { $0.includes(gameId: gameId) }
        return GameDetails(
            game: entry.map { withCustomArtwork(remote.game, $0.customArtwork) } ?? remote.game,
            inLibrary: entry != nil,
            isFavorite: entry?.isFavorite == true,
            media: remote.media,
            stats: remote.stats,
            howLongToBeat: remote.howLongToBeat,
            achievements: remote.achievements.map { achievement in
                guard let unlock = unlocked[achievement.id] else { return achievement }
                var unlockedAchievement = achievement
                unlockedAchievement.unlockedAt = unlock.at
                unlockedAchievement.unlockedWithoutDate = unlock.at == nil
                unlockedAchievement.souvenirUrl = unlock.souvenirUrl
                return unlockedAchievement
            },
            achievementsTotal: remote.achievements.count,
            reviewSummary: ReviewSummary(
                average: remote.stats?.rating,
                count: max((remote.stats?.reviewCount ?? remote.reviewCount) - remote.reviews.count { removed.contains($0.id) }, 0),
                distribution: remote.stats?.scoreCounts ?? [:]
            ),
            reviews: remote.reviews.filter { !removed.contains($0.id) }.map { updated[$0.id] ?? $0 },
            similar: remote.similar,
            controllerSupport: remote.controllerSupport,
            languages: remote.languages,
            protonDb: remote.protonDb,
            playtimeMinutes: entry?.playtimeMinutes ?? 0,
            lastPlayedAt: entry?.lastPlayedAt,
            manualPlaytime: entry?.hasManuallyUpdatedPlaytime == true,
            requirements: remote.requirements,
            regions: remote.regions
        )
    }

    private func withCustomArtwork(_ game: Game, _ custom: LibraryArtwork) -> Game {
        var game = game
        if game.shop != LibraryGame.classicsShop {
            game.heroUrl = custom.hero ?? game.heroUrl
            game.logoUrl = custom.logo ?? game.logoUrl
            return game
        }
        let heroIsCover = game.heroUrl == game.coverUrl
        let cover = custom.cover ?? game.coverUrl
        game.coverUrl = cover
        game.heroUrl = custom.hero ?? (heroIsCover ? nil : game.heroUrl) ?? (cover.isBlank ? nil : cover)
        game.logoUrl = custom.logo ?? game.logoUrl
        return game
    }

    // MARK: The remote half

    private func remoteDetails(_ gameId: String) async throws -> CatalogueRemoteDetails {
        let showsAdultGames = account.currentShowsAdultGames
        if let cached = state.details.withLock({ $0[gameId] }), cached.showsAdultGames == showsAdultGames,
           now() - cached.fetchedAt < catalogueDetailsTTLMillis {
            return cached
        }
        let (shop, objectId) = try split(gameId)
        let stale = CatalogueFlag()
        let part = DetailsParts(repository: self, shop: shop, objectId: objectId, showsAdultGames: showsAdultGames, stale: stale)

        async let listing = part.listing()
        // Classics have no Steam page: LaunchBox's shop details carry their text and screenshots.
        async let classic = attemptResult { try await part.classic() }
        // Epic games read the Epic store page Hydra keeps, as the desktop does when Epic can't be reached.
        async let epic = attemptResult { try await part.epic() }
        async let stats = attempt { try await part.stats().toModel() }
        async let hltb = attempt { try await part.howLongToBeat().map { $0.toModel() } }
        async let achievements = attempt { try await part.achievements() }
        async let reviews = attempt { try await part.reviews() }
        async let protonDb = part.protonDb()
        async let regions = part.skus()
        async let me = account.current()?.id
        async let similar = attempt { try await part.similar() }

        let (assetsResult, storeResult) = try await listing
        let classicResult = try await classic
        let epicResult = try await epic
        let assetsDTO = (try? assetsResult.get()) ?? nil
        let storeDTO = (try? storeResult.get()) ?? nil
        let classicDTO = (try? classicResult.get()) ?? nil
        let epicDTO = (try? epicResult.get()) ?? nil
        if assetsDTO == nil, storeDTO == nil, classicDTO == nil, epicDTO == nil {
            // Offline, or the API failing, isn't "no such game": the page offers a retry instead.
            let failures = [failure(assetsResult), failure(storeResult), failure(classicResult), failure(epicResult)]
                .compactMap { $0 }
            if let failure = failures.first(where: { !catalogueIsNotFound($0) }) { throw failure }
            throw NotFoundError("Unknown game \(gameId)")
        }
        let game = detailedGame(
            shop: shop, objectId: objectId, assets: assetsDTO, steam: storeDTO, classic: classicDTO, epic: epicDTO,
            locale: locale
        )
        let summary = GameSummary(id: game.id, title: game.title, coverUrl: game.coverUrl)
        let reviewPage = try await reviews
        let meId = try await me
        let media: [GameMedia]
        if let storeDTO {
            media = storeDTO.toMedia()
        } else if let classicDTO {
            media = classicDTO.toMedia()
        } else if let epicDTO {
            media = epicDTO.toMedia()
        } else {
            media = []
        }
        let details = CatalogueRemoteDetails(
            game: game,
            media: media.isEmpty
                ? [game.heroUrl].compactMap { $0 }.map { GameMedia(type: .screenshot, thumbnailUrl: $0, fullUrl: $0, title: game.title) }
                : media,
            stats: try await stats,
            howLongToBeat: try await hltb ?? [],
            achievements: (try await achievements ?? []).map { $0.toModel() },
            reviews: remember((reviewPage?.reviews ?? []).map { $0.toModel(fallbackGame: summary, meId: meId, language: language) }),
            reviewCount: reviewPage?.totalCount ?? 0,
            similar: try await similar ?? [],
            controllerSupport: storeDTO?.controllerSupportLevel(),
            languages: storeDTO?.languages() ?? [],
            protonDb: try await protonDb,
            requirements: storeDTO?.requirements(),
            regions: regionsOf(skus: try await regions, platform: game.platform),
            showsAdultGames: showsAdultGames,
            fetchedAt: now()
        )
        // A page pieced together from saved copies is fetched again on the next visit.
        if !stale.isRaised { state.details.withLock { $0[gameId] = details } }
        return details
    }

    private func failure<T>(_ result: Result<T, any Error>) -> (any Error)? {
        if case let .failure(error) = result { error } else { nil }
    }

    /// Your unlock times by achievement id; empty until loaded, when signed out, or if you don't own it.
    private func unlocks(_ gameId: String, emit: @Sendable ([String: CatalogueUnlock]) -> Void) async throws {
        func publish(_ unlocks: [String: CatalogueUnlock]) {
            state.unlocks.withLock { $0[gameId] = unlocks }
            emit(unlocks)
        }
        publish(state.unlocks.withLock { $0[gameId] } ?? [:])
        guard let me = try await account.current() else { return }
        let (shop, objectId) = try split(gameId)
        let unlocked = try await attempt {
            try await offline.fetch(.browse, key: "game/\(shop)/\(objectId)/unlocks-\(me.id)-\(language)") {
                try await api.unlockedAchievements(userId: me.id, shop: shop, objectId: objectId, language: language)
            }
        }
        let own = Dictionary(
            (unlocked ?? []).map { ($0.name, CatalogueUnlock(at: $0.unlockTime, souvenirUrl: $0.imageUrl)) },
            uniquingKeysWith: { _, new in new }
        )
        if unlocked != nil { publish(own) }
        if !catalogueCombinedShops.contains(shop) { return }
        var owned: [LibraryGame] = []
        for await games in library.games() {
            owned = games
            break
        }
        if !owned.contains(where: { $0.includes(gameId: gameId) }) { return }
        let api = api
        let language = language
        guard let combined = try await catalogueWithTimeout(millis: catalogueCombinedTimeoutMillis, {
            try await attempt { try await api.combinedAchievements(shop: shop, objectId: objectId, language: language) }
        }) else { return }
        var merged = own
        for group in combined.achievements ?? [] {
            let variants = group.variants ?? []
            guard let mine = variants.first(where: { $0.shop == shop && $0.objectId == objectId }) else { continue }
            let withTime = variants.filter { $0.unlockTime != nil }
            // Steam's copy wins over the others; otherwise the first.
            guard let source = withTime.first(where: { $0.shop == "steam" }) ?? withTime.first else { continue }
            merged[mine.name] = CatalogueUnlock(
                at: source.unlockTime,
                souvenirUrl: source.imageUrl ?? mine.imageUrl ?? own[mine.name]?.souvenirUrl
            )
        }
        if merged != own { publish(merged) }
    }

    func withSteamHiddenDescriptions(_ list: [AchievementDTO], shop: String, objectId: String) async throws -> [AchievementDTO] {
        func isHiddenWithoutDescription(_ achievement: AchievementDTO) -> Bool {
            (achievement.hidden ?? false) && achievement.description.nonBlank == nil
        }
        if shop != "steam" || !list.contains(where: isHiddenWithoutDescription) { return list }
        let steamWeb = steamWeb
        let steamLocale = steamLanguage(locale: locale)
        let envelope = try await catalogueWithTimeout(millis: catalogueSteamDescriptionsTimeoutMillis) {
            try await attempt { try await steamWeb.gameAchievements(appId: objectId, language: steamLocale) }
        }
        let descriptions = Dictionary(
            (envelope?.response?.achievements ?? []).compactMap { steam in
                steam.localizedDescription.nonBlank.map { (steam.internalName.lowercased(), $0) }
            },
            uniquingKeysWith: { _, new in new }
        )
        if descriptions.isEmpty { return list }
        return list.map { achievement in
            guard isHiddenWithoutDescription(achievement),
                  let description = descriptions[achievement.name.lowercased()]
            else { return achievement }
            return AchievementDTO(
                name: achievement.name,
                displayName: achievement.displayName,
                description: description,
                icon: achievement.icon,
                icongray: achievement.icongray,
                hidden: achievement.hidden,
                points: achievement.points,
                globalUnlockPercentage: achievement.globalUnlockPercentage,
                set: achievement.set
            )
        }
    }
}

/// The requests of one game page; offline, the copy saved on the last visit stands in for each.
private struct DetailsParts: Sendable {
    let repository: NetworkCatalogueRepository
    let shop: String
    let objectId: String
    let showsAdultGames: Bool?
    let stale: CatalogueFlag

    private func key(_ name: String) -> String { "game/\(shop)/\(objectId)/\(name)" }

    private func part<T: Codable & Sendable>(
        _ name: String, as type: T.Type = T.self, request: @Sendable () async throws -> T
    ) async throws -> T {
        let stale = stale
        return try await repository.offline.fetch(.browse, key: key(name), as: type, onFallback: { stale.raise() }, request: request)
    }

    private func optionalPart<T: Codable & Sendable>(
        _ name: String, as type: T.Type = T.self, request: @Sendable () async throws -> T?
    ) async throws -> T? {
        let stale = stale
        return try await repository.offline.fetchOptional(.browse, key: key(name), as: type, onFallback: { stale.raise() }, request: request)
    }

    private func assets() async throws -> ShopAssetsDTO? {
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await optionalPart("assets") { try await api.assets(shop: shop, objectId: objectId) }
    }

    func listing() async throws -> (assets: Result<ShopAssetsDTO?, any Error>, store: Result<SteamAppDetailsDTO?, any Error>) {
        let assets = try await attemptResult { try await self.assets() }
        if case let .failure(error) = assets, error.isAdultContentHidden { throw error }
        let isListed = if case .success(.some) = assets { true } else { false }
        let store = try await attemptResult { try await self.steamStore(followsMarks: !isListed && self.showsAdultGames != true) }
        if case let .failure(error) = store, error.isAdultContentHidden { throw error }
        return (assets, store)
    }

    private static let steamAdultContent: Set = [3, 4]

    private func steamStore(followsMarks: Bool) async throws -> SteamAppDetailsDTO? {
        if shop != "steam" { return nil }
        @Sendable func visible(_ details: SteamAppDetailsDTO?) throws -> SteamAppDetailsDTO? {
            let isAdult = (details?.contentDescriptors?.ids ?? []).contains { Self.steamAdultContent.contains($0) }
            if followsMarks, isAdult { throw AdultContentHiddenError() }
            return details
        }
        let steamLocale = steamLanguage(locale: repository.locale)
        let (steam, objectId) = (repository.steam, objectId)
        return try visible(await optionalPart("steam-\(steamLocale)") {
            try await visible(steam.appDetails(appId: objectId, language: steamLocale)[objectId]?.data)
        })
    }

    func classic() async throws -> ShopDetailsDTO? {
        if shop != LibraryGame.classicsShop { return nil }
        let tag = repository.languageTag
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await optionalPart("shop-details-\(tag)") {
            try await api.shopDetails(shop: shop, objectId: objectId, language: tag)
        }
    }

    func epic() async throws -> EpicShopDetailsDTO? {
        if shop != LibraryGame.epicShop { return nil }
        let tag = repository.languageTag
        let (api, objectId) = (repository.api, objectId)
        return try await optionalPart("epic-details-\(tag)") {
            try await api.epicShopDetails(objectId: objectId, language: tag)
        }
    }

    func stats() async throws -> GameStatsDTO {
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await part("stats") { try await api.stats(shop: shop, objectId: objectId) }
    }

    func howLongToBeat() async throws -> [HowLongToBeatDTO] {
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await optionalPart("hltb") { try await api.howLongToBeat(shop: shop, objectId: objectId) } ?? []
    }

    func achievements() async throws -> [AchievementDTO] {
        let (repository, shop, objectId) = (repository, shop, objectId)
        let language = repository.language
        // Saved with Steam's descriptions merged in, so they survive going offline.
        return try await part("achievements-\(language)") {
            let list = try await repository.api.achievements(shop: shop, objectId: objectId, language: language)
            return try await repository.withSteamHiddenDescriptions(list, shop: shop, objectId: objectId)
        }
    }

    func reviews() async throws -> ReviewsResponseDTO {
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await part("reviews") {
            try await api.reviews(shop: shop, objectId: objectId, sortBy: ReviewSort.mostVoted.apiValue)
        }
    }

    func protonDb() async throws -> ProtonDbRating? {
        if shop != "steam" { return nil }
        let (api, shop, objectId) = (repository.api, shop, objectId)
        let rating = try await attempt {
            try await optionalPart("protondb") { try await api.protonDb(shop: shop, objectId: objectId) }
        }
        return rating?.map { $0.toModel() } ?? nil
    }

    func skus() async throws -> [String] {
        if shop != LibraryGame.classicsShop { return [] }
        let tag = repository.languageTag
        let (api, shop, objectId) = (repository.api, shop, objectId)
        let items = try await attempt {
            try await part("skus-\(tag)") {
                try await api.shopDetailsBatch(request: ShopDetailsBatchRequestDTO(shop: shop, objectIds: [objectId], language: tag))
            }
        }
        return items?.first { $0.objectId == objectId }?.skus ?? []
    }

    func similar() async throws -> [Game] {
        let (api, shop, objectId) = (repository.api, shop, objectId)
        return try await part("similar") { try await api.similar(shop: shop, objectId: objectId) }
            .filter { $0.objectId != objectId }
            .map { $0.toGame() }
    }
}
