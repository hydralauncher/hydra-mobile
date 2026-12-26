import Foundation
import HydraModel
import HydraNetwork

/// A session that never talks to the network. Sign-in completes immediately.
public final class FakeSessionRepository: SessionRepository {
    private let state: ValueBroadcast<Bool>
    private let onboarding: (any OnboardingRepository)?

    /// With `onboarding`, signing out sends the app back to it, as `SessionManager.signOut()` does.
    public init(signedIn: Bool = true, onboarding: (any OnboardingRepository)? = nil) {
        state = ValueBroadcast(signedIn)
        self.onboarding = onboarding
    }

    public var signedIn: AsyncStream<Bool> { state.stream() }
    public var currentSignedIn: Bool { state.value }
    public var restored: AsyncStream<Bool> { AsyncStream { $0.yield(true); $0.finish() } }

    public func signInURL(language: String) -> URL { URL(string: "https://auth-staging.hydralauncher.gg")! }
    public func accountUpdateURL(page: AccountPage, language: String) async -> URL? { nil }
    public func isAccountUpdatedCallback(_ url: String) -> Bool { false }
    public func isSignInHost(_ host: String) -> Bool { true }
    public func isAuthCallback(_ url: String) -> Bool { url.hasPrefix("hydralauncher://auth") }
    public func completeSignIn(callbackURL: String) async -> Bool { state.send(true); return true }
    public func signOut() async {
        state.send(false)
        await onboarding?.reset()
    }
}

/// Connectivity you set by hand, for previews of the offline states.
public final class FakeNetworkMonitor: NetworkMonitor {
    private let online: ValueBroadcast<Bool>
    private let metered: ValueBroadcast<Bool>

    public init(online: Bool = true, unmetered: Bool = true) {
        self.online = ValueBroadcast(online)
        self.metered = ValueBroadcast(unmetered)
    }

    public var isOnline: AsyncStream<Bool> { online.stream() }
    public var currentIsOnline: Bool { online.value }
    public func isUnmetered() -> Bool { metered.value }
    public var unmetered: AsyncStream<Bool> { metered.stream() }

    public func setOnline(_ value: Bool) { online.send(value) }
}

extension HydraDependencies {
    /// The inbox of a fake run. `-HydraGift YES` (Debug only) adds a cloud gift, so the gift prompt
    /// opens over the tabs on launch. It's opt-in: the prompt would cover every other screenshot.
    private static func seededNotifications() -> [HydraNotification] {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "HydraGift") { return FakeData.notifications + [FakeData.giftNotification] }
        #endif
        return FakeData.notifications
    }

    /// Every repository backed by in-memory fakes with `FakeData`: for SwiftUI previews, and
    /// running the app with `-HydraFakes YES` to see screens without a server.
    public static func fake(signedIn: Bool = true, online: Bool = true, onboarded: Bool = true) -> HydraDependencies {
        let preferences = InMemoryKeyValueStore()
        preferences.set(onboarded, forKey: "hydra_app.onboarding_completed")
        let onboarding = PreferencesOnboardingRepository(store: preferences)
        let session = FakeSessionRepository(signedIn: signedIn, onboarding: onboarding)
        let social = FakeSocialGraph()
        let library = FakeLibraryRepository()
        let friends = FakeFriendsRepository(graph: social)
        return HydraDependencies(
            environment: .staging,
            api: HydraAPI(client: HTTPClient(environment: .staging)),
            catalogue: FakeCatalogueRepository(library: library, session: session, friends: friends, replyPageSize: 4),
            library: library,
            librarySearchHistory: PreferencesLibrarySearchHistoryRepository(store: preferences),
            friends: friends,
            chat: FakeChatRepository(),
            officialChat: FakeOfficialChatRepository(),
            profile: FakeProfileRepository(graph: social),
            recompilations: FakeRecompilationsRepository(),
            cloud: FakeCloudRepository(),
            leaderboards: FakeLeaderboardsRepository(),
            screenshots: FakeScreenshotsRepository(pageSize: 4, latency: .milliseconds(700)),
            notifications: FakeNotificationsRepository(notifications: Self.seededNotifications()),
            displayPreferences: PreferencesDisplayRepository(store: preferences),
            searchHistory: PreferencesSearchHistoryRepository(store: preferences),
            settings: FakeSettingsRepository(graph: social),
            session: session,
            onboarding: onboarding,
            networkMonitor: FakeNetworkMonitor(online: online),
            push: FakePushRepository(session: session)
        )
    }
}
