import Foundation
import SwiftUI
import Testing
import UIKit
import HydraDesign
import HydraData
import HydraModel
import HydraUI
@testable import GameFeature

@Suite struct ArtworkAccentTests {
    @Test func greyArtworkKeepsTheDefault() {
        #expect(ArtworkAccent.normalise(RGB(128, 128, 128)) == nil)
        #expect(ArtworkAccent.normalise(RGB(120, 128, 130)) == nil)
    }

    @Test func vibrantArtworkBecomesAReadableMidTone() throws {
        for source in [RGB(255, 0, 0), RGB(20, 200, 60), RGB(30, 60, 220), RGB(250, 210, 20), RGB(160, 40, 200)] {
            let accent = try #require(ArtworkAccent.normalise(source))
            let hsl = ArtworkAccent.toHSL(accent.container)
            #expect(hsl.lightness <= 0.56, "\(source)")
            #expect(hsl.saturation >= 0.44, "\(source)")
            let text = accent.darkContent ? RGB.darkText : RGB.white
            #expect(ArtworkAccent.contrast(text, accent.container) >= ArtworkAccent.minContrast, "\(source)")
        }
    }

    @Test func hueSurvives() throws {
        let accent = try #require(ArtworkAccent.normalise(RGB(30, 60, 220)))
        let before = ArtworkAccent.toHSL(RGB(30, 60, 220)).hue
        let after = ArtworkAccent.toHSL(accent.container).hue
        #expect(abs(before - after) < 3)
    }

    @Test func hslMatchesColorUtils() {
        let red = ArtworkAccent.toHSL(RGB(255, 0, 0))
        #expect(red.hue == 0 && red.saturation == 1 && red.lightness == 0.5)
        #expect(ArtworkAccent.fromHSL(ArtworkAccent.HSL(hue: 120, saturation: 1, lightness: 0.25)) == RGB(0, 128, 0))
        #expect(ArtworkAccent.fromHSL(ArtworkAccent.toHSL(RGB(18, 52, 86))) == RGB(18, 52, 86))
    }

    @Test func contrastIsWCAG() {
        #expect(abs(ArtworkAccent.contrast(.white, RGB(0, 0, 0)) - 21) < 0.01)
        #expect(ArtworkAccent.contrast(.white, .white) == 1)
    }

    @Test func paletteFindsTheVibrantColour() {
        // Mostly dark grey with a band of strong blue: the blue is the accent's source.
        var pixels: [UInt8] = []
        for index in 0..<(64 * 64) {
            let blue = index % 64 < 20
            pixels += blue ? [30, 80, 230, 255] : [40, 40, 40, 255]
        }
        let source = ArtworkPalette.accentSource(rgba: pixels)
        #expect(source.map { $0.blue > $0.red && $0.blue > 150 } == true)
    }

    @Test func redArtworkTakesDarkInk() throws {
        // WCAG prefers dark text on pure red (4.6:1 against 4.0:1 for white); the button's own
        // luminance rule would pick white, so the page sets the accent's ink itself.
        let accent = try #require(ArtworkAccent.normalise(RGB(255, 0, 0)))
        #expect(accent.darkContent)
        #expect(!ColorMath.prefersDarkContent(on: accent.container.color))
        #expect(ArtworkAccent.accentColors(RGB(255, 0, 0))?.content == HydraColors.background)
    }

    @Test func fewColoursComeBackInKeyOrder() {
        func pixels(_ rgb: RGB, _ count: Int) -> [UInt8] {
            Array(repeating: [UInt8(rgb.red), UInt8(rgb.green), UInt8(rgb.blue), 255], count: count).flatMap { $0 }
        }
        let rgba = pixels(RGB(40, 80, 200), 3) + pixels(RGB(200, 40, 80), 5) + pixels(RGB(40, 200, 80), 2)
        let swatches = ArtworkPalette.swatches(rgba: rgba)
        #expect(swatches.map(\.rgb) == [RGB(40, 80, 200), RGB(40, 200, 80), RGB(200, 40, 80)])
        #expect(swatches.map(\.population) == [3, 2, 5])
    }

    /// Values from a line-by-line port of AndroidX `ColorCutQuantizer` (Java `PriorityQueue`
    /// order, `findSplitPoint`, `Math.round` averages).
    @Test func medianCutMatchesPalette() {
        let blues: [UInt8] = (4...20).flatMap { (blue: Int) -> [UInt8] in [0, 0, UInt8(blue << 3), 255] }
        let swatches = ArtworkPalette.swatches(rgba: blues)
        #expect(swatches.map(\.rgb.blue) == [88, 128, 32, 64, 96, 152, 48, 144, 72, 104, 136, 160, 56, 40, 120, 112])
        #expect(swatches.map(\.population) == [2] + Array(repeating: 1, count: 15))

        var mixed: [UInt8] = []
        for index in 0..<40 {
            let pixel = [UInt8((index * 37) % 256), UInt8((index * 91 + 40) % 256), UInt8((index * 53 + 90) % 256), 255]
            mixed += Array(repeating: pixel, count: 1 + index % 5).flatMap { $0 }
        }
        let expected: [(RGB, Int)] = [
            (RGB(80, 208, 168), 7), (RGB(200, 216, 40), 13), (RGB(168, 80, 200), 7), (RGB(136, 160, 48), 18),
            (RGB(64, 32, 0), 7), (RGB(152, 8, 120), 8), (RGB(104, 56, 232), 7), (RGB(64, 96, 56), 14),
            (RGB(40, 248, 216), 5), (RGB(160, 136, 248), 3), (RGB(184, 232, 96), 1), (RGB(0, 32, 56), 10),
            (RGB(224, 64, 112), 8), (RGB(224, 192, 240), 3), (RGB(0, 160, 192), 5), (RGB(32, 136, 136), 4),
        ]
        let quantized = ArtworkPalette.swatches(rgba: mixed)
        #expect(quantized.map(\.rgb) == expected.map(\.0))
        #expect(quantized.map(\.population) == expected.map(\.1))
    }

    @Test func artworkIsSampledAtPalettesSize() throws {
        // Coil fits the decode inside 256 (400×300 → 256×192), then Palette scales it to about
        // 112×112 pixels, rounding each side up.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }()).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        let pixels = try #require(ArtworkPalette.pixels(of: image))
        #expect(pixels.count == 130 * 97 * 4)
    }

    @Test func paletteSkipsNearBlackAndWhite() {
        let white: [UInt8] = [255, 255, 255, 255]
        let black: [UInt8] = [0, 0, 0, 255]
        let pixels = Array(repeating: white, count: 16).flatMap { $0 } + Array(repeating: black, count: 16).flatMap { $0 }
        #expect(ArtworkPalette.accentSource(rgba: pixels) == nil)
    }
}

@Suite struct GameRoutesTests {
    @Test func screenshotRouteCarriesTheShownScreenshots() {
        let refs = [ScreenshotRef(ownerId: "o", screenshotId: "1"), ScreenshotRef(ownerId: "o", screenshotId: "2")]
        #expect(ScreenshotBrowse.route(refs[1], browse: refs) == .screenshot(ownerId: "o", screenshotId: "2", browse: ["o/1", "o/2"]))
    }

    @Test func nextSuggestionStaysInSurpriseMode() {
        #expect(GameRoutes.surprise(gameId: "steam:1") == .game(gameId: "steam:1", fromSurprise: true))
    }

    @Test func leaderboardRouteDropsABlankCover() {
        let route = GameRoutes.leaderboard(gameId: "steam:1", title: "Game", coverUrl: "", period: .allTime, scope: .friends, metricId: "streak")
        #expect(route == .leaderboard(period: LeaderboardPeriod.allTime.apiValue, scope: LeaderboardScope.friends.apiValue, metricId: "streak", gameId: "steam:1", title: "Game", coverURL: nil))
    }
}

@Suite struct GameSectionRulesTests {
    private func achievement(_ id: String, hidden: Bool = false, unlockedAt: Int64? = nil) -> Achievement {
        Achievement(id: id, name: id, description: nil, iconUrl: "", lockedIconUrl: nil, points: nil, unlockedAt: unlockedAt, hidden: hidden)
    }

    @Test func previewHidesSpoilersAndPutsLatestUnlocksFirst() {
        let achievements = [
            achievement("a", unlockedAt: 10),
            achievement("secret", hidden: true),
            achievement("b"),
            achievement("c", unlockedAt: 30),
            achievement("d", unlockedAt: 20),
            achievement("e"),
        ]
        #expect(achievementsPreview(achievements, inLibrary: true, showHidden: false).map(\.id) == ["c", "d", "a", "b"])
        #expect(achievementsPreview(achievements, inLibrary: false, showHidden: false).map(\.id) == ["a", "b", "c", "d"])
        #expect(achievementsPreview(achievements, inLibrary: false, showHidden: true).map(\.id) == ["a", "secret", "b", "c"])
    }

    @Test func unlocksAtTheSameTimeKeepTheGamesOrder() {
        let achievements = (0..<12).map { achievement("a\($0)", unlockedAt: $0 == 11 ? 20 : 10) }
        #expect(achievementsPreview(achievements, inLibrary: true, showHidden: false).map(\.id) == ["a11", "a0", "a1", "a2"])
    }

    @Test func detailRowsSkipBlanks() {
        var game = FakeData.witcher
        game.publisher = "  "
        game.platform = nil
        let rows = detailRows(game: game, regions: [.usa, .japan])
        #expect(rows.map(\.label) == ["Regions", "Developer", "Release date"])
        #expect(rows.first?.value == "USA, Japan")
    }

    @Test func lastPlayedCountsCalendarDays() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let enUS = Locale(identifier: "en_US")
        let now: Int64 = 1_765_800_000_000 // 2025-12-15 12:00 UTC
        let hour: Int64 = 3_600_000
        #expect(lastPlayedText(now - hour, now: now, timeZone: utc, locale: enUS) == "Last played today")
        #expect(lastPlayedText(now - 14 * hour, now: now, timeZone: utc, locale: enUS) == "Last played yesterday")
        #expect(lastPlayedText(now - 72 * hour, now: now, timeZone: utc, locale: enUS) == "Last played 3 days ago")
        #expect(lastPlayedText(now - 30 * 24 * hour, now: now, timeZone: utc, locale: enUS) == "Last played Nov 15, 2025")
    }

    @Test func lastPlayedAheadOfTheClockLooksForward() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let enUS = Locale(identifier: "en_US")
        let now: Int64 = 1_765_800_000_000 // 2025-12-15 12:00 UTC
        let hour: Int64 = 3_600_000
        #expect(lastPlayedText(now + 14 * hour, now: now, timeZone: utc, locale: enUS) == "Last played tomorrow")
        #expect(lastPlayedText(now + 72 * hour, now: now, timeZone: utc, locale: enUS) == "Last played in 3 days")
    }

    @Test func fixturesReshapeTheGame() {
        let details = FakeData.details(for: FakeData.witcher)
        #expect(GameDebugFixture.full.details(details).media.first?.type == .video)
        #expect(GameDebugFixture.bare.details(details).reviews.isEmpty)
        #expect(GameDebugFixture.mature.details(details).game.isAdultOnly)
        #expect(GameDebugFixture.classic.details(details).game.shop == LibraryGame.classicsShop)
    }
}

@MainActor
@Suite struct TrailerPlaybackTests {
    @Test func autoplayFollowsThePreferenceAndTheNetwork() {
        #expect(MediaCarousel.autoplays(.always, unmetered: false))
        #expect(MediaCarousel.autoplays(.wifiOnly, unmetered: true))
        #expect(!MediaCarousel.autoplays(.wifiOnly, unmetered: false))
        #expect(!MediaCarousel.autoplays(.off, unmetered: true))
    }

    @Test func aCoveredPreviewKeepsItsPlayer() throws {
        let controller = TrailerController()
        let url = "file:///nonexistent/trailer.mp4"
        controller.load(url: url, inline: true, autoplay: true, onError: {})
        let player = try #require(controller.player)
        #expect(player.isMuted)
        controller.suspend()
        #expect(controller.player === player)
        #expect(player.rate == 0)
        // Back on screen: `.task(id:)` loads again, which resumes the same player.
        controller.load(url: url, inline: true, autoplay: true, onError: {})
        #expect(controller.player === player)
        #expect(player.rate > 0)
        controller.load(url: "file:///nonexistent/other.mp4", inline: true, autoplay: true, onError: {})
        #expect(controller.player !== player)
        controller.release()
        #expect(controller.player == nil)
    }

    @Test func aFullScreenTrailerComesBackAsItWasLeft() throws {
        let controller = TrailerController()
        let url = "file:///nonexistent/trailer.mp4"
        controller.load(url: url, inline: false, autoplay: true, onError: {})
        let player = try #require(controller.player)
        #expect(!player.isMuted)
        player.pause()
        controller.load(url: url, inline: false, autoplay: true, onError: {})
        #expect(controller.player === player)
        #expect(player.rate == 0)
        controller.release()
        #expect(controller.player == nil)
    }
}

@Suite struct MediaTitleTests {
    @Test func untitledMediaIsNamedByKindAndCountedPerKind() {
        let media = [
            GameMedia(type: .video, thumbnailUrl: "t", fullUrl: "v"),
            GameMedia(type: .video, thumbnailUrl: "t", fullUrl: "w", title: "Launch Trailer"),
            GameMedia(type: .screenshot, thumbnailUrl: "s1", fullUrl: "s1"),
            GameMedia(type: .screenshot, thumbnailUrl: "s2", fullUrl: "s2"),
        ]
        #expect((0..<4).map(media.titleAt) == ["Trailer", "Launch Trailer", "Screenshot 1", "Screenshot 2"])
    }
}
