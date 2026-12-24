import Testing
@testable import HydraModel

struct GameTests {
    @Test func splitsIdIntoShopAndObjectId() {
        let game = makeGame(id: "steam:1030300")
        #expect(game.shop == "steam")
        #expect(game.objectId == "1030300")
    }

    @Test func splitsOnTheFirstColonOnly() {
        let game = makeGame(id: "epic:a:b")
        #expect(game.shop == "epic")
        #expect(game.objectId == "a:b")
    }

    @Test func idWithoutColonIsBothParts() {
        let game = makeGame(id: "plain")
        #expect(game.shop == "plain")
        #expect(game.objectId == "plain")
    }

    @Test func buildsIds() {
        #expect(Game.id(shop: "steam", objectId: "1") == "steam:1")
    }

    @Test func bylineSkipsWhatIsUnknown() {
        #expect(makeGame(developer: "Team Cherry", releaseYear: 2025).byline == "Team Cherry · 2025")
        #expect(makeGame(developer: "Team Cherry").byline == "Team Cherry")
        #expect(makeGame(releaseYear: 2025).byline == "2025")
        #expect(makeGame().byline == "")
    }

    @Test func gameDefaults() {
        let game = makeGame()
        #expect(game.genres.isEmpty)
        #expect(!game.hasRecompilation)
        #expect(!game.isAdultOnly)
        #expect(game.pegi == nil)
    }
}

struct LibraryGameTests {
    @Test func achievementProgressIsZeroWithoutAchievements() {
        #expect(makeLibraryGame(unlocked: 0, total: 0).achievementProgress == 0)
    }

    @Test func achievementProgressIsTheUnlockedShare() {
        #expect(makeLibraryGame(unlocked: 1, total: 4).achievementProgress == 0.25)
    }

    @Test func classicsComeFromTheLaunchboxShop() {
        #expect(makeLibraryGame(id: "launchbox:1").isClassic)
        #expect(!makeLibraryGame(id: "steam:1").isClassic)
        for (id, classic) in [("launchbox:77", true), ("launchbox", true), ("steam:launchbox", false), ("launchbox2:1", false), ("", false)] {
            #expect(Game(id: id, title: "", coverUrl: "").isClassic == classic)
            #expect(GameSummary(id: id, title: "", coverUrl: "").isClassic == classic)
        }
        #expect(LibraryGame.classicsShop == "launchbox")
        #expect(LibraryGame.epicShop == "epic")
    }

    @Test func retroAchievementsApplyToClassicsWithoutTrophies() {
        #expect(makeLibraryGame(id: "launchbox:1", platform: nil).usesRetroAchievements)
        #expect(makeLibraryGame(id: "launchbox:1", platform: "Super Nintendo").usesRetroAchievements)
        #expect(makeLibraryGame(id: "launchbox:1", platform: "Sony Playstation 2").usesRetroAchievements)
        #expect(!makeLibraryGame(id: "launchbox:1", platform: "Sony Playstation 3").usesRetroAchievements)
        #expect(!makeLibraryGame(id: "launchbox:1", platform: "Sony PlayStation4").usesRetroAchievements)
        #expect(!makeLibraryGame(id: "launchbox:1", platform: "PS3").usesRetroAchievements)
        #expect(!makeLibraryGame(id: "launchbox:1", platform: "ps4").usesRetroAchievements)
        #expect(makeLibraryGame(id: "launchbox:1", platform: "Eps3x").usesRetroAchievements)
        #expect(!makeLibraryGame(id: "steam:1", platform: nil).usesRetroAchievements)
    }

    @Test func hydraPlaytimeSubtractsStoreSharesAndNeverGoesNegative() {
        #expect(makeLibraryGame(playtimeMinutes: 100, steam: 30, epic: 20).hydraPlaytimeMinutes == 50)
        #expect(makeLibraryGame(playtimeMinutes: 10, steam: 30, epic: 20).hydraPlaytimeMinutes == 0)
    }

    @Test func importedPlaytimeSumsTheStores() {
        #expect(makeLibraryGame(steam: 30, epic: 20).importedPlaytimeMinutes == 50)
    }

    @Test func memberIdsDefaultToTheGameItself() {
        #expect(makeLibraryGame(id: "steam:1").memberIds == ["steam:1"])
        #expect(makeLibraryGame(id: "steam:1", memberIds: ["steam:1", "epic:x"]).memberIds == ["steam:1", "epic:x"])
    }

    @Test func includesTheCardAndItsMergedCopies() {
        let merged = makeLibraryGame(id: "steam:1", memberIds: ["steam:1", "epic:x"])
        #expect(merged.includes(gameId: "steam:1"))
        #expect(merged.includes(gameId: "epic:x"))
        #expect(!merged.includes(gameId: "epic:y"))
    }

    @Test func includesTheGameIdEvenWhenMemberIdsOmitIt() {
        #expect(makeLibraryGame(id: "steam:1", memberIds: ["epic:x"]).includes(gameId: "steam:1"))
    }
}

struct LibraryArtworkTests {
    @Test func readsByKind() {
        let art = LibraryArtwork(cover: "c", hero: "h", logo: "l", icon: "i")
        #expect(art[.cover] == "c")
        #expect(art[.hero] == "h")
        #expect(art[.logo] == "l")
        #expect(art[.icon] == "i")
        #expect(LibraryArtwork()[.cover] == nil)
    }

    @Test func withReplacesOnlyOneKind() {
        let art = LibraryArtwork(cover: "c", hero: "h").with(kind: .hero, url: "new")
        #expect(art == LibraryArtwork(cover: "c", hero: "new"))
        #expect(art.with(kind: .cover, url: nil).cover == nil)
    }

    @Test func kindsKeepTheDesktopOrder() {
        #expect(ArtworkKind.allCases == [.cover, .hero, .logo, .icon])
    }
}

struct CatalogueFiltersTests {
    @Test func startsEmpty() {
        let filters = CatalogueFilters()
        #expect(filters.isEmpty)
        #expect(filters.count == 0)
        #expect(filters[.genres].isEmpty)
        #expect(filters.sort == .popularity)
    }

    @Test func countsPickedValuesYearsAndRecompilations() {
        let filters = CatalogueFilters()
            .with(filter: .genres, values: ["a", "b"])
            .with(filter: .tags, values: ["c"])
            .withReleaseYears(years: 2000...2010)
            .withOnlyRecompilations(only: true)
        #expect(filters.count == 5)
        #expect(!filters.isEmpty)
    }

    @Test func sortAloneMakesItNonEmptyButNotCounted() {
        let filters = CatalogueFilters().withSort(sort: .newest)
        #expect(filters.count == 0)
        #expect(!filters.isEmpty)
    }

    @Test func settingNoValuesClearsTheSection() {
        let filters = CatalogueFilters().with(filter: .genres, values: ["a"]).with(filter: .genres, values: [])
        #expect(filters[.genres].isEmpty)
        #expect(filters == CatalogueFilters())
    }

    @Test func toggleAddsThenRemoves() {
        let added = CatalogueFilters().toggle(filter: .genres, value: "rpg")
        #expect(added[.genres] == ["rpg"])
        let two = added.toggle(filter: .genres, value: "action")
        #expect(two[.genres] == ["rpg", "action"])
        let removed = two.toggle(filter: .genres, value: "rpg")
        #expect(removed[.genres] == ["action"])
        #expect(removed.toggle(filter: .genres, value: "action") == CatalogueFilters())
    }

    @Test func sectionsAreIndependent() {
        let filters = CatalogueFilters().toggle(filter: .genres, value: "x").toggle(filter: .tags, value: "y")
        #expect(filters[.genres] == ["x"])
        #expect(filters[.tags] == ["y"])
        #expect(filters[.developers].isEmpty)
    }

    @Test func withersLeaveTheRestAlone() {
        let base = CatalogueFilters().toggle(filter: .genres, value: "x")
        #expect(base.withSort(sort: .oldest)[.genres] == ["x"])
        #expect(base.withReleaseYears(years: 1990...1999).releaseYears == 1990...1999)
        #expect(base.withReleaseYears(years: 1990...1999).withReleaseYears(years: nil).releaseYears == nil)
        #expect(CatalogueFilters.minReleaseYear == 1970)
    }

    @Test func sectionsPerModeFollowTheDesktopSidebar() {
        #expect(CatalogueFilter.of(mode: .modern) == [.genres, .tags, .developers, .publishers])
        #expect(CatalogueFilter.of(mode: .classics) == [.platforms, .genres, .developers, .publishers])
    }

    @Test func sortApiValues() {
        let expected: [(CatalogueSort, String, Bool)] = [
            (.popularity, "popularity", false),
            (.newest, "releaseDate", false),
            (.oldest, "releaseDate", true),
            (.titleAscending, "alphabetical", true),
            (.titleDescending, "alphabetical", false),
            (.highestRated, "hydraScore", false),
            (.lowestRated, "hydraScore", true),
        ]
        for (sort, api, ascending) in expected {
            #expect(sort.apiValue == api)
            #expect(sort.ascending == ascending)
        }
        #expect(CatalogueSort.allCases.count == expected.count)
    }

    @Test func categoryLabels() {
        #expect(CatalogueCategory.hotNow.label == "Hot now")
        #expect(CatalogueCategory.topOfTheWeek.label == "Top of the week")
        #expect(CatalogueCategory.gamesToBeat.label == "Games to beat")
    }

    @Test func librarySortKeepsTheDesktopOrder() {
        #expect(LibrarySort.allCases == [.titleAsc, .recentlyPlayed, .mostPlayed, .achievements, .titleDesc, .custom])
    }
}
