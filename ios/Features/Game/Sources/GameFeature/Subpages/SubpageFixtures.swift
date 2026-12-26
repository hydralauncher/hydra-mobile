#if DEBUG
import Foundation
import Synchronization
import HydraData
import HydraModel

// Richer sample data than `FakeData` for the subpages' previews and `-HydraOpen
// subpages.fixtures` screenshots: achievement sets, spoilers, souvenirs, a ready comparison and a
// long review thread. Debug only.

enum SubpageFixtures {
    static let now = FakeData.now
    static let day = FakeData.day

    static let game: Game = {
        var game = FakeData.witcher
        game.logoUrl = "https://shared.steamstatic.com/store_item_assets/steam/apps/292030/logo.png"
        return game
    }()

    static let base = AchievementSet(id: 1, name: nil, order: 0)
    static let heartsOfStone = AchievementSet(id: 2, name: "Hearts of Stone", order: 1)
    static let bloodAndWine = AchievementSet(id: 3, name: "Blood and Wine", order: 2)

    private static func icon(_ index: Int) -> String {
        // Steam's own artwork stands in for icons; any image will do.
        index.isMultiple(of: 2) ? FakeData.witcher.coverUrl : (FakeData.witcher.heroUrl ?? FakeData.witcher.coverUrl)
    }

    static let achievements: [Achievement] = [
        Achievement(id: "a-lilac", name: "Lilac and Gooseberries", description: "Find Yennefer of Vengerberg.", iconUrl: icon(0), lockedIconUrl: nil, points: 30, rarityPercent: 78.4, unlockedAt: now - 40 * day, set: base),
        Achievement(id: "a-baron", name: "Family Matters", description: "Complete the Bloody Baron's quest line.", iconUrl: icon(1), lockedIconUrl: nil, points: 120, rarityPercent: 46.1, unlockedAt: now - 2 * day, set: base, souvenirUrl: FakeData.witcher.heroUrl),
        Achievement(id: "a-gwent", name: "Card Collector", description: "Collect every Gwent card in the game.", iconUrl: icon(2), lockedIconUrl: nil, points: 1_540, rarityPercent: 4.2, set: base),
        Achievement(id: "a-wild", name: "The Wild Hunt", description: "Face the Wild Hunt at Kaer Morhen.", iconUrl: icon(3), lockedIconUrl: nil, points: 920, rarityPercent: 31.9, hidden: true, set: base),
        Achievement(id: "a-geralt", name: "Butcher of Blaviken", description: "Win a fistfight in every region.", iconUrl: icon(4), lockedIconUrl: nil, points: 210, rarityPercent: 22.5, unlockedAt: now - 12 * day, set: base),
        Achievement(id: "a-stone", name: "Hearts of Stone", description: "Finish the Hearts of Stone expansion.", iconUrl: icon(5), lockedIconUrl: nil, points: 600, rarityPercent: 8.8, set: heartsOfStone),
        Achievement(id: "a-mirror", name: "Mirror Man", description: "Outwit Gaunter O'Dimm.", iconUrl: icon(6), lockedIconUrl: nil, points: 1_210, rarityPercent: 6.1, hidden: true, set: heartsOfStone),
        Achievement(id: "a-wine", name: "Blood and Wine", description: "Finish the Blood and Wine expansion.", iconUrl: icon(7), lockedIconUrl: nil, points: 640, rarityPercent: 9.7, unlockedAt: now - 5 * day, set: bloodAndWine),
        Achievement(id: "a-vineyard", name: "Home Sweet Home", description: "Restore the Corvo Bianco vineyard.", iconUrl: icon(8), lockedIconUrl: nil, points: 300, rarityPercent: 12.4, set: bloodAndWine),
    ]

    static func details(inLibrary: Bool, achievements: [Achievement] = achievements) -> GameDetails {
        var details = FakeData.details(for: game)
        details.inLibrary = inLibrary
        details.achievements = inLibrary ? achievements : achievements.map { var locked = $0; locked.unlockedAt = nil; locked.souvenirUrl = nil; return locked }
        details.achievementsTotal = achievements.count
        details.playtimeMinutes = inLibrary ? 5_400 : 0
        return details
    }

    static let comparison = AchievementComparison(
        pointsTotal: achievements.reduce(0) { $0 + ($1.points ?? 0) },
        owner: ComparedPlayer(name: FakeData.me.displayName, avatarUrl: nil, unlocked: 4, total: achievements.count, points: 970),
        target: ComparedPlayer(name: FakeData.ana.displayName, avatarUrl: nil, unlocked: 5, total: achievements.count, points: 3_400),
        achievements: achievements.enumerated().map { index, achievement in
            let mine = achievement.isUnlocked
            let theirs = index % 3 != 2
            return ComparedAchievement(
                key: achievement.id,
                name: achievement.name,
                description: achievement.description,
                iconUrl: achievement.iconUrl,
                hidden: achievement.hidden,
                points: achievement.points,
                rarityPercent: achievement.rarityPercent,
                set: achievement.set,
                mine: ComparedUnlock(unlocked: mine, at: achievement.unlockedAt, hardcoreAt: nil),
                theirs: ComparedUnlock(
                    unlocked: theirs,
                    at: theirs ? now - Int64(index + 1) * 3 * day : nil,
                    hardcoreAt: theirs && index == 0 ? now - 3 * day : nil
                )
            )
        }
    )

    static let reviews: [Review] = [
        Review(
            id: "rv-1", author: FakeData.ana, game: FakeData.summary(game), score: 5, playtimeMinutes: 7_200,
            createdAt: now - 3 * day,
            content: "<p>Best open world I have ever played. Every side quest has a story worth hearing, and Velen at dusk is still the most atmospheric place in any game.</p><p>The Bloody Baron alone is worth the price.</p>",
            upvotes: 14, downvotes: 1, replyCount: 9, myVote: .up
        ),
        Review(
            id: "rv-2", author: FakeData.bruno, game: FakeData.summary(game), score: 4, playtimeMinutes: 2_400,
            createdAt: now - 9 * day, content: "Great story, clunky combat.", upvotes: 6, downvotes: 2, replyCount: 0,
            originalContent: "História ótima, combate travado.", originalLanguage: "pt"
        ),
        Review(
            id: "rv-3", author: FakeData.carla, game: FakeData.summary(game), score: 3, playtimeMinutes: 600,
            createdAt: now - 20 * day, content: "Not for me.", upvotes: 1, downvotes: 4, replyCount: 0, isBlocked: true
        ),
        Review(
            id: "rv-mine", author: FakeData.me, game: FakeData.summary(game), score: 5, playtimeMinutes: 5_400,
            createdAt: now - 30 * day, content: "Hunting monsters never gets old.", upvotes: 3, downvotes: 0, replyCount: 0, isOwn: true
        ),
    ]

    static let replies: [ReviewReply] = {
        let people = [FakeData.bruno, FakeData.carla, FakeData.me, FakeData.stranger, FakeData.bruno]
        let lines = [
            "Agree, the Bloody Baron quest alone is worth it.",
            "Velen at dusk is unmatched. Toussaint comes close though.",
            "Blood and Wine is the best expansion I've played.",
            "Did you play it on Death March? Combat felt much better there.",
            "Hearts of Stone has the better villain, fight me.",
            "Twenty hours in and I've barely touched the main story.",
            "Gwent took over my whole playthrough.",
            "Roach deserves an achievement of her own.",
            "Replaying it now with the next-gen update. Holds up.",
        ]
        return lines.enumerated().map { index, line in
            ReviewReply(
                id: "rp-\(index + 1)", author: people[index % people.count], createdAt: now - Int64(lines.count - index) * 3 * FakeData.hour,
                content: line, upvotes: index % 4, downvotes: index == 3 ? 1 : 0,
                myVote: index == 1 ? .up : nil, isOwn: people[index % people.count].id == FakeData.me.id,
                isBlocked: index == 4
            )
        }
    }()
}

/// `FakeCatalogueRepository` over `SubpageFixtures`, answering `compareAchievements` with a ready
/// comparison and `gameDetails` with the fixtures' achievements.
final class FixtureCatalogueRepository: CatalogueRepository {
    /// What one of the fixture calls answers.
    enum Answer<Value: Sendable>: Sendable {
        case value(Value)
        case failure(any Error)
        /// Never answers: the loading state.
        case never

        func resolve() async throws -> Value {
            switch self {
            case let .value(value): return value
            case let .failure(error): throw error
            case .never:
                try await Task.sleep(for: .seconds(86_400))
                throw CancellationError()
            }
        }
    }

    typealias Details = Answer<GameDetails>

    private let base: FakeCatalogueRepository
    private let answers: Answers

    private struct Answers: Sendable {
        let details: Details
        let comparison: Answer<HydraModel.ComparisonResult>
        let thread: Answer<Void>
        let reviewPages: Answer<Void>
    }

    /// `thread` gates `review` and `replyPage` (`.never` keeps the thread loading), `reviewPages`
    /// gates `reviewPage`.
    init(
        details: Details = .value(SubpageFixtures.details(inLibrary: true)),
        comparison: Answer<HydraModel.ComparisonResult> = .value(.ready(comparison: SubpageFixtures.comparison)),
        thread: Answer<Void> = .value(()),
        reviewPages: Answer<Void> = .value(()),
        reviews: [Review] = SubpageFixtures.reviews,
        replies: [String: [ReviewReply]] = ["rv-1": SubpageFixtures.replies]
    ) {
        base = FakeCatalogueRepository(games: FakeData.games, reviews: reviews, replies: replies)
        answers = Answers(details: details, comparison: comparison, thread: thread, reviewPages: reviewPages)
    }

    func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        AsyncThrowingStream { [answers] continuation in
            switch answers.details {
            case let .value(value):
                continuation.yield(value)
                continuation.finish()
            case let .failure(error):
                continuation.finish(throwing: error)
            case .never:
                break
            }
        }
    }

    func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        try await answers.comparison.resolve()
    }

    func featured() -> AsyncThrowingStream<Game?, any Error> { base.featured() }
    func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> { base.catalogue(category: category, take: take) }
    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int) async throws -> CatalogueSearchPage {
        try await base.searchPage(query: query, mode: mode, filters: filters, skip: skip, take: take)
    }
    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] { try await base.filterOptions(mode: mode, filter: filter) }
    func surpriseGameId() async throws -> String? { try await base.surpriseGameId() }
    func cardStats(gameId: String) async throws -> GameStats? { try await base.cardStats(gameId: gameId) }
    func reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?) async throws -> ReviewPage {
        try await answers.reviewPages.resolve()
        return try await base.reviewPage(gameId: gameId, sort: sort, skip: skip, take: take, recompilationSlug: recompilationSlug)
    }
    func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? { try await base.hasReviewed(gameId: gameId, recompilationSlug: recompilationSlug) }
    func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        try await base.submitReview(gameId: gameId, score: score, text: text, recompilationSlug: recompilationSlug)
    }
    var reviewUpdates: AsyncStream<[String: Review]> { base.reviewUpdates }
    var currentReviewUpdates: [String: Review] { base.currentReviewUpdates }
    func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        try await answers.thread.resolve()
        return try await base.review(gameId: gameId, reviewId: reviewId, recompilationSlug: recompilationSlug)
    }
    func rememberReviews(reviews: [Review]) { base.rememberReviews(reviews: reviews) }
    func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        try await answers.thread.resolve()
        return try await base.replyPage(gameId: gameId, reviewId: reviewId, skip: skip, take: take)
    }
    func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool { try await base.voteReview(gameId: gameId, reviewId: reviewId, vote: vote) }
    func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        try await base.voteReply(gameId: gameId, reviewId: reviewId, reply: reply, vote: vote)
    }
    func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? { try await base.postReply(gameId: gameId, reviewId: reviewId, text: text) }
    func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool { try await base.deleteReply(gameId: gameId, reviewId: reviewId, replyId: replyId) }
    var deletedReviews: AsyncStream<Set<String>> { base.deletedReviews }
    var currentDeletedReviews: Set<String> { base.currentDeletedReviews }
    func deleteReview(gameId: String, reviewId: String) async throws -> Bool { try await base.deleteReview(gameId: gameId, reviewId: reviewId) }
    func reportReview(gameId: String, reviewId: String, reason: ReviewReportReason, description: String) async throws -> ReviewReportResult {
        try await base.reportReview(gameId: gameId, reviewId: reviewId, reason: reason, description: description)
    }
    func reportReply(gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String) async throws -> ReviewReportResult {
        try await base.reportReply(gameId: gameId, reviewId: reviewId, replyId: replyId, reason: reason, description: description)
    }
}

extension HydraDependencies {
    /// These dependencies with another catalogue, and library when given.
    func with(catalogue: any CatalogueRepository, library: (any LibraryRepository)? = nil) -> HydraDependencies {
        HydraDependencies(
            environment: environment, api: api, catalogue: catalogue, library: library ?? self.library,
            librarySearchHistory: librarySearchHistory, friends: friends, chat: chat,
            officialChat: officialChat, profile: profile, recompilations: recompilations,
            cloud: cloud, leaderboards: leaderboards, screenshots: screenshots,
            notifications: notifications, displayPreferences: displayPreferences,
            searchHistory: searchHistory, settings: settings, session: session,
            onboarding: onboarding, networkMonitor: networkMonitor, push: push
        )
    }

    /// The fixtures' catalogue when `-HydraOpen` asks for it, else these dependencies. Pick one:
    /// `subpages.fixtures` (owned, ready comparison, long thread), `subpages.unowned`,
    /// `subpages.empty` (no achievements), `subpages.failed`, `subpages.notFound`,
    /// `subpages.loading`; for compare also `compare.needsCloud`, `compare.hidden` or
    /// `compare.guest` (no Hydra Cloud of your own); for the thread `thread.own` (the review is
    /// yours), `thread.blocked` (its author is blocked) or `thread.unplayed` (under an hour
    /// played). Add a screen's own states after a comma: `-HydraOpen subpages.fixtures,compare.comparing`.
    func withDebugFixtures() -> HydraDependencies {
        typealias Catalogue = FixtureCatalogueRepository
        let ready = Catalogue.Answer<HydraModel.ComparisonResult>.value(.ready(comparison: SubpageFixtures.comparison))
        var guest = SubpageFixtures.comparison
        guest.owner = nil
        if debugOpens("subpages.fixtures") {
            return with(catalogue: Catalogue())
        } else if debugOpens("subpages.unowned") {
            return with(catalogue: Catalogue(details: .value(SubpageFixtures.details(inLibrary: false))))
        } else if debugOpens("subpages.empty") {
            return with(catalogue: Catalogue(details: .value(SubpageFixtures.details(inLibrary: true, achievements: [])), comparison: ready))
        } else if debugOpens("subpages.failed") {
            let offline = URLError(.notConnectedToInternet)
            return with(catalogue: Catalogue(details: .failure(offline), comparison: .failure(offline), thread: .failure(offline)))
        } else if debugOpens("subpages.notFound") {
            let missing = NotFoundError("Not found")
            return with(catalogue: Catalogue(details: .failure(missing), comparison: .failure(missing), thread: .failure(missing)))
        } else if debugOpens("subpages.loading") {
            return with(catalogue: Catalogue(details: .never, comparison: .never, thread: .never))
        } else if debugOpens("compare.needsCloud") {
            return with(catalogue: Catalogue(comparison: .value(.needsCloud)))
        } else if debugOpens("compare.hidden") {
            return with(catalogue: Catalogue(comparison: .value(.profileHidden)))
        } else if debugOpens("compare.guest") {
            return with(catalogue: Catalogue(comparison: .value(.ready(comparison: guest))))
        } else if debugOpens("thread.own") {
            return with(catalogue: Catalogue(reviews: SubpageFixtures.reviews(editing: "rv-1") { $0.author = FakeData.me; $0.isOwn = true }))
        } else if debugOpens("thread.blocked") {
            return with(catalogue: Catalogue(reviews: SubpageFixtures.reviews(editing: "rv-1") { $0.isBlocked = true }))
        } else if debugOpens("thread.unplayed") {
            return with(catalogue: Catalogue(), library: FakeLibraryRepository(games: []))
        }
        return self
    }
}

extension SubpageFixtures {
    /// The fixture reviews with `id` changed by `edit`.
    static func reviews(editing id: String, _ edit: (inout Review) -> Void) -> [Review] {
        reviews.map { review in
            guard review.id == id else { return review }
            var copy = review
            edit(&copy)
            return copy
        }
    }
}

/// Preview models with the fixtures already loaded.
@MainActor
enum SubpagePreviews {
    static func achievementsModel(inLibrary: Bool = true, loading: Bool = false) -> AchievementsViewModel {
        let catalogue = FixtureCatalogueRepository(details: loading ? .never : .value(SubpageFixtures.details(inLibrary: inLibrary)))
        let model = AchievementsViewModel(
            gameId: SubpageFixtures.game.id,
            catalogue: catalogue,
            library: FakeLibraryRepository(),
            displayPreferences: HydraDependencies.fake().displayPreferences,
            cloud: FakeCloudRepository()
        )
        Task { await model.loadDetails() }
        return model
    }

    static func reviewsModel(reviews: [Review] = SubpageFixtures.reviews) -> ReviewsViewModel {
        let dependencies = HydraDependencies.fake()
        let model = ReviewsViewModel(
            gameId: SubpageFixtures.game.id,
            recompilationSlug: nil,
            recompilationName: nil,
            catalogue: FixtureCatalogueRepository(reviews: reviews),
            recompilations: dependencies.recompilations
        )
        model.start()
        Task { await model.loadDetails() }
        return model
    }

    static func threadModel(reviews: [Review] = SubpageFixtures.reviews) -> ReviewThreadViewModel {
        let model = ReviewThreadViewModel(
            gameId: SubpageFixtures.game.id,
            reviewId: "rv-1",
            recompilationSlug: nil,
            catalogue: FixtureCatalogueRepository(reviews: reviews),
            library: FakeLibraryRepository()
        )
        model.start()
        Task { await model.loadReview() }
        return model
    }

    static func compareModel(
        result: HydraModel.ComparisonResult = .ready(comparison: SubpageFixtures.comparison),
        comparing: Bool = false
    ) -> CompareAchievementsViewModel {
        let model = CompareAchievementsViewModel(
            gameId: SubpageFixtures.game.id,
            userId: FakeData.ana.id,
            catalogue: FixtureCatalogueRepository(comparison: .value(result)),
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
        model.setComparing(comparing)
        Task {
            await model.loadComparison()
            await model.loadGame()
        }
        return model
    }
}
#endif
