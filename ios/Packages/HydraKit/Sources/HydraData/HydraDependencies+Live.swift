import Foundation
import HydraNetwork
import HydraShared

extension HydraDependencies {
    /// The real graph: one HTTP client for the API (signed by the session), the repositories on top.
    public static func live(
        environment: HydraEnvironment,
        apnsEnvironment: NetworkPushRepository.APNsEnvironment
    ) -> HydraDependencies {
        // Shared, app-lifetime services (Android's @Singletons). Later repository ports build on
        // these locals: `api`, `session`, `offline`, `network`, `preferences`, `account`, `flags`.
        let preferences = UserDefaultsKeyValueStore()
        let offline = OfflineStore.live()
        let network = PathNetworkMonitor()
        let onboarding = PreferencesOnboardingRepository(store: preferences)

        // 1. Token endpoints, on a client with no token provider, so a refresh can't recurse.
        let authAPI = HydraAuthAPI(client: HTTPClient(environment: environment))
        // 2. The session, which signs and refreshes every API call below.
        let session = SessionManager(
            environment: environment,
            store: SecureSessionStore(storage: KeychainItem(), preferences: preferences),
            authAPI: authAPI,
            onboarding: onboarding,
            offline: offline
        )
        // 3. The API, signed by the session.
        let api = HydraAPI(client: HTTPClient(environment: environment, tokens: session))
        let account = AccountRepository(api: api, session: session, offline: offline, network: network)
        let flags = FeatureFlags(api: api, session: session, network: network, store: preferences)

        // Unsigned client for other hosts: presigned uploads and Steam.
        let uploadClient = HTTPClient(environment: environment)
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let friendSignals = FriendSignals()
        let friends = NetworkFriendsRepository(api: api, session: session, account: account, offline: offline, network: network, friendSignals: friendSignals)
        let chat = NetworkChatRepository(
            api: api,
            session: session,
            account: account,
            friends: friends,
            offline: offline,
            network: network,
            client: HTTPClient.defaultSession,
            imagePreparer: ImageIOChatImagePreparer(),
            friendSignals: friendSignals
        )
        let library = NetworkLibraryRepository(api: api, session: session, account: account, uploadClient: uploadClient, offline: offline, network: network)
        let language = DeviceLocale.languageCode
        let catalogue = NetworkCatalogueRepository(
            api: api,
            steam: SteamStoreAPI(client: uploadClient),
            steamWeb: SteamWebAPI(client: uploadClient),
            steam250: Steam250API(client: uploadClient),
            library: library,
            friends: friends,
            account: account,
            offline: offline,
            language: language,
            steamMetadataLanguage: NetworkCatalogueRepository.steamMetadataLanguage(for: language)
        )
        return HydraDependencies(
            environment: environment,
            api: api,
            catalogue: catalogue,
            library: library,
            librarySearchHistory: PreferencesLibrarySearchHistoryRepository(store: preferences),
            friends: friends,
            chat: chat,
            officialChat: NetworkOfficialChatRepository(api: api, session: session, network: network, language: DeviceLocale.current.identifier(.bcp47)),
            profile: NetworkProfileRepository(api: api, account: account, friends: friends, session: session, offline: offline, uploadClient: uploadClient),
            recompilations: NetworkRecompilationsRepository(api: api, featureFlags: flags),
            cloud: NetworkCloudRepository(api: api, account: account),
            leaderboards: NetworkLeaderboardsRepository(api: api, session: session, account: account, featureFlags: flags),
            screenshots: NetworkScreenshotsRepository(api: api, account: account, featureFlags: flags),
            notifications: NetworkNotificationsRepository(api: api, session: session, notificationSignals: { chat.notificationSignals }),
            displayPreferences: PreferencesDisplayRepository(store: preferences),
            searchHistory: PreferencesSearchHistoryRepository(store: preferences),
            settings: NetworkSettingsRepository(api: api, account: account, featureFlags: flags, appVersion: appVersion),
            session: session,
            onboarding: onboarding,
            networkMonitor: network,
            push: NetworkPushRepository(
                api: api,
                session: session,
                account: account,
                featureFlags: flags,
                store: preferences,
                environment: apnsEnvironment
            )
        )
    }
}
