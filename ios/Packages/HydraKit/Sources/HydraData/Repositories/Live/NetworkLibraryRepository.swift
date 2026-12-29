import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Your Hydra library and collections, as the desktop syncs them (`/profile/games`). Empty when
/// signed out. Edits show at once and are rolled back if the API refuses them. The last copy is
/// kept on the device, so the library shows at once and offline.
///
/// `uploadClient` carries no Hydra credentials: artwork uploads go straight to a presigned url.
///
/// Port of Android's `NetworkLibraryRepository`.
public final class NetworkLibraryRepository: LibraryRepository {
    private let api: HydraAPI
    private let session: any SessionRepository
    private let account: AccountRepository
    private let uploadClient: HTTPClient
    private let offline: OfflineStore

    private let gameState = ValueBroadcast<[LibraryGame]>([])
    private let collectionState = ValueBroadcast<[GameCollection]>([])
    private let hiddenAdultGamesState = ValueBroadcast(0)

    /// The pending reload that brings the offline copy up to date after edits.
    private let resync = Mutex<Task<Void, Never>?>(nil)

    private let fullSyncs = Mutex((asked: 0, done: 0))
    private let loading = AsyncLock()
    private let synced = Mutex(SyncedLibrary())

    /// How long after the last saved edit the library reloads. Android's `resyncDelayMillis`.
    private let resyncDelay: Duration

    private let accountGeneration = Mutex(0)
    private let pendingRemovals = Mutex<[String: Removal]>([:])
    private let observation = Mutex<Task<Void, Never>?>(nil)

    /// Follows the session for as long as the repository lives, like Android's `@Singleton` in the
    /// application scope.
    public init(
        api: HydraAPI,
        session: any SessionRepository,
        account: AccountRepository,
        uploadClient: HTTPClient,
        offline: OfflineStore,
        network: any NetworkMonitor,
        resyncDelay: Duration = .milliseconds(5_000)
    ) {
        self.api = api
        self.session = session
        self.account = account
        self.uploadClient = uploadClient
        self.offline = offline
        self.resyncDelay = resyncDelay
        let task = Task { [self] in
            await StreamCombiner.latest(session.signedIn, account.showsAdultGames, transform: { ($0, $1) }).collectLatest { signedIn, showsAdultGames in
                self.accountGeneration.withLock { $0 += 1 }
                self.cancelResync()
                self.synced.withLock { $0 = SyncedLibrary() }
                self.pendingRemovals.withLock { $0.removeAll() }
                self.gameState.send([])
                self.collectionState.send([])
                self.hiddenAdultGamesState.send(0)
                if !signedIn || showsAdultGames == nil { return }
                await self.restore()
                _ = try? await self.load()
                await network.whenBackOnline { _ = try? await self.load() }
            }
        }
        observation.withLock { $0 = task }
    }

    // MARK: Streams

    public func games() -> AsyncStream<[LibraryGame]> { gameState.stream() }

    public func collections() -> AsyncStream<[GameCollection]> { collectionState.stream() }

    public func hiddenAdultGames() -> AsyncStream<Int> { hiddenAdultGamesState.stream() }

    public func isInLibrary(gameId: String) -> AsyncStream<Bool> {
        let games = gameState
        return AsyncStream { continuation in
            let task = Task {
                var last: Bool?
                for await list in games.stream() {
                    let present = list.contains { $0.includes(gameId: gameId) }
                    if present != last {
                        last = present
                        continuation.yield(present)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Library

    public func addToLibrary(game: Game) async throws -> Bool {
        if !session.currentSignedIn { return false }
        let requested = currentGeneration
        while let removal = pendingRemoval(of: game.id) {
            if removal.undo() { return true }
            _ = await removal.commit()
        }
        if requested != currentGeneration { return false }
        if gameState.value.contains(where: { $0.includes(gameId: game.id) }) { return true }
        let entry = LibraryGame(
            game: game,
            playtimeMinutes: 0,
            lastPlayedAt: nil,
            achievementsUnlocked: 0,
            achievementsTotal: 0,
            isFavorite: false,
            collectionIds: [],
            // Known for classics added from search or their page, so the console badge and filter show at once.
            platform: game.platform,
            defaultArtwork: LibraryArtwork(cover: game.coverUrl, hero: game.heroUrl, logo: game.logoUrl, icon: game.iconUrl)
        )
        let generation = currentGeneration
        gameState.update { $0.append(entry) }
        return try await detached { [self] in
            let added = try await attempt { try await api.addGame(body: HydraAPI.addGameBody(shop: game.shop, objectId: game.objectId)) } != nil
            if generation != currentGeneration { return added }
            if added {
                resyncSoon()
            } else {
                gameState.update { games in games.removeAll { $0.game.id == game.id } }
            }
            return added
        }
    }

    public func removeFromLibrary(gameId: String) async throws -> Bool {
        guard let removal = beginRemove(gameId: gameId) else { return false }
        let saved = await removal.commit()
        try Task.checkCancellation()
        return saved
    }

    public func beginRemove(gameId: String) -> (any PendingRemoval)? {
        guard let entry = find(gameId) else { return nil }
        let removal = Removal(entry: entry, generation: currentGeneration, library: self)
        pendingRemovals.withLock { $0[entry.game.id] = removal }
        gameState.update { games in games.removeAll { $0.game.id == entry.game.id } }
        return removal
    }

    private final class Removal: PendingRemoval {
        private enum Progress {
            case pending
            case undone
            case committing(Task<Bool, Never>)
        }

        let entry: LibraryGame
        let generation: Int
        private let library: NetworkLibraryRepository
        private let progress = Mutex(Progress.pending)

        init(entry: LibraryGame, generation: Int, library: NetworkLibraryRepository) {
            self.entry = entry
            self.generation = generation
            self.library = library
        }

        func undo() -> Bool {
            let undone = progress.withLock { progress in
                guard case .pending = progress else { return false }
                progress = .undone
                return true
            }
            guard undone, library.settle(self) else { return false }
            library.putBack(entry)
            return true
        }

        func commit() async -> Bool {
            let task = progress.withLock { progress -> Task<Bool, Never>? in
                switch progress {
                case .undone:
                    return nil
                case let .committing(task):
                    return task
                case .pending:
                    let task = Task { await library.finish(self) }
                    progress = .committing(task)
                    return task
                }
            }
            return await task?.value ?? true
        }
    }

    private func finish(_ removal: Removal) async -> Bool {
        guard removal.generation == currentGeneration else { return true }
        let entry = removal.entry
        let saved = (try? await forEachCopy(entry) { [api] shop, objectId in try await api.removeGame(shop: shop, objectId: objectId) }) ?? false
        guard settle(removal) else { return saved }
        if saved {
            resyncSoon()
        } else {
            putBack(entry)
            if entry.memberIds.count > 1 { launchReload() }
        }
        return saved
    }

    private func pendingRemoval(of gameId: String) -> Removal? {
        pendingRemovals.withLock { $0.values.first { $0.entry.includes(gameId: gameId) } }
    }

    private func settle(_ removal: Removal) -> Bool {
        pendingRemovals.withLock { removals in
            let id = removal.entry.game.id
            guard removals[id] === removal else { return false }
            removals[id] = nil
            return true
        }
    }

    private func putBack(_ entry: LibraryGame) {
        gameState.update { games in
            if !games.contains(where: { $0.game.id == entry.game.id }) { games.append(entry) }
        }
    }

    public func toggleFavorite(gameId: String) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        let favorite = !entry.isFavorite
        return try await saveForEveryCopy(entry, { var game = $0; game.isFavorite = favorite; return game }) { [api] shop, objectId in
            if favorite {
                try await api.favoriteGame(shop: shop, objectId: objectId)
            } else {
                try await api.unfavoriteGame(shop: shop, objectId: objectId)
            }
        }
    }

    public func createCollection(name: String) async throws -> CollectionResult {
        if !session.currentSignedIn { return .failed }
        return try await saveCollection {
            let created = try await self.api.createCollection(request: CreateCollectionRequestDTO(name: name.trimmed))
            let collection = GameCollection(id: created.id, name: created.name)
            self.collectionState.update { $0.append(collection) }
            return collection
        }
    }

    public func renameCollection(collectionId: String, name: String) async throws -> CollectionResult {
        if !session.currentSignedIn { return .failed }
        let trimmed = name.trimmed
        return try await saveCollection {
            try await self.api.renameCollection(id: collectionId, request: CreateCollectionRequestDTO(name: trimmed))
            let renamed = GameCollection(id: collectionId, name: trimmed)
            self.collectionState.update { list in list = list.map { $0.id == collectionId ? renamed : $0 } }
            return renamed
        }
    }

    public func deleteCollection(collectionId: String) async throws -> Bool {
        if !session.currentSignedIn { return false }
        let collections = collectionState.value
        let games = gameState.value
        collectionState.update { list in list.removeAll { $0.id == collectionId } }
        gameState.update { list in
            list = list.map { game in
                guard game.collectionIds.contains(collectionId) else { return game }
                var copy = game
                copy.collectionIds.remove(collectionId)
                return copy
            }
        }
        let saved = try await attempt { try await api.deleteCollection(id: collectionId) } != nil
        if saved {
            resyncSoon(everything: true)
        } else {
            collectionState.send(collections)
            gameState.send(games)
        }
        return saved
    }

    public func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        let edited: @Sendable (LibraryGame) -> LibraryGame = { game in
            var copy = game
            copy.collectionIds = collectionIds
            copy.copyCollections = Dictionary(game.memberIds.map { ($0, collectionIds) }, uniquingKeysWith: { _, last in last })
            return copy
        }
        // A set has no order; sorted keeps the request stable.
        let ids = collectionIds.sorted()
        return try await saveForEveryCopy(entry, edited, resyncEverything: true) { [api] shop, objectId in
            try await api.setGameCollections(shop: shop, objectId: objectId, request: SetCollectionsRequestDTO(collectionIds: ids))
        }
    }

    public func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool {
        if !session.currentSignedIn { return false }
        let games = gameState.value
        let ordered = gameIds.compactMap { id in games.first { $0.game.id == id } }
        let copies = ordered.flatMap { entry in
            entry.memberIds.filter { copy in (entry.copyCollections[copy] ?? entry.collectionIds).contains(collectionId) }
        }
        let positions = Dictionary(
            ordered.enumerated().map { ($0.element.game.id, $0.offset) },
            uniquingKeysWith: { _, last in last }
        )
        // Nil values are kept: a game that had no position gets it removed again on rollback.
        let previous: [String: Int?] = Dictionary(
            games.filter { $0.collectionIds.contains(collectionId) }.map { ($0.game.id, $0.collectionPositions[collectionId]) },
            uniquingKeysWith: { _, last in last }
        )
        gameState.update { list in
            list = list.map { game in
                guard game.collectionIds.contains(collectionId) else { return game }
                var copy = game
                copy.collectionPositions[collectionId] = positions[game.game.id]
                return copy
            }
        }
        let request = CollectionOrderRequestDTO(games: copies.map {
            CollectionOrderGameDTO(shop: shopOf($0), objectId: objectIdOf($0))
        })
        let saved = try await attempt { try await api.setCollectionOrder(id: collectionId, request: request) } != nil
        if saved {
            resyncSoon(everything: true)
        } else {
            gameState.update { list in
                list = list.map { game in
                    guard let position = previous[game.game.id] else { return game }
                    var copy = game
                    copy.collectionPositions[collectionId] = position
                    return copy
                }
            }
        }
        return saved
    }

    public func setPinned(gameId: String, pinned: Bool) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        return try await saveForEveryCopy(entry, { var game = $0; game.isPinned = pinned; return game }) { [api] shop, objectId in
            if pinned {
                try await api.pinGame(shop: shop, objectId: objectId)
            } else {
                try await api.unpinGame(shop: shop, objectId: objectId)
            }
        }
    }

    public func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        return try await saveForEveryCopy(entry, { var game = $0; game.isHiddenFromOthers = hidden; return game }) { [api] shop, objectId in
            if hidden {
                try await api.hideGame(shop: shop, objectId: objectId)
            } else {
                try await api.unhideGame(shop: shop, objectId: objectId)
            }
        }
    }

    public func moveToHiddenGames(gameId: String) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        gameState.update { games in games.removeAll { $0.game.id == entry.game.id } }
        let saved = try await forEachCopy(entry) { [api] shop, objectId in try await api.concealGame(shop: shop, objectId: objectId) }
        if saved {
            resyncSoon()
        } else {
            gameState.update { $0.append(entry) }
            if entry.memberIds.count > 1 { launchReload() }
        }
        return saved
    }

    public func hiddenGames() async throws -> [LibraryGame] {
        func all(_ shops: [String]) async throws -> [LibraryGameDTO] {
            var games: [LibraryGameDTO] = []
            while true {
                let page = try await api.hiddenGames(take: Self.pageSize, skip: games.count, shops: shops)
                games += page
                if page.count < Self.pageSize { return games }
            }
        }
        let pc = try await all(["steam", LibraryGame.epicShop])
        let classics = try await attempt { try await all([LibraryGame.classicsShop]) } ?? []
        return (pc + classics).toLibraryGames()
    }

    public func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool {
        let saved = try await forEachCopy(game) { [api] shop, objectId in try await api.unconcealGame(shop: shop, objectId: objectId) }
        if saved { _ = try await load() }
        return saved
    }

    /// Hydra's time on the card's main copy; store time and other copies' Hydra time stay.
    public func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        let minutes = max(hydraMinutes, 0)
        return try await saveEdit(
            entry,
            { game in
                var copy = game
                copy.playtimeMinutes = game.playtimeMinutes - game.hydraPlaytimeMinutes + minutes
                copy.hasManuallyUpdatedPlaytime = true
                return copy
            }
        ) { [api] in
            try await api.updatePlaytime(
                shop: entry.game.shop,
                objectId: entry.game.objectId,
                request: UpdatePlaytimeRequestDTO(playTimeInSeconds: Int64(minutes) * 60)
            )
        }
    }

    public func resetPlaytime(gameId: String) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        return try await saveEdit(
            entry,
            { game in
                var copy = game
                copy.playtimeMinutes = game.importedPlaytimeMinutes
                copy.lastPlayedAt = nil
                copy.hasManuallyUpdatedPlaytime = false
                return copy
            }
        ) { [api] in
            try await api.resetPlaytime(shop: entry.game.shop, objectId: entry.game.objectId)
        }
    }

    public func resetAchievements(gameId: String) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        guard let remoteId = entry.remoteId else { return false }
        if try await attempt({ try await api.resetAchievements(remoteId: remoteId) }) == nil { return false }
        // Steam's and Epic's own achievements survive the reset, so only a reload knows what's left.
        if entry.hasSteamImport || entry.hasEpicImport {
            launchReload()
        } else {
            edit(entry.game.id) { game in
                var copy = game
                copy.achievementsUnlocked = 0
                return copy
            }
        }
        return true
    }

    public func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]? {
        let shop = shopOf(gameId)
        let objectId = objectIdOf(gameId)
        do {
            var filters = kind.filters
            filters["limit"] = "\(Self.artworkPageSize)"
            filters["page"] = "0"
            let list = try await api.gameArtwork(shop: shop, objectId: objectId, kind: kind.path, filters: filters)
            return (list.data ?? []).map { ArtworkOption(id: $0.id, url: $0.url, thumbnailUrl: $0.thumb.flatMap { isVideoURL($0) ? nil : $0 } ?? $0.url) }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError {
            return error.isNotFound ? [] : nil
        } catch {
            return nil
        }
    }

    public func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        return try await saveEdit(entry, { $0.withCustomArtwork(kind, option.url) }) { [api] in
            try await api.setArtwork(
                shop: entry.game.shop,
                objectId: entry.game.objectId,
                kind: kind.path,
                request: SetArtworkRequestDTO(source: "steamgriddb", url: option.url)
            )
        }
    }

    public func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        guard let fileExtension = Self.imageExtensions[mimeType] else { return false }
        if bytes.isEmpty || bytes.count > Self.maxArtworkBytes { return false }
        let imageUrl: String? = try await attempt { [api, uploadClient] in
            let target = try await api.artworkUploadUrl(
                shop: entry.game.shop,
                objectId: entry.game.objectId,
                kind: kind.path,
                request: ArtworkUploadRequestDTO(imageExt: fileExtension, imageLength: Int64(bytes.count))
            )
            try await uploadClient.putPresigned(url: target.presignedUrl, bytes: bytes, mimeType: mimeType)
            try await api.setArtwork(
                shop: entry.game.shop,
                objectId: entry.game.objectId,
                kind: kind.path,
                request: SetArtworkRequestDTO(source: "upload", url: target.imageUrl)
            )
            return target.imageUrl
        }
        guard let imageUrl else { return false }
        edit(entry.game.id) { $0.withCustomArtwork(kind, imageUrl) }
        resyncSoon()
        return true
    }

    public func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool {
        guard let entry = find(gameId) else { return false }
        return try await saveEdit(entry, { $0.withCustomArtwork(kind, nil) }) { [api] in
            try await api.deleteArtwork(shop: entry.game.shop, objectId: entry.game.objectId, kind: kind.path)
        }
    }

    public func sync() async throws -> Bool {
        if !session.currentSignedIn { return false }
        return try await load()
    }

    // MARK: Loading

    /// Shows the saved copy, if any, while the API answers.
    private func restore() async {
        if let games = await offline.read(.account, key: Self.gamesKey, as: [LibraryGameDTO].self) {
            showGames(games)
        }
        if let list = await offline.read(.account, key: Self.collectionsKey, as: [CollectionDTO].self) {
            collectionState.send(list.map { GameCollection(id: $0.id, name: $0.name) })
        }
        if let count = await offline.read(.account, key: OfflineStore.libraryHiddenAdultGamesKey, as: Int.self) {
            hiddenAdultGamesState.send(count)
        }
    }

    private func showHiddenAdultGames(_ count: Int) async {
        hiddenAdultGamesState.send(count)
        await offline.write(.account, key: OfflineStore.libraryHiddenAdultGamesKey, value: count)
    }

    /// False when the API couldn't be reached, even if the saved copy stood in.
    private func load() async throws -> Bool {
        try await loading.withLock { try await loadEverything() }
    }

    private func loadEverything() async throws -> Bool {
        let generation = currentGeneration
        let fresh = Mutex(true)
        let loaded = Mutex(SyncedLibrary())
        let games = try await attempt {
            try await offline.fetch(.account, key: Self.gamesKey, as: [LibraryGameDTO].self, onFallback: { fresh.withLock { $0 = false } }) {
                let library = SyncedLibrary(
                    pc: try await allGames(shop: nil),
                    classics: try await attempt { try await allGames(shop: LibraryGame.classicsShop) } ?? LibrarySlice()
                )
                loaded.withLock { $0 = library }
                return library.games
            }
        }
        guard let games, generation == currentGeneration else { return false }
        showGames(games)
        if fresh.withLock({ $0 }) {
            let library = loaded.withLock { $0 }
            synced.withLock { $0 = library }
            await showHiddenAdultGames(library.hiddenAdultGames)
        }
        let collections = try await attempt {
            try await offline.fetch(.account, key: Self.collectionsKey, as: [CollectionDTO].self) {
                try await api.collections()
            }
        }
        if let collections { collectionState.send(collections.map { GameCollection(id: $0.id, name: $0.name) }) }
        return fresh.withLock { $0 }
    }

    private func loadChanges() async throws -> ChangesResult {
        try await loading.withLock {
            let generation = currentGeneration
            let known = synced.withLock { $0 }
            guard let pc = try await changes(since: known.pc, shop: nil) else { return .mismatch }
            var classics: LibrarySlice?
            if let answer = try await attempt({ try await changes(since: known.classics, shop: LibraryGame.classicsShop) }) {
                guard let answer else { return .mismatch }
                classics = answer
            }
            guard generation == currentGeneration else { return .saved }
            let changed = SyncedLibrary(pc: pc, classics: classics ?? known.classics)
            synced.withLock { $0 = changed }
            if classics == nil { showPcGames(pc.games) } else { showGames(changed.games) }
            await offline.write(.account, key: Self.gamesKey, value: changed.games)
            await showHiddenAdultGames(changed.hiddenAdultGames)
            return classics == nil ? .failed : .saved
        }
    }

    private func showGames(_ games: [LibraryGameDTO]) {
        let cards = games.toLibraryGames()
        gameState.update { shown in
            let removing = pendingRemovals.withLock { Set($0.keys) }
            shown = cards.filter { !removing.contains($0.game.id) }
        }
    }

    private func showPcGames(_ games: [LibraryGameDTO]) {
        let cards = games.toLibraryGames()
        gameState.update { shown in
            let removing = pendingRemovals.withLock { Set($0.keys) }
            shown = cards.filter { !removing.contains($0.game.id) } + shown.filter(\.game.isClassic)
        }
    }

    private func allGames(shop: String?) async throws -> LibrarySlice {
        if let slice = try await changes(since: LibrarySlice(), shop: shop) { return slice }
        return LibrarySlice(games: try await pagedGames(shop: shop))
    }

    private func changes(since known: LibrarySlice, shop: String?) async throws -> LibrarySlice? {
        var games = known.games
        var cursor: String?
        while true {
            let page = try await api.changedGames(updatedSince: known.syncedAt, take: Self.changesPageSize, cursor: cursor, shop: shop)
            let changed = Set(page.games.map(\.gameId) + page.removed.map { Game.id(shop: $0.shop, objectId: $0.objectId) })
            games.removeAll { changed.contains($0.gameId) }
            games += page.games
            cursor = page.nextCursor
            if cursor == nil {
                guard games.count == page.total else { return nil }
                return LibrarySlice(games: games, syncedAt: page.syncedAt, hiddenAdultGames: page.hiddenAdultGames ?? 0)
            }
        }
    }

    private func pagedGames(shop: String?) async throws -> [LibraryGameDTO] {
        var games: [LibraryGameDTO] = []
        while true {
            let page = try await api.myGames(take: Self.pageSize, skip: games.count, shop: shop)
            games += page
            if page.count < Self.pageSize { return games }
        }
    }

    private func cancelResync() {
        resync.withLock { current in
            let previous = current
            current = nil
            return previous
        }?.cancel()
    }

    private func launchReload() {
        Task { _ = try? await load() }
    }

    private func syncEdits() async throws -> Bool {
        let (asked, done) = fullSyncs.withLock { $0 }
        if asked == done {
            let result = try await attempt { try await loadChanges() } ?? .failed
            if result != .mismatch { return result == .saved }
        }
        let loaded = try await load()
        if loaded { fullSyncs.withLock { $0.done = max($0.done, asked) } }
        return loaded
    }

    /// Reloads shortly after the last saved edit, so the offline copy has it too.
    private func resyncSoon(everything: Bool = false) {
        if everything { fullSyncs.withLock { $0.asked += 1 } }
        let next = Task { [self, resyncDelay] in
            do {
                for attemptNumber in 1...Self.resyncAttempts {
                    try await Task.sleep(for: resyncDelay * attemptNumber)
                    if try await syncEdits() { return }
                }
            } catch {
                return
            }
        }
        resync.withLock { current in
            let previous = current
            current = next
            return previous
        }?.cancel()
    }

    // MARK: Editing

    private var currentGeneration: Int { accountGeneration.withLock { $0 } }

    /// Runs `work` in a task of the repository's own, as Android's `scope.async { }.await()`: a
    /// caller that goes away mid-edit doesn't leave the optimistic state half-resolved.
    private func detached(_ work: @escaping @Sendable () async throws -> Bool) async throws -> Bool {
        let task = Task { try await work() }
        let result = try await task.value
        try Task.checkCancellation()
        return result
    }

    /// The card standing for `gameId`, which may be one of the store copies merged into it.
    private func find(_ gameId: String) -> LibraryGame? {
        gameState.value.first { $0.includes(gameId: gameId) }
    }

    /// Sends `request` for every store copy `entry` stands for; true only when all of them saved.
    private func forEachCopy(
        _ entry: LibraryGame,
        _ request: @escaping @Sendable (_ shop: String, _ objectId: String) async throws -> Void
    ) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for id in entry.memberIds {
                group.addTask { try await attempt { try await request(shopOf(id), objectIdOf(id)) } != nil }
            }
            var all = true
            for try await saved in group where !saved { all = false }
            return all
        }
    }

    /// `saveEdit` for edits that belong to the whole game, sent to each store copy as the desktop
    /// does. If any copy refuses, the card goes back and a reload shows what the others kept.
    private func saveForEveryCopy(
        _ entry: LibraryGame,
        _ transform: @Sendable (LibraryGame) -> LibraryGame,
        resyncEverything: Bool = false,
        _ request: @escaping @Sendable (_ shop: String, _ objectId: String) async throws -> Void
    ) async throws -> Bool {
        edit(entry.game.id, transform)
        let saved = try await forEachCopy(entry, request)
        if saved {
            resyncSoon(everything: resyncEverything)
        } else {
            edit(entry.game.id) { _ in entry }
            if entry.memberIds.count > 1 { launchReload() }
        }
        return saved
    }

    /// Applies `transform` at once, then keeps it only if `request` succeeds.
    private func saveEdit(
        _ entry: LibraryGame,
        _ transform: @Sendable (LibraryGame) -> LibraryGame,
        _ request: () async throws -> Void
    ) async throws -> Bool {
        edit(entry.game.id, transform)
        let saved = try await attempt { try await request() } != nil
        if saved { resyncSoon() } else { edit(entry.game.id) { _ in entry } }
        return saved
    }

    /// Maps the API's collection error codes, which arrive in the error body.
    private func saveCollection(_ save: () async throws -> GameCollection) async throws -> CollectionResult {
        do {
            let collection = try await save()
            resyncSoon(everything: true)
            return .saved(collection: collection)
        } catch is CancellationError {
            throw CancellationError()
        } catch let APIError.http(_, body, _) {
            let text = String(decoding: body, as: UTF8.self)
            if text.contains("collection-name-already-in-use") { return .nameInUse }
            if text.contains("collection-limit-reached") { return .limitReached }
            return .failed
        } catch {
            return .failed
        }
    }

    private func edit(_ gameId: String, _ transform: (LibraryGame) -> LibraryGame) {
        gameState.update { games in
            games = games.map { $0.game.id == gameId ? transform($0) : $0 }
        }
    }

    // MARK: Constants

    /// The API's largest page.
    private static let pageSize = 100
    private static let changesPageSize = 1_000
    private static let resyncAttempts = 3
    private static let artworkPageSize = 50

    private static let gamesKey = OfflineStore.libraryGamesKey
    private static let collectionsKey = OfflineStore.libraryCollectionsKey

    /// The desktop's upload limit.
    private static let maxArtworkBytes = 20 * 1024 * 1024

    private static let imageExtensions = [
        "image/png": "png",
        "image/jpeg": "jpg",
        "image/webp": "webp",
        "image/gif": "gif",
    ]
}

private enum ChangesResult {
    case saved, failed, mismatch
}

private struct LibrarySlice: Sendable {
    var games: [LibraryGameDTO] = []
    var syncedAt = "1970-01-01T00:00:00.000Z"
    var hiddenAdultGames = 0
}

private struct SyncedLibrary: Sendable {
    var pc = LibrarySlice()
    var classics = LibrarySlice()

    var games: [LibraryGameDTO] { pc.games + classics.games }
    var hiddenAdultGames: Int { pc.hiddenAdultGames + classics.hiddenAdultGames }
}

private extension LibraryGameDTO {
    var gameId: String { Game.id(shop: shop, objectId: objectId) }
}

private func shopOf(_ id: String) -> String { id.substringBefore(":") }

private func isVideoURL(_ url: String) -> Bool {
    let path = url.substringBefore("?").lowercased()
    return path.hasSuffix(".webm") || path.hasSuffix(".mp4")
}

/// Kotlin's `substringAfter(':')`: the whole string when it has no colon.
private func objectIdOf(_ id: String) -> String {
    guard let colon = id.firstIndex(of: ":") else { return id }
    return String(id[id.index(after: colon)...])
}

private extension LibraryGame {
    func withCustomArtwork(_ kind: ArtworkKind, _ url: String?) -> LibraryGame {
        var copy = self
        let custom = customArtwork.with(kind: kind, url: url)
        copy.customArtwork = custom
        copy.game = game.withArtwork(defaults: defaultArtwork, custom: custom)
        return copy
    }
}

private extension ArtworkKind {
    /// SteamGridDB's name for each kind, in the API's paths.
    var path: String {
        switch self {
        case .cover: "grids"
        case .hero: "heroes"
        case .logo: "logos"
        case .icon: "icons"
        }
    }

    /// The desktop's SteamGridDB filters: no NSFW, portrait covers only.
    var filters: [String: String] {
        switch self {
        case .cover:
            [
                "nsfw": "false",
                "dimensions": "600x900,342x482,660x930",
                "mimes": "image/png,image/jpeg,image/webp",
            ]
        case .hero: ["nsfw": "false", "mimes": "image/png,image/jpeg,image/webp"]
        case .logo: ["nsfw": "false", "mimes": "image/png,image/webp"]
        case .icon: ["nsfw": "false", "mimes": "image/png,image/vnd.microsoft.icon"]
        }
    }
}
