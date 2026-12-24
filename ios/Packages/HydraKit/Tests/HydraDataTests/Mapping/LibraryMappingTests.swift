import Foundation
import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct LibraryMappingTests {
    private func games(_ json: String) throws -> [LibraryGameDTO] { try dto(json) }

    @Test func libraryFixtureMapsOneToOne() throws {
        let response: [String: [LibraryGameDTO]] = try dto(try fixtureText("library"))
        let library = (response["library"] ?? []).toLibraryGames()

        let first = try #require(library.first)
        #expect(first.game.id == "steam:1030300")
        #expect(first.isFavorite)
        #expect(first.playtimeMinutes == 907_194 / 60)
        #expect(first.remoteId == "QdkyLp3g")
        #expect(first.memberIds == [first.game.id])
    }

    @Test func platformSplitReplacesTheTotalAndSumsUp() throws {
        let game = try #require(try games("""
            [{"objectId":"1","shop":"steam","title":"A","playTimeInSeconds":999999,
              "runtimeByPlatform":{"hydra":600,"steam":1200,"epic":-5},"lastTimePlayed":"1970-01-01T00:00:00.000Z"}]
            """).toLibraryGames().first)

        #expect(game.playtimeMinutes == 30)
        #expect(game.steamPlaytimeMinutes == 20)
        #expect(game.epicPlaytimeMinutes == 0)
        #expect(game.hydraPlaytimeMinutes == 10)
        #expect(game.lastPlayedAt == nil)
    }

    @Test func emptySplitFallsBackToTheTotal() throws {
        let game = try #require(try games("""
            [{"objectId":"1","shop":"steam","playTimeInSeconds":120,"runtimeByPlatform":{}}]
            """).toLibraryGames().first)

        #expect(game.playtimeMinutes == 2)
        #expect(game.game.title == "")
    }

    @Test func customArtworkWinsOverTheStoreArtwork() throws {
        let game = try #require(try games("""
            [{"objectId":"1","shop":"epic","title":"A","libraryImageUrl":"lib","libraryHeroImageUrl":null,"iconUrl":"icon",
              "customLibraryImageUrl":"mine","customLogoImageUrl":"logo"}]
            """).toLibraryGames().first)

        #expect(game.game.coverUrl == "mine")
        #expect(game.game.heroUrl == "lib")
        #expect(game.game.logoUrl == "logo")
        #expect(game.game.iconUrl == "icon")
        // Non-Steam shops fall back to the first alternative that is set.
        #expect(game.defaultArtwork.cover == "lib")
        #expect(game.customArtwork.cover == "mine")
    }

    @Test func steamAndEpicCopiesOfOneGameBecomeOneCard() throws {
        let cards = try games("""
            [{"id":"e1","objectId":"ns:hades","shop":"epic","title":"Hades (Epic)","canonicalId":"hades","playTimeInSeconds":600,
              "runtimeByPlatform":{"epic":600},"isFavorite":true,"collectionIds":["c1"],"collectionPositions":{"c1":4},
              "lastTimePlayed":"2025-02-01T00:00:00.000Z","hasActiveEpicImport":true,"catalogueGame":{"shop":"steam","objectId":"1145360"}},
             {"id":"s1","objectId":"1145360","shop":"steam","title":"Hades","canonicalId":"hades","playTimeInSeconds":1200,
              "isPinned":true,"collectionIds":["c2"],"collectionPositions":{"c1":2,"c2":9},"customLibraryImageUrl":"mine",
              "lastTimePlayed":"2025-03-01T00:00:00.000Z","hasActiveSteamImport":true},
             {"objectId":"1","shop":"launchbox","title":"Classic"},
             {"id":"dup","objectId":"1145360","shop":"steam","title":"Dup"}]
            """).toLibraryGames()

        #expect(cards.count == 2)
        let hades = cards[0]
        #expect(hades.game.id == "steam:1145360")
        #expect(hades.game.title == "Hades")
        #expect(hades.memberIds == ["steam:1145360", "epic:ns:hades"])
        #expect(hades.playtimeMinutes == 30)
        #expect(hades.epicPlaytimeMinutes == 10)
        #expect(hades.isFavorite && hades.isPinned)
        #expect(hades.collectionIds == ["c1", "c2"])
        #expect(hades.collectionPositions == ["c1": 2, "c2": 9])
        #expect(hades.copyCollections["epic:ns:hades"] == ["c1"])
        #expect(hades.lastPlayedAt == 1_740_787_200_000)
        #expect(hades.hasSteamImport && hades.hasEpicImport)
        #expect(hades.game.coverUrl == "mine")
        #expect(hades.remoteId == "s1")
        #expect(cards[1].game.id == "launchbox:1")
    }

    @Test func aCopyWithoutACanonicalIdJoinsItsStorePage() throws {
        let cards = try games("""
            [{"objectId":"ns:a","shop":"epic","title":"A","canonicalId":"a","catalogueGame":{"shop":"steam","objectId":"10"}},
             {"objectId":"10","shop":"steam","title":"A steam"}]
            """).toLibraryGames()

        #expect(cards.count == 1)
        #expect(cards[0].game.id == "steam:10")
    }

    @Test func profileGamesShareTheLibraryCard() throws {
        let game = try dto(UserGameDTO.self, """
            {"objectId":"5","shop":"steam","title":"P","playTimeInSeconds":3600,"lastTimePlayed":"2025-01-01T00:00:00.000Z",
             "unlockedAchievementCount":3,"achievementCount":10,"isPinned":true}
            """)

        let card = game.toLibraryGame()
        #expect(card.playtimeMinutes == 60)
        #expect(card.lastPlayedAt == 1_735_689_600_000)
        #expect(card.achievementsTotal == 10)
        #expect(card.isPinned)
        #expect(card.collectionIds.isEmpty)

        let recent = game.toRecentGame(playingNowId: "steam:5")
        #expect(recent.isPlayingNow)
        #expect(recent.game.coverUrl.hasSuffix("/5/library_600x900_2x.jpg"))
        #expect(game.toRecentGame(playingNowId: nil).isPlayingNow == false)
        #expect(!recent.hasCustomCover)
    }

    @Test func profileGamesKnowTheirCustomCovers() throws {
        let custom = try dto(UserGameDTO.self, """
            {"objectId":"77","shop":"launchbox","title":"Patapon","customLibraryImageUrl":"https://img/custom.png","coverImageUrl":"https://img/cover.png"}
            """).toLibraryGame()
        #expect(custom.customArtwork.cover == "https://img/custom.png")
        #expect(custom.game.coverUrl == "https://img/custom.png")

        let plain = try dto(UserGameDTO.self, """
            {"objectId":"77","shop":"launchbox","title":"Patapon","coverImageUrl":"https://img/cover.png"}
            """).toLibraryGame()
        #expect(plain.customArtwork.cover == nil)
    }

    @Test func recentGamesKnowTheirCustomCovers() throws {
        let game = try dto(UserGameDTO.self, """
            {"objectId":"77","shop":"launchbox","title":"Patapon","customLibraryImageUrl":"https://img/custom.png","coverImageUrl":"https://img/cover.png"}
            """)
        let recent = game.toRecentGame(playingNowId: nil)
        #expect(recent.hasCustomCover)
        #expect(recent.game.isClassic)
        #expect(recent.game.coverUrl == "https://img/custom.png")
    }
}
