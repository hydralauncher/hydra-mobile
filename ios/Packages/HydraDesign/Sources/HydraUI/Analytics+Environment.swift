import SwiftUI

/// Reports that a screen is showing, for usage analytics and crash reports: Android's
/// `HydraAppViewModel.showScreen(name)`.
/// The app reports every tab and `AppRoute` itself, with Android's names (`home`, `game`,
/// `review_thread`, …). A feature calls it only for a screen of its own that isn't a route:
/// `@Environment(\.screen) var screen; screen("compare_picker")`. Names are lowercase
/// `[a-z0-9_]`, at most 64 characters; anything else is reported as `other`.
public struct ScreenAction: Sendable {
    private let action: @MainActor @Sendable (String) -> Void

    public init(_ action: @escaping @MainActor @Sendable (String) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ name: String) {
        action(name)
    }
}

extension EnvironmentValues {
    /// Does nothing until the app provides it (previews).
    @Entry public var screen = ScreenAction { _ in }
}
