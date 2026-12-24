import Foundation
import HydraModel
import Synchronization

/// In-memory `CatalogueRepository` over seeded games and reviews. Votes, replies, new reviews and
/// deletions update `reviewUpdates`/`deletedReviews`, as the real one does.
public final class FakeCatalogueRepository: CatalogueRepository {
    private let games: [Game]
    private let reviews: ValueBroadcast<[Review]>
    private let replies: ValueBroadcast<[String: [ReviewReply]]>
    private let updates = ValueBroadcast<[String: Review]>([:])
    private let deleted = ValueBroadcast<Set<String>>([])
    private let library: (any LibraryRepository)?
    private let session: (any SessionRepository)?
    private let friends: (any FriendsRepository)?
    /// Replies come at most this many to a page, whatever the caller asks, so a short thread pages.
    private let replyPageSize: Int

    private let faults: FakeFaults

    public init(
        games: [Game] = FakeData.games,
        reviews: [Review] = FakeData.reviews,
        replies: [String: [ReviewReply]] = FakeData.replyThreads,
        library: (any LibraryRepository)? = nil,
        session: (any SessionRepository)? = nil,
        friends: (any FriendsRepository)? = nil,
        replyPageSize: Int = CatalogueRepositoryConstants.replyPageSize,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        self.replyPageSize = replyPageSize
        self.friends = friends
        self.library = library
        self.session = session
        self.games = games
        self.reviews = ValueBroadcast(reviews)
        self.replies = ValueBroadcast(replies)
    }

    public func featured() -> AsyncThrowingStream<Game?, any Error> {
        faults.throwingStream(.catalogue, seededFeatured())
    }

    private func seededFeatured() -> AsyncThrowingStream<Game?, any Error> {
        let first = games.first
        return oneShot { first }
    }

    /// With a `library`, `inLibrary` follows it and the list is sent again when it changes; without one
    /// nothing is marked.
    public func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        faults.throwingStream(.catalogue, shelf(take: take))
    }

    private func shelf(take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        let shown = Array(games.prefix(take))
        guard let library else {
            let entries = shown.map { CatalogueEntry(game: $0, inLibrary: false) }
            return oneShot { entries }
        }
        return AsyncThrowingStream { continuation in
            let task = Task {
                for await owned in ownedGames(in: library) {
                    continuation.yield(shown.map { game in CatalogueEntry(game: game, inLibrary: owned.contains { $0.includes(gameId: game.id) }) })
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func searchPage(
        query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int
    ) async throws -> CatalogueSearchPage {
        try await faults.check(.catalogue)
        let wanted = query.trimmingCharacters(in: .whitespaces)
        let matches = games.filter { game in
            (mode == .classics) == (game.shop == LibraryGame.classicsShop)
                && (wanted.isEmpty || game.title.localizedCaseInsensitiveContains(wanted))
        }
        return CatalogueSearchPage(games: matches.page(skip: skip, take: take).items, total: matches.count)
    }

    public func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        try await faults.check(.catalogue)
        let values = Set(games.flatMap(\.genres)).sorted()
        return values.map { CatalogueFilterOption(value: $0, label: $0) }
    }

    /// Without a `library` the page is the seeded one, once. With one, what your library says about
    /// the game follows it, and the page is sent again whenever that changes. Signed
    /// out (`session`) nothing is in the library.
    public func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        faults.throwingStream(.catalogue, seededDetails(gameId: gameId))
    }

    private func seededDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        let game = games.first { $0.id == gameId }
        guard let game else { return oneShot { throw NotFoundError("Game \(gameId) not found") } }
        guard let library else { return oneShot { FakeData.details(for: game) } }
        let owned = ownedGames(in: library)
        return AsyncThrowingStream { continuation in
            let task = Task {
                var sent: GameDetails?
                for await games in owned {
                    let shown = FakeData.details(for: game, in: games)
                    guard shown != sent else { continue }
                    sent = shown
                    continuation.yield(shown)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The library you own: empty while signed out. Sent again when either changes.
    private func ownedGames(in library: any LibraryRepository) -> AsyncStream<[LibraryGame]> {
        guard let session else { return library.games() }
        return AsyncStream { continuation in
            struct Inputs { var games: [LibraryGame]?; var signedIn: Bool? }
            let inputs = Mutex(Inputs())
            // Yielded under the lock, so a slower send can't land after a newer one.
            @Sendable func send() {
                inputs.withLock { inputs in
                    guard let games = inputs.games, let signedIn = inputs.signedIn else { return }
                    continuation.yield(signedIn ? games : [])
                }
            }
            let tasks = [
                Task { for await games in library.games() { inputs.withLock { $0.games = games }; send() } },
                Task { for await signedIn in session.signedIn { inputs.withLock { $0.signedIn = signedIn }; send() } },
            ]
            continuation.onTermination = { _ in tasks.forEach { $0.cancel() } }
        }
    }

    public func surpriseGameId() async throws -> String? { try await faults.check(.catalogue); return games.randomElement()?.id }

    public func cardStats(gameId: String) async throws -> GameStats? {
        try await faults.check(.catalogue)
        return games.contains { $0.id == gameId } ? FakeData.details(for: games[0]).stats : nil
    }

    public func reviewPage(
        gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?
    ) async throws -> ReviewPage {
        try await faults.check(.catalogue)
        let removed = deleted.value
        var matches = reviews.value.filter { $0.game.id == gameId && !removed.contains($0.id) }
        matches = matches.map { live($0) }
        switch sort {
        case .mostVoted: matches.sort { $0.upvotes - $0.downvotes > $1.upvotes - $1.downvotes }
        case .newest: matches.sort { $0.createdAt > $1.createdAt }
        case .oldest: matches.sort { $0.createdAt < $1.createdAt }
        case .highestScore: matches.sort { $0.score > $1.score }
        case .lowestScore: matches.sort { $0.score < $1.score }
        }
        let page = matches.page(skip: skip, take: take)
        return ReviewPage(reviews: page.items, totalCount: matches.count, nextSkip: page.nextSkip)
    }

    public func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        try await faults.check(.catalogue)
        return reviews.value.contains { $0.game.id == gameId && $0.isOwn && !deleted.value.contains($0.id) }
    }

    /// Friends can be compared with; anyone else keeps their achievements to themselves.
    public func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        try await faults.check(.catalogue)
        guard let game = games.first(where: { $0.id == gameId }) else { throw NotFoundError("Game \(gameId) not found") }
        var yours = FakeData.friendsWithInGame
        if let friends {
            for await list in friends.friends() { yours = list; break }
        }
        guard let friend = yours.first(where: { $0.user.id == userId })?.user else { return .profileHidden }
        return .ready(comparison: FakeData.comparison(for: game, friend: friend))
    }

    public func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        try await faults.check(.catalogue)
        guard let game = games.first(where: { $0.id == gameId }) else { return false }
        let review = Review(
            id: "rv-\(UUID().uuidString.prefix(8))", author: FakeData.me, game: FakeData.summary(game), score: score,
            playtimeMinutes: 0, createdAt: FakeData.now, content: text, upvotes: 0, downvotes: 0, replyCount: 0, isOwn: true
        )
        reviews.update { $0.insert(review, at: 0) }
        return true
    }

    public var reviewUpdates: AsyncStream<[String: Review]> { faults.stream(.catalogue, updates.stream()) }
    public var currentReviewUpdates: [String: Review] { updates.value }

    public func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        try await faults.check(.catalogue)
        guard let review = (updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId && $0.game.id == gameId })).map(live) else {
            throw NotFoundError("Review \(reviewId) not found")
        }
        return review
    }

    public func rememberReviews(reviews remembered: [Review]) {
        reviews.update { stored in
            for review in remembered where !stored.contains(where: { $0.id == review.id }) { stored.append(review) }
        }
    }

    public func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        try await faults.check(.catalogue)
        let all = replies.value[reviewId] ?? []
        let page = all.page(skip: skip, take: min(take, replyPageSize))
        return ReplyPage(replies: page.items, totalCount: all.count, nextSkip: page.nextSkip)
    }

    public func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        try await faults.check(.catalogue)
        guard var review = (updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId })).map(live) else { return false }
        let tally = Self.applying(vote, to: VoteTally(upvotes: review.upvotes, downvotes: review.downvotes, myVote: review.myVote))
        review.upvotes = tally.upvotes
        review.downvotes = tally.downvotes
        review.myVote = tally.myVote
        updates.update { $0[reviewId] = review }
        return true
    }

    public func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        try await faults.check(.catalogue)
        var voted = reply
        let tally = Self.applying(vote, to: VoteTally(upvotes: reply.upvotes, downvotes: reply.downvotes, myVote: reply.myVote))
        voted.upvotes = tally.upvotes
        voted.downvotes = tally.downvotes
        voted.myVote = tally.myVote
        replies.update { all in
            guard let index = all[reviewId]?.firstIndex(where: { $0.id == reply.id }) else { return }
            all[reviewId]?[index] = voted
        }
        return voted
    }

    public func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        try await faults.check(.catalogue)
        let reply = ReviewReply(
            id: "rp-\(UUID().uuidString.prefix(8))", author: FakeData.me, createdAt: FakeData.now, content: text,
            upvotes: 0, downvotes: 0, isOwn: true
        )
        replies.update { $0[reviewId, default: []].append(reply) }
        publishReplyCount(reviewId)
        return reply
    }

    public func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        try await faults.check(.catalogue)
        guard replies.value[reviewId]?.contains(where: { $0.id == replyId }) == true else { return false }
        replies.update { $0[reviewId]?.removeAll { $0.id == replyId } }
        publishReplyCount(reviewId)
        return true
    }

    public var deletedReviews: AsyncStream<Set<String>> { faults.stream(.catalogue, deleted.stream()) }
    public var currentDeletedReviews: Set<String> { deleted.value }

    public func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        try await faults.check(.catalogue)
        guard reviews.value.contains(where: { $0.id == reviewId }) else { return false }
        deleted.update { _ = $0.insert(reviewId) }
        return true
    }

    public func reportReview(
        gameId: String, reviewId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult { try await faults.check(.catalogue); return .sent }

    public func reportReply(
        gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult { try await faults.check(.catalogue); return .sent }

    /// Casts `vote`, or takes it back when it's already yours; switching sides moves the count across.
    private static func applying(_ vote: Vote, to tally: VoteTally) -> VoteTally {
        var next = tally
        if tally.myVote == vote {
            next.myVote = nil
            if vote == .up { next.upvotes -= 1 } else { next.downvotes -= 1 }
        } else {
            if tally.myVote == .up { next.upvotes -= 1 }
            if tally.myVote == .down { next.downvotes -= 1 }
            next.myVote = vote
            if vote == .up { next.upvotes += 1 } else { next.downvotes += 1 }
        }
        return next
    }

    /// The review as it stands: your vote, and a reply count that is the thread's own when it has one,
    /// so the review and its replies never disagree.
    private func live(_ review: Review) -> Review {
        var review = review
        if let thread = replies.value[review.id] { review.replyCount = thread.count }
        return review
    }

    /// Publishes the review with the thread's new reply count on `reviewUpdates`.
    private func publishReplyCount(_ reviewId: String) {
        guard let review = (updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId })).map(live) else { return }
        updates.update { $0[reviewId] = review }
    }
}
