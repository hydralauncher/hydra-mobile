import Foundation
import HydraModel
import HydraNetwork

// Reviews, replies, votes and reports, and the session-long local state that keeps every list agreeing.

extension NetworkCatalogueRepository {
    public var reviewUpdates: AsyncStream<[String: Review]> { state.updatedReviews.stream() }
    public var currentReviewUpdates: [String: Review] { state.updatedReviews.value }
    public var deletedReviews: AsyncStream<Set<String>> { state.removedReviews.stream() }
    public var currentDeletedReviews: Set<String> { state.removedReviews.value }

    private func cachedSummary(_ gameId: String) -> GameSummary? {
        state.details.withLock { $0[gameId] }?.game.summary
    }

    public func reviewPage(
        gameId: String,
        sort: ReviewSort,
        skip: Int,
        take: Int,
        recompilationSlug: String?
    ) async throws -> ReviewPage {
        let (shop, objectId) = try split(gameId)
        let summary = cachedSummary(gameId)
        // The API rejects pages smaller than five.
        let size = max(take, catalogueMinPageSize)
        let me = try await account.current()?.id
        let page = try await api.reviews(
            shop: shop, objectId: objectId, sortBy: sort.apiValue, take: size, skip: skip, recompilationSlug: recompilationSlug
        )
        let received = page.reviews ?? []
        let total = page.totalCount ?? 0
        let next = skip + received.count
        return ReviewPage(
            reviews: remember(received.map { $0.toModel(fallbackGame: summary, meId: me, language: language) }),
            totalCount: total,
            nextSkip: received.count >= size && next < total ? next : nil
        )
    }

    public func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        if let known = latest(reviewId) { return known }
        // Not loaded this session, e.g. the app was restored on the thread: look among the most voted.
        let (shop, objectId) = try split(gameId)
        let summary = cachedSummary(gameId)
        let me = try await account.current()?.id
        var skip = 0
        for _ in 0..<catalogueMaxReviewLookupPages {
            let page = try await api.reviews(
                shop: shop, objectId: objectId, sortBy: ReviewSort.newest.apiValue,
                take: catalogueMaxPageSize, skip: skip, recompilationSlug: recompilationSlug
            )
            let received = page.reviews ?? []
            if let found = received.first(where: { $0.id == reviewId }) {
                let review = found.toModel(fallbackGame: summary, meId: me, language: language)
                remember([review])
                return review
            }
            skip += received.count
            if received.isEmpty || skip >= (page.totalCount ?? 0) { throw NotFoundError("Unknown review \(reviewId)") }
        }
        throw NotFoundError("Unknown review \(reviewId)")
    }

    public func rememberReviews(reviews: [Review]) {
        remember(reviews)
    }

    public func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        let (shop, objectId) = try split(gameId)
        let size = min(max(take, catalogueMinPageSize), catalogueMaxPageSize)
        let me = try await account.current()?.id
        let page: ReviewAnswersResponseDTO
        do {
            page = try await api.reviewAnswers(shop: shop, objectId: objectId, reviewId: reviewId, take: size, skip: skip)
        } catch let error as APIError where error.status == 404 && !error.isAdultContentHidden {
            throw NotFoundError("Unknown review \(reviewId)")
        }
        let answers = page.answers ?? []
        let total = page.totalCount ?? 0
        let next = skip + answers.count
        return ReplyPage(
            replies: answers.map { $0.toModel(meId: me, language: language) },
            totalCount: total,
            nextSkip: answers.count >= size && next < total ? next : nil
        )
    }

    public func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        let (shop, objectId) = try split(gameId)
        guard let before = latest(reviewId) else { return false }
        let cast = before.withTally(tally: before.tally.toggle(vote: vote))
        publish(cast)
        let api = api
        guard let counts = try await attempt({
            try await api.voteReview(shop: shop, objectId: objectId, reviewId: reviewId, vote: vote.apiValue)
        }) else {
            publish(before)
            return false
        }
        var confirmed = cast
        confirmed.upvotes = counts.upvotes ?? 0
        confirmed.downvotes = counts.downvotes ?? 0
        publish(confirmed)
        return true
    }

    public func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        let (shop, objectId) = try split(gameId)
        var cast = reply.withTally(tally: reply.tally.toggle(vote: vote))
        let api = api
        guard let counts = try await attempt({
            try await api.voteReviewAnswer(shop: shop, objectId: objectId, reviewId: reviewId, answerId: reply.id, vote: vote.apiValue)
        }) else { return nil }
        cast.upvotes = counts.upvotes ?? 0
        cast.downvotes = counts.downvotes ?? 0
        return cast
    }

    public func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        let (shop, objectId) = try split(gameId)
        let body = text.trimmed
        if body.isEmpty { return nil }
        let api = api
        guard let posted = try await attempt({
            try await api.postReviewAnswer(
                shop: shop, objectId: objectId, reviewId: reviewId,
                request: CreateReviewAnswerRequestDTO(answerHtml: reviewHtml(body))
            )
        }) else { return nil }
        changeReplyCount(reviewId, by: 1)
        // Yours by definition, so it reads as you wrote it.
        return posted.toModel(meId: posted.user.id, language: language)
    }

    public func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        let (shop, objectId) = try split(gameId)
        let api = api
        guard try await attempt({
            try await api.deleteReviewAnswer(shop: shop, objectId: objectId, reviewId: reviewId, answerId: replyId)
        }) != nil else { return false }
        changeReplyCount(reviewId, by: -1)
        return true
    }

    public func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        let (shop, objectId) = try split(gameId)
        let api = api
        guard try await attempt({
            try await api.deleteReview(shop: shop, objectId: objectId, reviewId: reviewId)
        }) != nil else { return false }
        state.details.withLock { $0[gameId] = nil }
        state.knownReviews.withLock { $0[reviewId] = nil }
        state.updatedReviews.update { $0[reviewId] = nil }
        state.removedReviews.update { $0.insert(reviewId) }
        return true
    }

    public func reportReview(
        gameId: String,
        reviewId: String,
        reason: ReviewReportReason,
        description: String
    ) async throws -> ReviewReportResult {
        let (shop, objectId) = try split(gameId)
        let api = api
        let request = reportRequest(reason, description)
        return try await sendReport {
            try await api.reportReview(shop: shop, objectId: objectId, reviewId: reviewId, request: request)
        }
    }

    public func reportReply(
        gameId: String,
        reviewId: String,
        replyId: String,
        reason: ReviewReportReason,
        description: String
    ) async throws -> ReviewReportResult {
        let (shop, objectId) = try split(gameId)
        let api = api
        let request = reportRequest(reason, description)
        return try await sendReport {
            try await api.reportReviewAnswer(shop: shop, objectId: objectId, reviewId: reviewId, answerId: replyId, request: request)
        }
    }

    private func reportRequest(_ reason: ReviewReportReason, _ description: String) -> ReportRequestDTO {
        ReportRequestDTO(reason: reason.apiValue, description: description.trimmed.nonBlank)
    }

    private func sendReport(_ send: () async throws -> Void) async throws -> ReviewReportResult {
        guard case let .failure(failure) = try await attemptResult(send) else { return .sent }
        switch (failure as? APIError)?.status {
        case 409: return .alreadyReported
        case 429: return .rateLimited
        case 404: return .gone
        default: return .failed
        }
    }

    public func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        if try await account.current() == nil { return nil }
        let (shop, objectId) = try split(gameId)
        let api = api
        let check = try await attempt {
            try await api.reviewCheck(shop: shop, objectId: objectId, recompilationSlug: recompilationSlug)
        }
        return check?.hasReviewed
    }

    public func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        let (shop, objectId) = try split(gameId)
        let body: JSONValue
        do {
            body = try await api.comparedAchievements(userId: userId, shop: shop, objectId: objectId, language: language)
        } catch let failure as APIError {
            guard case let .http(_, data, _) = failure else { throw failure }
            let error = String(decoding: data, as: UTF8.self)
            if error.contains(catalogueSubscriptionRequired) { return .needsCloud }
            if error.contains(catalogueProfileNotVisible) { return .profileHidden }
            if failure.isAdultContentHidden { throw AdultContentHiddenError() }
            throw failure
        }
        guard case .object = body else { return .gameHidden }
        let dto: ComparedAchievementsDTO
        do {
            dto = try HydraJSON.decoder().decode(ComparedAchievementsDTO.self, from: HydraJSON.encoder().encode(body))
        } catch {
            throw APIError.decoding("GET users/\(userId)/games/achievements/compare: \(error)")
        }
        let definitions: [Achievement]
        if let cached = state.details.withLock({ $0[gameId] })?.achievements {
            definitions = cached
        } else {
            let api = api
            let language = language
            let list = try await attempt {
                try await withSteamHiddenDescriptions(
                    api.achievements(shop: shop, objectId: objectId, language: language),
                    shop: shop, objectId: objectId
                ).map { $0.toModel() }
            }
            definitions = list ?? []
        }
        let me = try await account.current()
        return .ready(comparison: dto.toModel(definitions: definitions, ownerName: me?.displayName, ownerAvatarUrl: me?.profileImageUrl))
    }

    public func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        let (shop, objectId) = try split(gameId)
        let api = api
        guard try await attempt({
            try await api.postReview(
                shop: shop, objectId: objectId,
                request: CreateReviewRequestDTO(reviewHtml: reviewHtml(text), score: score, recompilationSlug: recompilationSlug)
            )
        }) != nil else { return false }
        // The page's review list is cached; drop it so the new review shows.
        state.details.withLock { $0[gameId] = nil }
        return true
    }

    // MARK: Local state

    private func latest(_ reviewId: String) -> Review? {
        state.updatedReviews.value[reviewId] ?? state.knownReviews.withLock { $0[reviewId] }
    }

    private func publish(_ review: Review) {
        state.updatedReviews.update { $0[review.id] = review }
    }

    private func changeReplyCount(_ reviewId: String, by change: Int) {
        guard var review = latest(reviewId) else { return }
        review.replyCount = max(review.replyCount + change, 0)
        publish(review)
    }

    /// Keeps fetched reviews for threads; a fresh copy also replaces any older changed one.
    @discardableResult
    func remember(_ reviews: [Review]) -> [Review] {
        state.knownReviews.withLock { known in
            for review in reviews { known[review.id] = review }
        }
        state.updatedReviews.update { current in
            for review in reviews where current[review.id] != nil { current[review.id] = review }
        }
        return reviews
    }
}

extension Game {
    fileprivate var summary: GameSummary { GameSummary(id: id, title: title, coverUrl: coverUrl) }
}

extension ReviewReportReason {
    fileprivate var apiValue: String {
        switch self {
        case .hate: "hate"
        case .sexualContent: "sexual_content"
        case .violence: "violence"
        case .spam: "spam"
        case .personalInformation: "personal_information"
        case .other: "other"
        }
    }
}
