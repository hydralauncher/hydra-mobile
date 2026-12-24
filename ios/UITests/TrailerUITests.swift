import XCTest

final class TrailerUITests: HydraUITestCase {
    private let viewerClose = "xmark"

    @MainActor
    private func openTrailer() -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(route: "game", extra: ["-HydraGameFixture", "full"])
        app.buttons["Fullscreen"].firstMatch.waitOrFail(timeout, "The game page has no media").tap()
        app.buttons[viewerClose].waitOrFail(timeout, "The full-screen viewer didn't open")
        XCTAssertTrue(Flow.until(30) { self.elapsed(app) >= 3 }, "The trailer didn't play in our viewer")
        return app
    }

    @MainActor
    private func withControls<Value>(_ app: XCUIApplication, _ read: () -> Value?) -> Value? {
        for _ in 0..<8 {
            if let value = read() { return value }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
            Flow.pause(0.4)
        }
        return nil
    }

    @MainActor
    private func tapControl(_ app: XCUIApplication, _ identifier: String, until done: () -> Bool) -> Bool {
        for _ in 0..<3 {
            guard let frame = withControls(app, { try? app.buttons[identifier].snapshot().frame }) else { return false }
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
            if Flow.until(3, done) { return true }
        }
        return false
    }

    @MainActor
    private func elapsed(_ app: XCUIApplication) -> Int {
        guard let label = withControls(app, { try? app.staticTexts["Elapsed Time"].snapshot().label }) else { return -1 }
        let parts = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    @MainActor
    private func enterSystemFullScreen(_ app: XCUIApplication) {
        XCTAssertTrue(tapControl(app, "Fullscreen Button") { !app.buttons[self.viewerClose].isHittable }, "The system's full screen didn't cover our viewer")
        Flow.pause(1)
    }

    @MainActor
    private func leaveSystemFullScreen(_ app: XCUIApplication) {
        XCTAssertTrue(tapControl(app, "Close Button") { app.buttons[self.viewerClose].isHittable }, "Leaving the system's full screen didn't bring our viewer back")
        Flow.pause(1)
    }

    @MainActor
    private func state(_ app: XCUIApplication) -> String {
        withControls(app) { try? app.buttons["Play/Pause"].snapshot().label } ?? ""
    }

    @MainActor
    func testSystemFullScreenGoesOnWhereTheTrailerWasAndComesBackPlaying() {
        let app = openTrailer()
        let before = elapsed(app)
        enterSystemFullScreen(app)
        XCTAssertGreaterThanOrEqual(elapsed(app), before, "The trailer started again in the system's full screen")
        snapshot(app, "trailer-system-full-screen")
        let during = elapsed(app)
        XCTAssertTrue(Flow.until(timeout) { self.elapsed(app) > during }, "The trailer froze in the system's full screen")

        leaveSystemFullScreen(app)
        let back = elapsed(app)
        XCTAssertGreaterThanOrEqual(back, during, "The trailer started again after the system's full screen")
        XCTAssertTrue(Flow.until(timeout) { self.elapsed(app) > back }, "The trailer that was playing came back paused")
        snapshot(app, "trailer-back-in-viewer")
    }

    @MainActor
    func testATrailerPausedInSystemFullScreenComesBackPausedWhereItWas() {
        let app = openTrailer()
        enterSystemFullScreen(app)
        XCTAssertTrue(tapControl(app, "Play/Pause") { self.state(app) == "Play" }, "The trailer didn't pause")
        let paused = elapsed(app)
        leaveSystemFullScreen(app)
        Flow.pause(2)
        XCTAssertEqual(state(app), "Play", "A paused trailer started playing on the way back")
        XCTAssertLessThanOrEqual(abs(elapsed(app) - paused), 1, "A paused trailer moved on the way back")
    }

    @MainActor
    func testSystemFullScreenRotatesAndClosingTheViewerLocksPortraitAgain() {
        let app = openTrailer()
        enterSystemFullScreen(app)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(Flow.until(timeout) { app.frame.width > app.frame.height }, "The system's full screen didn't rotate")
        Flow.pause(1)
        snapshot(app, "trailer-landscape")
        leaveSystemFullScreen(app)
        app.buttons[viewerClose].tap()
        XCTAssertTrue(Flow.until(timeout) { app.frame.height > app.frame.width }, "The page stayed in landscape after the viewer closed")
        XCTAssertTrue(app.buttons["Game options"].waitForExistence(timeout: timeout), "The game page isn't back")
    }

    @MainActor
    func testEdgeSwipeClosesTheTrailerAndTakenBackKeepsIt() {
        let app = openTrailer()
        app.cancelledSwipeBackFromEdge()
        Flow.pause(1)
        XCTAssertTrue(app.buttons[viewerClose].isHittable, "A swipe taken back closed the trailer")
        app.swipeBackFromEdge()
        XCTAssertTrue(app.buttons[viewerClose].waitUntilGone(timeout), "The edge swipe left the trailer open")
        XCTAssertTrue(app.buttons["Game options"].isHittable, "The edge swipe left the game page too")
    }
}
