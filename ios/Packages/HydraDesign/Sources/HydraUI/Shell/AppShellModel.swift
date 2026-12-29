import Foundation
import Observation
import HydraData
import HydraModel

/// App-wide state the shell shows: launch phase, sign-in, tabs and their badge, offline, and the
/// foreground hooks. Android's `HydraAppViewModel` (push lives in the app's `PushCenter`).
///
/// It lives in HydraUI rather than the app target so its rules can be tested on fakes; only the
/// app shell creates one.
@MainActor @Observable
public final class AppShellModel {
    public enum Launch: Equatable, Sendable { case loading, onboarding, main }

    /// What the app shows at the top level. The launch background stays up while `.loading`.
    public private(set) var launch: Launch = .loading
    public private(set) var showsAdultGames: Bool?
    /// Guests get sign-in prompts in place of account-only screens and actions.
    public private(set) var signedIn = false
    /// Received friend requests plus unread messages, the Friends tab badge.
    public private(set) var friendsBadge = 0
    /// Unread notifications, for the bell on Home and Ranking (and the leaderboard screens).
    /// Android's `notificationsBadge`; the shell provides it as `@Environment(\.notificationsBadge)`.
    public private(set) var notificationsBadge: Int
    /// Drives the offline banner; a blip while switching networks doesn't show it.
    public private(set) var offline = false
    /// Android provides these app-wide (`LocalDisplayPreferences`).
    public private(set) var displayPreferences: DisplayPreferences
    /// The tabs on the bar: Ranking only while leaderboards are on. Android's `destinations`.
    public private(set) var tabs: [AppTab]
    /// Whether the leaderboards flag has been read yet. Until it has, a selected Ranking tab stays.
    public private(set) var tabsKnown: Bool

    public let signInPresenter: SignInPresenter

    @ObservationIgnored private let dependencies: HydraDependencies
    @ObservationIgnored private let offlineGrace: Duration
    @ObservationIgnored private let onLaunchChange: @MainActor (Launch) -> Void
    @ObservationIgnored private var onboardingCompleted: Bool?
    @ObservationIgnored private var restored = false
    @ObservationIgnored private var badgeParts = BadgeParts()
    @ObservationIgnored private var refreshingCount: Task<Void, Never>?
    @ObservationIgnored private var iconAccess = IconAccess()
    @ObservationIgnored private var iconCheck: Task<Void, Never>?

    /// A blip shorter than this while switching networks doesn't show the offline banner.
    public static let offlineGrace: Duration = .milliseconds(1_500)

    /// - Parameters:
    ///   - onLaunchChange: called each time `launch` changes, for analytics (`app_start`, the
    ///     onboarding screen view).
    public init(
        dependencies: HydraDependencies,
        signInPresenter: SignInPresenter? = nil,
        offlineGrace: Duration = AppShellModel.offlineGrace,
        onLaunchChange: @escaping @MainActor (Launch) -> Void = { _ in }
    ) {
        self.dependencies = dependencies
        self.offlineGrace = offlineGrace
        self.onLaunchChange = onLaunchChange
        self.signInPresenter = signInPresenter ?? SignInPresenter(session: dependencies.session)
        displayPreferences = dependencies.displayPreferences.currentPreferences
        notificationsBadge = dependencies.notifications.currentUnreadCount
        let features = dependencies.leaderboards.currentFeatures
        tabs = Self.tabs(rankingEnabled: features.enabled)
        tabsKnown = features.known
    }

    /// Follows every source until the calling task is cancelled.
    public func start() async {
        await withDiscardingTaskGroup { group in
            group.addTask { await self.observeOnboarding() }
            group.addTask { await self.observeRestored() }
            group.addTask { await self.observeAdultGames() }
            group.addTask { await self.observeSignedIn() }
            group.addTask { await self.observeOffline() }
            group.addTask { await self.observeDisplayPreferences() }
            group.addTask { await self.observeConfirmedMembership() }
            group.addTask { await self.observeLeaderboards() }
            group.addTask { await self.observeFriendRequests() }
            group.addTask { await self.observeChatUnread() }
            group.addTask { await self.observeOfficialUnread() }
            group.addTask { await self.observeNotificationsUnread() }
        }
    }

    /// The onboarding feature calls this once its intro is done, signed in or as a guest.
    public func finishOnboarding() {
        Task { await dependencies.onboarding.complete() }
    }

    /// A guest asked to sign in. Signing in lives in onboarding, which they skipped, so it shows
    /// again. Android's `signIn()`: `onboardingRepository.reset()`.
    public func requestSignIn() {
        Task { await dependencies.onboarding.reset() }
    }

    /// Hydra came on screen or left it, while the tabs show. Messages arrive live only while it's on
    /// screen, and coming back refreshes the notifications count. Android's `setForeground`.
    public func setForeground(_ foreground: Bool) {
        dependencies.chat.setForeground(foreground: foreground)
        dependencies.officialChat.setForeground(foreground: foreground)
        guard foreground else { return }
        refreshingCount?.cancel()
        refreshingCount = Task { [notifications = dependencies.notifications] in
            try? await notifications.refreshCount()
        }
        Task { [settings = dependencies.settings] in try? await settings.refreshAccount() }
    }

    /// The tabs for a leaderboards flag. Android's `TopLevelDestination.entries.filter { … }`.
    public static func tabs(rankingEnabled: Bool) -> [AppTab] {
        AppTab.allCases.filter { $0 != .ranking || rankingEnabled }
    }

    /// The Friends badge: received requests, unread chat messages and unread Hydra messages.
    public static func friendsBadge(requests: [FriendRequest], chatUnread: Int, officialUnread: Int) -> Int {
        requests.count(where: { $0.direction == .received }) + chatUnread + officialUnread
    }

    // MARK: Launch

    private func observeOnboarding() async {
        for await completed in dependencies.onboarding.completed {
            onboardingCompleted = completed
            updateLaunch()
        }
    }

    private func observeRestored() async {
        for await restored in dependencies.session.restored {
            self.restored = restored
            updateLaunch()
            checkAppIcon()
        }
    }

    private func observeAdultGames() async {
        for await shows in dependencies.settings.showsAdultGames {
            showsAdultGames = shows
            updateLaunch()
        }
    }

    /// Onboarding (with the first-entrance splash) until it's finished once, then the tabs. Signing
    /// out resets onboarding, so it shows again.
    private func updateLaunch() {
        let next: Launch
        if restored, showsAdultGames != nil, let onboardingCompleted {
            next = onboardingCompleted ? .main : .onboarding
        } else {
            next = .loading
        }
        guard next != launch else { return }
        launch = next
        onLaunchChange(next)
    }

    // MARK: Session, network, preferences

    private func observeSignedIn() async {
        for await signedIn in dependencies.session.signedIn {
            self.signedIn = signedIn
            iconAccess.signedIn = signedIn
            checkAppIcon()
        }
    }

    /// Going offline shows after a grace period; coming back hides it at once.
    private func observeOffline() async {
        var pending: Task<Void, Never>?
        for await online in dependencies.networkMonitor.isOnline {
            pending?.cancel()
            if online {
                offline = false
            } else {
                let grace = offlineGrace
                pending = Task {
                    try? await Task.sleep(for: grace)
                    if !Task.isCancelled { offline = true }
                }
            }
        }
        pending?.cancel()
    }

    private func observeDisplayPreferences() async {
        for await preferences in dependencies.displayPreferences.preferences {
            displayPreferences = preferences
        }
    }

    private struct IconAccess {
        var signedIn: Bool?
        var membershipKnown = false
        var cloudMember: Bool?
    }

    private func observeConfirmedMembership() async {
        for await member in dependencies.cloud.confirmedMembership {
            iconAccess.membershipKnown = true
            iconAccess.cloudMember = member
            checkAppIcon()
        }
    }

    private func checkAppIcon() {
        guard restored, let signedIn = iconAccess.signedIn, iconAccess.membershipKnown else { return }
        let member = iconAccess.cloudMember
        let preferences = dependencies.displayPreferences
        let profile = dependencies.profile
        iconCheck?.cancel()
        iconCheck = Task {
            let icon = preferences.currentPreferences.appIcon
            var badges: Set<String>?
            if signedIn, case .badge = icon.requirement { badges = try? await profile.badgeNames() }
            guard !Task.isCancelled else { return }
            let kept = icon.keptFor(signedIn: signedIn, cloudMember: member, badges: badges)
            if kept != icon && preferences.currentPreferences.appIcon == icon { preferences.setAppIcon(kept) }
        }
    }

    private func observeLeaderboards() async {
        for await features in dependencies.leaderboards.features {
            let next = Self.tabs(rankingEnabled: features.enabled)
            if next != tabs { tabs = next }
            if features.known != tabsKnown { tabsKnown = features.known }
        }
    }

    // MARK: Friends badge

    /// Android's `combine(requests, totalUnread, officialUnread)`: 0 until all three have a value.
    private struct BadgeParts {
        var requests: [FriendRequest]?
        var chatUnread: Int?
        var officialUnread: Int?
    }

    private func observeFriendRequests() async {
        for await requests in dependencies.friends.requests() {
            badgeParts.requests = requests
            updateFriendsBadge()
        }
    }

    private func observeChatUnread() async {
        for await unread in dependencies.chat.totalUnread {
            badgeParts.chatUnread = unread
            updateFriendsBadge()
        }
    }

    private func observeOfficialUnread() async {
        for await unread in dependencies.officialChat.unreadCount {
            badgeParts.officialUnread = unread
            updateFriendsBadge()
        }
    }

    private func observeNotificationsUnread() async {
        for await unread in dependencies.notifications.unreadCount where unread != notificationsBadge {
            notificationsBadge = unread
        }
    }

    private func updateFriendsBadge() {
        guard let requests = badgeParts.requests, let chatUnread = badgeParts.chatUnread,
              let officialUnread = badgeParts.officialUnread else { return }
        let next = Self.friendsBadge(requests: requests, chatUnread: chatUnread, officialUnread: officialUnread)
        if next != friendsBadge { friendsBadge = next }
    }
}

extension AppShellModel {
    /// The badge text: the count, "99+" past 99, nil (no badge) at 0. Android's `HydraNavigationBar`.
    public static func badgeText(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count > 99 ? "99+" : String(count)
    }

    /// The badge's spoken label, Android's `nav_friends_badge` "%1$d new".
    public static func badgeAccessibilityLabel(_ count: Int) -> String {
        String(localized: "\(count) new", bundle: #bundle)
    }
}
