import Foundation
import HydraModel

public protocol PendingRemoval: Sendable {
    @discardableResult func undo() -> Bool
    func commit() async -> Bool
}

/// The signed-in user's library; empty when signed out. Edits that return a Bool say whether
/// the API saved them; refused ones are rolled back.
///
/// Port of Android's `LibraryRepository` in core/data/.../repository/Repositories.kt.
public protocol LibraryRepository: Sendable {
    /// Kotlin's `games: Flow`; replays the current list.
    func games() -> AsyncStream<[LibraryGame]>
    /// Kotlin's `collections: Flow`; replays the current list.
    func collections() -> AsyncStream<[GameCollection]>
    func hiddenAdultGames() -> AsyncStream<Int>
    func isInLibrary(gameId: String) -> AsyncStream<Bool>
    func addToLibrary(game: Game) async throws -> Bool
    func removeFromLibrary(gameId: String) async throws -> Bool
    func beginRemove(gameId: String) -> (any PendingRemoval)?
    func toggleFavorite(gameId: String) async throws -> Bool
    /// `CollectionResult.failed` when signed out or the API refused for another reason.
    func createCollection(name: String) async throws -> CollectionResult
    func renameCollection(collectionId: String, name: String) async throws -> CollectionResult
    /// Games stay in the library; they just leave the collection.
    func deleteCollection(collectionId: String) async throws -> Bool
    func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool

    func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool
    func setPinned(gameId: String, pinned: Bool) async throws -> Bool
    func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool
    func moveToHiddenGames(gameId: String) async throws -> Bool
    func hiddenGames() async throws -> [LibraryGame]
    func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool
    /// Sets Hydra's share of the playtime and marks it as manually updated; Steam's share stays.
    func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool
    /// Zeroes Hydra's share of the playtime and clears the manually updated mark.
    func resetPlaytime(gameId: String) async throws -> Bool
    func resetAchievements(gameId: String) async throws -> Bool
    /// SteamGridDB images for `kind`; empty when there are none, nil when they couldn't load.
    func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]?
    /// Uses a SteamGridDB image. Custom artwork syncs for Hydra Cloud subscribers only.
    func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool
    /// Uploads your own image; `mimeType` is image/png, image/jpeg, image/webp or image/gif.
    func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool
    /// Goes back to the store artwork.
    func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool
    /// Reloads from the API; false when it couldn't be reached.
    func sync() async throws -> Bool
}
