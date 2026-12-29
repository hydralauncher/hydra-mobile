import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's ReviewThreadScreen.kt (ReviewThreadContent and its parts).

/// Whose report sheet is open.
enum ThreadReportTarget: Identifiable, Hashable {
    case review
    case reply(id: String)

    var id: String {
        switch self {
        case .review: "review"
        case let .reply(id): "reply-\(id)"
        }
    }
}

struct ReviewThreadContent: View {
    let model: ReviewThreadViewModel
    let onProfileClick: @MainActor (UserSummary) -> Void
    let onVoteReview: @MainActor (Vote) -> Void
    let onVoteReply: @MainActor (ReviewReply, Vote) -> Void
    let onReport: @MainActor (ThreadReportTarget) -> Void
    let onSignIn: @MainActor () -> Void

    @Environment(\.account) private var account
    @FocusState private var replyFocused: Bool
    @State private var confirmDeleteReview = false
    @State private var replyToDelete: ReviewReply?

    var body: some View {
        let state = model.uiState
        let gameTitle = state.page.map(\.review.game.title).flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        Group {
            switch state {
            case .loading:
                PageSpinner()
                    .padding(.top, 32)
                    .frame(maxHeight: .infinity, alignment: .top)
            case .adultContentHidden:
                AdultContentHiddenState()
            case .notFound:
                EmptyState(icon: .message, title: String(localized: "Review not found", bundle: #bundle), message: String(localized: "It may have been deleted.", bundle: #bundle))
            case .error:
                EmptyState(icon: .info, title: String(localized: "Couldn't load this game", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button(String(localized: "Retry", bundle: #bundle), action: model.retry).hydraButton(.primary)
                }
            case let .success(page):
                thread(page)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle(gameTitle ?? String(localized: "Review", bundle: #bundle))
        .navigationSubtitle(gameTitle == nil ? "" : String(localized: "Review", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        // A composer at the bottom, as in a chat: the tab bar would sit between it and the keyboard.
        .toolbarVisibility(.hidden, for: .tabBar)
        .alert(String(localized: "Delete your review?", bundle: #bundle), isPresented: $confirmDeleteReview) {
            Button(String(localized: "Delete", bundle: #bundle), role: .destructive) { model.deleteReview() }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: {
            Text("Your review and every reply to it will be removed. This can't be undone.", bundle: #bundle)
        }
        .alert(String(localized: "Delete this reply?", bundle: #bundle), isPresented: Binding(get: { replyToDelete != nil }, set: { if !$0 { replyToDelete = nil } }), presenting: replyToDelete) { reply in
            Button(String(localized: "Delete", bundle: #bundle), role: .destructive) { model.deleteReply(reply.id) }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: { _ in
            Text("It will be removed for everyone.", bundle: #bundle)
        }
        #if DEBUG
        // Once the review and the first replies are in.
        .task(id: state.page.map { $0.feed.status == .idle } ?? false) { openDebugState(state.page) }
        #endif
    }

    private func thread(_ page: ThreadPage) -> some View {
        let review = page.review
        let feed = page.feed
        let signedIn = account.signedIn
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ThreadReview(
                    review: review,
                    onProfileClick: { onProfileClick(review.author) },
                    onVote: onVoteReview,
                    onReply: signedIn && page.canReply ? { @MainActor in replyFocused = true } : nil,
                    onDelete: review.isOwn ? { @MainActor in confirmDeleteReview = true } : nil,
                    onReport: signedIn && !review.isOwn ? { @MainActor in onReport(.review) } : nil
                )
                HydraDivider()
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                RepliesHeader(count: max(feed.totalCount, review.replyCount, feed.replies.count))
                ForEach(feed.replies, id: \.id) { reply in
                    ReplyItem(
                        reply: reply,
                        onProfileClick: { onProfileClick(reply.author) },
                        onVote: { onVoteReply(reply, $0) },
                        onDelete: reply.isOwn ? { @MainActor in replyToDelete = reply } : nil,
                        onReport: signedIn && !reply.isOwn ? { @MainActor in onReport(.reply(id: reply.id)) } : nil
                    )
                }
                repliesFooter(page)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await model.pullToRefresh() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ReplyBar(
                draft: page.draft,
                signedIn: signedIn,
                canReply: page.canReply,
                focused: $replyFocused,
                onSignIn: onSignIn,
                onTextChange: model.setReplyText,
                onCancel: model.cancelReply,
                onSubmit: model.submitReply
            )
            .toastsRestAbove()
        }
    }

    @ViewBuilder
    private func repliesFooter(_ page: ThreadPage) -> some View {
        let feed = page.feed
        if feed.status == .loading {
            PageSpinner()
        } else if feed.status == .error {
            PageError(message: String(localized: "Couldn't load replies", bundle: #bundle), onRetry: model.loadMore)
        } else if feed.nextSkip != nil {
            Button(String(localized: "Load more replies", bundle: #bundle), action: model.loadMore)
                .hydraButton(.outline, size: .regular)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
        } else if feed.replies.isEmpty {
            EmptyState(icon: .message, title: String(localized: "No replies yet", bundle: #bundle), message: String(localized: "Be the first to answer \(page.review.author.displayName).", bundle: #bundle))
        }
    }

    #if DEBUG
    /// thread.reply · thread.draft · thread.deleteReview · thread.deleteReply · thread.report · thread.reportReply
    private func openDebugState(_ page: ThreadPage?) {
        guard let page, page.feed.status == .idle else { return }
        if debugOpens("thread.reply") { replyFocused = true }
        if debugOpens("thread.draft") { model.setReplyText("Agreed, Velen at dusk is something else.") }
        if debugOpens("thread.deleteReview"), page.review.isOwn { confirmDeleteReview = true }
        if debugOpens("thread.deleteReply") { replyToDelete = page.feed.replies.first(where: \.isOwn) }
        if debugOpens("thread.report") { onReport(.review) }
        if debugOpens("thread.reportReply"), let reply = page.feed.replies.first(where: { !$0.isOwn }) { onReport(.reply(id: reply.id)) }
    }
    #endif
}

private extension ReviewThreadUiState {
    var page: ThreadPage? {
        if case let .success(page) = self { page } else { nil }
    }
}

// MARK: - Review

private struct ThreadReview: View {
    let review: Review
    let onProfileClick: @MainActor () -> Void
    let onVote: @MainActor (Vote) -> Void
    let onReply: (@MainActor () -> Void)?
    let onDelete: (@MainActor () -> Void)?
    let onReport: (@MainActor () -> Void)?

    @State private var blockedShown = false

    var body: some View {
        if review.isBlocked && !blockedShown {
            BlockedNotice(String(localized: "Review from blocked user", bundle: #bundle)) { blockedShown = true }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: onProfileClick) { author }
                    .buttonStyle(.plain)
                TranslatableBody(
                    key: review.id,
                    content: review.content,
                    originalContent: review.originalContent,
                    originalLanguage: review.originalLanguage,
                    style: HydraFont.bodyLarge.weight(.regular),
                    lineSpacing: 4
                )
                .padding(.top, 16)
                HydraDivider()
                    .padding(.top, 12)
                HStack(spacing: 8) {
                    VotePill(vote: .up, count: review.upvotes, selected: review.myVote == .up) { onVote(.up) }
                    VotePill(vote: .down, count: review.downvotes, selected: review.myVote == .down) { onVote(.down) }
                    Spacer(minLength: 0)
                    if let onReply {
                        Button(action: onReply) { Label(String(localized: "Reply", bundle: #bundle), hydraIcon: .reply) }
                            .hydraButton(.text(color: HydraColors.muted), size: .regular)
                    }
                    // One action at a time, as on Android: your review can only be deleted, someone
                    // else's only reported, so each is its own button rather than a one-item menu.
                    if let onDelete {
                        Button(action: onDelete) { Label(String(localized: "Delete your review", bundle: #bundle), hydraIcon: .trash) }
                            .hydraIconButton(.plain, tint: HydraColors.secondary)
                    }
                    if let onReport {
                        Button(action: onReport) { Label(String(localized: "Report review", bundle: #bundle), hydraIcon: .flag) }
                            .hydraIconButton(.plain, tint: HydraColors.secondary)
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    private var author: some View {
        HStack(spacing: 12) {
            UserAvatar(user: review.author, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(review.author.displayName)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(formatReviewDate(review.createdAt))
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    ReviewScoreTag(score: review.score)
                    if review.playtimeMinutes > 0 {
                        MetaItem(icon: .clock, text: formatPlaytime(review.playtimeMinutes))
                    }
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Opens their profile", bundle: #bundle))
    }
}

private struct RepliesHeader: View {
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Replies", bundle: #bundle)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
            if count > 0 {
                Text("\(count)")
                    .font(HydraFont.labelLarge)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Replies

private struct ReplyItem: View {
    let reply: ReviewReply
    let onProfileClick: @MainActor () -> Void
    let onVote: @MainActor (Vote) -> Void
    let onDelete: (@MainActor () -> Void)?
    let onReport: (@MainActor () -> Void)?

    @State private var blockedShown = false

    var body: some View {
        if reply.isBlocked && !blockedShown {
            HStack(spacing: 0) {
                Text("Reply from blocked user", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(String(localized: "Show", bundle: #bundle)) { blockedShown = true }
                    .hydraButton(.text, size: .small)
            }
            .padding(.top, 12)
        } else {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onProfileClick) {
                    UserAvatar(user: reply.author, size: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(reply.author.displayName)
                VStack(alignment: .leading, spacing: 0) {
                    header
                    TranslatableBody(
                        key: reply.id,
                        content: reply.content,
                        originalContent: reply.originalContent,
                        originalLanguage: reply.originalLanguage,
                        style: HydraFont.body,
                        lineSpacing: 3
                    )
                    .padding(.top, 2)
                    HStack(spacing: 8) {
                        VotePill(vote: .up, count: reply.upvotes, selected: reply.myVote == .up) { onVote(.up) }
                        VotePill(vote: .down, count: reply.downvotes, selected: reply.myVote == .down) { onVote(.down) }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.top, 12)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onProfileClick) {
                Text(reply.author.displayName)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            if reply.isOwn { HydraTag(String(localized: "You", bundle: #bundle)) }
            Text(formatRelativeTime(reply.createdAt))
                .font(HydraFont.labelMedium.weight(.regular))
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if onDelete != nil || onReport != nil {
                Menu {
                    if let onReport {
                        Button(action: onReport) { Label(String(localized: "Report reply", bundle: #bundle), hydraIcon: .flag) }
                    }
                    if let onDelete {
                        Button(role: .destructive, action: onDelete) { Label(String(localized: "Delete reply", bundle: #bundle), hydraIcon: .trash) }
                    }
                } label: {
                    Label(String(localized: "Reply options", bundle: #bundle), hydraIcon: .moreVertical)
                }
                .menuStyle(.button)
                .hydraIconButton(.plain, size: .small)
            }
        }
        .frame(minHeight: 32)
    }
}

/// Outlined count button under the review and each reply; the selected vote is filled.
private struct VotePill: View {
    let vote: Vote
    let count: Int
    let selected: Bool
    let action: @MainActor () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        let icon: HydraIcon = switch vote {
        case .up: selected ? .thumbsUpFilled : .thumbsUp
        case .down: selected ? .thumbsDownFilled : .thumbsDown
        }
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                HydraIconImage(icon).font(.system(size: 14, weight: .medium))
                Text("\(count)").font(HydraFont.labelLarge)
            }
            .foregroundStyle(selected ? Color.white : HydraColors.body)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(selected ? HydraColors.indicator : .clear, in: shape)
            .overlay(shape.strokeBorder(selected ? Color.white : HydraColors.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voteLabel)
        .accessibilityValue(selected ? String(localized: "Voted", bundle: #bundle) : String(localized: "Not voted", bundle: #bundle))
    }

    private var voteLabel: String {
        vote == .up
            ? String(localized: "Upvote, \(count) votes", bundle: #bundle)
            : String(localized: "Downvote, \(count) votes", bundle: #bundle)
    }
}

// MARK: - Composer

/// Docked above the keyboard, in glass like the chat composer. Guests get a sign-in link; players
/// under an hour get desktop's playtime reason inline. Otherwise a field that grows to five lines,
/// with Clear while there's text and Send once there's something to post.
private struct ReplyBar: View {
    let draft: ReplyDraft
    let signedIn: Bool
    let canReply: Bool
    let focused: FocusState<Bool>.Binding
    let onSignIn: @MainActor () -> Void
    let onTextChange: @MainActor (String) -> Void
    let onCancel: @MainActor () -> Void
    let onSubmit: @MainActor () -> Void

    @ScaledMetric(relativeTo: .body) private var sendSize: CGFloat = 36

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            if !signedIn {
                HStack(spacing: 8) {
                    Text("Sign in to reply", bundle: #bundle)
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Sign in", bundle: #bundle), action: onSignIn)
                        .hydraButton(.text(color: HydraColors.muted), size: .regular)
                }
                .padding(.leading, 20)
                .padding(.trailing, 8)
                .frame(minHeight: 48)
                .hydraGlass(in: Capsule(), interactive: false)
            } else if !canReply {
                HStack(spacing: 10) {
                    HydraIconImage(.clock)
                        .font(.system(size: 14))
                        .foregroundStyle(HydraColors.secondary)
                        .accessibilityHidden(true)
                    Text("Play for \(ReviewThreadViewModel.replyMinPlaytimeMinutes / 60) hours to add a comment on a review for this game", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .hydraGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false)
                .accessibilityElement(children: .combine)
            } else {
                composer
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var composer: some View {
        let showSend = draft.canSubmit || draft.isSubmitting
        return HStack(alignment: .bottom, spacing: 4) {
            TextField(
                String(localized: "Write a reply…", bundle: #bundle),
                text: Binding(get: { draft.text }, set: { onTextChange($0) }),
                prompt: Text("Write a reply…", bundle: #bundle).foregroundStyle(HydraColors.placeholder),
                axis: .vertical
            )
            .font(HydraFont.body)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .lineLimit(1...5)
            .textInputAutocapitalization(.sentences)
            .focused(focused)
            .disabled(draft.isSubmitting)
            .padding(.vertical, 12)
            if !draft.text.isEmpty && !draft.isSubmitting {
                Button(action: onCancel) {
                    Label(String(localized: "Cancel", bundle: #bundle), hydraIcon: .close)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HydraColors.secondary)
                        .frame(width: 32, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if showSend {
                sendButton
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, showSend ? 0 : 6)
        .frame(minHeight: 48)
        .hydraGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false)
        .hydraAnimation(HydraMotion.morph, value: showSend)
    }

    private var sendButton: some View {
        Button {
            focused.wrappedValue = false
            onSubmit()
        } label: {
            Group {
                if draft.isSubmitting {
                    ProgressView().tint(HydraColors.background)
                } else {
                    Image(systemName: "arrow.up").font(.body.weight(.bold))
                }
            }
            .foregroundStyle(HydraColors.background)
            .frame(width: sendSize, height: sendSize)
            .background(HydraColors.muted, in: .circle)
            .padding([.vertical, .trailing], 6)
            .padding(.leading, 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(draft.isSubmitting)
        .accessibilityLabel(String(localized: "Reply", bundle: #bundle))
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Thread") {
    NavigationStack {
        ReviewThreadContent(
            model: SubpagePreviews.threadModel(),
            onProfileClick: { _ in },
            onVoteReview: { _ in },
            onVoteReply: { _, _ in },
            onReport: { _ in },
            onSignIn: {}
        )
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
    .preferredColorScheme(.dark)
}

#Preview("Thread · guest") {
    NavigationStack {
        ReviewThreadContent(
            model: SubpagePreviews.threadModel(),
            onProfileClick: { _ in },
            onVoteReview: { _ in },
            onVoteReply: { _, _ in },
            onReport: { _ in },
            onSignIn: {}
        )
    }
    .environment(\.account, .signedOut)
    .preferredColorScheme(.dark)
}
#endif
