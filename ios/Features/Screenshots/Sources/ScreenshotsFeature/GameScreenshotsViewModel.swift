import Foundation
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

enum GameScreenshotsTab: Int, CaseIterable, Sendable { case mine, community }

struct ScreenshotFeed: Equatable {
    var screenshots: [Screenshot] = []
    var nextCursor: String?
    var loading = false
    var failed = false
    var loaded = false

    func starting(reset: Bool) -> ScreenshotFeed {
        if reset { return ScreenshotFeed(loading: true) }
        var next = self
        next.loading = true
        next.failed = false
        return next
    }

    func merging(_ page: ScreenshotPage?, reset: Bool) -> ScreenshotFeed {
        guard let page else {
            var next = self
            next.loading = false
            next.failed = true
            next.loaded = loaded && !reset
            return next
        }
        if reset {
            return ScreenshotFeed(screenshots: page.screenshots, nextCursor: page.nextCursor, loading: false, failed: false, loaded: true)
        }
        var next = self
        next.screenshots = (screenshots + page.screenshots).uniqued(by: \.id)
        next.nextCursor = page.nextCursor
        next.loading = false
        next.loaded = true
        return next
    }
}

struct GameScreenshotsUiState: Equatable {
    var title: String
    var tab: GameScreenshotsTab = .community
    var sort: ScreenshotSort = .recent
    var hideSpoilers = true
    var community = ScreenshotFeed()
    var mine = ScreenshotFeed()
    var deletingMine = false
    var adultContentHidden = false
}

enum GameScreenshotsEvent: Equatable {
    case likeFailed
    case mineDeleted(ScreenshotBulkDeleteResult)
}

extension Array {
    /// Kotlin's `distinctBy`: the first element for each key.
    func uniqued<Key: Hashable>(by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert(key($0)).inserted }
    }
}

/// Port of `GameScreenshotsViewModel`.
@MainActor @Observable
final class GameScreenshotsViewModel {
    private(set) var state: GameScreenshotsUiState
    private(set) var features: ScreenshotFeatures
    private(set) var refreshing = false

    /// One-shot messages for the screen to show (Kotlin's `likeFailed` and `mineDeleted` flows).
    let events = EventQueue<GameScreenshotsEvent>()

    private let gameId: String
    private let initialMine: Bool
    private let repository: any ScreenshotsRepository
    private var changesTask: Task<Void, Never>?
    private var communityTask: Task<Void, Never>?
    private var mineTask: Task<Void, Never>?
    private let liking: ActionCooldown<String>
    private var started = false

    init(
        gameId: String,
        title: String,
        mine: Bool,
        repository: any ScreenshotsRepository,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.gameId = gameId
        self.initialMine = mine
        self.repository = repository
        state = GameScreenshotsUiState(title: title, tab: mine ? .mine : .community)
        features = repository.currentFeatures
        liking = ActionCooldown(now: now)
    }

    /// Loads the first page once, then follows feature flags until the screen goes away.
    func start() async {
        begin()
        await observeFeatures()
    }

    /// Starts the first load and the edit feed, once. `start()` calls it.
    private func begin() {
        guard !started else { return }
        started = true
        followChanges()
        if initialMine { loadMine(reset: true) } else { loadCommunity(reset: true) }
    }

    /// Kotlin collects `changes` in the view model's scope, for as long as it lives. Following
    /// them in the screen's `.task` missed every like, edit and delete made on a screenshot opened
    /// from here, since that task stops while the screenshot covers the grid.
    private func followChanges() {
        let changes = repository.changes
        changesTask = Task { [weak self] in
            for await change in changes {
                guard let self else { return }
                apply(change)
            }
        }
    }

    isolated deinit { changesTask?.cancel() }

    private func observeFeatures() async {
        for await next in repository.features { features = next }
    }

    func selectTab(_ tab: GameScreenshotsTab) {
        state.tab = tab
        switch tab {
        case .mine: if !state.mine.loaded && !state.mine.loading { loadMine(reset: true) }
        case .community: if !state.community.loaded && !state.community.loading { loadCommunity(reset: true) }
        }
    }

    func setSort(_ sort: ScreenshotSort) {
        guard sort != state.sort else { return }
        state.sort = sort
        loadCommunity(reset: true)
    }

    func setHideSpoilers(_ hide: Bool) { state.hideSpoilers = hide }

    func loadMore() {
        switch state.tab {
        case .community: if !state.community.loading && state.community.nextCursor != nil { loadCommunity(reset: false) }
        case .mine: if !state.mine.loading && state.mine.nextCursor != nil { loadMine(reset: false) }
        }
    }

    func retry() {
        switch state.tab {
        case .community: loadCommunity(reset: !state.community.loaded, keepShown: !state.community.screenshots.isEmpty)
        case .mine: loadMine(reset: !state.mine.loaded, keepShown: !state.mine.screenshots.isEmpty)
        }
    }

    func pullToRefresh() async {
        let community = state.tab == .community
        let feed = community ? state.community : state.mine
        guard !refreshing, !feed.loading else { return }
        refreshing = true
        let task = community ? loadCommunity(reset: true, keepShown: true) : loadMine(reset: true, keepShown: true)
        await task.value
        refreshing = false
    }

    func toggleLike(_ screenshot: Screenshot) {
        guard screenshot.isApproved, liking.start(screenshot.id) else { return }
        HydraHaptics.vote(wasOn: screenshot.likedByMe)
        let liked = !screenshot.likedByMe
        var optimistic = screenshot
        optimistic.likedByMe = liked
        optimistic.likes = max(screenshot.likes + (liked ? 1 : -1), 0)
        replace(optimistic)
        run { [self] in
            let result = try? await repository.setLiked(ownerId: screenshot.owner.id, screenshotId: screenshot.id, liked: liked)
            liking.finish(screenshot.id)
            var latest = find(screenshot.id)
            if let result {
                latest?.likedByMe = result.likedByMe
                if let likes = result.likes ?? latest?.likes { latest?.likes = likes }
                if let latest { replace(latest) }
            } else {
                latest?.likedByMe = screenshot.likedByMe
                latest?.likes = screenshot.likes
                if let latest { replace(latest) }
                events.send(.likeFailed)
            }
        }
    }

    func deleteAllMine() {
        guard !state.deletingMine else { return }
        state.deletingMine = true
        run { [self] in
            let result = (try? await repository.deleteMyGameScreenshots(gameId: gameId)) ?? .failed
            // Kotlin starts the reload and reports at once; the feed shows its own loading.
            if case .deleted = result { loadMine(reset: true) }
            state.deletingMine = false
            events.send(.mineDeleted(result))
        }
    }

    // MARK: Loading

    private func find(_ id: String) -> Screenshot? {
        state.community.screenshots.first { $0.id == id } ?? state.mine.screenshots.first { $0.id == id }
    }

    @discardableResult
    private func loadCommunity(reset: Bool, keepShown: Bool = false) -> Task<Void, Never> {
        let sort = state.sort
        let cursor = reset ? nil : state.community.nextCursor
        communityTask?.cancel()
        state.community = state.community.starting(reset: reset && !keepShown)
        let task = Task { [repository, gameId] in
            let page = await load { try await repository.gameScreenshots(gameId: gameId, sort: sort, cursor: cursor) }
            guard !Task.isCancelled else { return }
            state.community = state.community.merging(page, reset: reset)
        }
        communityTask = task
        return task
    }

    @discardableResult
    private func loadMine(reset: Bool, keepShown: Bool = false) -> Task<Void, Never> {
        let cursor = reset ? nil : state.mine.nextCursor
        mineTask?.cancel()
        state.mine = state.mine.starting(reset: reset && !keepShown)
        let task = Task { [repository, gameId] in
            let page = await load { try await repository.myGameScreenshots(gameId: gameId, cursor: cursor) }
            guard !Task.isCancelled else { return }
            state.mine = state.mine.merging(page, reset: reset)
        }
        mineTask = task
        return task
    }

    private func load(_ request: () async throws -> ScreenshotPage?) async -> ScreenshotPage? {
        do {
            return try await request()
        } catch {
            if error.isAdultContentHidden { state.adultContentHidden = true }
            return nil
        }
    }

    private func replace(_ screenshot: Screenshot) {
        apply(.updated(screenshot: screenshot))
        repository.publish(screenshot: screenshot)
    }

    private func apply(_ change: ScreenshotChange) {
        state.community.screenshots = state.community.screenshots.applying(change: change)
        state.mine.screenshots = state.mine.screenshots.applying(change: change)
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        Task { await work() }
    }
}

// MARK: - Capture days

struct CaptureDay: Equatable {
    var day: Date
    var screenshots: [Screenshot]
}

enum CaptureDays {
    /// Newest first, grouped by the day they were taken on in `calendar`.
    static func group(_ screenshots: [Screenshot], calendar: Calendar = .current) -> [CaptureDay] {
        let sorted = screenshots.sorted { $0.capturedAt > $1.capturedAt }
        var days: [CaptureDay] = []
        for screenshot in sorted {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(screenshot.capturedAt) / 1000))
            if let last = days.indices.last, days[last].day == day {
                days[last].screenshots.append(screenshot)
            } else {
                days.append(CaptureDay(day: day, screenshots: [screenshot]))
            }
        }
        return days
    }

    /// "Today", "Yesterday", else "Saturday, March 14" (with the year when it isn't this one).
    static func label(for day: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = DeviceLocale.current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return String(localized: "Today", bundle: #bundle) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) { return String(localized: "Yesterday", bundle: #bundle) }
        var style = Date.FormatStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day()
        if !calendar.isDate(day, equalTo: now, toGranularity: .year) { style = style.year() }
        let text = day.formatted(style)
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }
}
