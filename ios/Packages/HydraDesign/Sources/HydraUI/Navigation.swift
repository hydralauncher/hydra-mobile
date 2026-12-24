import SwiftUI

/// Pushes a route onto the current tab's stack: `@Environment(\.navigate) var navigate; navigate(.game(gameId: id))`.
/// Prefer `NavigationLink(value:)` for plain rows; use this from buttons and view models' callbacks.
public struct NavigateAction: Sendable {
    private let action: @MainActor @Sendable (AppRoute) -> Void

    public init(_ action: @escaping @MainActor @Sendable (AppRoute) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ route: AppRoute) {
        action(route)
    }
}

/// Stack edits beyond a push, Android's `popUpTo` navigations: `@Environment(\.stack) var stack`.
/// - `replaceTop(_:)` swaps the screen on top for `route`: the surprise game rolling again
///   (`replaceWithSurpriseGame`), the next screenshot while browsing (`replaceScreenshot`).
/// - `back(to:orPush:)` pops to the previous screen when it is `matches`, else pushes `route`:
///   `navigateBackToGame`.
public struct StackAction: Sendable {
    private let replace: @MainActor @Sendable (AppRoute) -> Void
    private let backOrPush: @MainActor @Sendable (@MainActor (AppRoute) -> Bool, AppRoute) -> Void

    public init(
        replaceTop: @escaping @MainActor @Sendable (AppRoute) -> Void,
        backOrPush: @escaping @MainActor @Sendable (@MainActor (AppRoute) -> Bool, AppRoute) -> Void
    ) {
        replace = replaceTop
        self.backOrPush = backOrPush
    }

    @MainActor public func replaceTop(_ route: AppRoute) {
        replace(route)
    }

    @MainActor public func back(to matches: @MainActor (AppRoute) -> Bool, orPush route: AppRoute) {
        backOrPush(matches, route)
    }

    public static let none = StackAction(replaceTop: { _ in }, backOrPush: { _, _ in })
}

/// Switches tab ("See library" on Home opens the Library tab).
public struct SelectTabAction: Sendable {
    private let action: @MainActor @Sendable (AppTab) -> Void

    public init(_ action: @escaping @MainActor @Sendable (AppTab) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ tab: AppTab) {
        action(tab)
    }
}

/// Whether someone is signed in, and how to ask them to. Android's `AccountAccess` /
/// `LocalAccountAccess`: account areas and actions call `requestSignIn()` when signed out.
public struct AccountAccess: Sendable {
    public let signedIn: Bool
    private let signIn: @MainActor @Sendable () -> Void

    public init(signedIn: Bool, requestSignIn: @escaping @MainActor @Sendable () -> Void) {
        self.signedIn = signedIn
        self.signIn = requestSignIn
    }

    @MainActor public func requestSignIn() {
        signIn()
    }

    public static let signedOut = AccountAccess(signedIn: false, requestSignIn: {})
}

/// Shows a transient message over the tab bar (Android's snackbar): the glass toast on the
/// "Sheets, dialogs & toasts" artboard. `toast(.init("Added to your library", action: .init("Undo") { … }))`.
public struct ToastAction: Sendable {
    private let action: @MainActor @Sendable (Toast) -> Void

    public init(_ action: @escaping @MainActor @Sendable (Toast) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ toast: Toast) {
        action(toast)
    }
}

public struct OpenAppSettingsAction: Sendable {
    private let action: @MainActor @Sendable () -> Void

    public init(_ action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction() {
        action()
    }
}

public struct OpenGameMenuAction: Sendable {
    private let action: @MainActor @Sendable () -> Void

    public init(_ action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction() {
        action()
    }
}

public struct ClearChatNotificationsAction: Sendable {
    private let action: @MainActor @Sendable (String) -> Void

    public init(_ action: @escaping @MainActor @Sendable (String) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(friendId: String) {
        action(friendId)
    }
}

public struct Toast: Identifiable, Sendable {
    public struct Action: Sendable {
        public let title: String
        public let perform: @MainActor @Sendable () -> Void

        public init(_ title: String, perform: @escaping @MainActor @Sendable () -> Void) {
            self.title = title
            self.perform = perform
        }
    }

    public enum Style: Sendable { case info, success, failure }

    public let id = UUID()
    public let message: String
    public let style: Style
    public let action: Action?

    public init(_ message: String, style: Style = .info, action: Action? = nil) {
        self.message = message
        self.style = style
        self.action = action
    }
}

extension EnvironmentValues {
    @Entry public var navigate = NavigateAction { _ in }
    @Entry public var stack = StackAction.none
    @Entry public var selectTab = SelectTabAction { _ in }
    /// Signed in outside the app shell (previews), as Android's `LocalAccountAccess` default.
    @Entry public var account = AccountAccess(signedIn: true, requestSignIn: {})
    @Entry public var toast = ToastAction { _ in }
    @Entry public var openAppSettings = OpenAppSettingsAction {}
    @Entry public var openGameMenu = OpenGameMenuAction {}
    @Entry public var clearChatNotifications = ClearChatNotificationsAction { _ in }
    /// True while the device is offline (drives `OfflineBanner` and offline-aware actions).
    @Entry public var isOffline = false
    /// Unread notifications, for the bell's badge on Home, Ranking and the leaderboard screens.
    /// Android's `notificationsBadge`, which the app passes down; the app shell provides it.
    @Entry public var notificationsBadge = 0
}
