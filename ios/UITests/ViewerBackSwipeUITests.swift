import XCTest

final class ViewerBackSwipeUITests: HydraUITestCase {
    @MainActor
    private func openSouvenir() -> XCUIApplication {
        let app = launch(route: "achievements", open: "subpages.fixtures")
        let souvenir = Flow.labelled(app.buttons, beginsWith: "Screenshot taken when")
        souvenir.waitOrFail(timeout, "No achievement shows a souvenir")
        app.scrollToElement(souvenir)
        souvenir.tap()
        app.buttons["Close"].waitOrFail(timeout, "The souvenir didn't open")
        Flow.waitForThePageToSettle()
        return app
    }

    @MainActor
    func testEdgeSwipeClosesASouvenirAndKeepsTheAchievements() {
        let app = openSouvenir()
        app.swipeBackFromEdge()
        XCTAssertTrue(app.buttons["Close"].waitUntilGone(timeout), "The edge swipe left the souvenir open")
        XCTAssertTrue(Flow.labelled(app.buttons, beginsWith: "Screenshot taken when").isHittable, "The edge swipe left the achievements page too")
        snapshot(app, "viewer-souvenir-closed")
    }

    @MainActor
    func testEdgeSwipeTakenBackLeavesTheSouvenirOpen() {
        let app = openSouvenir()
        app.cancelledSwipeBackFromEdge()
        Flow.pause(1)
        XCTAssertTrue(app.buttons["Close"].isHittable, "A swipe taken back closed the souvenir")
    }

    @MainActor
    func testSwipesAwayFromTheEdgeDoNotCloseASouvenir() {
        let app = openSouvenir()
        Flow.drag(app, from: CGVector(dx: 0.3, dy: 0.5), to: CGVector(dx: 0.95, dy: 0.5), hold: 0.01)
        Flow.pause(1)
        XCTAssertTrue(app.buttons["Close"].isHittable, "A sideways drag in the middle closed the souvenir")
        Flow.drag(app, from: CGVector(dx: 0.5, dy: 0.4), to: CGVector(dx: 0.5, dy: 0.9), hold: 0.01)
        XCTAssertTrue(app.buttons["Close"].waitUntilGone(timeout), "A swipe down no longer closes the souvenir")
    }

    @MainActor
    func testEdgeSwipeClosesTheGalleryViewerFromAnyPicture() {
        let app = launch(route: "myProfile", open: "profile.gallery")
        let tile = app.buttons["The Witcher 3: Wild Hunt"].firstMatch
        tile.waitOrFail(timeout, "The gallery's first tile never showed")
        Flow.waitForThePageToSettle()
        tile.tap()
        Flow.labelled(app.staticTexts, beginsWith: "1 of ").waitOrFail(timeout, "The viewer never opened")
        Flow.pause(1)
        Flow.drag(app, from: CGVector(dx: 0.85, dy: 0.5), to: CGVector(dx: 0.05, dy: 0.5), hold: 0.01)
        let second = Flow.labelled(app.staticTexts, beginsWith: "2 of ")
        second.waitOrFail(timeout, "Swiping left didn't page to the second picture")
        Flow.pause(1)

        app.cancelledSwipeBackFromEdge()
        Flow.pause(1)
        XCTAssertTrue(second.isHittable, "A swipe taken back closed the viewer or changed its picture")

        app.swipeBackFromEdge()
        XCTAssertTrue(app.buttons["Close"].waitUntilGone(timeout), "The edge swipe left the viewer open")
        XCTAssertTrue(tile.isHittable, "The edge swipe left the profile too")
    }

    @MainActor
    func testZoomedPicturePansFromTheEdgeInsteadOfClosing() {
        let app = openSouvenir()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        Flow.pause(1)
        app.swipeBackFromEdge()
        Flow.pause(1)
        XCTAssertTrue(app.buttons["Close"].isHittable, "Panning a zoomed picture from the edge closed it")
    }

    @MainActor
    func testEdgeSwipeClosesTheClassicsCover() {
        let app = launch(route: "game", extra: ["-HydraGameFixture", "classic"])
        app.buttons["View the cover"].waitOrFail(timeout, "The classic's hero has no cover to open").tap()
        let front = app.buttons["Super Metroid, front cover"].waitOrFail(timeout, "The cover viewer didn't open")
        Flow.waitForThePageToSettle()
        app.swipeBackFromEdge()
        XCTAssertTrue(front.waitUntilGone(timeout), "The edge swipe left the cover open")
        XCTAssertTrue(app.buttons["View the cover"].isHittable, "The hero's cover didn't come back")
    }
}
