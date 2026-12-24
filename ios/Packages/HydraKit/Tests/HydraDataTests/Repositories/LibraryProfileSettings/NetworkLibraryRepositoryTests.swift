import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// The library cases of Android's `AccountRepositoriesTest`, plus optimistic updates and offline.
@Suite struct NetworkLibraryRepositoryTests {
    private let table = RouteTable()
    private let session = TestSession(signedIn: true)
    private let network = TestNetwork()
    private let offline = testOfflineStore()

    private func library(
        session: TestSession? = nil,
        api: HydraAPI? = nil,
        network: TestNetwork? = nil,
        resyncDelay: Duration = .seconds(60)
    ) -> NetworkLibraryRepository {
        NetworkLibraryRepository(
            api: api ?? table.api,
            session: session ?? self.session,
            uploadClient: table.client,
            offline: offline.store,
            network: network ?? self.network,
            resyncDelay: resyncDelay
        )
    }

    private func game(_ objectId: String, shop: String = "steam", favorite: Bool = false) -> String {
        """
        {"objectId":"\(objectId)","shop":"\(shop)","source":"hydra","title":"Game \(objectId)","playTimeInSeconds":7260,
         "lastTimePlayed":"2026-09-01T10:00:00.000Z","achievementCount":40,"unlockedAchievementCount":12,
         "isFavorite":\(favorite),"collectionIds":["Col00001"]}
        """
    }

    private func loaded(_ library: NetworkLibraryRepository) async throws -> [LibraryGame] {
        try await firstValue(of: library.games()) { !$0.isEmpty }
    }

    private func current(_ library: NetworkLibraryRepository) async -> [LibraryGame] {
        await library.games().first(where: { _ in true }) ?? []
    }

    private func waitForCollectionsRequest() async throws {
        try await waitUntil { !table.sent("GET", "/profile/games/collections").isEmpty }
    }

    @Test func libraryLoadsEveryPageAndMapsEntries() async throws {
        let steamImport = """
        {"id":"Rem00009","objectId":"9","shop":"steam","title":"Imported","hasActiveSteamImport":true,
         "isPinned":true,"hasManuallyUpdatedPlaytime":true,"playTimeInSeconds":999999,
         "runtimeByPlatform":{"hydra":3600,"steam":7200},"customLibraryImageUrl":"https://img/custom.png",
         "coverImageUrl":"https://img/cover.png"}
        """
        let classic = #"{"objectId":"77","shop":"launchbox","title":"Patapon","platform":"Sony PSP"}"#
        table["GET /profile/games"] = .json("[" + (1...3).map { game("\($0)") }.joined(separator: ",") + "," + steamImport + "]")
        table["GET /profile/games?shop=launchbox"] = .json("[\(classic)]")
        table["GET /profile/games/collections"] = .json(#"[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]"#)
        let library = library()

        let games = try await firstValue(of: library.games()) { $0.count == 5 }

        let first = games[0]
        #expect(first.game.id == "steam:1")
        #expect(first.playtimeMinutes == 121)
        #expect(first.achievementsUnlocked == 12)
        #expect(first.collectionIds == ["Col00001"])
        #expect(!(first.hasSteamImport || first.isClassic || first.isPinned))
        let imported = games[3]
        // The per-platform split replaces playTimeInSeconds, like the desktop.
        #expect(imported.playtimeMinutes == 180)
        #expect(imported.steamPlaytimeMinutes == 120)
        #expect(imported.hydraPlaytimeMinutes == 60)
        #expect(imported.hasSteamImport && imported.isPinned && imported.hasManuallyUpdatedPlaytime)
        #expect(imported.remoteId == "Rem00009")
        #expect(imported.game.coverUrl == "https://img/custom.png")
        #expect(imported.defaultArtwork.cover == "https://img/cover.png")
        let patapon = games[4]
        #expect(patapon.isClassic)
        #expect(patapon.platform == "Sony PSP")
        let collections = try await firstValue(of: library.collections()) { !$0.isEmpty }
        #expect(collections.map(\.name) == ["Soulslikes"])
        // Classics (launchbox) are only listed when asked for, one shop per call.
        #expect(Set(table.sent("GET", "/profile/games").map { $0.query("shop") }) == [nil, "launchbox"])
    }

    @Test func aFullPageAsksForTheNextOne() async throws {
        let page = (0..<100).map { game("\($0)") }.joined(separator: ",")
        table.on("GET /profile/games") { $0.query("skip") == "0" ? .json("[\(page)]") : .json("[]") }
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        _ = try await loaded(library)
        try await waitUntil { table.sent("GET", "/profile/games").contains { $0.query("skip") == "100" } }
        #expect(table.sent("GET", "/profile/games").first?.query("take") == "100")
    }

    @Test func addingSendsTheKeysTheApiRequiresEvenWhenNull() async throws {
        table["GET /profile/games"] = .json("[]")
        table["POST /profile/games"] = .empty
        let library = library()
        // Collections load last; after that the initial (empty) library can't overwrite the add.
        try await waitForCollectionsRequest()

        let added = try await library.addToLibrary(game: Game(id: "steam:400", title: "Portal", coverUrl: ""))

        #expect(added)
        #expect(await current(library).map(\.game.id) == ["steam:400"])
        let body = try #require(table.sent("POST", "/profile/games").single?.json)
        #expect(body["objectId"] as? String == "400")
        #expect(body["shop"] as? String == "steam")
        #expect(body["playTimeInMilliseconds"] as? Int == 0)
        #expect(body["lastTimePlayed"] is NSNull)
    }

    @Test func addingAGameAlreadyThereIsANoOpAndSignedOutNeverAdds() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        _ = try await loaded(library)

        #expect(try await library.addToLibrary(game: Game(id: "steam:1", title: "One", coverUrl: "")))
        #expect(table.sent("POST", "/profile/games").isEmpty)

        let signedOut = self.library(session: TestSession(signedIn: false))
        #expect(try await signedOut.addToLibrary(game: Game(id: "steam:2", title: "Two", coverUrl: "")) == false)
        #expect(table.sent("POST", "/profile/games").isEmpty)
    }

    @Test func anAddedGameCarriesItsStoreArtworkAndConsole() async throws {
        table["GET /profile/games"] = .json("[]")
        table["POST /profile/games"] = .empty
        let library = library()
        try await waitForCollectionsRequest()

        let classic = Game(id: "launchbox:5", title: "Okami", coverUrl: "c", heroUrl: "h", logoUrl: "l", iconUrl: "i", platform: "Sony Playstation 2")
        _ = try await library.addToLibrary(game: classic)

        let entry = try #require(await current(library).first)
        #expect(entry.platform == "Sony Playstation 2")
        #expect(entry.defaultArtwork == LibraryArtwork(cover: "c", hero: "h", logo: "l", icon: "i"))
        #expect(await library.isInLibrary(gameId: "launchbox:5").first(where: { _ in true }) == true)
    }

    @Test func refusedEditsAreRolledBack() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/favorite"] = .json(#"{"message":"boom"}"#, code: 500)
        table["POST /profile/games"] = .json(#"{"message":"boom"}"#, code: 500)
        let library = library()
        _ = try await loaded(library)

        #expect(try await library.toggleFavorite(gameId: "steam:1") == false)
        #expect(try await library.addToLibrary(game: Game(id: "steam:2", title: "Two", coverUrl: "")) == false)

        let games = await current(library)
        #expect(!games.single!.isFavorite)
        #expect(games.map(\.game.id) == ["steam:1"])
    }

    @Test func anEditShowsBeforeTheApiAnswers() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table.on("PUT /profile/games/steam/1/favorite") { _ in
            Thread.sleep(forTimeInterval: 0.5)
            return .empty
        }
        let library = library()
        _ = try await loaded(library)

        let saving = Task { try await library.toggleFavorite(gameId: "steam:1") }
        // The card flips while the request is still in flight.
        let shown = try await firstValue(of: library.games()) { $0.first?.isFavorite == true }
        #expect(shown.first?.isFavorite == true)
        #expect(try await saving.value)
    }

    @Test func removingDropsTheCardAndARefusedRemovalPutsItBack() async throws {
        table["GET /profile/games"] = .json("[\(game("1")),\(game("2"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["DELETE /profile/games/steam/1"] = .empty
        table["DELETE /profile/games/steam/2"] = .json("{}", code: 500)
        let library = library()
        _ = try await firstValue(of: library.games()) { $0.count == 2 }

        #expect(try await library.removeFromLibrary(gameId: "steam:1"))
        #expect(await current(library).map(\.game.id) == ["steam:2"])
        #expect(try await library.removeFromLibrary(gameId: "steam:2") == false)
        #expect(await current(library).map(\.game.id) == ["steam:2"])
        #expect(try await library.removeFromLibrary(gameId: "steam:404") == false)
    }

    @Test func aRemovalSendsNothingUntilItIsCommitted() async throws {
        let library = try await libraryOfTwo()
        let removal = try #require(library.beginRemove(gameId: "steam:1"))
        #expect(await current(library).map(\.game.id) == ["steam:2"])

        #expect(try await library.sync())
        #expect(await current(library).map(\.game.id) == ["steam:2"])

        #expect(removal.undo())
        #expect(!removal.undo())
        #expect(await current(library).map(\.game.id).sorted() == ["steam:1", "steam:2"])
        #expect(await removal.commit())
        #expect(table.sent("DELETE", "/profile/games/steam/1").isEmpty)
    }

    @Test func aCommittedRemovalCannotBeUndoneAndIsSentOnce() async throws {
        let library = try await libraryOfTwo()
        table["DELETE /profile/games/steam/1"] = .empty
        let removal = try #require(library.beginRemove(gameId: "steam:1"))
        #expect(await removal.commit())
        #expect(await removal.commit())
        #expect(!removal.undo())
        #expect(table.sent("DELETE", "/profile/games/steam/1").count == 1)
        #expect(await current(library).map(\.game.id) == ["steam:2"])
    }

    @Test func addingAGameBackUndoesItsPendingRemoval() async throws {
        let library = try await libraryOfTwo()
        let entry = try #require(await current(library).first { $0.game.id == "steam:1" })
        let removal = try #require(library.beginRemove(gameId: "steam:1"))
        #expect(try await library.addToLibrary(game: entry.game))
        #expect(await current(library).contains(entry))
        #expect(await removal.commit())
        #expect(table.sent("POST", "/profile/games").isEmpty)
        #expect(table.sent("DELETE", "/profile/games/steam/1").isEmpty)
    }

    @Test func addingAGameBackWaitsForARunningRemoval() async throws {
        let removalTime: TimeInterval = 0.4
        let whileRemoving: Duration = .milliseconds(150)
        let library = try await libraryOfTwo()
        table.on("DELETE /profile/games/steam/1") { _ in
            Thread.sleep(forTimeInterval: removalTime)
            return .empty
        }
        table["POST /profile/games"] = .empty
        let entry = try #require(await current(library).first { $0.game.id == "steam:1" })
        let removal = try #require(library.beginRemove(gameId: "steam:1"))
        async let removed = removal.commit()
        try await waitUntil { !table.sent("DELETE", "/profile/games/steam/1").isEmpty }
        async let added = library.addToLibrary(game: entry.game)
        try await Task.sleep(for: whileRemoving)
        #expect(await current(library).map(\.game.id) == ["steam:2"])
        #expect(await removed)
        #expect(try await added)
        #expect(table.sent("POST", "/profile/games").count == 1)
        #expect(await current(library).map(\.game.id).sorted() == ["steam:1", "steam:2"])
    }

    private func libraryOfTwo() async throws -> NetworkLibraryRepository {
        table["GET /profile/games"] = .json("[\(game("1")),\(game("2"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["GET /profile/games/collections"] = .json("[]")
        let library = library()
        _ = try await firstValue(of: library.games()) { $0.count == 2 }
        return library
    }

    @Test func createdCollectionIsReturned() async throws {
        table["GET /profile/games"] = .json("[]")
        table["POST /profile/games/collections"] = .json(#"{"id":"Col00002","name":"Roguelikes","gamesCount":0}"#)
        let library = library()
        try await waitForCollectionsRequest()

        let created = try await library.createCollection(name: " Roguelikes ")

        #expect(created == .saved(collection: GameCollection(id: "Col00002", name: "Roguelikes")))
        let names = try await firstValue(of: library.collections()) { !$0.isEmpty }.map(\.name)
        #expect(names == ["Roguelikes"])
        #expect(table.sent("POST", "/profile/games/collections").single?.json["name"] as? String == "Roguelikes")

        table["POST /profile/games/collections"] = .json(#"{"message":"boom"}"#, code: 500)
        #expect(try await library.createCollection(name: "Metroidvanias") == .failed)
        table["POST /profile/games/collections"] = .json(#"{"message":"game/collection-limit-reached"}"#, code: 400)
        #expect(try await library.createCollection(name: "Metroidvanias") == .limitReached)
        table["POST /profile/games/collections"] = .json(#"{"message":"game/collection-name-already-in-use"}"#, code: 409)
        #expect(try await library.createCollection(name: "roguelikes") == .nameInUse)
    }

    @Test func collectionsCanBeRenamedAndDeleted() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["GET /profile/games/collections"] = .json(#"[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]"#)
        table["PUT /profile/games/collections/Col00001"] = .empty
        table["DELETE /profile/games/collections/Col00001"] = .json(#"{"message":"boom"}"#, code: 500)
        let library = library()
        _ = try await firstValue(of: library.collections()) { !$0.isEmpty }
        _ = try await loaded(library)

        let renamed = try await library.renameCollection(collectionId: "Col00001", name: " Metroidvanias ")

        #expect(renamed == .saved(collection: GameCollection(id: "Col00001", name: "Metroidvanias")))
        #expect(table.sent("PUT", "/profile/games/collections/Col00001").single?.json["name"] as? String == "Metroidvanias")
        #expect(await library.collections().first(where: { _ in true })?.map(\.name) == ["Metroidvanias"])

        // A refused delete puts the collection and the games' membership back.
        #expect(try await library.deleteCollection(collectionId: "Col00001") == false)
        #expect(await current(library).single?.collectionIds == ["Col00001"])
        #expect(await library.collections().first(where: { _ in true })?.count == 1)

        table["DELETE /profile/games/collections/Col00001"] = .empty
        #expect(try await library.deleteCollection(collectionId: "Col00001"))
        #expect(await library.collections().first(where: { _ in true })?.isEmpty == true)
        #expect(await current(library).single?.collectionIds.isEmpty == true)
    }

    @Test func pinPlaytimeAndAchievementEditsReachTheApi() async throws {
        table["GET /profile/games"] = .json(
            """
            [{"id":"Rem00001","objectId":"1","shop":"steam","title":"One","hasActiveSteamImport":false,
              "runtimeByPlatform":{"hydra":6000,"steam":1200},"achievementCount":10,"unlockedAchievementCount":4}]
            """
        )
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/pin"] = .json(#"{"pinnedDate":"2026-09-29T10:00:00.000Z"}"#)
        table["PUT /profile/games/steam/1/playtime"] = .empty
        table["DELETE /profile/games/steam/1/playtime"] = .empty
        table["DELETE /profile/games/achievements/Rem00001"] = .empty
        let library = library()
        _ = try await loaded(library)

        #expect(try await library.setPinned(gameId: "steam:1", pinned: true))
        #expect(await current(library).single?.isPinned == true)

        #expect(try await library.updatePlaytime(gameId: "steam:1", hydraMinutes: 150))
        #expect(table.sent("PUT", "/profile/games/steam/1/playtime").single?.json["playTimeInSeconds"] as? Int == 9000)
        var entry = try #require(await current(library).single)
        // Steam's 20 minutes stay on top of the new Hydra time.
        #expect(entry.playtimeMinutes == 170)
        #expect(entry.hasManuallyUpdatedPlaytime)

        #expect(try await library.resetPlaytime(gameId: "steam:1"))
        entry = try #require(await current(library).single)
        #expect(entry.playtimeMinutes == 20)
        #expect(!entry.hasManuallyUpdatedPlaytime)

        #expect(try await library.resetAchievements(gameId: "steam:1"))
        #expect(await current(library).single?.achievementsUnlocked == 0)
        #expect(table.sent("DELETE", "/profile/games/achievements/Rem00001").count == 1)

        // Refused: the pin comes back on.
        table["PUT /profile/games/steam/1/unpin"] = .json(#"{"message":"boom"}"#, code: 500)
        #expect(try await library.setPinned(gameId: "steam:1", pinned: false) == false)
        #expect(await current(library).single?.isPinned == true)
    }

    @Test func negativePlaytimeIsClampedAndAnUnknownGameIsRefused() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/playtime"] = .empty
        let library = library()
        _ = try await loaded(library)

        #expect(try await library.updatePlaytime(gameId: "steam:1", hydraMinutes: -5))
        #expect(table.sent("PUT", "/profile/games/steam/1/playtime").single?.json["playTimeInSeconds"] as? Int == 0)
        #expect(try await library.updatePlaytime(gameId: "steam:404", hydraMinutes: 5) == false)
        #expect(try await library.resetAchievements(gameId: "steam:1") == false) // no remote id
    }

    /// Control in both linked libraries, and Alan Wake 2 only on Epic.
    private let storeCopies = """
    [
     {"id":"RemSteam","objectId":"870780","shop":"steam","source":"steam","title":"Control","canonicalId":"Can00001",
      "catalogueGame":{"shop":"steam","objectId":"870780"},"hasActiveSteamImport":true,"collectionIds":["Col00001"],
      "runtimeByPlatform":{"hydra":0,"steam":50400,"epic":0},"achievementCount":67,"unlockedAchievementCount":31,
      "coverImageUrl":"https://img/control-steam.png"},
     {"id":"RemEpic","objectId":"calluna:item1","shop":"epic","source":"epic","title":"Control Epic","canonicalId":"Can00001",
      "catalogueGame":{"shop":"steam","objectId":"870780"},"hasActiveEpicImport":true,"isFavorite":true,"isPinned":true,
      "collectionIds":["Col00002"],"runtimeByPlatform":{"hydra":0,"steam":0,"epic":28200},"achievementCount":67,
      "unlockedAchievementCount":9,"lastTimePlayed":"2026-10-20T10:00:00.000Z","customLibraryImageUrl":"https://img/mine.png"},
     {"id":"RemAw2","objectId":"ns:aw2","shop":"epic","source":"epic","title":"Alan Wake 2","hasActiveEpicImport":true,
      "runtimeByPlatform":{"hydra":10800,"steam":0,"epic":34200}}
    ]
    """

    @Test func epicPlaytimeCountsAndStoreCopiesShareOneCard() async throws {
        table["GET /profile/games"] = .json(storeCopies)
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()

        let games = try await loaded(library)

        #expect(games.map(\.game.id) == ["steam:870780", "epic:ns:aw2"])
        let control = games[0]
        // Steam's copy runs the card; the Epic copy joins it.
        #expect(control.memberIds == ["steam:870780", "epic:calluna:item1"])
        #expect(control.game.title == "Control")
        #expect(control.playtimeMinutes == 840 + 470)
        #expect(control.steamPlaytimeMinutes == 840)
        #expect(control.epicPlaytimeMinutes == 470)
        #expect(control.hydraPlaytimeMinutes == 0)
        #expect(control.achievementsUnlocked == 31)
        #expect(control.remoteId == "RemSteam")
        #expect(control.isFavorite && control.isPinned && control.hasSteamImport && control.hasEpicImport)
        #expect(control.collectionIds == ["Col00001", "Col00002"])
        #expect(control.game.coverUrl == "https://img/mine.png")
        #expect(control.defaultArtwork.cover == "https://img/control-steam.png")
        #expect(control.lastPlayedAt != nil)
        let wake = games[1]
        #expect(wake.playtimeMinutes == 750)
        #expect(wake.epicPlaytimeMinutes == 570)
        #expect(wake.hydraPlaytimeMinutes == 180)
        #expect(wake.hasEpicImport && !wake.hasSteamImport)
        // The Epic copy's own id still finds the card, e.g. from its game page.
        #expect(await library.isInLibrary(gameId: "epic:calluna:item1").first(where: { _ in true }) == true)
    }

    @Test func wholeGameEditsReachEveryCopyAndPlaytimeEditsOnlyTheMainOne() async throws {
        table["GET /profile/games"] = .json(storeCopies)
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        for path in [
            "PUT /profile/games/steam/870780/unfavorite", "PUT /profile/games/epic/calluna:item1/unfavorite",
            "PUT /profile/games/steam/870780/collection", "PUT /profile/games/epic/calluna:item1/collection",
            "PUT /profile/games/steam/870780/playtime", "DELETE /profile/games/steam/870780",
        ] { table[path] = .empty }
        let library = library()
        _ = try await loaded(library)

        // Asked from the Epic copy's id, the edit still covers the whole card.
        #expect(try await library.toggleFavorite(gameId: "epic:calluna:item1"))
        #expect(await current(library).first?.isFavorite == false)
        #expect(table.sent("PUT", "/profile/games/steam/870780/unfavorite").count == 1)
        #expect(table.sent("PUT", "/profile/games/epic/calluna:item1/unfavorite").count == 1)

        #expect(try await library.setCollections(gameId: "steam:870780", collectionIds: ["Col00003"]))
        #expect(await current(library).first?.collectionIds == ["Col00003"])
        #expect(table.sent("PUT", "/profile/games/steam/870780/collection").count == 1)
        #expect(table.sent("PUT", "/profile/games/epic/calluna:item1/collection").count == 1)
        #expect(table.sent("PUT", "/profile/games/steam/870780/collection").first?.json["collectionIds"] as? [String] == ["Col00003"])

        #expect(try await library.updatePlaytime(gameId: "steam:870780", hydraMinutes: 60))
        #expect(table.server.requests.filter { $0.method == "PUT" && $0.path.hasSuffix("/playtime") }.count == 1)
        // Store time stays on top of the new Hydra hour.
        #expect(await current(library).first?.playtimeMinutes == 60 + 840 + 470)

        // One copy refuses removal: the card stays.
        #expect(try await library.removeFromLibrary(gameId: "steam:870780") == false)
        #expect(await current(library).contains { $0.game.id == "steam:870780" })
        #expect(table.sent("DELETE", "/profile/games/epic/calluna:item1").count == 1)
    }

    @Test func aRefusedCopyReloadsTheCardsThatOthersKept() async throws {
        table["GET /profile/games"] = .json(storeCopies)
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/870780/unfavorite"] = .empty
        let library = library()
        _ = try await loaded(library)
        let before = table.sent("GET", "/profile/games").count

        #expect(try await library.toggleFavorite(gameId: "steam:870780") == false)

        // The card is back as it was, and a reload follows because it spans several copies.
        #expect(await current(library).first?.isFavorite == true)
        try await waitUntil { table.sent("GET", "/profile/games").count > before }
    }

    @Test func collectionOrderIsOptimisticAndRolledBack() async throws {
        let one = #"{"objectId":"1","shop":"steam","title":"One","collectionIds":["C1"],"collectionPositions":{"C1":0}}"#
        let two = #"{"objectId":"2","shop":"steam","title":"Two","collectionIds":["C1"],"collectionPositions":{"C1":1}}"#
        table["GET /profile/games"] = .json("[\(one),\(two)]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/collections/C1/order"] = .empty
        let library = library()
        _ = try await firstValue(of: library.games()) { $0.count == 2 }

        #expect(try await library.setCollectionOrder(collectionId: "C1", gameIds: ["steam:2", "steam:1"]))
        var positions = await current(library).map { $0.collectionPositions["C1"] }
        #expect(positions == [1, 0])
        let sent = table.sent("PUT", "/profile/games/collections/C1/order").single?.json["games"] as? [[String: String]]
        #expect(sent == [["shop": "steam", "objectId": "2"], ["shop": "steam", "objectId": "1"]])

        table["PUT /profile/games/collections/C1/order"] = .json("{}", code: 500)
        #expect(try await library.setCollectionOrder(collectionId: "C1", gameIds: ["steam:1", "steam:2"]) == false)
        positions = await current(library).map { $0.collectionPositions["C1"] }
        #expect(positions == [1, 0])
    }

    @Test func hiddenGamesListEveryPageAndClassicsSeparately() async throws {
        table["GET /profile/games"] = .json("[]")
        table["GET /profile/games/hidden"] = .json("[\(game("1"))]")
        let library = library()

        let hidden = try await library.hiddenGames()

        #expect(hidden.map(\.game.id) == ["steam:1"])
        let shops = table.sent("GET", "/profile/games/hidden").map { $0.queryItems.filter { $0.name == "shop" }.compactMap(\.value) }
        #expect(shops == [["steam", "epic"], ["launchbox"]])
    }

    @Test func movingToHiddenAndRestoringReachTheApi() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/conceal"] = .empty
        table["DELETE /profile/games/steam/1/conceal"] = .empty
        let library = library()
        let entry = try #require(try await loaded(library).first)

        #expect(try await library.moveToHiddenGames(gameId: "steam:1"))
        #expect(await current(library).isEmpty)
        #expect(try await library.restoreFromHiddenGames(game: entry))
        #expect(table.sent("DELETE", "/profile/games/steam/1/conceal").count == 1)
        _ = try await firstValue(of: library.games()) { !$0.isEmpty }
    }

    @Test func hidingFromOthersIsOptimisticAndRolledBack() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/hide"] = .empty
        table["DELETE /profile/games/steam/1/hide"] = .json("{}", code: 500)
        let library = library()
        _ = try await loaded(library)

        #expect(try await library.setHiddenFromOthers(gameId: "steam:1", hidden: true))
        #expect(await current(library).first?.isHiddenFromOthers == true)
        #expect(try await library.setHiddenFromOthers(gameId: "steam:1", hidden: false) == false)
        #expect(await current(library).first?.isHiddenFromOthers == true)
    }

    @Test func artworkComesFromSteamGridDbAndCanBeReset() async throws {
        table["GET /profile/games"] = .json(#"[{"objectId":"1","shop":"steam","title":"One","coverImageUrl":"https://img/store.png"}]"#)
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["GET /games/steam/1/artwork/grids"] =
            .json(#"{"success":true,"data":[{"id":42,"url":"https://sgdb/42.png","thumb":"https://sgdb/42_thumb.png"}]}"#)
        table["PUT /profile/games/steam/1/artwork/grids"] = .empty
        table["DELETE /profile/games/steam/1/artwork/grids"] = .empty
        let library = library()
        _ = try await loaded(library)

        let options = try #require(try await library.artworkOptions(gameId: "steam:1", kind: .cover))

        #expect(options.map(\.thumbnailUrl) == ["https://sgdb/42_thumb.png"])
        let query = try #require(table.sent("GET", "/games/steam/1/artwork/grids").single)
        #expect(query.query("nsfw") == "false")
        #expect(query.query("dimensions") == "600x900,342x482,660x930")
        #expect(query.query("limit") == "50")
        #expect(query.query("page") == "0")
        // No logos on SteamGridDB answers 404, which just means no options.
        #expect(try await library.artworkOptions(gameId: "steam:1", kind: .logo) == [])
        // Any other failure is nil, not empty.
        table["GET /games/steam/1/artwork/heroes"] = .json("{}", code: 500)
        #expect(try await library.artworkOptions(gameId: "steam:1", kind: .hero) == nil)

        #expect(try await library.setArtwork(gameId: "steam:1", kind: .cover, option: options[0]))
        let body = table.sent("PUT", "/profile/games/steam/1/artwork/grids").single?.json
        #expect(body?["source"] as? String == "steamgriddb")
        #expect(body?["url"] as? String == "https://sgdb/42.png")
        #expect(await current(library).single?.game.coverUrl == "https://sgdb/42.png")

        #expect(try await library.resetArtwork(gameId: "steam:1", kind: .cover))
        #expect(await current(library).single?.game.coverUrl == "https://img/store.png")
    }

    @Test func uploadedArtworkGoesToThePresignedUrlUnsigned() async throws {
        table["GET /profile/games"] = .json(#"[{"objectId":"1","shop":"steam","title":"One","coverImageUrl":"https://img/store.png"}]"#)
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["POST /profile/games/steam/1/artwork/grids/upload-url"] =
            .json(#"{"presignedUrl":"https://storage.example/up/abc","imageUrl":"https://cdn.example/abc.jpg"}"#)
        table["PUT /profile/games/steam/1/artwork/grids"] = .empty
        table["PUT /up/abc"] = .empty
        let library = library(resyncDelay: .seconds(60))
        _ = try await loaded(library)
        let bytes = Data(repeating: 7, count: 10)

        // Unsupported type, empty and oversized files never leave the device.
        #expect(try await library.uploadArtwork(gameId: "steam:1", kind: .cover, bytes: bytes, mimeType: "image/bmp") == false)
        #expect(try await library.uploadArtwork(gameId: "steam:1", kind: .cover, bytes: Data(), mimeType: "image/png") == false)
        #expect(try await library.uploadArtwork(gameId: "steam:1", kind: .cover, bytes: Data(count: 20 * 1024 * 1024 + 1), mimeType: "image/png") == false)
        #expect(table.server.requests.filter { $0.method != "GET" }.isEmpty)

        #expect(try await library.uploadArtwork(gameId: "steam:1", kind: .cover, bytes: bytes, mimeType: "image/jpeg"))

        let request = try #require(table.sent("POST", "/profile/games/steam/1/artwork/grids/upload-url").single?.json)
        #expect(request["imageExt"] as? String == "jpg")
        #expect(request["imageLength"] as? Int == 10)
        let put = try #require(table.server.requests(method: "PUT", path: "/up/abc").single)
        #expect(put.headers["Content-Type"] == "image/jpeg")
        #expect(put.body == bytes)
        #expect(put.authorization == nil)
        #expect(table.sent("PUT", "/profile/games/steam/1/artwork/grids").single?.json["source"] as? String == "upload")
        #expect(await current(library).single?.game.coverUrl == "https://cdn.example/abc.jpg")
    }

    @Test func signedOutEditsNeverReachTheApi() async throws {
        let library = library(session: TestSession(signedIn: false))

        #expect(try await library.createCollection(name: "Soulslikes") == .failed)
        #expect(try await library.renameCollection(collectionId: "C", name: "X") == .failed)
        #expect(try await library.deleteCollection(collectionId: "Col00001") == false)
        #expect(try await library.setCollectionOrder(collectionId: "C", gameIds: []) == false)
        #expect(try await library.sync() == false)

        #expect(table.server.requests.isEmpty)
    }

    @Test func signingOutEmptiesTheLibrary() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        _ = try await loaded(library)

        session.state.send(false)

        _ = try await firstValue(of: library.games()) { $0.isEmpty }
    }

    @Test func comingBackOnlineReloads() async throws {
        table["GET /profile/games"] = .json("[]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        try await waitForCollectionsRequest()

        table["GET /profile/games"] = .json("[\(game("1"))]")
        network.online.send(false)
        // Connectivity is a conflated stream (like StateFlow): sent back to back, the repository
        // could see only the final `true` and no transition. Real drops last far longer than this.
        try await Task.sleep(for: .milliseconds(200))
        network.online.send(true)

        let games = try await loaded(library)
        #expect(games.map(\.game.id) == ["steam:1"])
    }

    @Test func syncReloadsAndSaysSoWhenItWorked() async throws {
        table["GET /profile/games"] = .json("[]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        try await waitForCollectionsRequest()

        table["GET /profile/games"] = .json("[\(game("1"))]")
        #expect(try await library.sync())
        #expect(await current(library).map(\.game.id) == ["steam:1"])
    }

    @Test func offlineTheLibraryShowsTheLastCopy() async throws {
        table["GET /profile/games"] = .json("[\(game("1", favorite: true))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["GET /profile/games/collections"] = .json(#"[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]"#)
        let online = library()
        _ = try await firstValue(of: online.collections()) { !$0.isEmpty }
        _ = try await loaded(online)

        // The app opens again with no connection.
        let library = library(api: unreachableAPI, network: TestNetwork(online: false))

        let games = try await loaded(library)
        #expect(games.map(\.game.id) == ["steam:1"])
        #expect(games.single?.isFavorite == true)
        let collections = try await firstValue(of: library.collections()) { !$0.isEmpty }
        #expect(collections.map(\.name) == ["Soulslikes"])
        #expect(try await library.sync() == false)
    }

    @Test func aSavedEditReachesTheOfflineCopy() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        table["PUT /profile/games/steam/1/favorite"] = .empty
        let library = library(resyncDelay: .zero)
        _ = try await loaded(library)

        // The API now has it favourited; the reload after the edit saves that.
        table["GET /profile/games"] = .json("[\(game("1", favorite: true))]")
        #expect(try await library.toggleFavorite(gameId: "steam:1"))
        let saved = try await eventually { () async -> [LibraryGameDTO]? in
            let copy = await offline.store.read(.account, key: "library/games", as: [LibraryGameDTO].self)
            return copy?.single?.isFavorite == true ? copy : nil
        }
        #expect(saved.single?.objectId == "1")
    }

    @Test func aBadAnswerNeverReplacesTheSavedCopy() async throws {
        table["GET /profile/games"] = .json("[\(game("1"))]")
        table["GET /profile/games?shop=launchbox"] = .json("[]")
        let library = library()
        _ = try await loaded(library)

        table["GET /profile/games"] = .json(#"{"not":"a list"}"#)
        #expect(try await library.sync() == false)

        let saved = await offline.store.read(.account, key: "library/games", as: [LibraryGameDTO].self)
        #expect(saved?.map(\.objectId) == ["1"])
    }
}

private extension Collection {
    var single: Element? { count == 1 ? first : nil }
}
