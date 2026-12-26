#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// Debug-only page states for screenshots, picked with `-HydraGameFixture <name>` next to
/// `-HydraFakes YES -HydraRoute game`. Each one reshapes the fake game details the page loads.
enum GameDebugFixture: String, CaseIterable {
    /// Trailer, logo, languages, requirements, regions, playtime set by hand, a long description.
    case full
    /// Nothing optional: no media, stats, reviews, achievements, about, similar games or rating.
    case bare
    /// An adults-only game, behind the mature dialog.
    case mature
    /// A classic (LaunchBox) game with its own hero and bookmark.
    case classic
    /// In the library with an hour played and no review yet: the review prompt shows.
    case prompt
    case loading
    case error
    case notFound

    static var current: GameDebugFixture? {
        UserDefaults.standard.string(forKey: "HydraGameFixture").flatMap(GameDebugFixture.init(rawValue:))
    }

    func catalogue(wrapping base: any CatalogueRepository) -> any CatalogueRepository {
        let fixture = self
        let neverReviewed: @Sendable (String) async throws -> Bool? = { _ in false }
        return OverridingCatalogue(
            base: base,
            gameDetails: { gameId, stream in fixture.stream(gameId: gameId, base: stream) },
            hasReviewed: fixture == .prompt ? neverReviewed : nil
        )
    }

    private func stream(gameId: String, base: AsyncThrowingStream<GameDetails, any Error>) -> AsyncThrowingStream<GameDetails, any Error> {
        let fixture = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                switch fixture {
                case .loading:
                    try? await Task.sleep(for: .seconds(3600))
                    continuation.finish()
                case .error:
                    continuation.finish(throwing: URLError(.notConnectedToInternet))
                case .notFound:
                    continuation.finish(throwing: NotFoundError("Game \(gameId) not found"))
                default:
                    do {
                        for try await details in base { continuation.yield(fixture.details(details)) }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func details(_ details: GameDetails) -> GameDetails {
        var details = details
        switch self {
        case .full:
            details.game.logoUrl = "https://shared.steamstatic.com/store_item_assets/steam/apps/\(details.game.objectId)/logo.png"
            details.game.description = String(repeating: "Hunt monsters for coin across a war-torn continent, take contracts in villages that have little left to give, and follow the trail of a child of prophecy. ", count: 4)
            details.game.platform = nil
            details.inLibrary = true
            details.isFavorite = true
            details.playtimeMinutes = 1_480
            details.lastPlayedAt = currentEpochMillis() - 86_400_000
            details.manualPlaytime = true
            details.media.insert(
                GameMedia(
                    type: .video,
                    thumbnailUrl: details.game.heroUrl ?? details.game.coverUrl,
                    fullUrl: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8",
                    title: "Launch trailer"
                ),
                at: 0
            )
            details.media.append(GameMedia(type: .screenshot, thumbnailUrl: details.game.coverUrl, fullUrl: details.game.coverUrl, title: "Screenshot"))
            details.languages = ["English", "French", "German", "Italian", "Japanese", "Polish", "Portuguese - Brazil", "Spanish - Spain"]
                .enumerated().map { GameLanguage(name: $1, fullAudio: $0 % 3 != 2) }
            details.requirements = SystemRequirements(
                minimumHtml: "<ul><li><strong>OS:</strong> 64-bit Windows 10</li><li><strong>Processor:</strong> Intel Core i5-2500K</li><li><strong>Memory:</strong> 6 GB RAM</li><li><strong>Graphics:</strong> GeForce GTX 660</li></ul>",
                recommendedHtml: "<ul><li><strong>OS:</strong> 64-bit Windows 11</li><li><strong>Processor:</strong> Intel Core i7-3770</li><li><strong>Memory:</strong> 8 GB RAM</li><li><strong>Graphics:</strong> GeForce GTX 1070</li></ul>"
            )
            details.regions = [.usa, .europe, .japan]
            details.game.pegi = PegiRating(age: 18, descriptors: ["Violence", "Bad Language", "In-Game Purchases"])
            details.achievements = details.achievements.map { var achievement = $0; achievement.unlockedAt = achievement.unlockedAt ?? currentEpochMillis(); return achievement }
        case .bare:
            details.game.genres = []
            details.game.description = nil
            details.game.pegi = nil
            details.game.developer = nil
            details.game.publisher = nil
            details.game.releaseDate = nil
            details.media = []
            details.stats = nil
            details.achievements = []
            details.achievementsTotal = 0
            details.reviewSummary = ReviewSummary(average: nil, count: 0)
            details.reviews = []
            details.similar = []
        case .mature:
            details.game.isAdultOnly = true
        case .classic:
            details = FakeData.details(for: FakeData.classic)
        case .prompt:
            details.inLibrary = true
            details.playtimeMinutes = 95
            details.reviews = details.reviews.map { var review = $0; review.isOwn = false; return review }
        case .loading, .error, .notFound:
            break
        }
        return details
    }
}

/// A catalogue that forwards to `base` except where a closure says otherwise, for the
/// screenshot fixtures.
final class OverridingCatalogue: CatalogueRepository {
    typealias DetailsOverride = @Sendable (_ gameId: String, _ base: AsyncThrowingStream<GameDetails, any Error>) -> AsyncThrowingStream<GameDetails, any Error>

    let base: any CatalogueRepository
    private let detailsOverride: DetailsOverride?
    private let hasReviewedOverride: (@Sendable (String) async throws -> Bool?)?
    private let submitOverride: (@Sendable (String, Int, String) async throws -> Bool)?
    private let surpriseOverride: (@Sendable () async throws -> String?)?

    init(
        base: any CatalogueRepository,
        gameDetails: DetailsOverride? = nil,
        hasReviewed: (@Sendable (String) async throws -> Bool?)? = nil,
        submitReview: (@Sendable (String, Int, String) async throws -> Bool)? = nil,
        surpriseGameId: (@Sendable () async throws -> String?)? = nil
    ) {
        self.base = base
        detailsOverride = gameDetails
        hasReviewedOverride = hasReviewed
        submitOverride = submitReview
        surpriseOverride = surpriseGameId
    }

    func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        let stream = base.gameDetails(gameId: gameId)
        return detailsOverride?(gameId, stream) ?? stream
    }

    func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        if let hasReviewedOverride { return try await hasReviewedOverride(gameId) }
        return try await base.hasReviewed(gameId: gameId, recompilationSlug: recompilationSlug)
    }

    func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        if let submitOverride { return try await submitOverride(gameId, score, text) }
        return try await base.submitReview(gameId: gameId, score: score, text: text, recompilationSlug: recompilationSlug)
    }

    func surpriseGameId() async throws -> String? {
        if let surpriseOverride { return try await surpriseOverride() }
        return try await base.surpriseGameId()
    }

    // Everything else is the fake's.

    func featured() -> AsyncThrowingStream<Game?, any Error> { base.featured() }
    func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        base.catalogue(category: category, take: take)
    }
    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int) async throws -> CatalogueSearchPage {
        try await base.searchPage(query: query, mode: mode, filters: filters, skip: skip, take: take)
    }
    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        try await base.filterOptions(mode: mode, filter: filter)
    }
    func cardStats(gameId: String) async throws -> GameStats? { try await base.cardStats(gameId: gameId) }
    func reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?) async throws -> ReviewPage {
        try await base.reviewPage(gameId: gameId, sort: sort, skip: skip, take: take, recompilationSlug: recompilationSlug)
    }
    func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        try await base.compareAchievements(gameId: gameId, userId: userId)
    }
    var reviewUpdates: AsyncStream<[String: Review]> { base.reviewUpdates }
    var currentReviewUpdates: [String: Review] { base.currentReviewUpdates }
    func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        try await base.review(gameId: gameId, reviewId: reviewId, recompilationSlug: recompilationSlug)
    }
    func rememberReviews(reviews: [Review]) { base.rememberReviews(reviews: reviews) }
    func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        try await base.replyPage(gameId: gameId, reviewId: reviewId, skip: skip, take: take)
    }
    func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        try await base.voteReview(gameId: gameId, reviewId: reviewId, vote: vote)
    }
    func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        try await base.voteReply(gameId: gameId, reviewId: reviewId, reply: reply, vote: vote)
    }
    func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        try await base.postReply(gameId: gameId, reviewId: reviewId, text: text)
    }
    func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        try await base.deleteReply(gameId: gameId, reviewId: reviewId, replyId: replyId)
    }
    var deletedReviews: AsyncStream<Set<String>> { base.deletedReviews }
    var currentDeletedReviews: Set<String> { base.currentDeletedReviews }
    func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        try await base.deleteReview(gameId: gameId, reviewId: reviewId)
    }
    func reportReview(gameId: String, reviewId: String, reason: ReviewReportReason, description: String) async throws -> ReviewReportResult {
        try await base.reportReview(gameId: gameId, reviewId: reviewId, reason: reason, description: description)
    }
    func reportReply(gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String) async throws -> ReviewReportResult {
        try await base.reportReply(gameId: gameId, reviewId: reviewId, replyId: replyId, reason: reason, description: description)
    }
}
#endif
