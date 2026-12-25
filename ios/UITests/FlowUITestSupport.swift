import XCTest
import UIKit

/// Helpers for the flow suites (Screenshots, Profile, Notifications, Settings, Search, Home,
/// Onboarding). A namespace rather than extensions on the shared types, so another suite's helpers
/// can't collide with these names.
@MainActor
enum Flow {
    /// Polls `condition` until it holds or `timeout` passes. For a label or value that changes in
    /// place, which `waitForExistence` can't wait for.
    @discardableResult
    static func until(_ timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    /// Lets an animation or a debounce settle.
    static func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    static func predicate(_ format: String, _ args: Any...) -> NSPredicate {
        NSPredicate(format: format, argumentArray: args)
    }

    /// The first element of `query` whose label starts with `prefix`.
    static func labelled(_ query: XCUIElementQuery, beginsWith prefix: String) -> XCUIElement {
        query.matching(predicate("label BEGINSWITH %@", prefix)).firstMatch
    }

    /// The first element of `query` whose label contains `text`.
    static func labelled(_ query: XCUIElementQuery, contains text: String) -> XCUIElement {
        query.matching(predicate("label CONTAINS %@", text)).firstMatch
    }

    /// The first hittable element of `query`, waiting up to `timeout` for one. Menus, dialogs and
    /// sheets often leave a copy of a label behind (a row's value, a menu's own button), so tap the
    /// one on top.
    static func hittable(_ query: XCUIElementQuery, timeout: TimeInterval = 10) -> XCUIElement? {
        var found: XCUIElement?
        until(timeout) {
            found = query.allElementsBoundByIndex.first { $0.exists && $0.isHittable }
            return found != nil
        }
        return found
    }

    /// Taps the hittable button labelled `label` (a menu item, a dialog's action), failing when none shows.
    static func tapButton(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        guard let button = hittable(app.buttons.matching(predicate("label == %@", label)), timeout: timeout) else {
            XCTFail("No hittable \"\(label)\" button", file: file, line: line)
            return
        }
        button.tap()
    }

    static func keyboardShown(_ app: XCUIApplication) -> Bool {
        app.keyboards.firstMatch.exists
    }

    /// A slow drag from `from` to `to` (normalized window coordinates), as a finger would: unlike
    /// `swipeLeft()`, it starts where it's told, so it can stay clear of the screen edges.
    static func drag(_ app: XCUIApplication, from: CGVector, to: CGVector, hold: TimeInterval = 0.05) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: from)
            .press(forDuration: hold, thenDragTo: window.coordinate(withNormalizedOffset: to))
    }

    static func pullDown(_ app: XCUIApplication) {
        let nearTheTop = CGVector(dx: 0.5, dy: 0.3)
        let nearTheBottom = CGVector(dx: 0.5, dy: 0.85)
        drag(app, from: nearTheTop, to: nearTheBottom)
    }

    static func waitForThePageToSettle() {
        let settleTime: TimeInterval = 1.5
        pause(settleTime)
    }

    /// Swipes up over `container` until `element` is hittable, at most `attempts` times.
    @discardableResult
    static func scrollTo(_ element: XCUIElement, in container: XCUIElement, attempts: Int = 6) -> Bool {
        for _ in 0..<attempts {
            if element.exists && element.isHittable { return true }
            container.swipeUp(velocity: .slow)
        }
        return element.exists && element.isHittable
    }

    /// The share of sampled pixels in the window's middle band that aren't the near-black
    /// background: about 0 for a blank screen, well above it once covers and art draw.
    static func inkRatio(_ app: XCUIApplication, top: CGFloat = 0.15, bottom: CGFloat = 0.85) -> Double {
        guard let image = app.screenshot().image.cgImage else { return 0 }
        let width = 60, height = 130
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        // Bitmap rows run bottom-up after `draw`; the band is symmetric enough not to care.
        let rows = Int(CGFloat(height) * top)..<Int(CGFloat(height) * bottom)
        var ink = 0, total = 0
        for y in rows {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
                if max(r, g, b) > 60 { ink += 1 }
                total += 1
            }
        }
        return total == 0 ? 0 : Double(ink) / Double(total)
    }

    static func screenshots(during steps: () -> Void) -> [XCUIScreenshot] {
        let interval: TimeInterval = 0.1
        var shots: [XCUIScreenshot] = []
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { shots.append(XCUIScreen.main.screenshot()) }
        }
        RunLoop.current.add(timer, forMode: .common)
        steps()
        timer.invalidate()
        return shots
    }

    static func brightness(_ screenshot: XCUIScreenshot, in area: CGRect) -> Double {
        guard let image = screenshot.image.cgImage else { return 0 }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let pixels = CGRect(x: area.minX * width, y: area.minY * height, width: area.width * width, height: area.height * height)
        guard let crop = image.cropping(to: pixels) else { return 0 }
        var average: UInt8 = 0
        let context = CGContext(
            data: &average, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )
        context?.interpolationQuality = .medium
        context?.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(average)
    }

    /// Text dumped to the result bundle next to the screenshots, for diagnosing a failure.
    static func attachTree(_ app: XCUIApplication, _ name: String, to test: XCTestCase) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
