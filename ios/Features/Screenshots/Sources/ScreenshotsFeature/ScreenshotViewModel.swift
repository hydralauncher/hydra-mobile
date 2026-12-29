import Foundation
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

enum ScreenshotLoad: Equatable {
    case loading
    case unavailable
    case withheld
    case adultContentHidden
    case error
    case ready(Screenshot)

    var screenshot: Screenshot? {
        if case let .ready(screenshot) = self { screenshot } else { nil }
    }
}

struct CommentFeed: Equatable {
    var comments: [ScreenshotComment] = []
    var total = 0
    var sort: ScreenshotCommentSort = .newest
    var nextCursor: String?
    var loading = false
    var failed = false
    var loaded = false
}

struct CommentDraft: Equatable {
    var text = ""
    var editing: ScreenshotComment?
    var submitting = false

    var canSubmit: Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.kotlinLength <= commentMaxLength && !submitting
    }
}

enum ScreenshotEvent: Equatable {
    case likeFailed, reported, alreadyReported, reportRateLimited, reportFailed
    case saved, descriptionHidden, titleNotAllowed, saveRateLimited, saveFailed
    case deleted, deleteFailed
    case commentPosted, commentUpdated, commentHidden, commentRateLimited, commentNotAllowed, commentFailed
    case commentDeleted, commentDeleteFailed, voteFailed, commentReported

    var message: String {
        switch self {
        case .likeFailed: String(localized: "Could not update your like", bundle: #bundle)
        case .reported: String(localized: "Screenshot reported", bundle: #bundle)
        case .alreadyReported: String(localized: "You already reported this", bundle: #bundle)
        case .reportRateLimited: String(localized: "You have sent too many reports. Please try again later.", bundle: #bundle)
        case .reportFailed: String(localized: "Could not send the report", bundle: #bundle)
        case .saved: String(localized: "Changes saved", bundle: #bundle)
        case .descriptionHidden: String(localized: "Only you can see this description", bundle: #bundle)
        case .titleNotAllowed: String(localized: "This title isn't allowed", bundle: #bundle)
        case .saveRateLimited: String(localized: "Another change is still being checked, try again in a moment", bundle: #bundle)
        case .saveFailed: String(localized: "Could not save your changes", bundle: #bundle)
        case .deleted: String(localized: "Screenshot deleted", bundle: #bundle)
        case .deleteFailed: String(localized: "Could not delete the screenshot", bundle: #bundle)
        case .commentPosted: String(localized: "Comment posted", bundle: #bundle)
        case .commentUpdated: String(localized: "Comment updated", bundle: #bundle)
        case .commentHidden: String(localized: "Only you can see this comment", bundle: #bundle)
        case .commentRateLimited: String(localized: "You're commenting too fast. Please wait a moment.", bundle: #bundle)
        case .commentNotAllowed: String(localized: "You can't comment on this screenshot", bundle: #bundle)
        case .commentFailed: String(localized: "Could not post the comment", bundle: #bundle)
        case .commentDeleted: String(localized: "Comment deleted", bundle: #bundle)
        case .commentDeleteFailed: String(localized: "Could not delete the comment", bundle: #bundle)
        case .voteFailed: String(localized: "Could not register your vote", bundle: #bundle)
        case .commentReported: String(localized: "Comment reported", bundle: #bundle)
        }
    }

    /// How the toast reads: done, worth knowing (saved, but only you see it), or failed.
    var tone: ScreenshotEventTone {
        switch self {
        case .reported, .saved, .deleted, .commentPosted, .commentUpdated, .commentDeleted, .commentReported: .success
        case .descriptionHidden, .commentHidden, .alreadyReported: .notice
        default: .failure
        }
    }
}

enum ScreenshotEventTone { case success, notice, failure }

let commentMaxLength = 500

/// Port of `ScreenshotViewModel`: one screenshot, its comments and the actions on both.
@MainActor @Observable
final class ScreenshotViewModel {
    private(set) var load: ScreenshotLoad
    private(set) var feed = CommentFeed()
    private(set) var draft = CommentDraft()
    private(set) var features: ScreenshotFeatures

    let browseKeys: [String]
    let position: Int
    let events = EventQueue<ScreenshotEvent>()

    private let ownerId: String
    private let screenshotId: String
    private let repository: any ScreenshotsRepository
    private var commentsTask: Task<Void, Never>?
    private let liking: ActionCooldown<String>
    private let voting: ActionCooldown<String>
    private var started = false
    /// Bumped whenever `load` is replaced, so a quiet refresh can tell it was overtaken.
    private var loadVersion = 0

    init(
        ownerId: String,
        screenshotId: String,
        browse: [String],
        repository: any ScreenshotsRepository,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.ownerId = ownerId
        self.screenshotId = screenshotId
        self.repository = repository
        browseKeys = browse
        let key = ScreenshotBrowse.key(ownerId: ownerId, screenshotId: screenshotId)
        position = browse.firstIndex(of: key) ?? -1
        load = repository.cached(ownerId: ownerId, screenshotId: screenshotId).map(ScreenshotLoad.ready) ?? .loading
        features = repository.currentFeatures
        liking = ActionCooldown(now: now)
        voting = ActionCooldown(now: now)
    }

    var current: Screenshot? { load.screenshot }

    func neighbor(_ offset: Int) -> ScreenshotRef? {
        let index = position + offset
        guard position >= 0, browseKeys.indices.contains(index) else { return nil }
        return ScreenshotBrowse.ref(browseKeys[index])
    }

    /// Loads once (quietly when the screenshot was already cached), then follows the comments flag.
    func start() async {
        begin()
        var lastComments: Bool?
        for await next in repository.features {
            features = next
            guard next.comments != lastComments else { continue }
            lastComments = next.comments
            if !next.comments {
                commentsTask?.cancel()
                feed.loading = false
            } else if current != nil && !feed.loaded && !feed.loading {
                loadComments(reset: true)
            }
        }
    }

    /// Starts the first load, once. `start()` calls it.
    private func begin() {
        guard !started else { return }
        started = true
        refresh(quietly: current != nil)
    }

    func refresh() { refresh(quietly: false) }

    private func refresh(quietly: Bool) {
        if !quietly { setLoad(.loading) }
        let startedAt = loadVersion
        run { [self] in
            let result: ScreenshotLoad
            do {
                result = .ready(try await repository.screenshot(ownerId: ownerId, screenshotId: screenshotId))
            } catch is CancellationError {
                return
            } catch is ContentWithheldError {
                result = .withheld
            } catch is NotFoundError {
                result = .unavailable
            } catch {
                result = error.isAdultContentHidden ? .adultContentHidden : .error
            }
            if quietly && loadVersion != startedAt {
                if let current { repository.publish(screenshot: current) }
                return
            }
            if quietly && result == .error { return }
            setLoad(result)
            if let shot = current {
                repository.publish(screenshot: shot)
                let commentsPending = !quietly || (!feed.loaded && !feed.loading)
                if repository.currentFeatures.comments && commentsPending { loadComments(reset: true) }
            }
        }
    }

    private func setLoad(_ next: ScreenshotLoad) {
        load = next
        loadVersion += 1
    }

    // MARK: Screenshot actions

    func toggleLike() {
        guard let shot = current, shot.isApproved, liking.start(shot.id) else { return }
        HydraHaptics.vote(wasOn: shot.likedByMe)
        let liked = !shot.likedByMe
        var optimistic = shot
        optimistic.likedByMe = liked
        optimistic.likes = max(shot.likes + (liked ? 1 : -1), 0)
        replace(optimistic)
        run { [self] in
            let result = try? await repository.setLiked(ownerId: ownerId, screenshotId: screenshotId, liked: liked)
            liking.finish(shot.id)
            guard var latest = current else { return }
            if let result {
                latest.likedByMe = result.likedByMe
                latest.likes = result.likes ?? latest.likes
                replace(latest)
            } else {
                latest.likedByMe = shot.likedByMe
                latest.likes = shot.likes
                replace(latest)
                events.send(.likeFailed)
            }
        }
    }

    func report(reason: ScreenshotReportReason, description: String) {
        run { [self] in
            let result = (try? await repository.report(ownerId: ownerId, screenshotId: screenshotId, reason: reason, description: description)) ?? .failed
            events.send(Self.reportEvent(result))
        }
    }

    func save(_ edit: ScreenshotEdit) {
        guard let shot = current else { return }
        run { [self] in
            let result = (try? await repository.update(screenshot: shot, edit: edit)) ?? .failed
            switch result {
            case let .saved(saved, descriptionHidden, titleHidden):
                var next = saved
                next.likedByMe = shot.likedByMe
                next.owner = shot.owner
                replace(next)
                events.send(titleHidden ? .titleNotAllowed : descriptionHidden ? .descriptionHidden : .saved)
            case .rateLimited: events.send(.saveRateLimited)
            case .failed: events.send(.saveFailed)
            }
        }
    }

    func delete() {
        run { [self] in
            let deleted = (try? await repository.delete(screenshotId: screenshotId)) ?? false
            events.send(deleted ? .deleted : .deleteFailed)
        }
    }

    // MARK: Comments

    func setCommentSort(_ sort: ScreenshotCommentSort) {
        guard sort != feed.sort else { return }
        feed.sort = sort
        loadComments(reset: true)
    }

    func loadMoreComments() {
        guard !feed.loading, feed.nextCursor != nil else { return }
        loadComments(reset: false)
    }

    func retryComments() { loadComments(reset: !feed.loaded) }

    private func loadComments(reset: Bool) {
        let sort = feed.sort
        let cursor = reset ? nil : feed.nextCursor
        commentsTask?.cancel()
        if reset {
            feed.comments = []
            feed.nextCursor = nil
            feed.loaded = false
        }
        feed.loading = true
        feed.failed = false
        commentsTask = Task { [repository, ownerId, screenshotId] in
            let page = try? await repository.comments(ownerId: ownerId, screenshotId: screenshotId, sort: sort, cursor: cursor)
            guard !Task.isCancelled else { return }
            guard let page else {
                feed.loading = false
                feed.failed = true
                return
            }
            feed.comments = reset ? page.comments : (feed.comments + page.comments).uniqued(by: \.id)
            feed.total = page.total
            feed.nextCursor = page.nextCursor
            feed.loading = false
            feed.loaded = true
        }
    }

    func updateDraft(_ text: String) { draft.text = text.kotlinPrefix(commentMaxLength) }

    func startEditing(_ comment: ScreenshotComment) {
        draft = CommentDraft(text: commentText(comment.bodyHtml), editing: comment)
    }

    func cancelEditing() { draft = CommentDraft() }

    func submit() {
        let state = draft
        guard state.canSubmit else { return }
        draft.submitting = true
        let html = commentHtml(state.text)
        run { [self] in
            let editing = state.editing
            let result: ScreenshotCommentResult
            do {
                if let editing {
                    result = try await repository.editComment(ownerId: ownerId, screenshotId: screenshotId, commentId: editing.id, bodyHtml: html)
                } else {
                    result = try await repository.postComment(ownerId: ownerId, screenshotId: screenshotId, bodyHtml: html)
                }
            } catch { result = .failed }
            switch result {
            case let .posted(comment, hidden):
                draft = CommentDraft()
                if let editing {
                    let shift = (hidden ? 0 : 1) - (editing.isHidden ? 0 : 1)
                    feed.comments = feed.comments.map { $0.id == editing.id ? comment : $0 }
                    feed.total = max(feed.total + shift, 0)
                    if shift != 0, var shot = current {
                        shot.comments = max(shot.comments + shift, 0)
                        replace(shot)
                    }
                } else {
                    feed.comments = [comment] + feed.comments
                    feed.total += hidden ? 0 : 1
                    if !hidden, var shot = current {
                        shot.comments += 1
                        replace(shot)
                    }
                }
                events.send(hidden ? .commentHidden : editing != nil ? .commentUpdated : .commentPosted)
            case .rateLimited: fail(.commentRateLimited)
            case .notAllowed: fail(.commentNotAllowed)
            case .failed: fail(.commentFailed)
            }
        }
    }

    private func fail(_ event: ScreenshotEvent) {
        draft.submitting = false
        events.send(event)
    }

    func deleteComment(_ comment: ScreenshotComment) {
        run { [self] in
            guard (try? await repository.deleteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: comment.id)) == true else {
                events.send(.commentDeleteFailed)
                return
            }
            feed.comments.removeAll { $0.id == comment.id }
            feed.total = max(feed.total - (comment.isHidden ? 0 : 1), 0)
            if !comment.isHidden, var shot = current {
                shot.comments = max(shot.comments - 1, 0)
                replace(shot)
            }
            if draft.editing?.id == comment.id { draft = CommentDraft() }
            events.send(.commentDeleted)
        }
    }

    func vote(_ comment: ScreenshotComment, _ vote: Vote) {
        guard voting.start(comment.id) else { return }
        HydraHaptics.vote(wasOn: comment.votes.myVote == vote)
        let before = comment.votes
        replaceComment(comment.id) { $0.votes = before.toggle(vote: vote) }
        run { [self] in
            let tally = try? await repository.voteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: comment.id, vote: vote)
            voting.finish(comment.id)
            if let tally {
                replaceComment(comment.id) { $0.votes = tally }
            } else {
                replaceComment(comment.id) { $0.votes = before }
                events.send(.voteFailed)
            }
        }
    }

    func reportComment(_ comment: ScreenshotComment, reason: ScreenshotReportReason, description: String) {
        run { [self] in
            let result = (try? await repository.reportComment(ownerId: ownerId, screenshotId: screenshotId, commentId: comment.id, reason: reason, description: description)) ?? .failed
            events.send(result == .sent ? .commentReported : Self.reportEvent(result))
        }
    }

    // MARK: Helpers

    private func replace(_ screenshot: Screenshot) {
        // Through `setLoad`, so a quiet refresh that started before this (a like, an edit)
        // drops its older copy instead of undoing it, as Kotlin's identity check does.
        if case .ready = load { setLoad(.ready(screenshot)) }
        repository.publish(screenshot: screenshot)
    }

    private func replaceComment(_ id: String, _ transform: (inout ScreenshotComment) -> Void) {
        guard let index = feed.comments.firstIndex(where: { $0.id == id }) else { return }
        transform(&feed.comments[index])
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        Task { await work() }
    }

    private static func reportEvent(_ result: ScreenshotReportResult) -> ScreenshotEvent {
        switch result {
        case .sent: .reported
        case .alreadyReported: .alreadyReported
        case .rateLimited: .reportRateLimited
        case .failed: .reportFailed
        }
    }
}

// MARK: - Comment text

/// A comment as the HTML the API stores: one `<p>` per line, with `&`, `<` and `>` escaped.
func commentHtml(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
        .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        .map { line in
            let escaped = String(line).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            return "<p>\(escaped)</p>"
        }
        .joined()
}

/// A stored comment back as the plain text it was typed as (for editing).
func commentText(_ html: String) -> String {
    html
        .replacing(/(?i)<\/p>\s*<p>|<br\s*\/?>/, with: "\n")
        .replacing(/<[^>]+>/, with: "")
        .replacingOccurrences(of: "&lt;", with: "<")
        .replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&quot;", with: "\"")
        .replacingOccurrences(of: "&#39;", with: "'")
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .replacingOccurrences(of: "&amp;", with: "&")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
