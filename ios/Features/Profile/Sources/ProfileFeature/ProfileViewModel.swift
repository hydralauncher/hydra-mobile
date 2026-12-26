import Foundation
import Observation
import Synchronization
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Android's `ProfileUiState`.
enum ProfileUiState: Equatable {
    case loading
    case notFound
    /// Network or server failure; the screen offers a retry.
    case error
    case success(UserProfile)

    var profile: UserProfile? {
        if case let .success(profile) = self { profile } else { nil }
    }
}

/// The Library tab: pinned games, then the whole library a page at a time.
struct ProfileLibraryState: Equatable {
    var sort: ProfileLibrarySort = .playedRecently
    var platform: ProfileLibraryPlatform = .all
    var pinned: [LibraryGame] = []
    var games: [LibraryGame] = []
    /// All games matching the filter, when the API says.
    var total: Int?
    var loading = false
    /// The last page failed; scrolling to the end tries again.
    var failed = false
    var nextSkip: Int? = 0

    var endReached: Bool { nextSkip == nil }
}

/// The souvenirs in the Gallery tab, a page at a time in the chosen order.
struct ProfileSouvenirsState: Equatable {
    var sort: SouvenirSort = .recent
    var souvenirs: [Souvenir] = []
    var total = 0
    var loading = false
    var nextSkip: Int?
    var hidden: SouvenirsHidden?
    var limitReached = false
}

/// The screenshots in the Gallery tab.
struct ProfileScreenshotsState: Equatable {
    var screenshots: [Screenshot] = []
    var total: Int?
    var sort: ScreenshotSort = .recent
    var game: ScreenshotGameFilter?
    var games: [ScreenshotGameFilter] = []
    var hidden: ScreenshotsHidden?
    var nextCursor: String?
    var loading = false
    var failed = false
    var loaded = false
}

/// Which picture a profile edit uploads.
enum ProfileImageTarget: Sendable { case avatar, banner }

/// One-off feedback, shown as a toast: Android's `ProfileEvent`.
enum ProfileEvent: CaseIterable, Sendable {
    case requestSent, requestCancelled, requestAccepted, requestRefused, friendshipRemoved, userBlocked
    /// The action wasn't tried: there's no connection.
    case offline
    case friendActionFailed, souvenirsLoadFailed, likeFailed
    case profileReported, souvenirReported, reportFailed
    case gamePinned, gameUnpinned, favoriteAdded, favoriteRemoved
    /// A pin or favorite change the API refused.
    case libraryEditFailed
    case souvenirVisibilityChanged, souvenirDeleted, souvenirEditFailed
    case profileSaved, profileSaveFailed, bannerNeedsCloud
    case imageTooLarge, imageUnsupported, imageUnreadable

    var message: String {
        switch self {
        case .requestSent: String(localized: "Friend request sent", bundle: #bundle)
        case .requestCancelled: String(localized: "Request cancelled", bundle: #bundle)
        case .requestAccepted: String(localized: "Friend request accepted", bundle: #bundle)
        case .requestRefused: String(localized: "Friend request refused", bundle: #bundle)
        case .friendshipRemoved: String(localized: "Friend removed", bundle: #bundle)
        case .userBlocked: String(localized: "User blocked successfully", bundle: #bundle)
        case .offline: String(localized: "You're offline. Try again once you're connected.", bundle: #bundle)
        case .friendActionFailed: String(localized: "That didn't go through. Try again.", bundle: #bundle)
        case .souvenirsLoadFailed: String(localized: "Couldn't load souvenirs. Try again.", bundle: #bundle)
        case .likeFailed: String(localized: "Could not update the souvenir like", bundle: #bundle)
        case .profileReported: String(localized: "Profile reported", bundle: #bundle)
        case .souvenirReported: String(localized: "Souvenir reported", bundle: #bundle)
        case .reportFailed: String(localized: "Couldn't send the report. Try again.", bundle: #bundle)
        case .gamePinned: String(localized: "Game added to pinned", bundle: #bundle)
        case .gameUnpinned: String(localized: "Game removed from pinned", bundle: #bundle)
        case .favoriteAdded: String(localized: "Added to favorites", bundle: #bundle)
        case .favoriteRemoved: String(localized: "Removed from favorites", bundle: #bundle)
        case .libraryEditFailed: String(localized: "Couldn't save that change. Try again.", bundle: #bundle)
        case .souvenirVisibilityChanged: String(localized: "Souvenir visibility updated", bundle: #bundle)
        case .souvenirDeleted: String(localized: "Souvenir deleted", bundle: #bundle)
        case .souvenirEditFailed: String(localized: "Couldn't change that souvenir. Try again.", bundle: #bundle)
        case .profileSaved: String(localized: "Profile updated", bundle: #bundle)
        case .profileSaveFailed: String(localized: "Couldn't update your profile. Try again.", bundle: #bundle)
        case .bannerNeedsCloud: String(localized: "Banners need an active Hydra Cloud subscription", bundle: #bundle)
        case .imageTooLarge: String(localized: "That image is too large", bundle: #bundle)
        case .imageUnsupported: String(localized: "Use a PNG, JPEG, WebP or GIF image", bundle: #bundle)
        case .imageUnreadable: String(localized: "Couldn't read that image. Try another one.", bundle: #bundle)
        }
    }

    /// Android's haptics for each: a new friend celebrates, what the user sent answers yes or no.
    @MainActor func playHaptic() {
        switch self {
        case .requestAccepted: HydraHaptics.celebrate()
        case .requestSent, .profileSaved: HydraHaptics.success()
        case .offline, .friendActionFailed, .profileSaveFailed, .reportFailed: HydraHaptics.error()
        default: break
        }
    }

    /// Whether it reports something that didn't happen.
    var isFailure: Bool {
        switch self {
        case .offline, .friendActionFailed, .souvenirsLoadFailed, .likeFailed, .reportFailed, .libraryEditFailed,
             .souvenirEditFailed, .profileSaveFailed, .bannerNeedsCloud, .imageTooLarge, .imageUnsupported, .imageUnreadable:
            true
        default:
            false
        }
    }
}

/// Android's `ProfileViewModel`: someone's profile (yours when `userId` is "me" or your id), its
/// library, gallery and reviews, and everything you can do there.
@MainActor @Observable
final class ProfileViewModel {
    let initialSouvenirId: String?
    /// The user as the previous screen showed them; the screen shows it while the profile loads.
    let preview: UserSummary?

    private(set) var refreshing = false
    private(set) var library = ProfileLibraryState()
    private(set) var souvenirs = ProfileSouvenirsState()
    private(set) var screenshots = ProfileScreenshotsState()
    private(set) var screenshotFeatures: ScreenshotFeatures
    private(set) var cloudActive: Bool
    /// Your favourites, for the long-press menu on your own library.
    private(set) var favoriteIds: Set<String> = []
    private(set) var profileSaving = false
    /// Feedback not shown yet; the screen takes it with `takeEvents()`.
    private(set) var events: [ProfileEvent] = []

    private var load: ProfileLoad = .loading
    private var reviewUpdates: [String: Review]
    private var deletedReviews: Set<String>
    private var selfId: String?
    private var acknowledgedNotice: String?
    private var souvenirsVisibility: ProfileVisibility?

    @ObservationIgnored private let userId: String
    @ObservationIgnored private let profileRepository: any ProfileRepository
    @ObservationIgnored private let friendsRepository: any FriendsRepository
    @ObservationIgnored private let libraryRepository: any LibraryRepository
    @ObservationIgnored private let catalogueRepository: any CatalogueRepository
    @ObservationIgnored private let networkMonitor: any NetworkMonitor
    @ObservationIgnored private let screenshotsRepository: any ScreenshotsRepository
    @ObservationIgnored private let cloudRepository: any CloudRepository
    @ObservationIgnored private let settingsRepository: any SettingsRepository
    @ObservationIgnored private let displayPreferences: any DisplayPreferencesRepository

    /// The profile's real id once it loads; "me" resolves to your own.
    @ObservationIgnored private var ownerId: String?
    @ObservationIgnored private var screenshotOwner: String?
    @ObservationIgnored private var screenshotSource: ScreenshotSource?
    @ObservationIgnored private var lastProfileKey: ProfileKey?
    @ObservationIgnored private var sortFallback: ProfileSouvenirsState?
    @ObservationIgnored private let likingScreenshots = ActionCooldown<String>()
    @ObservationIgnored private let likingSouvenirs = ActionCooldown<String>()
    @ObservationIgnored private var friendActionRunning = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var libraryJob: Task<Void, Never>?
    @ObservationIgnored private var souvenirJob: Task<Void, Never>?
    @ObservationIgnored private var screenshotJob: Task<Void, Never>?
    @ObservationIgnored private var screenshotGamesJob: Task<Void, Never>?
    /// The profile stream and screenshot changes, followed for as long as the model lives (Android's
    /// view-model scope): a screenshot deleted on a pushed screen still leaves this grid.
    private let lifetime = LifetimeTasks()

    init(
        userId: String,
        displayName: String? = nil,
        avatarURL: URL? = nil,
        isCloudSubscriber: Bool = false,
        souvenirId: String? = nil,
        profile: any ProfileRepository,
        friends: any FriendsRepository,
        library: any LibraryRepository,
        catalogue: any CatalogueRepository,
        networkMonitor: any NetworkMonitor,
        screenshots: any ScreenshotsRepository,
        cloud: any CloudRepository,
        settings: any SettingsRepository,
        displayPreferences: any DisplayPreferencesRepository
    ) {
        self.userId = userId
        initialSouvenirId = souvenirId
        preview = displayName.map { UserSummary(id: userId, displayName: $0, avatarUrl: avatarURL?.absoluteString, isCloudSubscriber: isCloudSubscriber) }
        profileRepository = profile
        friendsRepository = friends
        libraryRepository = library
        catalogueRepository = catalogue
        self.networkMonitor = networkMonitor
        screenshotsRepository = screenshots
        cloudRepository = cloud
        settingsRepository = settings
        self.displayPreferences = displayPreferences
        screenshotFeatures = screenshots.currentFeatures
        cloudActive = cloud.currentCloudActive
        reviewUpdates = catalogue.currentReviewUpdates
        deletedReviews = catalogue.currentDeletedReviews
    }

    convenience init(
        userId: String,
        displayName: String?,
        avatarURL: URL?,
        isCloudSubscriber: Bool,
        souvenirId: String?,
        dependencies: HydraDependencies
    ) {
        self.init(
            userId: userId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber, souvenirId: souvenirId,
            profile: dependencies.profile, friends: dependencies.friends, library: dependencies.library,
            catalogue: dependencies.catalogue, networkMonitor: dependencies.networkMonitor, screenshots: dependencies.screenshots,
            cloud: dependencies.cloud, settings: dependencies.settings, displayPreferences: dependencies.displayPreferences
        )
    }

    /// Votes and replies made in a review's thread show on the profile's cards too.
    var uiState: ProfileUiState {
        switch load {
        case .loading: .loading
        case .notFound: .notFound
        case .error: .error
        case let .loaded(profile): .success(withReviewEdits(profile))
        }
    }

    /// Your souvenirs' visibility, while it isn't public and you haven't dismissed the notice.
    var souvenirNotice: ProfileVisibility? {
        guard let visibility = souvenirsVisibility, selfId != nil, cloudActive, visibility != .public,
              acknowledgedNotice != visibility.storageName else { return nil }
        return visibility
    }

    /// Follows the profile and what it depends on while the screen shows.
    func start() async {
        if !started {
            started = true
            collectProfile(quiet: false)
            let changes = screenshotsRepository.changes
            lifetime.set("changes", Task { [weak self] in
                for await change in changes {
                    guard let self else { return }
                    self.applyScreenshotChange(change)
                }
            })
        }
        await withDiscardingTaskGroup { group in
            group.addTask { await self.observeFeatures() }
            group.addTask { await self.observeCloud() }
            group.addTask { await self.observeSettings() }
            group.addTask { await self.observeReviewUpdates() }
            group.addTask { await self.observeDeletedReviews() }
            group.addTask { await self.observeFavorites() }
        }
    }

    func retry() {
        collectProfile(quiet: false)
    }

    func pullToRefresh() {
        if refreshing { return }
        refreshing = true
        refreshQuietly()
        if uiState.profile?.isPrivate == false {
            loadLibrary(reset: true, keepShown: true)
            if screenshotsRepository.currentFeatures.enabled { loadScreenshots(reset: true, keepShown: true) }
        }
    }

    /// `pullToRefresh` for `.refreshable`: returns once the profile has answered.
    func refresh() async {
        pullToRefresh()
        let answered = Task { for await busy in Observations({ self.refreshing }) where !busy { break } }
        await answered.value
    }

    /// Takes the feedback not shown yet.
    func takeEvents() -> [ProfileEvent] {
        defer { events = [] }
        return events
    }

    func dismissSouvenirNotice() {
        guard let selfId, let visibility = souvenirNotice else { return }
        displayPreferences.acknowledgeSouvenirNotice(userId: selfId, visibility: visibility.storageName)
        acknowledgedNotice = visibility.storageName
    }

    // MARK: Profile

    private func refreshQuietly() {
        collectProfile(quiet: true)
    }

    /// Android's `LoadAttempts`: a fresh attempt shows Loading and then the profile or the error; a
    /// quiet one keeps what's shown and only replaces it with a newer profile.
    private func collectProfile(quiet: Bool) {
        if !quiet { load = .loading }
        let stream = profileRepository.profile(userId: userId)
        lifetime.set("profile", Task { [weak self] in
            do {
                for try await profile in stream {
                    guard let self, !Task.isCancelled else { return }
                    self.refreshing = false
                    self.receive(profile)
                }
            } catch {
                guard let self, !Task.isCancelled, !(error is CancellationError) else { return }
                self.refreshing = false
                if !quiet { self.load = LoadState<Void>.failed(error).isNotFound ? .notFound : .error }
            }
        })
    }

    /// Each newly loaded profile starts its library and souvenirs over.
    private func receive(_ profile: UserProfile) {
        load = .loaded(profile)
        let key = ProfileKey(userId: profile.user.id, isPrivate: profile.isPrivate, souvenirs: profile.souvenirs, souvenirsHidden: profile.souvenirsHidden)
        guard key != lastProfileKey else { return }
        lastProfileKey = key
        catalogueRepository.rememberReviews(reviews: withReviewEdits(profile).reviews)
        let changedUser = ownerId != profile.user.id
        ownerId = profile.user.id
        if profile.relation == .myself && selfId != profile.user.id {
            acknowledgedNotice = displayPreferences.acknowledgedSouvenirNotice(userId: profile.user.id)
            selfId = profile.user.id
        }
        screenshotOwner = profile.isPrivate ? nil : profile.user.id
        followScreenshotSource()
        if profile.isPrivate { return }
        souvenirs = ProfileSouvenirsState(
            souvenirs: profile.souvenirs,
            total: profile.souvenirsTotal,
            nextSkip: profile.souvenirs.count < profile.souvenirsTotal ? profile.souvenirs.count : nil,
            hidden: profile.souvenirsHidden,
            limitReached: profile.souvenirsLimitReached
        )
        if changedUser { loadLibrary(reset: true) }
    }

    private func withReviewEdits(_ profile: UserProfile) -> UserProfile {
        var profile = profile
        profile.reviews = profile.reviews.filter { !deletedReviews.contains($0.id) }.map { reviewUpdates[$0.id] ?? $0 }
        return profile
    }

    private func observeFeatures() async {
        for await features in screenshotsRepository.features {
            screenshotFeatures = features
            followScreenshotSource()
        }
    }

    private func observeCloud() async {
        for await active in cloudRepository.cloudActive { cloudActive = active }
    }

    private func observeSettings() async {
        for await settings in settingsRepository.settings() { souvenirsVisibility = settings.souvenirsVisibility }
    }

    private func observeReviewUpdates() async {
        for await updates in catalogueRepository.reviewUpdates { reviewUpdates = updates }
    }

    private func observeDeletedReviews() async {
        for await removed in catalogueRepository.deletedReviews { deletedReviews = removed }
    }

    private func observeFavorites() async {
        for await games in libraryRepository.games() {
            favoriteIds = Set(games.filter(\.isFavorite).flatMap(\.memberIds))
        }
    }

    // MARK: Screenshots

    /// A new owner, or screenshots turning on or off, starts the screenshots over.
    private func followScreenshotSource() {
        let source = ScreenshotSource(owner: screenshotOwner, enabled: screenshotFeatures.enabled)
        guard source != screenshotSource else { return }
        screenshotSource = source
        screenshotJob?.cancel()
        screenshotGamesJob?.cancel()
        screenshots = ProfileScreenshotsState()
        guard let owner = source.owner, source.enabled else { return }
        loadScreenshots(reset: true)
        screenshotGamesJob = run {
            let games = await self.request { try await self.screenshotsRepository.userScreenshotGames(userId: owner) } ?? []
            guard !Task.isCancelled else { return }
            self.screenshots.games = games
        }
    }

    func setScreenshotSort(_ sort: ScreenshotSort) {
        if sort == screenshots.sort { return }
        screenshots.sort = sort
        loadScreenshots(reset: true)
    }

    func setScreenshotGame(_ game: ScreenshotGameFilter?) {
        if game == screenshots.game { return }
        screenshots.game = game
        loadScreenshots(reset: true)
    }

    func loadMoreScreenshots() {
        if screenshots.loading || screenshots.nextCursor == nil { return }
        loadScreenshots(reset: false)
    }

    func retryScreenshots() {
        loadScreenshots(reset: !screenshots.loaded)
    }

    private func loadScreenshots(reset: Bool, keepShown: Bool = false) {
        guard let owner = screenshotOwner else { return }
        let state = screenshots
        screenshotJob?.cancel()
        if reset && !keepShown {
            screenshots.screenshots = []
            screenshots.nextCursor = nil
            screenshots.loaded = false
        }
        screenshots.loading = true
        screenshots.failed = false
        screenshotJob = run {
            let page = await self.request {
                try await self.screenshotsRepository.userScreenshots(userId: owner, sort: state.sort, game: state.game, cursor: reset ? nil : state.nextCursor)
            }
            guard !Task.isCancelled else { return }
            var next = self.screenshots
            next.loading = false
            if let page {
                if reset {
                    next.screenshots = page.screenshots
                    if state.game == nil { next.total = page.total ?? next.total }
                    next.hidden = page.hidden
                } else {
                    next.screenshots = (next.screenshots + page.screenshots).distinct(by: \.id)
                }
                next.nextCursor = page.nextCursor
                next.loaded = true
            } else {
                next.failed = !keepShown || next.screenshots.isEmpty
            }
            self.screenshots = next
        }
    }

    func toggleScreenshotLike(_ screenshot: Screenshot) {
        guard screenshot.isApproved, likingScreenshots.start(screenshot.id) else { return }
        let liked = !screenshot.likedByMe
        var optimistic = screenshot
        optimistic.likedByMe = liked
        optimistic.likes = max(screenshot.likes + (liked ? 1 : -1), 0)
        replaceScreenshot(optimistic)
        run {
            let result = await self.request {
                try await self.screenshotsRepository.setLiked(ownerId: screenshot.owner.id, screenshotId: screenshot.id, liked: liked)
            } ?? nil
            self.likingScreenshots.finish(screenshot.id)
            guard var latest = self.screenshots.screenshots.first(where: { $0.id == screenshot.id }) else {
                if result == nil { self.send(.likeFailed) }
                return
            }
            if let result {
                latest.likedByMe = result.likedByMe
                latest.likes = result.likes ?? latest.likes
                self.replaceScreenshot(latest)
            } else {
                latest.likedByMe = screenshot.likedByMe
                latest.likes = screenshot.likes
                self.replaceScreenshot(latest)
                self.send(.likeFailed)
            }
        }
    }

    private func replaceScreenshot(_ screenshot: Screenshot) {
        applyScreenshotChange(.updated(screenshot: screenshot))
        screenshotsRepository.publish(screenshot: screenshot)
    }

    private func applyScreenshotChange(_ change: ScreenshotChange) {
        var state = screenshots
        let remaining = state.screenshots.applying(change: change)
        if case let .gameCleared(ownerId, gameId, count) = change, ownerId == screenshotOwner {
            state.games.removeAll { filter in filter.objectId.map { Game.id(shop: filter.shop, objectId: $0) } == gameId }
            state.total = state.total.map { max($0 - count, 0) }
        } else {
            let removed = state.screenshots.count - remaining.count
            state.total = state.total.map { max($0 - removed, 0) }
        }
        state.screenshots = remaining
        if state != screenshots { screenshots = state }
    }

    // MARK: Library tab

    func setLibrarySort(_ sort: ProfileLibrarySort) {
        if sort == library.sort { return }
        library.sort = sort
        loadLibrary(reset: true)
    }

    func setLibraryPlatform(_ platform: ProfileLibraryPlatform) {
        if platform == library.platform { return }
        library.platform = platform
        loadLibrary(reset: true)
    }

    func loadMoreLibrary() {
        loadLibrary(reset: false)
    }

    private func loadLibrary(reset: Bool, keepShown: Bool = false) {
        guard let owner = ownerId else { return }
        let current = library
        if !reset && (current.loading || current.endReached) { return }
        guard let skip = reset ? 0 : current.nextSkip else { return }
        libraryJob?.cancel()
        // A new filter keeps the pinned row until its first page answers, so it doesn't flicker.
        if reset && !keepShown {
            library.games = []
            library.total = nil
            library.nextSkip = 0
        }
        library.loading = true
        library.failed = false
        libraryJob = run {
            let page = await self.request {
                try await self.profileRepository.libraryPage(userId: owner, sort: current.sort, platform: current.platform, skip: skip)
            }
            guard !Task.isCancelled else { return }
            var state = self.library
            state.loading = false
            if let page {
                if skip == 0 { state.pinned = page.pinned }
                state.games = skip == 0 ? page.games : (state.games + page.games).distinct(by: \.game.id)
                state.total = page.total ?? state.total
                state.nextSkip = page.nextSkip
            } else {
                state.failed = !keepShown || state.games.isEmpty
            }
            self.library = state
        }
    }

    // MARK: Souvenirs

    func setSouvenirSort(_ sort: SouvenirSort) {
        if sort == souvenirs.sort { return }
        guard let owner = ownerId else { return }
        souvenirJob?.cancel()
        var fallback = sortFallback ?? souvenirs
        fallback.loading = false
        sortFallback = fallback
        souvenirs.sort = sort
        souvenirs.souvenirs = []
        souvenirs.loading = true
        souvenirs.nextSkip = nil
        souvenirJob = run {
            let page = await self.request { try await self.profileRepository.souvenirPage(userId: owner, sort: sort, skip: 0) }
            guard !Task.isCancelled else { return }
            self.sortFallback = nil
            guard let page else {
                self.souvenirs = fallback
                self.send(.souvenirsLoadFailed)
                return
            }
            self.souvenirs.souvenirs = page.souvenirs
            self.souvenirs.total = page.total
            self.souvenirs.loading = false
            self.souvenirs.nextSkip = page.nextSkip
            self.souvenirs.hidden = page.hidden
            self.souvenirs.limitReached = page.limitReached
        }
    }

    func loadMoreSouvenirs() {
        guard let owner = ownerId else { return }
        let current = souvenirs
        guard let skip = current.nextSkip, !current.loading else { return }
        souvenirs.loading = true
        souvenirJob = run {
            let page = await self.request { try await self.profileRepository.souvenirPage(userId: owner, sort: current.sort, skip: skip) }
            guard !Task.isCancelled else { return }
            self.souvenirs.loading = false
            guard let page else { return }
            self.souvenirs.souvenirs = (self.souvenirs.souvenirs + page.souvenirs).distinct(by: \.id)
            self.souvenirs.total = page.total
            self.souvenirs.nextSkip = page.nextSkip
        }
    }

    /// Likes at once and takes it back if the API refuses, as desktop does.
    func toggleSouvenirLike(_ souvenir: Souvenir) {
        guard let owner = ownerId else { return }
        guard networkMonitor.currentIsOnline else { return send(.offline) }
        guard likingSouvenirs.start(souvenir.id) else { return }
        let before = souvenirs.souvenirs.first { $0.id == souvenir.id } ?? souvenir
        var liked = before
        liked.likedByMe = !before.likedByMe
        liked.likes = max(before.likes + (liked.likedByMe ? 1 : -1), 0)
        replaceSouvenir(liked)
        run {
            defer { self.likingSouvenirs.finish(souvenir.id) }
            let done = await self.request { try await self.profileRepository.toggleSouvenirLike(ownerId: owner, souvenirId: souvenir.id) } ?? false
            if !done {
                self.replaceSouvenir(before)
                self.send(.likeFailed)
            }
        }
    }

    func setSouvenirVisibility(_ souvenir: Souvenir, _ visibility: ProfileVisibility) {
        guard networkMonitor.currentIsOnline else { return send(.offline) }
        let before = souvenirs.souvenirs.first { $0.id == souvenir.id } ?? souvenir
        var changed = before
        changed.visibility = visibility
        replaceSouvenir(changed)
        act {
            if await self.succeeded({ try await self.profileRepository.setSouvenirVisibility(souvenirId: souvenir.id, visibility: visibility) }) {
                self.send(.souvenirVisibilityChanged)
            } else {
                self.replaceSouvenir(before)
                self.send(.souvenirEditFailed)
            }
        }
    }

    func deleteSouvenir(_ souvenir: Souvenir) {
        act {
            if await self.succeeded({ try await self.profileRepository.deleteSouvenir(souvenirId: souvenir.id) }) {
                self.souvenirs.souvenirs.removeAll { $0.id == souvenir.id }
                self.souvenirs.limitReached = false
                self.souvenirs.total = max(self.souvenirs.total - 1, 0)
                self.souvenirs.nextSkip = self.souvenirs.nextSkip.map { max($0 - 1, 0) }
                self.send(.souvenirDeleted)
            } else {
                self.send(.souvenirEditFailed)
            }
        }
    }

    private func replaceSouvenir(_ souvenir: Souvenir) {
        souvenirs.souvenirs = souvenirs.souvenirs.map { $0.id == souvenir.id ? souvenir : $0 }
    }

    // MARK: Editing your profile

    func saveDisplayName(_ displayName: String) {
        saveProfile { try await self.profileRepository.updateProfileDetails(displayName: displayName, bio: nil) }
    }

    func uploadProfileImage(_ target: ProfileImageTarget, bytes: Data, mimeType: String) {
        saveProfile {
            switch target {
            case .avatar: try await self.profileRepository.uploadProfileImage(bytes: bytes, mimeType: mimeType)
            case .banner: try await self.profileRepository.uploadBanner(bytes: bytes, mimeType: mimeType)
            }
        }
    }

    func removeBanner() {
        saveProfile { try await self.profileRepository.removeBanner() }
    }

    func reportPickFailure(_ result: ProfileEditResult) {
        send(result == .tooLarge ? .imageTooLarge : .imageUnreadable)
    }

    /// Saving shows at once, so a second tap in the same moment does nothing.
    private func saveProfile(_ change: @escaping @MainActor () async throws -> ProfileEditResult) {
        if profileSaving { return }
        guard networkMonitor.currentIsOnline else { return send(.offline) }
        profileSaving = true
        run {
            let result = await self.request(change) ?? .failed
            self.profileSaving = false
            self.send(result.event)
            if result == .saved { self.refreshQuietly() }
        }
    }

    // MARK: Reviews

    func voteReview(_ review: Review, _ vote: Vote) async -> Bool {
        await succeeded { try await self.catalogueRepository.voteReview(gameId: review.game.id, reviewId: review.id, vote: vote) }
    }

    func deleteReview(_ review: Review) async -> Bool {
        await succeeded { try await self.catalogueRepository.deleteReview(gameId: review.game.id, reviewId: review.id) }
    }

    func reportReview(_ review: Review, _ reason: ReviewReportReason, _ description: String) async -> ReviewReportResult {
        await request {
            try await self.catalogueRepository.reportReview(gameId: review.game.id, reviewId: review.id, reason: reason, description: description)
        } ?? .failed
    }

    // MARK: Reports

    func reportUser(_ reason: ReportReason, _ description: String) {
        act {
            let target = self.ownerId ?? self.userId
            let sent = await self.succeeded { try await self.profileRepository.reportUser(userId: target, reason: reason, description: description) }
            self.send(sent ? .profileReported : .reportFailed)
        }
    }

    func reportSouvenir(_ souvenir: Souvenir, _ reason: ReportReason, _ description: String) {
        act {
            guard let owner = self.ownerId else { return }
            let sent = await self.succeeded {
                try await self.profileRepository.reportSouvenir(ownerId: owner, souvenirId: souvenir.id, reason: reason, description: description)
            }
            self.send(sent ? .souvenirReported : .reportFailed)
        }
    }

    // MARK: Your own library, from the long-press menu

    func togglePinned(_ game: LibraryGame) {
        act {
            let pin = !game.isPinned
            if await self.succeeded({ try await self.libraryRepository.setPinned(gameId: game.game.id, pinned: pin) }) {
                self.send(pin ? .gamePinned : .gameUnpinned)
                self.loadLibrary(reset: true)
            } else {
                self.send(.libraryEditFailed)
            }
        }
    }

    func toggleFavorite(_ game: LibraryGame) {
        act {
            let favorite = !self.favoriteIds.contains(game.game.id)
            if await self.succeeded({ try await self.libraryRepository.toggleFavorite(gameId: game.game.id) }) {
                self.send(favorite ? .favoriteAdded : .favoriteRemoved)
            } else {
                self.send(.libraryEditFailed)
            }
        }
    }

    // MARK: Friend requests

    func sendRequest() {
        friendAct(.requestSent) { try await self.friendsRepository.sendRequest(userId: self.userId) }
    }

    func cancelRequest() {
        friendAct(.requestCancelled) {
            guard let request = await self.request(for: .sent) else { return false }
            return try await self.friendsRepository.cancelRequest(requestId: request.id)
        }
    }

    func acceptRequest() {
        friendAct(.requestAccepted) {
            guard let request = await self.request(for: .received) else { return false }
            let accepted = try await self.friendsRepository.acceptRequest(requestId: request.id)
            if accepted && self.uiState.profile?.isPrivate == true { self.refreshQuietly() }
            return accepted
        }
    }

    func refuseRequest() {
        friendAct(.requestRefused) {
            guard let request = await self.request(for: .received) else { return false }
            return try await self.friendsRepository.refuseRequest(requestId: request.id)
        }
    }

    func undoFriendship() {
        friendAct(.friendshipRemoved) { try await self.friendsRepository.undoFriendship(userId: self.userId) }
    }

    func blockUser() {
        friendAct(.userBlocked) { try await self.friendsRepository.blockUser(userId: self.userId) }
    }

    private func friendAct(_ event: ProfileEvent, _ block: @escaping @MainActor () async throws -> Bool) {
        guard !friendActionRunning else { return }
        friendActionRunning = true
        run {
            defer { self.friendActionRunning = false }
            guard self.networkMonitor.currentIsOnline else { return self.send(.offline) }
            self.send(await self.succeeded(block) ? event : .friendActionFailed)
        }
    }

    private func request(for direction: FriendRequest.Direction) async -> FriendRequest? {
        for await requests in friendsRepository.requests() {
            return requests.first { $0.user.id == userId && $0.direction == direction }
        }
        return nil
    }

    // MARK: Support

    /// Runs `block` when online; offline, says so instead.
    private func act(_ block: @escaping @MainActor () async -> Void) {
        run {
            guard self.networkMonitor.currentIsOnline else { return self.send(.offline) }
            await block()
        }
    }

    private func send(_ event: ProfileEvent) {
        events.append(event)
    }

    /// A request's answer; nil when it failed or was cancelled.
    private func request<T>(_ body: @MainActor () async throws -> T) async -> T? {
        do {
            return try await body()
        } catch {
            return nil
        }
    }

    /// Whether a request said yes.
    private func succeeded(_ body: @MainActor () async throws -> Bool) async -> Bool {
        await request(body) ?? false
    }

    @discardableResult
    private func run(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        Task { @MainActor in await work() }
    }
}

private enum ProfileLoad: Equatable {
    case loading, notFound, error
    case loaded(UserProfile)
}

/// What makes a profile "new" to the library and souvenirs.
private struct ProfileKey: Equatable {
    let userId: String
    let isPrivate: Bool
    let souvenirs: [Souvenir]
    let souvenirsHidden: SouvenirsHidden?
}

private struct ScreenshotSource: Equatable {
    let owner: String?
    let enabled: Bool
}

/// Long-lived tasks, cancelled when the model goes away.
private final class LifetimeTasks: Sendable {
    private let tasks = Mutex<[String: Task<Void, Never>]>([:])

    func set(_ key: String, _ task: Task<Void, Never>) {
        tasks.withLock { tasks in
            tasks[key]?.cancel()
            tasks[key] = task
        }
    }

    deinit {
        tasks.withLock { tasks in tasks.values.forEach { $0.cancel() } }
    }
}

extension ProfileEditResult {
    fileprivate var event: ProfileEvent {
        switch self {
        case .saved: .profileSaved
        case .failed: .profileSaveFailed
        case .needsCloud: .bannerNeedsCloud
        case .tooLarge: .imageTooLarge
        case .unsupported: .imageUnsupported
        case .unreadable: .imageUnreadable
        }
    }
}

extension ProfileVisibility {
    /// The name Android stores for an acknowledged notice ("FriendsOnly", "Private").
    var storageName: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}

extension Array {
    /// The first of each run of elements sharing `key`, in order: Kotlin's `distinctBy`.
    func distinct<Key: Hashable>(by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert(key($0)).inserted }
    }
}
