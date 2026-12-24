import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// The catalogue cases of Android's `NetworkRepositoriesTest`, plus caching and offline fallback.
@Suite struct CatalogueRepositoryTests {
    private static let game = "steam:1030300"

    private func searchBodies(_ server: StubServer) -> [String] {
        server.requests(method: "POST", path: "/catalogue/search").map(\.bodyText)
    }

    @Test func gameDetailsMergesHydraAndSteamData() async throws {
        let harness = CatalogueHarness()
        let details = try await firstValue(harness.repository().gameDetails(gameId: Self.game))

        #expect(details.game.title == "Hollow Knight: Silksong")
        #expect(details.game.developer == "Team Cherry")
        #expect(details.game.releaseYear == 2025)
        #expect(details.media.first?.type == .video)
        #expect(details.howLongToBeat.count == 3)
        #expect(abs(try #require(details.howLongToBeat.first?.hours) - 28.0) < 0.01)
        #expect(details.achievementsTotal == 52)
        // Hidden achievements are listed too, flagged so the UI can cover them.
        #expect(details.achievements.count == 52)
        #expect(details.achievements.count { $0.hidden } == 16)
        // Signed out, so nothing is unlocked.
        #expect(details.achievements.allSatisfy { !$0.isUnlocked })
        #expect(details.reviewSummary.count == 611)
        #expect(details.reviewSummary.distribution == [1: 3, 2: 2, 3: 6, 4: 20, 5: 580])
        #expect(!details.reviews.isEmpty && details.reviews.allSatisfy { (1...5).contains($0.score) })
        #expect(details.similar.allSatisfy { $0.id != Self.game })
    }

    @Test func libraryEditsShowOnAnOpenGamePage() async throws {
        let harness = CatalogueHarness()
        let game = try await firstValue(harness.repository().gameDetails(gameId: Self.game)).game
        let entry = LibraryGame(
            game: game, playtimeMinutes: 60, lastPlayedAt: nil, achievementsUnlocked: 0, achievementsTotal: 0, isFavorite: false, collectionIds: []
        )
        let library = FakeLibraryRepository(games: [entry])
        var pages = harness.repository(library: library).gameDetails(gameId: Self.game).makeAsyncIterator()
        func page(_ matches: (GameDetails) -> Bool) async throws -> GameDetails? {
            while let details = try await pages.next() {
                if matches(details) { return details }
            }
            return nil
        }
        #expect(try await page { $0.inLibrary }?.playtimeMinutes == 60)

        #expect(try await library.updatePlaytime(gameId: Self.game, hydraMinutes: 300))
        #expect(try await page { $0.manualPlaytime }?.playtimeMinutes == 300)

        let hero = ArtworkOption(id: 7, url: "https://img.example/hero.png", thumbnailUrl: "https://img.example/hero-small.png")
        #expect(try await library.setArtwork(gameId: Self.game, kind: .hero, option: hero))
        #expect(try await page { $0.game.heroUrl == hero.url } != nil)
        #expect(try await library.resetArtwork(gameId: Self.game, kind: .hero))
        #expect(try await page { $0.game.heroUrl == game.heroUrl } != nil)

        let removal = try #require(library.beginRemove(gameId: Self.game))
        #expect(try await page { !$0.inLibrary }?.playtimeMinutes == 0)
        #expect(removal.undo())
        #expect(try await page { $0.inLibrary }?.playtimeMinutes == 300)
    }

    @Test func classicGameDetailsComeFromLaunchboxShopDetails() async throws {
        let harness = CatalogueHarness()
        let details = try await firstValue(harness.repository(locale: Locale(identifier: "en-US")).gameDetails(gameId: "launchbox:2129"))

        #expect(details.game.title == "Shadow of the Colossus")
        #expect(details.game.description?.hasPrefix("Tales speak of a distant place") == true)
        #expect(details.game.platform == "Sony Playstation 2")
        #expect(details.game.developer == "Team ICO")
        #expect(details.game.publisher == "Sony Computer Entertainment America")
        #expect(details.game.releaseDate == "Oct 18, 2005")
        #expect(details.game.releaseYear == 2005)
        #expect(details.game.genres == ["Action", "Adventure"])
        // Every screenshot, not the hero standing in for them.
        #expect(details.media.count == 5)
        #expect(details.media.allSatisfy { $0.type == .screenshot && $0.fullUrl.hasPrefix("https://cdn.losbroxas.org/launchbox/") })
        let shopDetails = harness.server.requests(method: "GET").filter { $0.path.hasSuffix("/shop-details") }
        #expect(shopDetails.count == 1)
        #expect(shopDetails.first?.query("language") == "en-US")
        // Classics have no Steam page to ask.
        #expect(harness.server.requests(path: "/api/appdetails").isEmpty)
    }

    @Test func searchAsksForClassicsOnlyInClassicsMode() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()

        let modern = try await repo.searchPage(query: "shadow of the colossus", mode: .modern, filters: CatalogueFilters(), skip: 0)
        let classics = try await repo.searchPage(query: "shadow of the colossus", mode: .classics, filters: CatalogueFilters(), skip: 0)

        let bodies = searchBodies(harness.server)
        #expect(!bodies[0].contains("\"shops\""))
        #expect(bodies[1].contains("\"shops\":[\"launchbox\"]"))
        #expect(modern.games.allSatisfy { $0.shop == "steam" && $0.platform == nil })
        #expect(modern.total == 191)
        #expect(classics.games.first?.id == "launchbox:2129")
        #expect(classics.games.first?.platform == "Sony Playstation 2")
        // The PS3 remake is a separate game with its own console.
        #expect(classics.games[1].platform == "Sony Playstation 3")
        #expect(classics.total == 861)
    }

    @Test func searchSendsTheDesktopFilterFields() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()
        let filters = CatalogueFilters()
            .with(filter: .genres, values: ["Strategy"])
            .with(filter: .tags, values: ["4166"])
            .with(filter: .developers, values: ["FromSoftware, Inc."])
            .with(filter: .publishers, values: ["Alice &amp; Smith"])
            .with(filter: .platforms, values: ["n64"])

        _ = try await repo.searchPage(query: "", mode: .modern, filters: filters, skip: 20)
        _ = try await repo.searchPage(query: "mario", mode: .classics, filters: filters, skip: 0)

        let bodies = searchBodies(harness.server)
        let (modern, classics) = (bodies[0], bodies[1])
        #expect(modern.contains("\"title\":\"\""))
        #expect(modern.contains("\"genres\":[\"Strategy\"]"))
        #expect(modern.contains("\"tags\":[4166]"))
        #expect(modern.contains("\"developers\":[\"FromSoftware, Inc.\"]"))
        // Values go out as the API listed them, escaped or not.
        #expect(modern.contains("\"publishers\":[\"Alice &amp; Smith\"]"))
        #expect(modern.contains("\"skip\":20"))
        #expect(!modern.contains("platforms"))
        // Tags are Steam's; classics filter on platform keys instead.
        #expect(!classics.contains("\"tags\":[4166]"))
        #expect(classics.contains("\"platforms\":[\"n64\"]"))
        #expect(classics.contains("\"genres\":[\"Strategy\"]"))
    }

    @Test func searchPagesAreAtLeastFiveAndSortAsAsked() async throws {
        let harness = CatalogueHarness()
        _ = try await harness.repository().searchPage(
            query: " mario ", mode: .modern,
            filters: CatalogueFilters().withSort(sort: .oldest).withReleaseYears(years: 1990...1999), skip: 0, take: 1
        )
        let body = try #require(harness.server.requests(path: "/catalogue/search").first).json
        #expect(body["title"] as? String == "mario")
        #expect(body["take"] as? Int == 5)
        #expect(body["sortBy"] as? String == "releaseDate")
        #expect(body["sortOrder"] as? String == "asc")
        #expect((body["releaseYear"] as? [String: Int]) == ["gte": 1990, "lte": 1999])
    }

    @Test func searchShowsGenresInTheDeviceLanguage() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository(language: "pt", locale: Locale(identifier: "pt-BR"))
        let page = try await repo.searchPage(query: "x", mode: .modern, filters: CatalogueFilters(), skip: 0)
        // Genres the catalogue lists are swapped for their Portuguese names; the rest stay.
        let english = Set(["Action", "Strategy", "RPG"])
        let portuguese = Set(["Ação", "Estratégia", "RPG"])
        let genres = Set(page.games.flatMap(\.genres))
        #expect(genres.isDisjoint(with: english.subtracting(portuguese)))
    }

    @Test func steamGenresShowInTheDeviceLanguageButFilterInEnglish() async throws {
        let harness = CatalogueHarness()
        let genres = try await harness.repository(language: "pt", locale: Locale(identifier: "pt-BR"))
            .filterOptions(mode: .modern, filter: .genres)

        #expect(genres == [
            CatalogueFilterOption(value: "Action", label: "Ação"),
            CatalogueFilterOption(value: "Strategy", label: "Estratégia"),
            CatalogueFilterOption(value: "RPG", label: "RPG"),
        ])
    }

    @Test func filterOptionsMapTagIdsNamesAndPlatforms() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()

        let tags = try await repo.filterOptions(mode: .modern, filter: .tags)
        let publishers = try await repo.filterOptions(mode: .modern, filter: .publishers)
        let platforms = try await repo.filterOptions(mode: .classics, filter: .platforms)
        let classicGenres = try await repo.filterOptions(mode: .classics, filter: .genres)

        #expect(tags == [
            CatalogueFilterOption(value: "4166", label: "Atmospheric"),
            CatalogueFilterOption(value: "1654", label: "Relaxing"),
        ])
        // Shown unescaped, sent as listed; a repeated name is one row.
        #expect(publishers == [
            CatalogueFilterOption(value: "Alice &amp; Smith", label: "Alice & Smith"),
            CatalogueFilterOption(value: "Team Cherry", label: "Team Cherry"),
        ])
        #expect(platforms == [
            CatalogueFilterOption(value: "n64", label: "Nintendo 64"),
            CatalogueFilterOption(value: "Sega Saturn", label: "Sega Saturn"),
        ])
        #expect(classicGenres == [CatalogueFilterOption(value: "Action", label: "Action")])
        // The classics' lists come in one response, asked for once.
        let filterRequests = harness.server.requests(path: "/catalogue/filters")
        #expect(filterRequests.count == 1)
        #expect(filterRequests.first?.query("shop") == "launchbox")
    }

    @Test func filterOptionsAreKeptForTheSession() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()
        _ = try await repo.filterOptions(mode: .modern, filter: .tags)
        _ = try await repo.filterOptions(mode: .modern, filter: .tags)
        #expect(harness.server.requests(path: "/catalogue/steam/tags").count == 1)
    }

    @Test func reviewPagesReportTheNextOffsetUntilAShortPage() async throws {
        let repo = CatalogueHarness().repository()

        let full = try await repo.reviewPage(gameId: Self.game, sort: .newest, skip: 0, take: 5)
        #expect(full.reviews.count == 5)
        #expect(full.totalCount == 558)
        #expect(full.nextSkip == 5)

        // The fixture only has five reviews, so a page of twenty is the last one.
        #expect(try await repo.reviewPage(gameId: Self.game, sort: .newest, skip: 0, take: 20).nextSkip == nil)
    }

    @Test func unknownGameIsNotFound() async throws {
        let error = await thrownError { _ = try await firstValue(CatalogueHarness().repository().gameDetails(gameId: "steam:0")) }
        #expect(error is NotFoundError)
    }

    @Test func aMalformedGameIdIsNotFound() async throws {
        let error = await thrownError { _ = try await CatalogueHarness().repository().reviewPage(gameId: "nope", sort: .newest, skip: 0) }
        #expect(error is NotFoundError)
    }

    // MARK: Offline

    @Test func offlineAGameNeverVisitedIsAnErrorNotNotFound() async throws {
        let error = await thrownError { _ = try await firstValue(CatalogueHarness().offlineRepository().gameDetails(gameId: Self.game)) }
        #expect(error is APIError)
        #expect((error as? APIError)?.isOffline == true)
    }

    @Test func offlineAVisitedGameOpensFromItsCopy() async throws {
        let harness = CatalogueHarness()
        _ = try await firstValue(harness.repository().gameDetails(gameId: Self.game))

        let details = try await firstValue(harness.offlineRepository().gameDetails(gameId: Self.game))

        #expect(details.game.title == "Hollow Knight: Silksong")
        #expect(!details.media.isEmpty)
        #expect(details.achievementsTotal == 52)
        #expect(details.howLongToBeat.count == 3)
        #expect(details.reviewSummary.count == 611)
        #expect(!details.reviews.isEmpty)
    }

    @Test func aPageFromSavedCopiesIsFetchedAgainOnTheNextVisit() async throws {
        let harness = CatalogueHarness()
        _ = try await firstValue(harness.repository().gameDetails(gameId: Self.game))
        let offline = harness.offlineRepository()
        _ = try await firstValue(offline.gameDetails(gameId: Self.game))
        #expect(offline.state.details.withLock { $0[Self.game] } == nil)
    }

    @Test func offlineTheShelvesOpenFromTheirCopy() async throws {
        let server = CatalogueHarness.productionServer()
        server.on("/catalogue/featured", json: try fixtureText("assets").wrapped)
        server.on("/catalogue/hot", json: try fixtureText("similar"))
        let harness = CatalogueHarness(server: server)
        let online = harness.repository()
        let featured = try await firstValue(online.featured())
        let hot = try await firstValue(online.catalogue(category: .hotNow, take: 12))
        #expect(hot.isEmpty == false)

        let offline = harness.offlineRepository()
        #expect(try await firstValue(offline.featured()) == featured)
        #expect(try await firstValue(offline.catalogue(category: .hotNow, take: 12)) == hot)
        #expect(hot.allSatisfy { !$0.inLibrary })
    }

    // MARK: Caches

    @Test func aVisitedPageIsKeptUntilItsTimeIsUp() async throws {
        let harness = CatalogueHarness()
        let clock = Switch()
        let repo = harness.repository(now: { clock.isOn ? 16 * 60 * 1000 : 0 })

        _ = try await firstValue(repo.gameDetails(gameId: Self.game))
        let first = harness.server.requests(path: "/games/steam/1030300/assets").count
        _ = try await firstValue(repo.gameDetails(gameId: Self.game))
        #expect(harness.server.requests(path: "/games/steam/1030300/assets").count == first)

        clock.turnOn()
        _ = try await firstValue(repo.gameDetails(gameId: Self.game))
        #expect(harness.server.requests(path: "/games/steam/1030300/assets").count == first + 1)
    }

    @Test func submittingAReviewDropsThePageCopy() async throws {
        let harness = CatalogueHarness()
        harness.server.on("/games/steam/1030300/reviews", method: "POST", json: "")
        let repo = harness.repository()
        _ = try await firstValue(repo.gameDetails(gameId: Self.game))

        #expect(try await repo.submitReview(gameId: Self.game, score: 5, text: "Great"))
        let posted = try #require(harness.server.requests(method: "POST", path: "/games/steam/1030300/reviews").first)
        #expect(posted.json["reviewHtml"] as? String == "<p>Great</p>")
        #expect(posted.json["score"] as? Int == 5)

        _ = try await firstValue(repo.gameDetails(gameId: Self.game))
        #expect(harness.server.requests(path: "/games/steam/1030300/assets").count == 2)
    }

    @Test func signingOutForgetsThePagesAndReviews() async throws {
        let session = TestSession(signedIn: true)
        let server = CatalogueHarness.productionServer()
        server.on("/profile/me", json: #"{"id":"Me000001","displayName":"Night Owl"}"#)
        let harness = CatalogueHarness(server: server, session: session)
        let repo = harness.repository()
        _ = try await firstValue(repo.gameDetails(gameId: Self.game))
        #expect(repo.state.details.withLock { $0.count } == 1)

        session.state.send(false)

        try await waitUntil { repo.state.details.withLock { $0.isEmpty } }
        #expect(repo.state.knownReviews.withLock { $0.isEmpty })
    }

    @Test func cardStatsAreSharedAndKept() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()

        let stats = try #require(try await repo.cardStats(gameId: Self.game))
        #expect(stats.activePlayers == 311)
        #expect(stats.reviewCount == 611)
        _ = try await repo.cardStats(gameId: Self.game)
        #expect(harness.server.requests(path: "/games/steam/1030300/stats").count == 1)
        #expect(try await repo.cardStats(gameId: "custom:abc") == nil)
    }

    @Test func cardStatsRetryAfterAServerErrorButNotAfterANotFound() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()
        harness.server.on("/games/steam/1/stats", status: 500, json: "{}")
        harness.server.on("/games/steam/2/stats", status: 404, json: "{}")
        harness.server.on("/games/steam/3/stats", status: 429, json: "{}")

        #expect(try await repo.cardStats(gameId: "steam:1") == nil)
        #expect(try await repo.cardStats(gameId: "steam:1") == nil)
        #expect(harness.server.requests(path: "/games/steam/1/stats").count == 2)
        #expect(try await repo.cardStats(gameId: "steam:2") == nil)
        #expect(try await repo.cardStats(gameId: "steam:2") == nil)
        #expect(harness.server.requests(path: "/games/steam/2/stats").count == 1)
        // Throttled: left alone for a while.
        #expect(try await repo.cardStats(gameId: "steam:3") == nil)
        #expect(try await repo.cardStats(gameId: "steam:3") == nil)
        #expect(harness.server.requests(path: "/games/steam/3/stats").count == 1)
    }

    @Test func cardStatsBackOffForAsLongAsRetryAfterAsks() async throws {
        let clock = Mutex<Int64>(1_000_000)
        let harness = CatalogueHarness()
        let repo = harness.repository(now: { clock.withLock { $0 } })
        harness.server.on(where: { $0.path == "/games/steam/1/stats" }) { _ in .json("{}", status: 429, headers: ["Retry-After": "120"]) }
        harness.server.on(where: { $0.path == "/games/steam/2/stats" }) { _ in .json("{}", status: 429) }

        #expect(try await repo.cardStats(gameId: "steam:1") == nil)
        #expect(try await repo.cardStats(gameId: "steam:2") == nil)
        clock.withLock { $0 += 119_000 }
        #expect(try await repo.cardStats(gameId: "steam:1") == nil)
        #expect(harness.server.requests(path: "/games/steam/1/stats").count == 1)
        // Without a header the wait is a minute, so game 2 is asked again by now.
        #expect(try await repo.cardStats(gameId: "steam:2") == nil)
        #expect(harness.server.requests(path: "/games/steam/2/stats").count == 2)

        clock.withLock { $0 += 2_000 }
        #expect(try await repo.cardStats(gameId: "steam:1") == nil)
        #expect(harness.server.requests(path: "/games/steam/1/stats").count == 2)
    }

    @Test func theBackoffIsClampedAndFallsBackToAMinute() {
        let minute: Int64 = 60_000
        #expect(catalogueCardStatsBackoffMillis(retryAfter: nil) == minute)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(120)) == 120_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(0)) == 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(-30)) == 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(1)) == 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(30 * 60)) == 30 * 60 * 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(31 * 60)) == 30 * 60 * 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(Int64.max)) == 30 * 60 * 1_000)
        #expect(catalogueCardStatsBackoffMillis(retryAfter: .seconds(Int64.min)) == 1_000)
    }

    // MARK: Surprise

    @Test func surpriseDealsGamesFromTheListsWithoutRepeating() async throws {
        let server = StubServer()
        server.on(where: { $0.host?.contains("steam250") == true }) { request in
            let id = request.path.contains("top250") ? "111" : "222"
            return .json(#"<a data-title="x" href="/app/\#(id)/x">x</a>"#)
        }
        let repo = CatalogueHarness(server: server).repository()

        var dealt: Set<String> = []
        for _ in 0..<2 { dealt.insert(try #require(try await repo.surpriseGameId())) }
        #expect(dealt == ["steam:111", "steam:222"])
        // Dealt out, so the deck is shuffled again.
        #expect(try await repo.surpriseGameId() != nil)
    }

    @Test func surpriseIsNilWhenNoListLoads() async throws {
        let repo = CatalogueHarness(server: StubServer()).repository()
        #expect(try await repo.surpriseGameId() == nil)
    }

    // MARK: Account-bound

    @Test func reportsAnswerTheWayTheServerDid() async throws {
        let server = StubServer()
        for (review, status) in [("a", 200), ("b", 409), ("c", 429), ("d", 404), ("e", 500)] {
            server.on("/games/steam/1/reviews/\(review)/report", method: "POST", status: status, json: "{}")
        }
        let repo = CatalogueHarness(server: server).repository()
        func report(_ review: String) async throws -> ReviewReportResult {
            try await repo.reportReview(gameId: "steam:1", reviewId: review, reason: .sexualContent, description: "  ")
        }
        #expect(try await report("a") == .sent)
        #expect(try await report("b") == .alreadyReported)
        #expect(try await report("c") == .rateLimited)
        #expect(try await report("d") == .gone)
        #expect(try await report("e") == .failed)
        let body = try #require(server.requests(method: "POST").first).json
        #expect(body["reason"] as? String == "sexual_content")
        #expect(body["description"] == nil)
    }

    @Test func comparingAchievementsExplainsWhyItCant() async throws {
        let server = StubServer()
        server.on("/users/cloud/games/achievements/compare", status: 403, json: #"{"message":"subscription/active-subscription-required"}"#)
        server.on("/users/hidden/games/achievements/compare", status: 403, json: #"{"message":"profile/profile-not-visibile"}"#)
        server.on("/users/none/games/achievements/compare", json: "null")
        server.on("/users/boom/games/achievements/compare", status: 500, json: "{}")
        let repo = CatalogueHarness(server: server).repository()

        #expect(try await repo.compareAchievements(gameId: "steam:1", userId: "cloud") == .needsCloud)
        #expect(try await repo.compareAchievements(gameId: "steam:1", userId: "hidden") == .profileHidden)
        #expect(try await repo.compareAchievements(gameId: "steam:1", userId: "none") == .gameHidden)
        let error = await thrownError { _ = try await repo.compareAchievements(gameId: "steam:1", userId: "boom") }
        #expect((error as? APIError)?.status == 500)
    }

    @Test func hasReviewedIsUnknownWhenSignedOut() async throws {
        let repo = CatalogueHarness().repository()
        #expect(try await repo.hasReviewed(gameId: Self.game) == nil)
    }

    @Test func aReviewNotLoadedIsLookedUpAndThenKnown() async throws {
        let harness = CatalogueHarness()
        let repo = harness.repository()
        let id = try await repo.reviewPage(gameId: Self.game, sort: .newest, skip: 0, take: 5).reviews[0].id

        let fresh = harness.repository()
        let found = try await fresh.review(gameId: Self.game, reviewId: id)
        #expect(found.id == id)
        let before = harness.server.requests.count
        _ = try await fresh.review(gameId: Self.game, reviewId: id)
        #expect(harness.server.requests.count == before)
    }

    @Test func deletingAReviewIsAnnounced() async throws {
        let harness = CatalogueHarness()
        harness.server.on(where: { $0.method == "DELETE" && $0.path.hasPrefix("/games/steam/1030300/reviews/") }) { _ in .empty }
        let repo = harness.repository()
        let id = try await repo.reviewPage(gameId: Self.game, sort: .newest, skip: 0, take: 5).reviews[0].id

        #expect(try await repo.deleteReview(gameId: Self.game, reviewId: id))

        #expect(repo.currentDeletedReviews == [id])
        #expect(repo.currentReviewUpdates[id] == nil)
    }
}

private extension String {
    /// `[ ... ]` of the one game a fixture holds, as `catalogue/featured` lists them.
    var wrapped: String { "[\(self)]" }
}
