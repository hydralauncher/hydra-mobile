import XCTest

final class RecompilationUITests: HydraUITestCase {
    private let timeToScrollThroughAndCollapse: TimeInterval = 15

    @MainActor
    private func collapseUnobserved(_ state: String) -> XCUIApplication {
        let app = launch(route: "recompilation", open: "\(state),shell.scrollThroughToEnd")
        Flow.pause(timeToScrollThroughAndCollapse)
        return app
    }

    @MainActor
    private func assertBelowTheBar(_ element: XCUIElement, in app: XCUIApplication, within distance: CGFloat) {
        XCTAssertTrue(element.exists && element.isHittable, "Show less left \(element) off the screen")
        let gap = element.frame.minY - app.navigationBars.firstMatch.frame.maxY
        XCTAssertTrue((0..<distance).contains(gap), "Show less left \(element) \(gap) pt below the bar")
    }

    @MainActor
    func testShowLessAtTheEndOfALongReadme() {
        let app = collapseUnobserved("recompilation.longCollapse")
        snapshot(app, "readme-collapsed")
        assertBelowTheBar(app.staticTexts["README"], in: app, within: 60)
        XCTAssertTrue(app.buttons["Show full README"].isHittable, "The preview isn't on screen")
    }

    @MainActor
    func testShowLessAtTheEndOfLongReleaseNotes() {
        let app = collapseUnobserved("recompilation.longNotesCollapse")
        snapshot(app, "notes-collapsed")
        assertBelowTheBar(app.staticTexts["Version 1.32"], in: app, within: 300)
        XCTAssertTrue(app.buttons["Show more"].isHittable, "The preview isn't on screen")
    }
}
