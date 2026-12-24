import Foundation
import Testing
import HydraModel
import HydraData
@testable import HydraUI

@Suite struct GameUiTests {
    @Test(arguments: [
        (0, false, "0 minutes"), (1, false, "1 minute"), (119, false, "119 minutes"), (120, false, "2 hours"),
        (179, false, "2 hours"), (1_480, false, "24 hours"), (45, true, "45m"), (119, true, "119m"), (120, true, "2h"),
        (1_480, true, "24h"),
    ])
    func libraryPlaytimeSwitchesToHoursAtTwo(minutes: Int, short: Bool, expected: String) {
        #expect(libraryPlaytime(minutes, short: short) == expected)
    }

    @Test(arguments: [
        ("Sony PlayStation Portable", "PSP"), ("PSP", "PSP"), ("Sony Playstation 3", "PS3"), ("ps3", "PS3"),
        ("Sony Playstation 2", "PS2"), ("Sony Playstation", "PS"), ("PSX", "PS"), ("PS1", "PS"),
        ("Nintendo GameCube", "GC"), ("Nintendo Wii", "Wii"), ("wii", "Wii"), ("Nintendo Wii U", nil),
        ("Nintendo Game Boy Advance", "GBA"), ("GBA", "GBA"), ("Nintendo Game Boy Color", "GBC"),
        ("Nintendo Game Boy", "GB"), ("gb", "GB"), ("Nintendo 64", "N64"), ("N64", "N64"),
        ("Super Nintendo Entertainment System", "SNES"), ("SNES", "SNES"), ("Nintendo Entertainment System", "NES"),
        ("Nintendo Famicom", "NES"), ("  NES  ", "NES"), ("Sega Genesis", nil), ("", nil), ("gbx", nil), ("ps4", nil), ("Sony Playstation 4", "PS"),
    ] as [(String, String?)])
    func classicsBadges(platform: String, expected: String?) {
        #expect(classicsBadgeLabel(platform: platform) == expected)
    }

    @Test(arguments: [(29, 100, 29), (0, 10, 0), (1, 3, 33), (2, 3, 66), (57, 100, 57), (9, 10, 90), (10, 10, 100), (0, 0, 0)])
    func achievementPercentTruncatesInFloatAsKotlinDoes(unlocked: Int, total: Int, expected: Int) {
        let entry = FakeData.libraryGame(FakeData.hades, minutes: 10, unlocked: unlocked, total: total)
        #expect(achievementPercent(entry) == expected)
    }

    @Test func onlyClassicsGetConsoleBadges() {
        let classic = FakeData.libraryGame(FakeData.classic, minutes: 10, unlocked: 0, total: 0)
        #expect(classicsBadgeLabel(classic) == "SNES")
        var steam = FakeData.libraryGame(FakeData.hades, minutes: 10, unlocked: 0, total: 0)
        steam.platform = "Nintendo 64"
        #expect(classicsBadgeLabel(steam) == nil)
        #expect(classicsBadgeLabel(platform: nil) == nil)
    }

    @Test(arguments: [("launchbox:77", false, true), ("launchbox:77", true, false), ("steam:77", false, false), ("steam:77", true, false)])
    func recentClassicsShowTheirDefaultCoverWhole(id: String, hasCustomCover: Bool, expected: Bool) {
        let recent = RecentGame(
            game: GameSummary(id: id, title: "", coverUrl: ""), playtimeMinutes: 0, lastPlayedAt: 0,
            achievementsUnlocked: 0, achievementsTotal: 0, isPlayingNow: false, hasCustomCover: hasCustomCover
        )
        #expect(recent.hasClassicCover == expected)
    }

    @Test func steamCoversTryBothSizesThenTheHeader() {
        let base = "https://cdn.steam/apps/1145360/"
        #expect(steamCoverUrls(base + "library_600x900_2x.jpg", preferSmall: false) == [
            base + "library_600x900_2x.jpg", base + "library_600x900.jpg", base + "header.jpg",
        ])
        #expect(steamCoverUrls(base + "library_600x900_2x.jpg", preferSmall: true) == [
            base + "library_600x900.jpg", base + "library_600x900_2x.jpg", base + "header.jpg",
        ])
        #expect(steamCoverUrls(base + "library_600x900.jpg", preferSmall: true) == [base + "library_600x900.jpg"])
        #expect(steamCoverUrls("https://cdn/cover.png", preferSmall: false) == ["https://cdn/cover.png"])
    }

    @Test func platinumNeedsEveryAchievement() {
        #expect(FakeData.libraryGame(FakeData.hades, minutes: 0, unlocked: 5, total: 5).isPlatinum)
        #expect(!FakeData.libraryGame(FakeData.hades, minutes: 0, unlocked: 4, total: 5).isPlatinum)
        #expect(!FakeData.libraryGame(FakeData.hades, minutes: 0, unlocked: 0, total: 0).isPlatinum)
    }

    @Test func cardsReadAsOneSentence() {
        let entry = FakeData.libraryGame(FakeData.hades, minutes: 1_480, unlocked: 30, total: 49)
        #expect(libraryCardDescription(entry, platinum: false) == "Hades, 24 hours played, 30 of 49 achievements")
        let done = FakeData.libraryGame(FakeData.celeste, minutes: 1, unlocked: 2, total: 2)
        #expect(libraryCardDescription(done, platinum: true) == "Celeste, 1 minute played, 2 of 2 achievements, Platinum")
        let bare = FakeData.libraryGame(FakeData.celeste, minutes: 300, unlocked: 0, total: 0)
        #expect(libraryCardDescription(bare, platinum: false) == "Celeste, 5 hours played")
    }

    @Test func storeBadgeLabels() {
        #expect(storeBadgeLabel(steam: true, epic: false) == "Imported from the Steam library linked to this profile.")
        #expect(storeBadgeLabel(steam: false, epic: true) == "Imported from the Epic library linked to this profile.")
        #expect(storeBadgeLabel(steam: true, epic: true) == "Imported from the Steam and Epic Games libraries linked to this profile.")
        #expect(storeBadgeLabel(steam: false, epic: false) == nil)
    }
}
