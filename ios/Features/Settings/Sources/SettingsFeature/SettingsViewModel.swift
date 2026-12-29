import Foundation
import HydraData
import HydraModel
import HydraUI
import Observation

struct SettingsSuccess: Equatable {
    var me: UserSummary
    var settings: UserSettings
    var signedIn: Bool
    var display: DisplayPreferences = DisplayPreferences()
    var screenshotsEnabled = false
    var bannerUrl: String?
}

enum SettingsUiState: Equatable {
    case loading
    case success(SettingsSuccess)
}

/// What the section pages tell the person (Android's `saved`, `accountUpdated`, `accountPageFailed` flows).
enum SettingsEvent: Equatable {
    case saved(Bool)
    case accountUpdated
    case accountPageFailed

    var message: String {
        switch self {
        case let .saved(saved): saved ? String(localized: "Settings saved", bundle: #bundle) : String(localized: "Couldn't save that. Try again.", bundle: #bundle)
        case .accountUpdated: String(localized: "Account data updated successfully", bundle: #bundle)
        case .accountPageFailed: String(localized: "Couldn't open this page. Sign in again and retry.", bundle: #bundle)
        }
    }
}

/// Android's `SettingsViewModel`, shared by the Settings tab and every section page.
@MainActor @Observable
final class SettingsViewModel {
    private(set) var state: SettingsUiState = .loading
    private(set) var badgeNames: Set<String> = []
    private(set) var showsAdultGames = false

    @ObservationIgnored private let eventQueue = EventQueue<SettingsEvent>()

    @ObservationIgnored private let settingsRepository: any SettingsRepository
    @ObservationIgnored private let sessionRepository: any SessionRepository
    @ObservationIgnored private let displayPreferences: any DisplayPreferencesRepository
    @ObservationIgnored private let profileRepository: any ProfileRepository
    @ObservationIgnored private let screenshotsRepository: any ScreenshotsRepository
    @ObservationIgnored private let networkMonitor: any NetworkMonitor
    @ObservationIgnored private var savingGifts = false
    @ObservationIgnored private var badgeInputs = BadgeInputs()
    @ObservationIgnored private var badgeLoad: Task<Void, Never>?

    private struct BadgeInputs {
        var signedIn: Bool?
        var online: Bool?
    }

    private struct Parts {
        var me: UserProfile?
        var settings: UserSettings?
        var signedIn: Bool?
        var display: DisplayPreferences?
        var screenshots: ScreenshotFeatures?

        var combined: SettingsSuccess? {
            guard let me, let settings, let signedIn, let display, let screenshots else { return nil }
            return SettingsSuccess(
                me: me.user, settings: settings, signedIn: signedIn, display: display,
                screenshotsEnabled: screenshots.enabled, bannerUrl: me.backgroundUrl
            )
        }
    }
    @ObservationIgnored private var parts = Parts()

    init(
        settingsRepository: any SettingsRepository,
        sessionRepository: any SessionRepository,
        displayPreferences: any DisplayPreferencesRepository,
        profileRepository: any ProfileRepository,
        screenshotsRepository: any ScreenshotsRepository,
        networkMonitor: any NetworkMonitor
    ) {
        self.settingsRepository = settingsRepository
        self.sessionRepository = sessionRepository
        self.displayPreferences = displayPreferences
        self.profileRepository = profileRepository
        self.screenshotsRepository = screenshotsRepository
        self.networkMonitor = networkMonitor
    }

    /// What to tell the person, for the showing page to collect while it's on screen.
    func events() -> AsyncStream<SettingsEvent> { eventQueue.stream() }

    convenience init(dependencies: HydraDependencies) {
        var settings = dependencies.settings
        #if DEBUG
        settings = DebugSettingsRepository.wrap(settings)
        #endif
        self.init(
            settingsRepository: settings, sessionRepository: dependencies.session,
            displayPreferences: dependencies.displayPreferences, profileRepository: dependencies.profile,
            screenshotsRepository: dependencies.screenshots, networkMonitor: dependencies.networkMonitor
        )
    }

    /// Combines the five sources like Android's `combine`; runs until the screen goes away.
    func start() async {
        let me = profileRepository.me()
        let settings = settingsRepository.settings()
        let signedIn = sessionRepository.signedIn
        let display = displayPreferences.preferences
        let screenshots = screenshotsRepository.features
        async let a: Void = consume(me) { $0.me = $1 }
        async let b: Void = consume(settings) { $0.settings = $1 }
        async let c: Void = consume(signedIn) { $0.signedIn = $1 }
        async let d: Void = consume(display) { $0.display = $1 }
        async let e: Void = consume(screenshots) { $0.screenshots = $1 }
        async let f: Void = observeBadgeInput(sessionRepository.signedIn) { $0.signedIn = $1 }
        async let g: Void = observeBadgeInput(networkMonitor.isOnline) { $0.online = $1 }
        async let h: Void = observeAdultGames()
        async let i: Void? = try? settingsRepository.refreshAccount()
        _ = await (a, b, c, d, e, f, g, h, i)
    }

    private func observeAdultGames() async {
        for await shows in settingsRepository.showsAdultGames { showsAdultGames = shows == true }
    }

    private func observeBadgeInput<Value: Sendable>(_ stream: AsyncStream<Value>, _ change: (inout BadgeInputs, Value) -> Void) async {
        for await value in stream {
            change(&badgeInputs, value)
            loadBadgeNames()
        }
    }

    private func loadBadgeNames() {
        guard let signedIn = badgeInputs.signedIn, badgeInputs.online != nil else { return }
        badgeLoad?.cancel()
        badgeLoad = Task { [profileRepository] in
            let names: Set<String>? = signedIn ? (try? await profileRepository.badgeNames()) : []
            guard !Task.isCancelled, let names else { return }
            badgeNames = names
        }
    }

    private func consume<Value: Sendable>(_ stream: AsyncStream<Value>, _ change: (inout Parts, Value) -> Void) async {
        for await value in stream { update { change(&$0, value) } }
    }

    private func update(_ change: (inout Parts) -> Void) {
        change(&parts)
        if let combined = parts.combined { state = .success(combined) }
    }

    // MARK: Account pages

    /// Shows a hosted account page and reacts to how it ended. `presenter` is nil in previews.
    func openAccountPage(_ page: AccountPage, using presenter: SignInPresenter?) async {
        guard let presenter else {
            eventQueue.send(.accountPageFailed)
            return
        }
        switch await presenter.openAccountPage(page) {
        case .updated:
            try? await settingsRepository.refreshAccount()
            if page != .delete { eventQueue.send(.accountUpdated) }
        case .closed:
            break
        case .unavailable:
            eventQueue.send(.accountPageFailed)
        }
    }

    // MARK: Server-backed settings

    func setProfileVisibility(_ visibility: ProfileVisibility) async {
        await save { try await self.settingsRepository.setProfileVisibility(visibility: visibility) }
    }

    func setSouvenirsVisibility(_ visibility: ProfileVisibility) async {
        await save { try await self.settingsRepository.setSouvenirsVisibility(visibility: visibility) }
    }

    func setScreenshotsVisibility(_ visibility: ProfileVisibility) async {
        await save { try await self.settingsRepository.setScreenshotsVisibility(visibility: visibility) }
    }

    func setScreenshotCommentsPolicy(_ policy: CommentsPolicy) async {
        await save { try await self.settingsRepository.setScreenshotCommentsPolicy(policy: policy) }
    }

    /// One request at a time, so a double tap can't send two.
    func setAllowCloudGifts(_ allow: Bool) async {
        if savingGifts { return }
        savingGifts = true
        defer { savingGifts = false }
        await save { try await self.settingsRepository.setAllowCloudGifts(allow: allow) }
    }

    private func save(_ change: () async throws -> Bool) async {
        do {
            eventQueue.send(.saved(try await change()))
        } catch is CancellationError {
            return
        } catch {
            eventQueue.send(.saved(false))
        }
    }

    // MARK: On-device preferences

    func setShowHiddenAchievementDescriptions(_ show: Bool) { displayPreferences.setShowHiddenAchievementDescriptions(show) }
    func setHideCommunityScreenshots(_ hide: Bool) { displayPreferences.setHideCommunityScreenshots(hide) }
    func setHideClassicsBookmark(_ hide: Bool) { displayPreferences.setHideClassicsBookmark(hide) }
    func setAutoplayTrailers(_ mode: TrailerAutoplay) { displayPreferences.setAutoplayTrailers(mode) }
    func setClassicsUseHeroLayout(_ enabled: Bool) { displayPreferences.setClassicsUseHeroLayout(enabled) }
    func setUsageAnalytics(_ enabled: Bool) { displayPreferences.setUsageAnalytics(enabled) }
    func setAppIcon(_ icon: AppIcon) { displayPreferences.setAppIcon(icon) }

    func recheckAccess(_ icon: AppIcon) {
        if case .badge = icon.requirement { loadBadgeNames() }
    }

    /// Ends the session; the app then goes back to onboarding.
    func signOut() async {
        await sessionRepository.signOut()
    }
}
