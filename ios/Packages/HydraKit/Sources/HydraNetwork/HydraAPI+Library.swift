import Foundation

// Library endpoints of Android's `HydraApi`.

extension HydraAPI {
    /// Without `shop` the API lists steam and epic games. The live API rejects several `shop`
    /// params in one call, so launchbox (classics) takes a call of its own, as on desktop.
    public func myGames(take: Int = 100, skip: Int = 0, shop: String? = nil) async throws -> [LibraryGameDTO] {
        try await client.decode(
            HTTPRequest(.get, "profile/games",
                query: .query(.q("take", take), .q("skip", skip), .q("shop", shop))
            )
        )
    }

    public func changedGames(updatedSince: String, take: Int, cursor: String? = nil, shop: String? = nil) async throws -> LibraryChangesDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/games",
                query: .query(.q("updatedSince", updatedSince), .q("take", take), .q("cursor", cursor), .q("shop", shop))
            )
        )
    }

    /// Body needs `playTimeInMilliseconds` and `lastTimePlayed` present, even as null; see `addGameBody`.
    public func addGame(body: JSONObject) async throws {
        try await client.send(HTTPRequest.json(.post, "profile/games", body: body))
    }

    public func removeGame(shop: String, objectId: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)"))
    }

    public func favoriteGame(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/favorite")
        )
    }

    public func unfavoriteGame(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/unfavorite")
        )
    }

    public func hideGame(shop: String, objectId: String) async throws {
        try await client.send(HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/hide"))
    }

    public func unhideGame(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/hide")
        )
    }

    public func concealGame(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/conceal")
        )
    }

    public func unconcealGame(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/conceal")
        )
    }

    public func hiddenGames(take: Int = 100, skip: Int = 0, shops: [String]) async throws -> [LibraryGameDTO] {
        try await client.decode(
            HTTPRequest(.get, "profile/games/hidden",
                query: .query(.q("take", take), .q("skip", skip)) + shops.map { URLQueryItem(name: "shop", value: $0) }
            )
        )
    }

    public func collections() async throws -> [CollectionDTO] {
        try await client.decode(HTTPRequest(.get, "profile/games/collections"))
    }

    public func createCollection(request: CreateCollectionRequestDTO) async throws -> CollectionDTO {
        try await client.decode(HTTPRequest.json(.post, "profile/games/collections", body: request))
    }

    public func setGameCollections(shop: String, objectId: String, request: SetCollectionsRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/collection", body: request)
        )
    }

    public func renameCollection(id: String, request: CreateCollectionRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.put, "profile/games/collections/\(id.pathSegment)", body: request))
    }

    /// Games stay in the library; only their membership goes.
    public func deleteCollection(id: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/games/collections/\(id.pathSegment)"))
    }

    public func setCollectionOrder(id: String, request: CollectionOrderRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.put, "profile/games/collections/\(id.pathSegment)/order", body: request)
        )
    }

    public func pinGame(shop: String, objectId: String) async throws {
        try await client.send(HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/pin"))
    }

    public func unpinGame(shop: String, objectId: String) async throws {
        try await client.send(HTTPRequest(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/unpin"))
    }

    /// Marks the playtime as manually updated; only `resetPlaytime` clears that.
    public func updatePlaytime(shop: String, objectId: String, request: UpdatePlaytimeRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/playtime", body: request)
        )
    }

    public func resetPlaytime(shop: String, objectId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/playtime")
        )
    }

    /// `remoteId` is the library entry's `id`. Steam achievements aren't affected.
    public func resetAchievements(remoteId: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/games/achievements/\(remoteId.pathSegment)"))
    }

    /// Custom artwork syncs for Hydra Cloud subscribers only.
    public func setArtwork(shop: String, objectId: String, kind: String, request: SetArtworkRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.put, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/artwork/\(kind.pathSegment)", body: request)
        )
    }

    public func deleteArtwork(shop: String, objectId: String, kind: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/artwork/\(kind.pathSegment)")
        )
    }

    public func artworkUploadUrl(
        shop: String,
        objectId: String,
        kind: String,
        request: ArtworkUploadRequestDTO
    ) async throws -> ArtworkUploadUrlDTO {
        try await client.decode(
            HTTPRequest.json(.post, "profile/games/\(shop.pathSegment)/\(objectId.pathSegment)/artwork/\(kind.pathSegment)/upload-url", body: request)
        )
    }
}
