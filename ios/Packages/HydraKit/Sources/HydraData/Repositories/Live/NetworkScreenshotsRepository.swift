import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Screenshots, their likes and comments. Port of Android's `NetworkScreenshotsRepository`.
public final class NetworkScreenshotsRepository: ScreenshotsRepository {
    private static let changeBuffer = 64
    private static let hidden = "hidden"
    private static let gameDeletionRateLimited = "screenshots/game-deletion-rate-limited"

    private let api: HydraAPI
    private let account: AccountRepository
    private let state: ValueBroadcast<ScreenshotFeatures>
    private let changeEvents = SignalHub<ScreenshotChange>(buffer: NetworkScreenshotsRepository.changeBuffer)
    private let cache = Mutex(ScreenshotCache())
    private let observation: Task<Void, Never>
    private let adultGamesObservation = Mutex<Task<Void, Never>?>(nil)

    public init(api: HydraAPI, account: AccountRepository, featureFlags: FeatureFlags) {
        self.api = api
        self.account = account
        let state = ValueBroadcast(Self.features(featureFlags.currentEnabled))
        self.state = state
        let flags = featureFlags.enabled
        observation = Task {
            for await enabled in flags {
                state.send(Self.features(enabled))
            }
        }
        let showsAdultGames = account.showsAdultGames
        let task = Task { [weak self] in
            for await _ in showsAdultGames.dropFirst() {
                self?.cache.withLock { $0.removeAll { _ in true } }
            }
        }
        adultGamesObservation.withLock { $0 = task }
    }

    deinit {
        observation.cancel()
        adultGamesObservation.withLock { $0 }?.cancel()
    }

    public var features: AsyncStream<ScreenshotFeatures> { state.stream() }

    public var currentFeatures: ScreenshotFeatures { state.value }

    public var changes: AsyncStream<ScreenshotChange> { changeEvents.stream() }

    public func publish(screenshot: Screenshot) {
        let key = Self.cacheKey(screenshot.owner.id, screenshot.id)
        cache.withLock { cache in
            guard let entry = cache.get(key) else { return }
            cache.put(key, CachedScreenshot(viewer: entry.viewer, screenshot: screenshot))
        }
        changeEvents.emit(.updated(screenshot: screenshot))
    }

    public func cached(ownerId: String, screenshotId: String) -> Screenshot? {
        guard let entry = cache.withLock({ $0.get(Self.cacheKey(ownerId, screenshotId)) }) else { return nil }
        return entry.viewer == Viewer(id: account.currentMe?.id, showsAdultGames: account.currentShowsAdultGames) ? entry.screenshot : nil
    }

    private func viewer() async throws -> Viewer {
        let id = try await myId()
        return Viewer(id: id, showsAdultGames: account.currentShowsAdultGames)
    }

    private func keep(_ screenshots: [Screenshot], viewer: Viewer) {
        cache.withLock { cache in
            for screenshot in screenshots {
                cache.put(Self.cacheKey(screenshot.owner.id, screenshot.id), CachedScreenshot(viewer: viewer, screenshot: screenshot))
            }
        }
    }

    private func kept(_ page: ScreenshotPage, viewer: Viewer) -> ScreenshotPage {
        keep(page.screenshots, viewer: viewer)
        return page
    }

    public func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage {
        let viewer = try await viewer()
        let page = try await visibleScreenshotPage(cursor: cursor, viewerId: viewer.id) { from in
            try await Self.notFoundOn404 {
                try await self.api.userScreenshots(userId: userId, sort: sort.apiValue, cursor: from, shop: game?.shop, objectId: game?.objectId)
            }
        }
        return kept(page, viewer: viewer)
    }

    public func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter] {
        try await Self.notFoundOn404 { try await api.userScreenshotGames(userId: userId) }.items?.map {
            ScreenshotGameFilter(shop: $0.shop, objectId: $0.objectId, title: $0.title, iconUrl: $0.iconUrl, count: $0.count ?? 0)
        } ?? []
    }

    public func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot {
        let viewer = try await viewer()
        let screenshot = try await Self.notFoundOn404 { try await api.screenshot(userId: ownerId, id: screenshotId) }.toModel(myId: viewer.id)
        if screenshot.isWithheld { throw ContentWithheldError("Screenshot \(screenshotId) is sensitive") }
        keep([screenshot], viewer: viewer)
        return screenshot
    }

    public func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage {
        let shop = gameId.substringBefore(":")
        let objectId = Self.substringAfterColon(gameId)
        let viewer = try await viewer()
        let page = try await visibleScreenshotPage(cursor: cursor, viewerId: viewer.id) { from in
            try await self.api.gameScreenshots(shop: shop, objectId: objectId, sort: sort.apiValue, cursor: from)
        }
        return kept(page, viewer: viewer)
    }

    public func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage? {
        guard let myId = try await myId() else { return nil }
        let game = ScreenshotGameFilter(shop: gameId.substringBefore(":"), objectId: Self.substringAfterColon(gameId), title: nil, iconUrl: nil, count: 0)
        return try await userScreenshots(userId: myId, sort: .recent, game: game, cursor: cursor)
    }

    public func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike? {
        try await attempt {
            let result = liked
                ? try await api.likeScreenshot(userId: ownerId, id: screenshotId)
                : try await api.unlikeScreenshot(userId: ownerId, id: screenshotId)
            return ScreenshotLike(likes: result.likeCount, likedByMe: result.likedByMe ?? false)
        }
    }

    public func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        try await sendReport {
            try await self.api.reportScreenshot(
                userId: ownerId, id: screenshotId, request: ReportRequestDTO(reason: reason.apiValue, description: description.trimmed.nonBlank)
            )
        }
    }

    public func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult {
        let customGameTitle: JSONValue? = edit.customGameTitle.map { title in
            title.trimmed.nonEmpty.map(JSONValue.string) ?? .null
        }
        let request = UpdateScreenshotRequestDTO(
            description: edit.description?.trimmed,
            visibility: edit.visibility?.apiValue,
            isSpoiler: edit.isSpoiler,
            commentsEnabled: edit.commentsEnabled,
            customGameTitle: customGameTitle
        )
        do {
            let saved = try await api.updateScreenshot(id: screenshot.id, request: request)
            return .saved(
                screenshot: saved.toModel(myId: try await myId()),
                descriptionHidden: saved.textModeration?.description == Self.hidden,
                titleHidden: saved.textModeration?.title == Self.hidden
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError where error.status == 429 {
            return .rateLimited
        } catch {
            return .failed
        }
    }

    private func myId() async throws -> String? {
        try await account.current()?.id
    }

    public func delete(screenshotId: String) async throws -> Bool {
        guard try await attempt({ try await api.deleteScreenshot(id: screenshotId) }) != nil else { return false }
        cache.withLock { $0.removeAll { $0.screenshot.id == screenshotId } }
        changeEvents.emit(.deleted(screenshotId: screenshotId))
        return true
    }

    public func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult {
        do {
            let deleted = try await api.deleteGameScreenshots(shop: gameId.substringBefore(":"), objectId: Self.substringAfterColon(gameId)).deleted ?? 0
            cache.withLock { $0.removeAll { $0.screenshot.game.gameId == gameId } }
            if let myId = try await myId() {
                changeEvents.emit(.gameCleared(ownerId: myId, gameId: gameId, count: deleted))
            }
            return .deleted(count: deleted)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError {
            var rateLimited = error.status == 429
            if case let .http(_, body, _) = error, String(decoding: body, as: UTF8.self).contains(Self.gameDeletionRateLimited) {
                rateLimited = true
            }
            return rateLimited ? .rateLimited : .failed
        } catch {
            return .failed
        }
    }

    public func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage {
        let page = try await api.screenshotComments(userId: ownerId, id: screenshotId, sort: sort.apiValue, cursor: cursor)
        return ScreenshotCommentPage(comments: (page.items ?? []).map { $0.toModel() }, total: page.total ?? 0, nextCursor: page.nextCursor)
    }

    public func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await sendComment {
            try await self.api.postScreenshotComment(userId: ownerId, id: screenshotId, request: ScreenshotCommentRequestDTO(bodyHtml: bodyHtml))
        }
    }

    public func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await sendComment {
            try await self.api.editScreenshotComment(
                userId: ownerId, id: screenshotId, commentId: commentId, request: ScreenshotCommentRequestDTO(bodyHtml: bodyHtml)
            )
        }
    }

    public func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool {
        try await attempt { try await api.deleteScreenshotComment(userId: ownerId, id: screenshotId, commentId: commentId) } != nil
    }

    public func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally? {
        try await attempt {
            let counts = try await api.voteScreenshotComment(userId: ownerId, id: screenshotId, commentId: commentId, vote: vote.apiValue)
            return VoteTally(upvotes: counts.upvotes ?? 0, downvotes: counts.downvotes ?? 0, myVote: screenshotVoteOf(counts.myVote))
        }
    }

    public func reportComment(
        ownerId: String,
        screenshotId: String,
        commentId: String,
        reason: ScreenshotReportReason,
        description: String
    ) async throws -> ScreenshotReportResult {
        try await sendReport {
            try await self.api.reportScreenshotComment(
                userId: ownerId, id: screenshotId, commentId: commentId,
                request: ReportRequestDTO(reason: reason.apiValue, description: description.trimmed.nonBlank)
            )
        }
    }

    /// A 403 or 404 on screenshots means they aren't there for this viewer.
    private static func notFoundOn404<T>(_ block: () async throws -> T) async throws -> T {
        do {
            return try await block()
        } catch let error as APIError {
            if error.isAdultContentHidden { throw AdultContentHiddenError() }
            if let status = error.status, status == 403 || status == 404 {
                throw NotFoundError("Screenshots unavailable (\(status))")
            }
            throw error
        }
    }

    private func sendReport(_ send: () async throws -> Void) async throws -> ScreenshotReportResult {
        do {
            try await send()
            return .sent
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError {
            switch error.status {
            case 409: return .alreadyReported
            case 429: return .rateLimited
            default: return .failed
            }
        } catch {
            return .failed
        }
    }

    private func sendComment(_ send: () async throws -> ScreenshotCommentDTO) async throws -> ScreenshotCommentResult {
        do {
            let comment = try await send()
            return .posted(comment: comment.toModel(), hidden: comment.moderation == Self.hidden || comment.isHidden == true)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError {
            switch error.status {
            case 403: return .notAllowed
            case 429: return .rateLimited
            default: return .failed
            }
        } catch {
            return .failed
        }
    }

    private static func features(_ enabled: Set<String>) -> ScreenshotFeatures {
        let on = enabled.contains(FeatureFlags.screenshots)
        return ScreenshotFeatures(enabled: on, comments: on && enabled.contains(FeatureFlags.screenshotComments))
    }

    private static func cacheKey(_ ownerId: String, _ screenshotId: String) -> String { "\(ownerId)/\(screenshotId)" }

    /// Kotlin's `substringAfter(':')`: the whole id when it has no colon.
    private static func substringAfterColon(_ value: String) -> String {
        value.firstIndex(of: ":").map { String(value[value.index(after: $0)...]) } ?? value
    }
}

private struct Viewer: Equatable {
    let id: String?
    let showsAdultGames: Bool?
}

private struct CachedScreenshot: Sendable {
    let viewer: Viewer
    let screenshot: Screenshot
}

/// Kotlin's access-ordered `LinkedHashMap` holding at most 300 entries: reads and writes mark an
/// entry as the newest, and the oldest goes when a write overflows it.
struct ScreenshotCache: Sendable {
    fileprivate static let capacity = 300

    fileprivate var entries: [String: CachedScreenshot] = [:]
    /// Keys, oldest first.
    private var order: [String] = []

    fileprivate mutating func get(_ key: String) -> CachedScreenshot? {
        guard let entry = entries[key] else { return nil }
        touch(key)
        return entry
    }

    fileprivate mutating func put(_ key: String, _ entry: CachedScreenshot) {
        entries[key] = entry
        touch(key)
        if order.count > Self.capacity, let eldest = order.first {
            order.removeFirst()
            entries[eldest] = nil
        }
    }

    fileprivate mutating func removeAll(where shouldRemove: (CachedScreenshot) -> Bool) {
        order.removeAll { key in
            guard let entry = entries[key], shouldRemove(entry) else { return false }
            entries[key] = nil
            return true
        }
    }

    var keys: [String] { order }

    private mutating func touch(_ key: String) {
        if let index = order.lastIndex(of: key) { order.remove(at: index) }
        order.append(key)
    }
}

/// Loads a page and, while it came back with screenshots withheld from this viewer (a sensitive
/// one hides from everyone but its owner), keeps fetching the next page, up to five in all, to
/// fill it back up.
func visibleScreenshotPage(
    cursor: String?,
    viewerId: String?,
    fetch: (String?) async throws -> ScreenshotPageDTO
) async throws -> ScreenshotPage {
    let maxPagesPerLoad = 5
    let first = try await fetch(cursor)
    var page = first.toModel(myId: viewerId)
    var fetched = 1
    while page.screenshots.count < (first.items ?? []).count, let next = page.nextCursor, fetched < maxPagesPerLoad {
        let more = try await fetch(next).toModel(myId: viewerId)
        var seen = Set<String>()
        var merged = more
        merged.screenshots = (page.screenshots + more.screenshots).filter { seen.insert($0.id).inserted }
        page = merged
        fetched += 1
    }
    return page
}

extension ScreenshotPageDTO {
    func toModel(myId: String?) -> ScreenshotPage {
        let hidden: ScreenshotsHidden? = switch hiddenReason {
        case "FRIENDS_ONLY": .friendsOnly
        case "PRIVATE": .private
        default: nil
        }
        return ScreenshotPage(
            screenshots: (items ?? []).map { $0.toModel(myId: myId) }.filter { !$0.isWithheld },
            total: total,
            hidden: hidden,
            nextCursor: nextCursor
        )
    }
}

extension ScreenshotDTO {
    func toModel(myId: String?) -> Screenshot {
        let moderation: ScreenshotModeration = switch moderationStatus {
        case "PENDING": .pending
        case "BLOCKED": .blocked
        default: .approved
        }
        return Screenshot(
            id: id,
            owner: UserSummary(id: owner.id, displayName: owner.displayName ?? "", avatarUrl: owner.profileImageUrl, isCloudSubscriber: false),
            imageUrl: imageUrl,
            thumbnailUrl: thumbnailUrl ?? imageUrl,
            width: width ?? 0,
            height: height ?? 0,
            capturedAt: capturedAt ?? 0,
            createdAt: createdAt ?? 0,
            game: ScreenshotGame(
                shop: shop ?? "",
                objectId: objectId,
                title: gameTitle,
                iconUrl: gameIconUrl,
                isCustom: (isCustomGame ?? false) || objectId == nil
            ),
            description: description.nonBlank,
            isSpoiler: isSpoiler ?? false,
            isSensitive: isSensitive ?? false,
            likes: likeCount ?? 0,
            comments: commentCount ?? 0,
            likedByMe: likedByMe ?? false,
            commentsEnabled: commentsEnabled ?? true,
            canComment: canComment ?? false,
            visibility: visibility.map { visibilityOf($0) },
            moderation: moderation,
            descriptionHiddenFromOthers: descriptionModerationStatus == "BLOCKED",
            isMine: myId != nil && owner.id == myId
        )
    }
}

extension ScreenshotCommentDTO {
    func toModel() -> ScreenshotComment {
        ScreenshotComment(
            id: id,
            bodyHtml: bodyHtml ?? "",
            createdAt: createdAt ?? 0,
            editedAt: editedAt,
            author: UserSummary(
                id: author.id,
                displayName: author.displayName ?? "",
                avatarUrl: author.profileImageUrl,
                isCloudSubscriber: author.backgroundImageUrl != nil
            ),
            authorBannerUrl: author.backgroundImageUrl,
            votes: VoteTally(upvotes: upvotes ?? 0, downvotes: downvotes ?? 0, myVote: screenshotVoteOf(myVote)),
            isHidden: isHidden ?? false,
            isOwn: isOwn ?? false,
            canDelete: canDelete ?? false
        )
    }
}

private func screenshotVoteOf(_ value: String?) -> Vote? {
    switch value {
    case "UPVOTE": .up
    case "DOWNVOTE": .down
    default: nil
    }
}

private extension ScreenshotSort {
    var apiValue: String {
        switch self {
        case .recent: "recent"
        case .top: "top"
        }
    }
}

private extension ScreenshotCommentSort {
    var apiValue: String {
        switch self {
        case .newest: "newest"
        case .top: "top"
        }
    }
}

private extension ScreenshotReportReason {
    var apiValue: String {
        switch self {
        case .hate: "hate"
        case .notGameScreenshot: "not_game_screenshot"
        case .personalInformation: "personal_information"
        case .sexualContent: "sexual_content"
        case .spam: "spam"
        case .violence: "violence"
        case .other: "other"
        }
    }
}
