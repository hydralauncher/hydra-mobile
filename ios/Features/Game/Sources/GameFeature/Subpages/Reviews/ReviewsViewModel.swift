import Foundation
import Observation
import HydraData
import HydraModel

// Android's ReviewsViewModel.kt.

enum FeedStatus: Sendable, Hashable {
    case idle, loading, error
}

/// Reviews loaded so far for one sort; `nextSkip` is nil once every page is in.
struct ReviewFeed: Sendable, Hashable {
    var sort: ReviewSort
    var reviews: [Review] = []
    var totalCount: Int?
    var nextSkip: Int? = 0
    var status = FeedStatus.loading
}

struct ReviewsPage: Sendable, Hashable {
    var game: Game
    var summary: ReviewSummary
    var feed: ReviewFeed
    var draft: ReviewDraft
    var recompilationName: String?
    var playtimeMinutes = 0
    var hasReviewed: Bool?
}

enum ReviewsUiState: Sendable, Hashable {
    case loading
    case notFound
    case adultContentHidden
    case error
    case success(ReviewsPage)
}

@MainActor @Observable
final class ReviewsViewModel {
    let gameId: String
    let recompilationSlug: String?
    let recompilationName: String?
    let composer = ReviewComposer()

    /// The details load again on change: `retry()` with the loading state, a refresh quietly.
    private(set) var detailsAttempt = DetailsAttempt(number: 0, quiet: false)
    private(set) var refreshing = false

    private var details: LoadState<GameDetails> = .loading
    private var feed = ReviewFeed(sort: .mostVoted)
    private var updated: [String: Review] = [:]
    private var portSummary: ReviewSummary?
    private var reviewed: Bool?

    @ObservationIgnored private let catalogue: any CatalogueRepository
    @ObservationIgnored private let recompilations: any RecompilationsRepository
    @ObservationIgnored private var pageTask: Task<Void, Never>?
    @ObservationIgnored private var feedGeneration = 0
    @ObservationIgnored private var started = false
    /// The details attempt `loadDetails` last started, so coming back to the screen follows the
    /// details again without blanking the page.
    @ObservationIgnored private var collectedAttempt: Int?
    /// The deleted reviews last seen, so a deletion made while another screen covered this one
    /// still counts as one (Android's `deletedReviews.drop(1)` runs for the view model's lifetime).
    @ObservationIgnored private var seenDeletions: Set<String>?

    struct DetailsAttempt: Hashable {
        var number: Int
        var quiet: Bool
    }

    init(
        gameId: String,
        recompilationSlug: String?,
        recompilationName: String?,
        catalogue: any CatalogueRepository,
        recompilations: any RecompilationsRepository
    ) {
        self.gameId = gameId
        self.recompilationSlug = recompilationSlug
        self.recompilationName = recompilationName
        self.catalogue = catalogue
        self.recompilations = recompilations
    }

    var uiState: ReviewsUiState {
        switch details {
        case .loading:
            return .loading
        case .failed:
            return details.isAdultContentHidden ? .adultContentHidden : details.isNotFound ? .notFound : .error
        case let .loaded(data):
            let base = recompilationSlug == nil ? data.reviewSummary : (portSummary ?? ReviewSummary(average: nil, count: 0))
            var summary = base
            // The stats count lags behind new reviews; the feed's total is live.
            if let total = feed.totalCount { summary.count = max(base.count, total) }
            var shown = feed
            // Votes and replies from a thread show here too.
            if !updated.isEmpty { shown.reviews = feed.reviews.map { updated[$0.id] ?? $0 } }
            return .success(ReviewsPage(
                game: data.game,
                summary: summary,
                feed: shown,
                draft: composer.draft,
                recompilationName: recompilationName,
                playtimeMinutes: data.playtimeMinutes,
                hasReviewed: reviewed
            ))
        }
    }

    // MARK: Loading

    /// Starts the first page and the port's summary, once: Android does it in the view model's
    /// init, and SwiftUI calls this again each time the screen comes back.
    func start() {
        guard !started else { return }
        started = true
        loadNextPage()
        loadPortSummary()
    }

    /// The game's details; a quiet attempt keeps what's shown until fresh details arrive. SwiftUI
    /// cancels this when another screen covers this one, and on the way back it follows the stream
    /// again just as quietly.
    func loadDetails() async {
        let attempt = detailsAttempt
        let fresh = !attempt.quiet && collectedAttempt != attempt.number
        collectedAttempt = attempt.number
        if fresh { details = .loading }
        do {
            for try await value in catalogue.gameDetails(gameId: gameId) {
                details = .loaded(value)
            }
        } catch {
            if !Task.isCancelled, fresh || details.value == nil { details = .failed(error) }
        }
    }

    /// Votes and replies made in a thread, mirrored onto the feed.
    func observeUpdates() async {
        updated = catalogue.currentReviewUpdates
        for await value in catalogue.reviewUpdates {
            updated = value
        }
    }

    /// Reviews deleted anywhere leave the feed; deleting your own lets you review again.
    func observeDeletions() async {
        for await removed in catalogue.deletedReviews {
            removeFromFeed(removed)
            let changed = seenDeletions.map { $0 != removed } ?? false
            seenDeletions = removed
            if changed, reviewed == true {
                reviewed = (try? await catalogue.hasReviewed(gameId: gameId, recompilationSlug: recompilationSlug)) ?? reviewed
            }
        }
    }

    private func removeFromFeed(_ removed: Set<String>) {
        let gone = feed.reviews.count { removed.contains($0.id) }
        guard gone > 0 else { return }
        feed.reviews.removeAll { removed.contains($0.id) }
        feed.totalCount = feed.totalCount.map { max($0 - gone, 0) }
        feed.nextSkip = feed.nextSkip.map { max($0 - gone, 0) }
    }

    /// Whether you've reviewed the game; unknown (nil) for guests.
    func loadReviewed(signedIn: Bool) async {
        guard signedIn else {
            reviewed = nil
            return
        }
        if let value = try? await catalogue.hasReviewed(gameId: gameId, recompilationSlug: recompilationSlug) { reviewed = value }
    }

    private func loadPortSummary() {
        guard let slug = recompilationSlug else { return }
        let objectId = recompilationObjectId(gameId)
        Task {
            guard let details = try? await recompilations.details(objectId: objectId, slug: slug) else { return }
            portSummary = ReviewSummary(average: details.averageScore, count: details.reviewCount)
        }
    }

    func retry() {
        detailsAttempt = DetailsAttempt(number: detailsAttempt.number + 1, quiet: false)
        if feed.status == .error { loadNextPage() }
    }

    func setSort(_ sort: ReviewSort) {
        guard sort != feed.sort else { return }
        pageTask?.cancel()
        feed = ReviewFeed(sort: sort)
        loadNextPage()
    }

    /// Called as the list nears its end; ignored while a page is in flight or after the last one.
    func loadMore() {
        guard feed.status == .idle, feed.nextSkip != nil else { return }
        loadNextPage()
    }

    /// Pull to refresh: the details quietly, the port's summary, the review check and the first
    /// page again. False when the page couldn't load, for a toast.
    func pullToRefresh(signedIn: Bool) async -> Bool {
        guard !refreshing, feed.status != .loading else { return true }
        refreshing = true
        defer { refreshing = false }
        detailsAttempt = DetailsAttempt(number: detailsAttempt.number + 1, quiet: true)
        loadPortSummary()
        if reviewed != nil {
            Task { await loadReviewed(signedIn: signedIn) }
        }
        feed.nextSkip = 0
        loadNextPage()
        await pageTask?.value
        return feed.status != .error
    }

    func retryPage() {
        if feed.status == .error { loadNextPage() }
    }

    private func loadNextPage() {
        let current = feed
        guard let skip = current.nextSkip else { return }
        feed.status = .loading
        feedGeneration += 1
        let generation = feedGeneration
        pageTask = Task {
            let page: ReviewPage
            do {
                page = try await catalogue.reviewPage(gameId: gameId, sort: current.sort, skip: skip, recompilationSlug: recompilationSlug)
            } catch {
                if !Task.isCancelled, feed.sort == current.sort, generation == feedGeneration { feed.status = .error }
                return
            }
            guard !Task.isCancelled, feed.sort == current.sort else { return }
            let removed = catalogue.currentDeletedReviews
            let fresh = page.reviews.filter { !removed.contains($0.id) }
            let stale = page.reviews.count - fresh.count
            if skip == 0 {
                feed.reviews = fresh
            } else {
                var seen = Set<String>()
                feed.reviews = (feed.reviews + fresh).filter { seen.insert($0.id).inserted }
            }
            feed.totalCount = max(page.totalCount - stale, 0)
            feed.nextSkip = page.nextSkip.map { next in max((feed.nextSkip ?? skip) + next - skip - stale, 0) }
            feed.status = .idle
        }
    }

    // MARK: Review actions

    func voteReview(_ review: Review, _ vote: Vote) async -> Bool {
        (try? await catalogue.voteReview(gameId: gameId, reviewId: review.id, vote: vote)) ?? false
    }

    func deleteReview(_ review: Review) async -> Bool {
        (try? await catalogue.deleteReview(gameId: gameId, reviewId: review.id)) ?? false
    }

    func reportReview(_ review: Review, _ reason: ReviewReportReason, _ description: String) async -> ReviewReportResult {
        (try? await catalogue.reportReview(gameId: gameId, reviewId: review.id, reason: reason, description: description)) ?? .failed
    }

    // MARK: Writing

    func openReview(score: Int) {
        composer.open(score: score)
    }

    /// Posts the draft. Nil when there was nothing to send; else whether it posted, for a toast.
    func submitReview() async -> Bool? {
        let slug = recompilationSlug
        let catalogue = catalogue
        let gameId = gameId
        let posted: Bool?
        do {
            posted = try await composer.submit { score, text in
                try await catalogue.submitReview(gameId: gameId, score: score, text: text, recompilationSlug: slug)
            }
        } catch {
            posted = false
        }
        guard posted == true else { return posted }
        reviewed = true
        loadPortSummary()
        detailsAttempt = DetailsAttempt(number: detailsAttempt.number + 1, quiet: true)
        // Start the feed over so the new review is in it.
        pageTask?.cancel()
        feed = ReviewFeed(sort: feed.sort)
        loadNextPage()
        return true
    }
}

/// The object id a port's details are asked by: everything after the shop prefix ("steam:292030"
/// → "292030"), or the whole id when there's none. Kotlin's `substringAfter(':')`.
func recompilationObjectId(_ gameId: String) -> String {
    guard let colon = gameId.firstIndex(of: ":") else { return gameId }
    return String(gameId[gameId.index(after: colon)...])
}
