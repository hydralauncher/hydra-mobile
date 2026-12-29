import Foundation
import Observation
import HydraData
import HydraModel
import HydraUI

struct GameScreenshotPreview: Sendable, Hashable {
    var mine: Bool
    var screenshots: [Screenshot]
    var showComments: Bool
}

enum GameUiState {
    case loading
    case notFound
    case adultContentHidden
    case error
    case success(details: GameDetails, draft: ReviewDraft)

    var details: GameDetails? {
        if case let .success(details, _) = self { details } else { nil }
    }
}

/// Android's `GameViewModel`: the game's details, the review form, the screenshot preview,
/// library edits and the surprise picker.
@MainActor @Observable
final class GameViewModel {
    static let suggestionAttempts = 3
    static let screenshotPreviewSize = 4

    let gameId: String
    let fromSurprise: Bool

    private(set) var unmetered: Bool
    private(set) var screenshots: GameScreenshotPreview?
    private(set) var hasReviewed: Bool?
    private var cloudMember: Bool?
    private(set) var details: LoadState<GameDetails> = .loading
    let composer = ReviewComposer()

    var uiState: GameUiState {
        switch details {
        case .loading: .loading
        case .failed: details.isAdultContentHidden ? .adultContentHidden : details.isNotFound ? .notFound : .error
        case let .loaded(value): .success(details: value, draft: composer.draft)
        }
    }

    var showCloudNote: Bool {
        guard let details = uiState.details else { return false }
        return showsCloudNote(inLibrary: details.inLibrary, achievements: details.achievementsTotal, cloudMember: cloudMember)
    }

    /// Library edits aren't tried offline: they'd only show and then roll back.
    var isOffline: Bool { !networkMonitor.currentIsOnline }

    @ObservationIgnored private let catalogue: any CatalogueRepository
    @ObservationIgnored private let library: any LibraryRepository
    @ObservationIgnored private let networkMonitor: any NetworkMonitor
    @ObservationIgnored private let screenshotsRepository: any ScreenshotsRepository
    @ObservationIgnored private let displayPreferences: any DisplayPreferencesRepository
    @ObservationIgnored private let cloud: any CloudRepository
    @ObservationIgnored let tasks = ViewModelTasks()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var detailsTask: Task<Void, Never>?
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var screenshotFeatures: ScreenshotFeatures?
    @ObservationIgnored private var prefetchedSuggestion: String?
    @ObservationIgnored private var suggestionTask: Task<Void, Never>?
    @ObservationIgnored private var reviewedTask: Task<Void, Never>?
    @ObservationIgnored private var achievementsUnlocked: Int?
    /// A library edit is running.
    @ObservationIgnored private var libraryBusy = false
    @ObservationIgnored private var queuedLibraryAction: (@MainActor () async -> Void)?

    init(
        gameId: String,
        fromSurprise: Bool,
        catalogue: any CatalogueRepository,
        library: any LibraryRepository,
        networkMonitor: any NetworkMonitor,
        screenshots: any ScreenshotsRepository,
        displayPreferences: any DisplayPreferencesRepository,
        cloud: any CloudRepository
    ) {
        self.gameId = gameId
        self.fromSurprise = fromSurprise
        self.catalogue = catalogue
        self.library = library
        self.networkMonitor = networkMonitor
        screenshotsRepository = screenshots
        self.displayPreferences = displayPreferences
        self.cloud = cloud
        unmetered = networkMonitor.isUnmetered()
    }

    convenience init(gameId: String, fromSurprise: Bool, dependencies: HydraDependencies) {
        self.init(
            gameId: gameId,
            fromSurprise: fromSurprise,
            catalogue: dependencies.catalogue,
            library: dependencies.library,
            networkMonitor: dependencies.networkMonitor,
            screenshots: dependencies.screenshots,
            displayPreferences: dependencies.displayPreferences,
            cloud: dependencies.cloud
        )
    }

    /// Starts loading and observing, once; later calls (the screen showing again) do nothing.
    func start() {
        guard !started else { return }
        started = true
        loadDetails(quiet: false)
        if fromSurprise {
            tasks.add(Task { [weak self] in
                let next = await self?.pickSuggestion()
                guard let self, self.prefetchedSuggestion == nil else { return }
                self.prefetchedSuggestion = next
            })
        }
        observe(networkMonitor.unmetered) { $0.unmetered = $1 }
        observe(cloud.confirmedMembership) { $0.cloudMember = $1 }
        observe(library.games()) { $0.refreshAfterAchievementsReset($1) }
        observeDeletedReviews()
        observe(screenshotsRepository.features) { model, features in
            model.screenshotFeatures = features
            model.reloadScreenshotPreview()
        }
        observe(screenshotsRepository.changes) { model, change in
            guard var preview = model.screenshots else { return }
            preview.screenshots = preview.screenshots.applying(change: change)
            model.screenshots = preview
            if preview.mine && preview.screenshots.isEmpty { model.reloadScreenshotPreview() }
        }
    }

    // MARK: Details

    func retry() {
        loadDetails(quiet: false)
    }

    /// Android's `LoadAttempts`: a retry shows loading and errors again; a quiet refresh only ever
    /// replaces what's shown with newer details.
    private func loadDetails(quiet: Bool) {
        detailsTask?.cancel()
        if !quiet { details = .loading }
        let stream = catalogue.gameDetails(gameId: gameId)
        let task = Task { [weak self] in
            do {
                for try await value in stream {
                    guard let self, !Task.isCancelled else { return }
                    self.details = .loaded(value)
                }
            } catch {
                guard let self, !quiet, !Task.isCancelled, !(error is CancellationError) else { return }
                self.details = .failed(error)
            }
        }
        detailsTask = task
        tasks.add(task)
    }

    private func refreshAfterAchievementsReset(_ games: [LibraryGame]) {
        let unlocked = games.first { $0.includes(gameId: gameId) }?.achievementsUnlocked
        defer { achievementsUnlocked = unlocked }
        guard let unlocked, let achievementsUnlocked, unlocked < achievementsUnlocked, uiState.details != nil else { return }
        loadDetails(quiet: true)
    }

    // MARK: Reviews

    func loadReviewed(signedIn: Bool) {
        guard signedIn else {
            // An answer still on its way belonged to the account that just left.
            reviewedTask?.cancel()
            reviewedTask = nil
            hasReviewed = nil
            return
        }
        // A failed check keeps what was known.
        refreshReviewed(keepingOnFailure: true)
    }

    /// Asks whether you've reviewed the game, dropping a check still running: answers land in the
    /// order they were asked for, so an old one never overwrites a newer one.
    private func refreshReviewed(keepingOnFailure: Bool) {
        reviewedTask?.cancel()
        let task = Task { [weak self, catalogue, gameId] in
            let reviewed: Bool?
            do {
                reviewed = try await catalogue.hasReviewed(gameId: gameId)
            } catch {
                reviewed = nil
            }
            guard let self, !Task.isCancelled else { return }
            if reviewed == nil && keepingOnFailure { return }
            self.hasReviewed = reviewed
        }
        reviewedTask = task
        tasks.add(task)
    }

    func dismissReviewPrompt() {
        displayPreferences.dismissReviewPrompt(at: currentEpochMillis())
    }

    func openReview(score: Int) { composer.open(score: score) }

    func setReviewScore(_ score: Int) { composer.setScore(score) }

    func setReviewText(_ text: String) { composer.setText(text) }

    func dismissReview() { composer.dismiss() }

    /// Posts the review; whether it went up, or nil when the draft wasn't ready to send.
    func submitReview() async -> Bool? {
        let catalogue = catalogue
        let gameId = gameId
        let posted: Bool?
        do {
            posted = try await composer.submit { score, text in
                try await catalogue.submitReview(gameId: gameId, score: score, text: text)
            }
        } catch {
            posted = false
        }
        if posted == true {
            hasReviewed = true
            loadDetails(quiet: true)
        }
        return posted
    }

    func voteReview(_ review: Review, _ vote: Vote) async -> Bool {
        (try? await catalogue.voteReview(gameId: gameId, reviewId: review.id, vote: vote)) ?? false
    }

    func deleteReview(_ review: Review) async -> Bool {
        (try? await catalogue.deleteReview(gameId: gameId, reviewId: review.id)) ?? false
    }

    func reportReview(_ review: Review, _ reason: ReviewReportReason, _ description: String) async -> ReviewReportResult {
        (try? await catalogue.reportReview(gameId: gameId, reviewId: review.id, reason: reason, description: description)) ?? .failed
    }

    private func observeDeletedReviews() {
        let stream = catalogue.deletedReviews
        tasks.add(Task { [weak self] in
            var first = true
            for await _ in stream {
                // The first value is the set as it stood; only later deletions matter.
                if first {
                    first = false
                    continue
                }
                guard let self else { return }
                // Your review may be the one that went: ask again. A failed answer is unknown.
                if self.hasReviewed == true { self.refreshReviewed(keepingOnFailure: false) }
            }
        })
    }

    // MARK: Surprise

    /// The next surprise pick, prefetched when the page opened from Surprise me.
    func takeSuggestion(_ onReady: @escaping @MainActor (_ gameId: String) -> Void) {
        if let prefetchedSuggestion { return onReady(prefetchedSuggestion) }
        if suggestionTask != nil { return }
        suggestionTask = Task { [weak self] in
            let next = await self?.pickSuggestion()
            guard let self else { return }
            self.suggestionTask = nil
            self.prefetchedSuggestion = next
            if let next { onReady(next) }
        }
    }

    /// "Next suggestion": the pick replaces this page on the stack rather than piling up on it.
    func rollSuggestion(on stack: StackAction) {
        takeSuggestion { stack.replaceTop(GameRoutes.surprise(gameId: $0)) }
    }

    private func pickSuggestion() async -> String? {
        for _ in 0..<Self.suggestionAttempts {
            if let id = (try? await catalogue.surpriseGameId()) ?? nil, id != gameId { return id }
        }
        return nil
    }

    // MARK: Library

    /// With `favorite`, also favourites it once it's in, as the heart does for a game not yet added.
    @discardableResult
    func addToLibrary(favorite: Bool = false) -> Bool {
        guard let game = uiState.details?.game else { return false }
        let library = library
        let gameId = gameId
        return libraryAct {
            guard (try? await library.addToLibrary(game: game)) == true, favorite else { return }
            var current = library.games().makeAsyncIterator()
            let entry = await current.next()?.first { $0.includes(gameId: gameId) }
            if entry?.isFavorite == false { _ = try? await library.toggleFavorite(gameId: gameId) }
        }
    }

    @discardableResult
    func toggleFavorite() -> Bool {
        let library = library
        let gameId = gameId
        return libraryAct { _ = try? await library.toggleFavorite(gameId: gameId) }
    }

    func undoAdd() {
        let library = library
        let gameId = gameId
        libraryAct(queue: true) { _ = try? await library.removeFromLibrary(gameId: gameId) }
    }

    /// One library edit at a time; an undo tapped meanwhile runs right after.
    @discardableResult
    private func libraryAct(queue: Bool = false, _ block: @escaping @MainActor () async -> Void) -> Bool {
        if libraryBusy {
            if queue { queuedLibraryAction = block }
            return false
        }
        libraryBusy = true
        tasks.add(Task {
            await block()
            while let next = self.queuedLibraryAction {
                self.queuedLibraryAction = nil
                await next()
            }
            self.libraryBusy = false
        })
        return true
    }

    // MARK: Screenshots

    private func reloadScreenshotPreview() {
        previewTask?.cancel()
        guard let features = screenshotFeatures else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            guard features.enabled else {
                self.screenshots = nil
                return
            }
            guard let preview = try? await self.loadScreenshotPreview(showComments: features.comments), !Task.isCancelled else { return }
            self.screenshots = preview
        }
        previewTask = task
        tasks.add(task)
    }

    /// Your own screenshots of the game when you have any, else the community's best; nil when
    /// the community's can't load either.
    private func loadScreenshotPreview(showComments: Bool) async throws -> GameScreenshotPreview? {
        let mine: [Screenshot]
        do {
            mine = try await screenshotsRepository.myGameScreenshots(gameId: gameId, cursor: nil)?.screenshots ?? []
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            mine = []
        }
        if !mine.isEmpty {
            return GameScreenshotPreview(mine: true, screenshots: Array(mine.prefix(Self.screenshotPreviewSize)), showComments: showComments)
        }
        do {
            let community = try await screenshotsRepository.gameScreenshots(gameId: gameId, sort: .top, cursor: nil).screenshots
            return GameScreenshotPreview(mine: false, screenshots: Array(community.prefix(Self.screenshotPreviewSize)), showComments: showComments)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
    }

    // MARK: Support

    /// Applies every value of `stream` for as long as this model lives.
    private func observe<T: Sendable>(_ stream: AsyncStream<T>, _ apply: @escaping @MainActor (GameViewModel, T) -> Void) {
        tasks.add(Task { [weak self] in
            for await value in stream {
                guard let self else { return }
                apply(self, value)
            }
        })
    }
}
