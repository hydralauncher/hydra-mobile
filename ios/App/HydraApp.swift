import SwiftUI
import HydraData
import HydraDesign
import HydraShared
import HydraUI

@main
struct HydraApp: App {
    /// Push and launch hooks (APNs token, notification taps). It starts `AppServices`.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let services = AppServices.shared

    init() {
        Self.styleTabBadges()
    }

    /// Android's Friends badge: `Error` fill, `Muted` text. SwiftUI's `.badge` has no colour of its
    /// own, and `UITabBarItem.appearance()` doesn't reach the iOS 26 bar; its appearance does, and
    /// the Liquid Glass background is unchanged.
    private static func styleTabBadges() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            layout.normal.badgeBackgroundColor = UIColor(HydraColors.error)
            layout.normal.badgeTextAttributes = [.foregroundColor: UIColor(HydraColors.muted)]
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootView(dependencies: services.dependencies)
                .preferredColorScheme(.dark)
                .environment(services.pushCenter)
                .environment(\.screen, ScreenAction { [services] name in services.showScreen(name) })
                .environment(\.clearChatNotifications, ClearChatNotificationsAction { [notifier = services.pushNotifier] friendId in
                    Task { await notifier.clearChatNotifications(friendId: friendId) }
                })
        }
    }
}

/// The app-lifetime graph: the data layer plus push, analytics, crash reports and diagnostics. Android's
/// `HydraApplication` with its Hilt singletons. Built on first use, by the app or its delegate,
/// whichever iOS starts first.
final class AppServices {
    static let shared = AppServices()

    let crashReports = CrashReports()
    let dependencies: HydraDependencies
    let appForeground = AppForeground()
    let analytics: Analytics
    let pushNotifier = PushNotifier()
    let pushRegistrar: PushRegistrar
    let pushCenter: PushCenter
    let chatReplies: ChatReplies
    let diagnostics = Diagnostics()
    private var started = false
    private var prefetching: Task<Void, Never>?
    private var followingDepartures: Task<Void, Never>?
    private var followingAdultGames: Task<Void, Never>?

    private init() {
        let preferences = UserDefaultsKeyValueStore()
        let dependencies = Self.graph()
        let push = dependencies.push
        self.dependencies = dependencies
        analytics = Analytics(dependencies: dependencies, appForeground: appForeground, store: preferences)
        let pushPreferences = PushPreferences(store: preferences)
        pushRegistrar = PushRegistrar(push: push, preferences: pushPreferences, notifier: pushNotifier)
        pushCenter = PushCenter(push: push, preferences: pushPreferences, dependencies: dependencies, analytics: analytics)
        chatReplies = ChatReplies(push: push, chats: dependencies.chat, friends: dependencies.friends, notifications: pushNotifier)
    }

    /// Android's `HydraApplication.onCreate`.
    func start() {
        guard !started else { return }
        started = true
        appForeground.start()
        diagnostics.start()
        pushRegistrar.start()
        followingDepartures = Task { [dependencies, pushNotifier] in
            await dependencies.friends.followDepartures { await pushNotifier.forgetChat(friendId: $0) }
        }
        followingAdultGames = Task { [weak self, dependencies, pushNotifier] in
            var shown = false
            for await shows in dependencies.settings.showsAdultGames {
                if shown, shows == false {
                    pushNotifier.clearAll()
                    self?.prefetching?.cancel()
                    RemoteImagePrefetcher.shared.forgetImages()
                    self?.prefetchArtwork()
                }
                shown = shows == true
            }
        }
        analytics.start()
        prefetchArtwork()
    }

    // Android's `imagePrefetcher.start(scope)`: library artwork and your pictures, on Wi-Fi only.
    private func prefetchArtwork() {
        prefetching = Task.detached(priority: .utility) { [dependencies] in
            await RemoteImagePrefetcher.shared.run(ImagePrefetchURLs.updates(dependencies: dependencies))
        }
    }

    func showScreen(_ name: String) {
        let name = AnalyticsRules.validScreenName(name)
        analytics.screen(name)
        analytics.whenOnScreen { [crashReports] in crashReports.screen(name) }
    }

    private static func graph() -> HydraDependencies {
        #if DEBUG
        // `-HydraFakes YES` (Debug only) runs on in-memory fakes, to see every screen without a server;
        // add `-HydraSignedOut YES` for a guest, `-HydraOffline YES` for no network,
        // `-HydraOnboarded NO` for onboarding.
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "HydraFakes") {
            return .fake(
                signedIn: !defaults.bool(forKey: "HydraSignedOut"),
                online: !defaults.bool(forKey: "HydraOffline"),
                onboarded: defaults.object(forKey: "HydraOnboarded") == nil || defaults.bool(forKey: "HydraOnboarded")
            )
        }
        #endif
        return .live(environment: .current, apnsEnvironment: .current)
    }
}
