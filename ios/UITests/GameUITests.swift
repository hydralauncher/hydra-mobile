import XCTest

/// The game page: Add to library (and its Undo), the heart, the options sheet, and the reviews
/// flow (all reviews, a review's thread, back). The fake details follow the fake library, as the
/// live ones merge `library.games()`, so each edit shows on the page and in the Library tab.
final class GameUITests: HydraUITestCase {
    /// Celeste, from the Witcher page's similar games: a game that isn't in the fake library.
    @MainActor
    func openCeleste() -> XCUIApplication {
        let app = launch(route: "game")
        let celeste = app.buttons["Celeste"]
        app.buttons["Game options"].waitOrFail(timeout)
        app.scrollToElement(celeste)
        celeste.tap()
        app.navigationBars["Celeste"].waitOrFail(timeout, "Celeste's page didn't open from the similar games")
        return app
    }

    /// "Add to library" offers Undo, which keeps the game out of the library; added again, it
    /// shows in the Library tab. (Undo comes straight away: the toast holds 4 s, less than a tab
    /// switch takes here.)
    @MainActor
    func testAddToLibraryUndoThenAdd() {
        let app = openCeleste()
        let add = app.buttons["Add to library"].waitOrFail(timeout, "A game outside the library has no Add to library")
        XCTAssertFalse(app.buttons["Game options"].exists, "Game options shows for a game outside the library")
        snapshot(app, "game-not-in-library")

        add.tap()
        let added = app.staticTexts["Added to your library"]
        XCTAssertTrue(added.waitForExistence(timeout: timeout), "No toast after adding")
        snapshot(app, "game-added")
        app.buttons["Undo"].waitOrFail(2, "The Added toast has no Undo").tap()
        XCTAssertTrue(added.waitUntilGone(timeout), "The toast stayed after Undo")
        app.tapTab("Library")
        app.libraryCard("Hades").waitOrFail(timeout)
        XCTAssertFalse(app.libraryCard("Celeste").exists, "Celeste is in the library after Undo")

        app.tapTab("Home")
        app.navigationBars["Celeste"].waitOrFail(timeout, "Home lost Celeste's page")
        add.waitOrFail(timeout).tap()
        XCTAssertTrue(added.waitForExistence(timeout: timeout), "No toast after adding again")
        // In the library now, the page swaps Add to library for the playtime line and offers options.
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "Game options didn't show once the game was in the library")
        XCTAssertTrue(add.waitUntilGone(timeout), "Add to library still shows after adding")
        snapshot(app, "game-in-library")
        app.tapTab("Library")
        XCTAssertTrue(app.libraryCard("Celeste").waitForExistence(timeout: timeout), "Celeste isn't in the Library tab after adding it")
        snapshot(app, "game-added-library")
    }

    /// The heart on a game in the library toggles its favourite, with no toast (as on Android).
    @MainActor
    func testFavoriteToggles() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout).tap()
        let heart = app.switches["Add to favorites"].waitOrFail(timeout, "No heart on the game page")
        XCTAssertEqual(heart.value as? String, "0")
        heart.tap()
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2), "Favouriting showed a toast")
        XCTAssertTrue(app.switches["Remove from favorites"].waitForExistence(timeout: timeout), "The heart didn't turn into Remove from favorites")
        snapshot(app, "game-favorite")

        // Hades is a favourite now: its actions in Library list it under Favorites.
        app.backButton.tap()
        app.navigationBars["Library"].waitOrFail(timeout)
        openActions(app, "Hades")
        // The Collection row reads its membership out with its title.
        XCTAssertTrue(app.buttons["Collection, Favorites"].exists, "The heart didn't make Hades a favourite")
    }

    /// The heart on a game outside the library adds it, favourited, with the Added toast.
    @MainActor
    func testFavoriteOnAGameOutsideTheLibraryAddsIt() {
        let app = openCeleste()
        let add = app.buttons["Add to library"].waitOrFail(timeout)
        app.switches["Add to favorites"].waitOrFail(timeout).tap()
        XCTAssertTrue(app.staticTexts["Added to your library"].waitForExistence(timeout: timeout), "No Added toast")
        XCTAssertTrue(app.switches["Remove from favorites"].waitForExistence(timeout: timeout), "The heart didn't fill once the game was added")
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "Game options didn't show once the game was in the library")
        snapshot(app, "game-favorite-added")
        XCTAssertFalse(add.exists, "Add to library still shows after the game was added")

        app.tapTab("Library")
        app.libraryCard("Celeste").waitOrFail(timeout, "The heart didn't add Celeste to the library")
        openActions(app, "Celeste")
        XCTAssertTrue(app.buttons["Collection, Favorites"].exists, "Celeste was added but not favourited")
    }

    @MainActor
    func testOptionsSheetDismissThenRemove() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout).tap()
        let options = app.buttons["Game options"].waitOrFail(timeout)
        options.tap()
        let remove = app.buttons["Remove from library"].waitOrFail(timeout, "Game options didn't open")
        XCTAssertFalse(app.popovers.firstMatch.exists, "Game options opened a popover instead of a sheet")
        XCTAssertGreaterThan(remove.frame.minY, app.frame.midY, "Game options aren't at the bottom of the screen")
        XCTAssertTrue(app.staticTexts.matching(identifier: "Hades").allElementsBoundByIndex.contains { $0.isHittable && $0.frame.maxY <= remove.frame.minY }, "The sheet isn't titled with the game")
        snapshot(app, "game-options")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        XCTAssertTrue(remove.waitUntilGone(timeout), "The sheet didn't close on a tap outside")
        XCTAssertFalse(app.staticTexts["Removed from your library"].exists, "A tap outside the sheet removed the game")

        options.tap()
        remove.waitOrFail(timeout, "Game options didn't open again").tap()
        XCTAssertTrue(app.staticTexts["Removed from your library"].waitForExistence(timeout: timeout), "No toast after removing")
        snapshot(app, "game-removed")

        // The toast holds 4 s: straight back to Library, then Undo.
        app.backButton.tap()
        XCTAssertTrue(app.libraryCard("Hades").waitUntilGone(timeout), "Hades is still in the Library tab after removing it")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.libraryCard("Hades").waitForExistence(timeout: timeout), "Undo didn't put Hades back")
    }

    @MainActor
    func testOptionsOfflineKeepsTheGameAndSaysWhy() {
        let app = launch(route: "game", offline: true, extra: ["-HydraGameFixture", "full"])
        app.buttons["Game options"].waitOrFail(timeout).tap()
        app.buttons["Remove from library"].waitOrFail(timeout, "Game options didn't open").tap()
        XCTAssertTrue(app.staticTexts["You're offline. Try again once you're connected."].waitForExistence(timeout: timeout), "Removing offline didn't say why nothing happened")
        XCTAssertTrue(app.buttons["Game options"].exists, "Removing offline took the game out of the library")
    }

    /// Long-presses a Library card until its actions sheet shows.
    @MainActor
    func openActions(_ app: XCUIApplication, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        app.libraryCard(title).waitOrFail(timeout).press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: timeout), "A long press on \(title) didn't open its actions", file: file, line: line)
    }

    /// See all reviews, a review's thread, then back to the reviews (the edge swipe) and back to
    /// the game (the back button).
    @MainActor
    func testReviewsThreadAndBack() {
        let app = launch(route: "game")
        let seeAll = app.buttons["See all 2 reviews"]
        app.buttons["Game options"].waitOrFail(timeout)
        app.scrollToElement(seeAll)
        seeAll.tap()
        let reviews = app.navigationBars["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: timeout), "See all reviews didn't open Reviews")
        snapshot(app, "game-reviews")

        app.staticTexts["Best open world I have ever played."].waitOrFail(timeout, "Ana's review didn't show").tap()
        XCTAssertTrue(app.staticTexts["Agree, the Bloody Baron quest alone is worth it."].waitForExistence(timeout: timeout), "Tapping the review didn't open its thread")
        XCTAssertTrue(app.navigationBars.staticTexts["Review"].exists, "The thread's bar isn't subtitled Review")
        snapshot(app, "game-review-thread")

        app.swipeBackFromEdge()
        XCTAssertTrue(reviews.waitForExistence(timeout: timeout), "The edge swipe from the thread didn't return to Reviews")
        app.backButton.tap()
        XCTAssertTrue(app.navigationBars["The Witcher 3: Wild Hunt"].waitForExistence(timeout: timeout), "Back from Reviews didn't return to the game page")
        XCTAssertTrue(app.buttons["Game options"].exists)
    }

    /// A classic's cover lifts into the cover viewer, turns over on a tap and back on another,
    /// and Close lands it back in the hero.
    @MainActor
    func testClassicsCoverTurnsOverAndCloses() {
        let app = launch(route: "game", extra: ["-HydraGameFixture", "classic"])
        app.buttons["View the cover"].waitOrFail(timeout, "The classic's hero has no cover to open").tap()
        let front = app.buttons["Super Metroid, front cover"].waitOrFail(timeout, "The cover viewer didn't open")
        snapshot(app, "game-cover-front")
        front.tap()
        let back = app.buttons["Super Metroid, back cover"].waitOrFail(timeout, "A tap didn't turn the cover over")
        snapshot(app, "game-cover-back")
        back.tap()
        app.buttons["Super Metroid, front cover"].waitOrFail(timeout, "A second tap didn't turn it face up")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Super Metroid, front cover"].waitUntilGone(timeout), "Close left the cover viewer open")
        XCTAssertTrue(app.buttons["View the cover"].isHittable, "The hero's cover didn't come back after closing")
    }
}
