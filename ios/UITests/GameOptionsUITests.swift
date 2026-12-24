import XCTest

final class GameOptionsUITests: HydraUITestCase {
    private static let witcher = "The Witcher 3: Wild Hunt"
    private static let toastLifetime: TimeInterval = 4
    private static let commitMargin: TimeInterval = 2
    private static let artworkLoading: TimeInterval = 3
    private static let longestHoursEntry = 6
    private static let aboveTheSheet = CGVector(dx: 0.5, dy: 0.1)

    @MainActor
    private func openOptions(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["Game options"].waitOrFail(timeout, "No Game options on the page", file: file, line: line).tap()
        app.buttons["Customize"].waitOrFail(timeout, "Game options didn't open", file: file, line: line)
    }

    @MainActor
    private func openProperties(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        openOptions(app, file: file, line: line)
        app.buttons["Properties"].tap()
        app.navigationBars["Properties"].waitOrFail(timeout, "Properties didn't open over the game page", file: file, line: line)
    }

    @MainActor
    private func waitForToast(_ app: XCUIApplication, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        app.staticTexts[message].waitOrFail(timeout, "No \"\(message)\" toast", file: file, line: line)
    }

    @MainActor
    func testOptionsShowAndroidsRowsInOrder() {
        let app = launch(route: "game")
        openOptions(app)
        snapshot(app, "ios-options")
        let rows = ["Collection, Favorites, RPGs", "Pin game", "Hide from others", "Move to Hidden games", "Customize", "Properties", "Remove from library"]
        let tops = rows.map { app.buttons[$0].waitOrFail(timeout, "No \($0) in the options").frame.minY }
        XCTAssertEqual(tops, tops.sorted(), "The rows aren't in Android's order")
        XCTAssertFalse(app.buttons["Open game page for \(Self.witcher)"].exists, "The options offer to open the page they're on")
        let titled = app.staticTexts.matching(identifier: Self.witcher).allElementsBoundByIndex.contains { $0.isHittable && $0.frame.maxY <= tops[0] }
        XCTAssertTrue(titled, "The options aren't titled with the game")
    }

    @MainActor
    func testPropertiesReturnsToThePageWhereItWas() {
        let app = launch(route: "game")
        app.buttons["Game options"].waitOrFail(timeout)
        let reviews = app.buttons["See all 2 reviews"]
        app.scrollToElement(reviews)
        Flow.waitForThePageToSettle()
        let position = reviews.frame.minY

        openProperties(app)
        Flow.pause(Self.artworkLoading)
        snapshot(app, "ios-properties")
        app.swipeBackFromEdge()
        XCTAssertTrue(app.navigationBars[Self.witcher].waitForExistence(timeout: timeout), "The back swipe didn't return to the game page")
        Flow.waitForThePageToSettle()
        XCTAssertEqual(reviews.frame.minY, position, accuracy: 1, "The page moved after the back swipe")

        openProperties(app)
        app.backButton.tap()
        XCTAssertTrue(app.navigationBars[Self.witcher].waitForExistence(timeout: timeout), "The back button didn't return to the game page")
        Flow.waitForThePageToSettle()
        XCTAssertEqual(reviews.frame.minY, position, accuracy: 1, "The page moved after the back button")
    }

    @MainActor
    func testPinAndUnpin() {
        let app = launch(route: "game")
        openOptions(app)
        app.buttons["Pin game"].tap()
        waitForToast(app, "Game added to pinned")
        openOptions(app)
        app.buttons["Unpin game"].waitOrFail(timeout, "The options still offer to pin a pinned game").tap()
        waitForToast(app, "Game removed from pinned")
        openOptions(app)
        XCTAssertTrue(app.buttons["Pin game"].exists, "The options still offer to unpin")
    }

    @MainActor
    func testCollectionSheetFavoriteAndCreateCollection() {
        let app = launch(route: "game")
        openOptions(app)
        app.buttons["Collection, Favorites, RPGs"].tap()
        let favorites = app.switches["Favorites"].waitOrFail(timeout, "Collection didn't open its sheet")
        favorites.tap()
        waitForToast(app, "Game removed from favorites")
        XCTAssertTrue(app.buttons["Done"].exists, "Taking the game out of Favorites closed the sheet")
        snapshot(app, "game-options-collection")

        app.buttons["Create collection"].tap()
        let name = app.textFields["Enter collection name"].waitOrFail(timeout, "Create collection didn't open its dialog")
        name.tap()
        name.typeText("Road trip")
        app.buttons["Create"].tap()
        waitForToast(app, "Collection created")
        XCTAssertTrue(app.switches["Add to favorites"].waitForExistence(timeout: timeout), "The page's heart is still full")

        openOptions(app)
        XCTAssertTrue(app.buttons["Collection, RPGs, Road trip"].waitForExistence(timeout: timeout), "The game isn't in the collection made from its options")
    }

    @MainActor
    func testPropertiesDialogsChangeThePageBehind() {
        let app = launch(route: "game")
        openProperties(app)

        app.buttons["Change"].waitOrFail(timeout).tap()
        let hours = app.textFields["hours"].waitOrFail(timeout, "Change didn't open Update playtime")
        hours.tap()
        hours.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: Self.longestHoursEntry) + "300")
        app.keyboards.firstMatch.waitOrFail(timeout, "The number pad didn't open")
        Flow.waitForThePageToSettle()
        app.buttons.matching(identifier: "Update playtime").firstMatch.tap()
        waitForToast(app, "Playtime updated successfully")
        app.backButton.tap()
        let played = Flow.labelled(app.staticTexts, beginsWith: "Played for 30")
        XCTAssertTrue(played.waitForExistence(timeout: timeout), "The page kept the old playtime")
        snapshot(app, "game-playtime-updated")

        openProperties(app)
        let reset = app.buttons.matching(identifier: "Reset")
        reset.element(boundBy: 0).waitOrFail(timeout).tap()
        Flow.tapButton(app, "Reset playtime")
        waitForToast(app, "Playtime reset successfully")
        XCTAssertTrue(app.staticTexts["Playtime reset successfully"].waitUntilGone(timeout))
        app.scrollToElement(app.buttons["Remove"])
        reset.element(boundBy: 1).tap()
        Flow.tapButton(app, "Reset achievements")
        waitForToast(app, "Achievements successfully reset")
        app.backButton.tap()
        XCTAssertTrue(app.staticTexts["You haven't played this yet"].waitForExistence(timeout: timeout), "The page kept the playtime after a reset")
        XCTAssertTrue(Flow.labelled(app.staticTexts, beginsWith: "0 of ").waitForExistence(timeout: timeout), "The page kept the achievements after a reset")
    }

    @MainActor
    func testRemoveAsksThenUndoPutsTheGameBack() {
        let app = launch(route: "game")
        openOptions(app)
        let remove = app.buttons["Remove from library"]
        app.coordinate(withNormalizedOffset: Self.aboveTheSheet).tap()
        XCTAssertTrue(remove.waitUntilGone(timeout), "The sheet didn't close on a tap outside")

        openOptions(app)
        remove.tap()
        let alert = app.alerts["Are you sure?"].waitOrFail(timeout, "Remove from library didn't ask to confirm")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitUntilGone(timeout))
        XCTAssertTrue(app.buttons["Game options"].exists, "Cancel removed the game")

        openOptions(app)
        remove.tap()
        alert.waitOrFail(timeout).buttons["Remove"].tap()
        waitForToast(app, "Game removed from library")
        XCTAssertTrue(app.buttons["Add to library"].waitForExistence(timeout: timeout), "The page has no Add to library after removing the game")
        XCTAssertFalse(app.buttons["Game options"].exists, "Game options still shows after removing the game")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "Undo didn't put the game back")
        Flow.pause(Self.toastLifetime + Self.commitMargin)
        XCTAssertTrue(app.buttons["Game options"].exists, "The game went away after Undo")
    }

    @MainActor
    func testRemoveFromPropertiesReturnsToThePageAndLastsWithoutUndo() {
        let app = launch(route: "game")
        openProperties(app)
        app.scrollToElement(app.buttons["Remove"])
        app.buttons["Remove"].tap()
        app.alerts["Are you sure?"].waitOrFail(timeout, "Remove in Properties didn't ask to confirm").buttons["Remove"].tap()
        waitForToast(app, "Game removed from library")
        XCTAssertTrue(app.navigationBars[Self.witcher].waitForExistence(timeout: timeout), "Removing the game left Properties open")
        XCTAssertTrue(app.buttons["Add to library"].waitForExistence(timeout: timeout), "The page has no Add to library after removing the game")
        Flow.pause(Self.toastLifetime + Self.commitMargin)
        XCTAssertTrue(app.buttons["Add to library"].exists, "The game came back by itself")
        app.buttons["Add to library"].tap()
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "The game can't be added again")
    }

    @MainActor
    func testMovingToHiddenGamesOffersToAddAgain() {
        let app = launch(route: "game")
        openOptions(app)
        app.buttons["Move to Hidden games"].tap()
        waitForToast(app, "Moved to Hidden games")
        XCTAssertTrue(app.buttons["Add to library"].waitForExistence(timeout: timeout), "The page still shows the game in the library")
    }

    @MainActor
    func testOfflineEditsKeepTheGameAndSayWhy() {
        let offline = "You're offline. Try again once you're connected."
        let app = launch(route: "game", offline: true)
        openOptions(app)
        app.buttons["Pin game"].tap()
        waitForToast(app, offline)
        XCTAssertTrue(app.staticTexts[offline].waitUntilGone(timeout))

        openOptions(app)
        app.buttons["Remove from library"].tap()
        app.alerts["Are you sure?"].waitOrFail(timeout).buttons["Remove"].tap()
        waitForToast(app, "Game removed from library")
        waitForToast(app, offline)
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "Removing offline took the game out of the library")
    }
}
