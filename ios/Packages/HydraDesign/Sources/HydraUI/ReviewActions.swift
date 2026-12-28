import SwiftUI
import Observation
import HydraDesign
import HydraModel

/// Android's `ReviewActions` / `rememberReviewActions`: voting, deleting and reporting reviews
/// the same way on every screen that lists them. Guests asked to sign in; one vote per review in
/// flight; a toast for every outcome. The work runs in unstructured tasks, so it finishes after
/// the screen goes away (Android's app scope).
///
/// ```swift
/// @State private var reviewActions = ReviewActions(onVote: model.vote, onDelete: model.delete, onReport: model.report)
/// ReviewCard(review: review, header: .author, onVote: reviewActions.voteOn(review),
///            onDelete: reviewActions.deleteOf(review), onReport: reviewActions.reportOf(review))
/// …
/// .reviewActionsHost(reviewActions)   // once, on the screen
/// ```
@MainActor @Observable
public final class ReviewActions {
    public typealias VoteRequest = @MainActor (Review, Vote) async -> Bool
    public typealias DeleteRequest = @MainActor (Review) async -> Bool
    public typealias ReportRequest = @MainActor (Review, ReviewReportReason, String) async -> ReviewReportResult

    /// The review whose report sheet is open.
    public private(set) var reporting: Review?
    /// Whether there's an account to act with; `reviewActionsHost` keeps it current.
    public internal(set) var signedIn = false

    @ObservationIgnored private let vote: VoteRequest
    @ObservationIgnored private let delete: DeleteRequest
    @ObservationIgnored private let report: ReportRequest
    @ObservationIgnored private let canDelete: (Review) -> Bool
    @ObservationIgnored private let voting: ActionCooldown<String>
    @ObservationIgnored var toast: ToastAction = ToastAction { _ in }
    @ObservationIgnored var promptSignIn: (@MainActor (String) -> Void) = { _ in }

    public init(
        onVote: @escaping VoteRequest,
        onDelete: @escaping DeleteRequest,
        onReport: @escaping ReportRequest,
        canDelete: @escaping (Review) -> Bool = { $0.isOwn },
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        vote = onVote
        delete = onDelete
        report = onReport
        self.canDelete = canDelete
        voting = ActionCooldown(now: now)
    }

    /// Votes, or asks a guest to sign in.
    public func voteOn(_ review: Review) -> @MainActor (Vote) -> Void {
        { [weak self] choice in
            guard let self else { return }
            guard signedIn else { return promptSignIn(String(localized: "Sign in to vote on reviews", bundle: #bundle)) }
            guard voting.start(review.id) else { return }
            HydraHaptics.vote(wasOn: review.myVote == choice)
            run {
                defer { self.voting.finish(review.id) }
                if await !self.vote(review, choice) {
                    self.toast(Toast(String(localized: "Couldn't save your vote. Try again.", bundle: #bundle), style: .failure))
                }
            }
        }
    }

    /// Deletes the review, when the person may (their own, by default).
    public func deleteOf(_ review: Review) -> (@MainActor () -> Void)? {
        guard canDelete(review) else { return nil }
        return { [weak self] in
            guard let self else { return }
            run {
                if await self.delete(review) {
                    self.toast(Toast(String(localized: "Review deleted", bundle: #bundle), style: .success))
                } else {
                    self.toast(Toast(String(localized: "Couldn't delete your review. Try again.", bundle: #bundle), style: .failure))
                }
            }
        }
    }

    /// Opens the report sheet for someone else's review, when signed in.
    public func reportOf(_ review: Review) -> (@MainActor () -> Void)? {
        guard signedIn, !review.isOwn, !canDelete(review) else { return nil }
        return { [weak self] in self?.reporting = review }
    }

    func dismissReport() {
        reporting = nil
    }

    func submitReport(reason: ReviewReportReason, description: String) {
        guard let review = reporting else { return }
        reporting = nil
        run {
            let result = await self.report(review, reason, description)
            self.toast(Toast(result.message, style: result == .sent ? .success : result == .failed ? .failure : .info))
        }
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        Task { @MainActor in await work() }
    }
}

extension View {
    /// Android's `ReviewActionsHost`: shows `actions`' report sheet, and gives them this screen's
    /// account and toasts. Attach it once per screen that uses them.
    public func reviewActionsHost(_ actions: ReviewActions) -> some View {
        modifier(ReviewActionsHost(actions: actions))
    }
}

private struct ReviewActionsHost: ViewModifier {
    let actions: ReviewActions
    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var signInSnackbar

    func body(content: Content) -> some View {
        content
            .onChange(of: account.signedIn, initial: true) { _, signedIn in
                actions.signedIn = signedIn
                actions.toast = toast
                let prompt = signInSnackbar
                actions.promptSignIn = { prompt($0) }
            }
            .hydraSheet(isPresented: Binding(get: { actions.reporting != nil }, set: { if !$0 { actions.dismissReport() } })) {
                ReviewReportSheet(forReply: false, onDismiss: { actions.dismissReport() }) { reason, description in
                    actions.submitReport(reason: reason, description: description)
                }
            }
    }
}
