import Foundation
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's ReviewThreadViewModel.kt.

/// Replies loaded so far, oldest first; `nextSkip` is nil once every page is in.
struct ReplyFeed: Sendable, Hashable {
    var replies: [ReviewReply] = []
    var totalCount = 0
    var nextSkip: Int? = 0
    var status = FeedStatus.loading
}

struct ReplyDraft: Sendable, Hashable {
    var text = ""
    var isSubmitting = false

    var canSubmit: Bool { !text.allSatisfy(\.isWhitespace) && !isSubmitting }
}

struct ThreadPage: Sendable, Hashable {
    var review: Review
    var feed: ReplyFeed
    var draft: ReplyDraft
    /// Enough playtime to reply, as on desktop; being signed in is checked by the screen.
    var canReply: Bool
}

enum ReviewThreadUiState: Sendable, Hashable {
    case loading
    case notFound
    case adultContentHidden
    case error
    case success(ThreadPage)
}

enum ReviewThreadEvent: Sendable, Hashable {
    case voteFailed, replyPosted, replyFailed, replyDeleted, deleteFailed, reviewDeleted, reviewDeleteFailed

    var message: String {
        switch self {
        case .voteFailed: String(localized: "Couldn't save your vote", bundle: #bundle)
        case .replyPosted: String(localized: "Reply posted", bundle: #bundle)
        case .replyFailed: String(localized: "Couldn't post your reply", bundle: #bundle)
        case .replyDeleted: String(localized: "Reply deleted", bundle: #bundle)
        case .deleteFailed: String(localized: "Couldn't delete your reply", bundle: #bundle)
        case .reviewDeleted: String(localized: "Review deleted", bundle: #bundle)
        case .reviewDeleteFailed: String(localized: "Couldn't delete your review. Try again.", bundle: #bundle)
        }
    }

    var isFailure: Bool {
        switch self {
        case .voteFailed, .replyFailed, .deleteFailed, .reviewDeleteFailed: true
        case .replyPosted, .replyDeleted, .reviewDeleted: false
        }
    }
}

/// One review with its replies: votes, replying and deleting your own replies.
@MainActor @Observable
final class ReviewThreadViewModel {
    /// Desktop's REVIEW_MIN_PLAYTIME_IN_MS, one hour.
    static let replyMinPlaytimeMinutes = 60
    /// Desktop's MAX_REPLY_CHARS.
    static let maxReplyLength = 1000

    let gameId: String
    let reviewId: String
    let recompilationSlug: String?
    /// Bumped by `retry()`; the screen reloads the review on change.
    private(set) var attempt = 0
    private(set) var refreshing = false

    private var review: LoadState<Review> = .loading
    private var updated: [String: Review] = [:]
    private var feed = ReplyFeed()
    private var draft = ReplyDraft()
    private var playtimeMinutes = 0

    /// Toasts and navigation the screen acts on, one at a time: `events.stream()` in `.task`.
    /// Events sent while another screen covers this one wait for it to come back.
    @ObservationIgnored let events = EventQueue<ReviewThreadEvent>()
    /// The attempt whose review is in, so coming back to the screen doesn't load it again.
    @ObservationIgnored private var resolvedAttempt: Int?
    @ObservationIgnored private let catalogue: any CatalogueRepository
    @ObservationIgnored private let library: any LibraryRepository
    @ObservationIgnored private let votingReview = ActionCooldown<String>()
    @ObservationIgnored private let votingReplies = ActionCooldown<String>()
    @ObservationIgnored private var pageTask: Task<Void, Never>?

    init(
        gameId: String,
        reviewId: String,
        recompilationSlug: String?,
        catalogue: any CatalogueRepository,
        library: any LibraryRepository
    ) {
        self.gameId = gameId
        self.reviewId = reviewId
        self.recompilationSlug = recompilationSlug
        self.catalogue = catalogue
        self.library = library
    }

    var uiState: ReviewThreadUiState {
        switch review {
        case .loading:
            return .loading
        case .failed:
            return review.isAdultContentHidden ? .adultContentHidden : review.isNotFound ? .notFound : .error
        case let .loaded(value):
            // Votes and reply counts change underneath; the repository keeps the latest copy.
            let current = updated[reviewId] ?? value
            return .success(ThreadPage(
                review: current,
                feed: feed,
                draft: draft,
                // Desktop lets reviewers reply whatever their playtime; your own review stands in for that.
                canReply: playtimeMinutes >= Self.replyMinPlaytimeMinutes || current.isOwn
            ))
        }
    }

    // MARK: Loading

    /// The review, once per `retry()` like Android's view model. SwiftUI runs this again when the
    /// screen comes back from one it pushed (a profile); that keeps what's shown.
    func loadReview() async {
        let attempt = attempt
        guard resolvedAttempt != attempt else { return }
        review = .loading
        do {
            review = .loaded(try await catalogue.review(gameId: gameId, reviewId: reviewId, recompilationSlug: recompilationSlug))
            resolvedAttempt = attempt
        } catch {
            guard !Task.isCancelled else { return }
            review = .failed(error)
            resolvedAttempt = attempt
        }
    }

    /// Starts the first page of replies; call once, on appear.
    func start() {
        if feed.replies.isEmpty, pageTask == nil { loadNextPage() }
    }

    func observeUpdates() async {
        updated = catalogue.currentReviewUpdates
        for await value in catalogue.reviewUpdates {
            updated = value
        }
    }

    func observePlaytime() async {
        for await games in library.games() {
            playtimeMinutes = games.first { $0.includes(gameId: gameId) }?.playtimeMinutes ?? 0
        }
    }

    func retry() {
        attempt += 1
        if feed.status == .error { loadNextPage() }
    }

    func loadMore() {
        guard feed.status != .loading, feed.nextSkip != nil else { return }
        loadNextPage()
    }

    func pullToRefresh() async {
        guard !refreshing, feed.status != .loading else { return }
        refreshing = true
        defer { refreshing = false }
        feed.nextSkip = 0
        loadNextPage()
        await pageTask?.value
    }

    private func loadNextPage() {
        guard let skip = feed.nextSkip else { return }
        let shown = Set(feed.replies.map(\.id))
        feed.status = .loading
        pageTask = Task {
            let page: ReplyPage
            do {
                page = try await catalogue.replyPage(gameId: gameId, reviewId: reviewId, skip: skip)
            } catch {
                if !Task.isCancelled { feed.status = .error }
                return
            }
            let pulled = skip == 0 && refreshing
            let replies: [ReviewReply]
            if skip != 0 {
                replies = mergeReplies(feed.replies, page.replies)
            } else if pulled {
                replies = mergeReplies(page.replies, keptOnRefresh(feed.replies, page: page, shown: shown))
            } else {
                replies = mergeReplies(page.replies, feed.replies)
            }
            feed.replies = replies
            feed.totalCount = page.totalCount
            if pulled {
                feed.nextSkip = page.nextSkip.flatMap { next in
                    let offset = max(next, replies.count)
                    return offset < page.totalCount ? offset : nil
                }
            } else {
                feed.nextSkip = page.nextSkip
            }
            feed.status = .idle
        }
    }

    // MARK: Votes

    /// Casts `vote` on the review, or takes it back when it's already yours.
    func voteReview(_ vote: Vote) {
        guard votingReview.start(reviewId) else { return }
        let current = updated[reviewId] ?? review.value
        HydraHaptics.vote(wasOn: current?.myVote == vote)
        Task {
            defer { votingReview.finish(reviewId) }
            let voted = (try? await catalogue.voteReview(gameId: gameId, reviewId: reviewId, vote: vote)) ?? false
            if !voted { events.send(.voteFailed) }
        }
    }

    /// Like `voteReview` for a reply: counts move at once and roll back if the vote fails.
    func voteReply(_ replyId: String, _ vote: Vote) {
        guard let original = feed.replies.first(where: { $0.id == replyId }) else { return }
        guard votingReplies.start(replyId) else { return }
        HydraHaptics.vote(wasOn: original.myVote == vote)
        replaceReply(original.withTally(tally: original.tally.toggle(vote: vote)))
        Task {
            defer { votingReplies.finish(replyId) }
            let voted = try? await catalogue.voteReply(gameId: gameId, reviewId: reviewId, reply: original, vote: vote)
            replaceReply(voted ?? original)
            if voted == nil { events.send(.voteFailed) }
        }
    }

    // MARK: Replying

    var replyText: String { draft.text }

    func setReplyText(_ text: String) {
        draft.text = clampedUTF16(text, to: Self.maxReplyLength)
    }

    func cancelReply() {
        draft = ReplyDraft()
    }

    func submitReply() {
        let current = draft
        guard current.canSubmit else { return }
        draft.isSubmitting = true
        Task {
            let reply = try? await catalogue.postReply(gameId: gameId, reviewId: reviewId, text: current.text.trimmingCharacters(in: .whitespacesAndNewlines))
            guard let reply else {
                draft.isSubmitting = false
                events.send(.replyFailed)
                return
            }
            draft = ReplyDraft()
            // Shown at once. With pages still to load it also comes back last from the server;
            // merging by id keeps a single copy, so the offset stays as it is.
            feed.replies = mergeReplies(feed.replies, [reply])
            feed.totalCount += 1
            events.send(.replyPosted)
        }
    }

    // MARK: Deleting and reporting

    func deleteReview() {
        Task {
            let deleted = (try? await catalogue.deleteReview(gameId: gameId, reviewId: reviewId)) ?? false
            events.send(deleted ? .reviewDeleted : .reviewDeleteFailed)
        }
    }

    func deleteReply(_ replyId: String) {
        Task {
            guard (try? await catalogue.deleteReply(gameId: gameId, reviewId: reviewId, replyId: replyId)) == true else {
                events.send(.deleteFailed)
                return
            }
            feed.replies.removeAll { $0.id == replyId }
            feed.totalCount = max(feed.totalCount - 1, 0)
            feed.nextSkip = feed.nextSkip.map { max($0 - 1, 0) }
            events.send(.replyDeleted)
        }
    }

    func reportReview(_ reason: ReviewReportReason, _ description: String) async -> ReviewReportResult {
        (try? await catalogue.reportReview(gameId: gameId, reviewId: reviewId, reason: reason, description: description)) ?? .failed
    }

    func reportReply(_ replyId: String, _ reason: ReviewReportReason, _ description: String) async -> ReviewReportResult {
        (try? await catalogue.reportReply(gameId: gameId, reviewId: reviewId, replyId: replyId, reason: reason, description: description)) ?? .failed
    }

    private func replaceReply(_ reply: ReviewReply) {
        feed.replies = feed.replies.map { $0.id == reply.id ? reply : $0 }
    }
}

/// Kotlin's `take(n)` counts UTF-16 units, as the API does; this keeps whole characters.
func clampedUTF16(_ text: String, to limit: Int) -> String {
    guard text.utf16.count > limit else { return text }
    var units = 0
    var end = text.startIndex
    for index in text.indices {
        let next = text.index(after: index)
        let width = text.utf16.distance(from: index, to: next)
        if units + width > limit { break }
        units += width
        end = next
    }
    return String(text[..<end])
}

/// Oldest first, one copy per reply (desktop's mergeReplies); the first copy of a reply wins.
func mergeReplies(_ existing: [ReviewReply], _ incoming: [ReviewReply]) -> [ReviewReply] {
    var seen = Set<String>()
    return (existing + incoming)
        .filter { seen.insert($0.id).inserted }
        .enumerated()
        .sorted { $0.element.createdAt != $1.element.createdAt ? $0.element.createdAt < $1.element.createdAt : $0.offset < $1.offset }
        .map(\.element)
}

/// On a pull to refresh: replies posted since the list loaded, and ones newer than the fresh
/// page's last when more pages follow.
func keptOnRefresh(_ replies: [ReviewReply], page: ReplyPage, shown: Set<String>) -> [ReviewReply] {
    let last = page.replies.last
    return replies.filter { reply in
        !shown.contains(reply.id) || (page.nextSkip != nil && last.map { reply.createdAt > $0.createdAt } == true)
    }
}
