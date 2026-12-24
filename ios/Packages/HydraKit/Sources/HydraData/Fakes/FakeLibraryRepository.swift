import Foundation
import HydraModel
import Synchronization

/// In-memory `LibraryRepository` seeded with a few games and collections. Edits succeed and show up
/// on `games()`/`collections()`. Edits to a game that isn't in the library return false.
public final class FakeLibraryRepository: LibraryRepository {
    private let library: ValueBroadcast<[LibraryGame]>
    private let collectionList: ValueBroadcast<[GameCollection]>
    private let hidden: ValueBroadcast<[LibraryGame]>
    private let artworkChoices: [ArtworkOption]

    private let faults: FakeFaults
    private let pendingRemovals = Mutex<[String: Removal]>([:])

    public init(
        games: [LibraryGame] = FakeData.libraryGames,
        collections: [GameCollection] = FakeData.collections,
        hiddenGames: [LibraryGame] = [],
        artworkOptions: [ArtworkOption] = [
            ArtworkOption(id: 1, url: "https://cdn2.steamgriddb.com/grid/1.png", thumbnailUrl: "https://cdn2.steamgriddb.com/thumb/1.png"),
        ],
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        library = ValueBroadcast(games)
        collectionList = ValueBroadcast(collections)
        hidden = ValueBroadcast(hiddenGames)
        artworkChoices = artworkOptions
    }

    public func games() -> AsyncStream<[LibraryGame]> { faults.stream(.library, library.stream()) }
    public func collections() -> AsyncStream<[GameCollection]> { faults.stream(.library, collectionList.stream()) }

    public func isInLibrary(gameId: String) -> AsyncStream<Bool> {
        faults.stream(.library, library.stream { games in games.contains { $0.includes(gameId: gameId) } })
    }

    public func addToLibrary(game: Game) async throws -> Bool {
        try await faults.check(.library)
        if pendingRemovals.withLock({ $0[game.id] })?.undo() == true { return true }
        if library.value.contains(where: { $0.includes(gameId: game.id) }) { return true }
        library.update { $0.append(LibraryGame(game: game, playtimeMinutes: 0, lastPlayedAt: nil, achievementsUnlocked: 0, achievementsTotal: 0, isFavorite: false, collectionIds: [])) }
        return true
    }

    public func removeFromLibrary(gameId: String) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { _ in nil }
    }

    public func beginRemove(gameId: String) -> (any PendingRemoval)? {
        guard let entry = library.value.first(where: { $0.includes(gameId: gameId) }) else { return nil }
        let removal = Removal(entry: entry, library: self)
        pendingRemovals.withLock { $0[entry.game.id] = removal }
        library.update { $0.removeAll { $0.game.id == entry.game.id } }
        return removal
    }

    private final class Removal: PendingRemoval {
        let entry: LibraryGame
        private let library: FakeLibraryRepository

        init(entry: LibraryGame, library: FakeLibraryRepository) {
            self.entry = entry
            self.library = library
        }

        func undo() -> Bool {
            guard settle() else { return false }
            library.library.update { $0.append(entry) }
            return true
        }

        func commit() async -> Bool {
            if (try? await library.faults.check(.library)) == nil {
                _ = undo()
                return false
            }
            _ = settle()
            return true
        }

        private func settle() -> Bool {
            library.pendingRemovals.withLock { removals in
                guard removals[entry.game.id] === self else { return false }
                removals[entry.game.id] = nil
                return true
            }
        }
    }

    public func toggleFavorite(gameId: String) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.isFavorite.toggle(); return $0 }
    }

    public func createCollection(name: String) async throws -> CollectionResult {
        try await faults.check(.library)
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .failed }
        guard !collectionList.value.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return .nameInUse }
        let collection = GameCollection(id: "c-\(UUID().uuidString.prefix(8))", name: trimmed)
        collectionList.update { $0.append(collection) }
        return .saved(collection: collection)
    }

    public func renameCollection(collectionId: String, name: String) async throws -> CollectionResult {
        try await faults.check(.library)
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard let index = collectionList.value.firstIndex(where: { $0.id == collectionId }), !trimmed.isEmpty else { return .failed }
        let clash = collectionList.value.contains { $0.id != collectionId && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
        guard !clash else { return .nameInUse }
        var renamed = collectionList.value[index]
        renamed.name = trimmed
        collectionList.update { $0[index] = renamed }
        return .saved(collection: renamed)
    }

    public func deleteCollection(collectionId: String) async throws -> Bool {
        try await faults.check(.library)
        guard collectionList.value.contains(where: { $0.id == collectionId }) else { return false }
        collectionList.update { $0.removeAll { $0.id == collectionId } }
        library.update { games in
            for index in games.indices {
                games[index].collectionIds.remove(collectionId)
                games[index].collectionPositions[collectionId] = nil
            }
        }
        return true
    }

    public func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.collectionIds = collectionIds; return $0 }
    }

    public func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool {
        try await faults.check(.library)
        guard collectionList.value.contains(where: { $0.id == collectionId }) else { return false }
        library.update { games in
            for index in games.indices {
                games[index].collectionPositions[collectionId] = gameIds.firstIndex { games[index].includes(gameId: $0) }
            }
        }
        return true
    }

    public func setPinned(gameId: String, pinned: Bool) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.isPinned = pinned; return $0 }
    }

    public func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.isHiddenFromOthers = hidden; return $0 }
    }

    public func moveToHiddenGames(gameId: String) async throws -> Bool {
        try await faults.check(.library, .hiddenGames)
        guard let game = library.value.first(where: { $0.includes(gameId: gameId) }) else { return false }
        library.update { $0.removeAll { $0.includes(gameId: gameId) } }
        hidden.update { $0.append(game) }
        return true
    }

    public func hiddenGames() async throws -> [LibraryGame] { try await faults.check(.library, .hiddenGames); return hidden.value }

    public func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool {
        try await faults.check(.library, .hiddenGames)
        guard hidden.value.contains(where: { $0.game.id == game.game.id }) else { return false }
        hidden.update { $0.removeAll { $0.game.id == game.game.id } }
        library.update { $0.append(game) }
        return true
    }

    public func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) {
            $0.playtimeMinutes = $0.importedPlaytimeMinutes + hydraMinutes
            $0.hasManuallyUpdatedPlaytime = true
            return $0
        }
    }

    public func resetPlaytime(gameId: String) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) {
            $0.playtimeMinutes = $0.importedPlaytimeMinutes
            $0.hasManuallyUpdatedPlaytime = false
            return $0
        }
    }

    public func resetAchievements(gameId: String) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.achievementsUnlocked = 0; return $0 }
    }

    public func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]? { try await faults.check(.library); return artworkChoices }

    public func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.customArtwork = $0.customArtwork.with(kind: kind, url: option.url); return $0 }
    }

    public func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.customArtwork = $0.customArtwork.with(kind: kind, url: "https://cdn.hydralauncher.gg/uploads/\(gameId)-\(kind.rawValue)"); return $0 }
    }

    public func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool {
        try await faults.check(.library)
        return edit(gameId) { $0.customArtwork = $0.customArtwork.with(kind: kind, url: nil); return $0 }
    }

    public func sync() async throws -> Bool { try await faults.check(.library); return true }

    /// Applies `change` to the library entry for `gameId` (nil removes it); false when it isn't there.
    private func edit(_ gameId: String, _ change: (inout LibraryGame) -> LibraryGame?) -> Bool {
        guard let index = library.value.firstIndex(where: { $0.includes(gameId: gameId) }) else { return false }
        library.update { games in
            var game = games[index]
            if let next = change(&game) { games[index] = next } else { games.remove(at: index) }
        }
        return true
    }
}
