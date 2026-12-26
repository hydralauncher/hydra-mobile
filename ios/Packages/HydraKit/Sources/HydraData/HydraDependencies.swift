import Foundation
import HydraNetwork
import HydraShared

/// Everything the UI needs from the data layer, built once by the app (`HydraDependencies.live`)
/// and handed to each feature's entry view. Previews build one from fakes.
public final class HydraDependencies: Sendable {
    public let environment: HydraEnvironment
    /// The Hydra API, signed and refreshed by the session. Exposed for the data layer: repositories
    /// ported later are built on it in `live()`, and code built from a `HydraDependencies` (debug
    /// tools, a repository that needs it after the fact) can reach the same signed client instead
    /// of making its own. Screens never call it directly; they go through repositories.
    public let api: HydraAPI
    public let catalogue: any CatalogueRepository
    public let library: any LibraryRepository
    public let librarySearchHistory: any LibrarySearchHistoryRepository
    public let friends: any FriendsRepository
    public let chat: any ChatRepository
    public let officialChat: any OfficialChatRepository
    public let profile: any ProfileRepository
    public let recompilations: any RecompilationsRepository
    public let cloud: any CloudRepository
    public let leaderboards: any LeaderboardsRepository
    public let screenshots: any ScreenshotsRepository
    public let notifications: any NotificationsRepository
    public let displayPreferences: any DisplayPreferencesRepository
    public let searchHistory: any SearchHistoryRepository
    public let settings: any SettingsRepository
    public let session: any SessionRepository
    public let onboarding: any OnboardingRepository
    public let networkMonitor: any NetworkMonitor
    public let push: any PushRepository

    public init(
        environment: HydraEnvironment,
        api: HydraAPI,
        catalogue: any CatalogueRepository,
        library: any LibraryRepository,
        librarySearchHistory: any LibrarySearchHistoryRepository,
        friends: any FriendsRepository,
        chat: any ChatRepository,
        officialChat: any OfficialChatRepository,
        profile: any ProfileRepository,
        recompilations: any RecompilationsRepository,
        cloud: any CloudRepository,
        leaderboards: any LeaderboardsRepository,
        screenshots: any ScreenshotsRepository,
        notifications: any NotificationsRepository,
        displayPreferences: any DisplayPreferencesRepository,
        searchHistory: any SearchHistoryRepository,
        settings: any SettingsRepository,
        session: any SessionRepository,
        onboarding: any OnboardingRepository,
        networkMonitor: any NetworkMonitor,
        push: any PushRepository
    ) {
        self.environment = environment
        self.api = api
        self.catalogue = catalogue
        self.library = library
        self.librarySearchHistory = librarySearchHistory
        self.friends = friends
        self.chat = chat
        self.officialChat = officialChat
        self.profile = profile
        self.recompilations = recompilations
        self.cloud = cloud
        self.leaderboards = leaderboards
        self.screenshots = screenshots
        self.notifications = notifications
        self.displayPreferences = displayPreferences
        self.searchHistory = searchHistory
        self.settings = settings
        self.session = session
        self.onboarding = onboarding
        self.networkMonitor = networkMonitor
        self.push = push
    }
}
