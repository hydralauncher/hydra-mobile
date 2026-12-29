import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's ReviewsScreen.kt (ReviewsContent and its parts).

/// Reviews before the list end at which the next page starts loading.
private let prefetchDistance = 4

struct ReviewsContent: View {
    let model: ReviewsViewModel
    let reviewActions: ReviewActions
    let onRefresh: @MainActor () async -> Void
    let onProfileClick: @MainActor (UserSummary) -> Void
    let onReviewClick: @MainActor (_ reviewId: String) -> Void
    let onWriteReview: @MainActor (_ score: Int) -> Void
    let onSubmitReview: @MainActor () -> Void

    @Environment(\.account) private var account
    @State private var bar = HeroBarState()
    @State private var position = ScrollPosition()
    /// Whether the sort tabs are on screen; a new sort scrolls them back when the list was deep.
    @State private var tabsVisible = true

    var body: some View {
        let state = model.uiState
        Group {
            switch state {
            case .loading:
                SubpageLoading()
            case .adultContentHidden:
                AdultContentHiddenState()
            case .notFound, .error:
                SubpageGameError(notFound: state == .notFound, onRetry: model.retry)
            case let .success(page):
                list(page)
                    .reviewSheet(gameTitle: page.game.title, composer: model.composer, onSubmit: onSubmitReview)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .subpageNavigation(title: String(localized: "Reviews", bundle: #bundle), bar: state.isSuccess ? bar : nil)
    }

    private func list(_ page: ReviewsPage) -> some View {
        let feed = page.feed
        let signedIn = account.signedIn
        let reviewKnown = !signedIn || page.hasReviewed != nil
        let canWrite = reviewKnown && page.hasReviewed != true && !feed.reviews.contains { $0.isOwn }
        let locked = canWrite && signedIn && !hasReviewPlaytime(page.playtimeMinutes)
        let overline = page.recompilationName.map { String(localized: "Reviews · \($0)", bundle: #bundle) } ?? String(localized: "Reviews", bundle: #bundle)
        return SubpageScroll(bar: $bar, position: $position) {
            SubpageHero(game: page.game, overline: overline, bar: bar)
        } content: {
            if page.summary.count > 0 {
                SummaryCard(summary: page.summary, framed: false)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }
            if canWrite && !locked {
                RatePrompt(onRate: onWriteReview)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
            }
            if locked {
                ReviewLockedNotice()
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
            }
            SortTabs(sort: feed.sort, onSortChange: model.setSort)
                .padding(.top, 16)
                .padding(.bottom, 8)
                .id(ReviewsScrollID.tabs)
                .onScrollVisibilityChange(threshold: 0.01) { tabsVisible = $0 }
            feedContent(feed)
        }
        .refreshable { await onRefresh() }
        .onChange(of: feed.sort) {
            if !tabsVisible { position.scrollTo(id: ReviewsScrollID.tabs, anchor: .top) }
        }
        #if DEBUG
        .task(id: feed.reviews.count) {
            if debugOpens("reviews.scrolled"), feed.reviews.count > 1 { position.scrollTo(y: 520) }
        }
        #endif
    }

    @ViewBuilder
    private func feedContent(_ feed: ReviewFeed) -> some View {
        if feed.reviews.isEmpty {
            switch feed.status {
            case .loading:
                PageSpinner().padding(.top, 32)
            case .error:
                EmptyState(icon: .info, title: String(localized: "Couldn't load reviews", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button(String(localized: "Retry", bundle: #bundle), action: model.retryPage).hydraButton(.primary)
                }
            case .idle:
                EmptyState(icon: .message, title: String(localized: "No reviews yet", bundle: #bundle), message: String(localized: "Be the first to review this game.", bundle: #bundle))
            }
        } else {
            ForEach(Array(feed.reviews.enumerated()), id: \.element.id) { index, review in
                ReviewCard(
                    review: review,
                    header: .author,
                    onHeaderClick: { onProfileClick(review.author) },
                    onClick: { onReviewClick(review.id) },
                    onVote: reviewActions.voteOn(review),
                    onDelete: reviewActions.deleteOf(review),
                    onReport: reviewActions.reportOf(review)
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .onAppear {
                    if index >= feed.reviews.count - prefetchDistance { model.loadMore() }
                }
            }
            switch feed.status {
            case .loading: PageSpinner()
            case .error: PageError(message: String(localized: "Couldn't load more reviews", bundle: #bundle), onRetry: model.retryPage)
            case .idle: EmptyView()
            }
        }
    }
}

private enum ReviewsScrollID: Hashable {
    case tabs
}

private extension ReviewsUiState {
    var isSuccess: Bool {
        if case .success = self { true } else { false }
    }
}

/// Most voted, Newest and Score. Tapping the selected Newest or Score tab again flips its
/// direction (Oldest, lowest score first), shown by the arrow.
private struct SortTabs: View {
    let sort: ReviewSort
    let onSortChange: @MainActor (ReviewSort) -> Void

    var body: some View {
        let selectedIndex = switch sort {
        case .mostVoted: 0
        case .newest, .oldest: 1
        case .highestScore, .lowestScore: 2
        }
        let newest = String(localized: "Newest", bundle: #bundle)
        let oldest = String(localized: "Oldest", bundle: #bundle)
        let highest = String(localized: "Highest score", bundle: #bundle)
        let lowest = String(localized: "Lowest score", bundle: #bundle)
        let dateLabel = sort == .oldest ? oldest : newest
        let arrow = HydraIcon.arrowDown.systemName
        let tabs = [
            HydraTab(String(localized: "Most voted", bundle: #bundle)),
            HydraTab(
                dateLabel,
                systemImage: arrow,
                iconRotation: sort == .oldest ? .degrees(180) : .zero,
                accessibilityLabel: selectedIndex == 1 ? sortFlip(dateLabel, sort == .oldest ? newest : oldest) : nil
            ),
            HydraTab(
                String(localized: "Score", bundle: #bundle),
                systemImage: arrow,
                iconRotation: sort == .lowestScore ? .degrees(180) : .zero,
                accessibilityLabel: selectedIndex == 2
                    ? sortFlip(sort == .lowestScore ? lowest : highest, sort == .lowestScore ? highest : lowest)
                    : highest
            ),
        ]
        HydraTabRow(tabs: tabs, selectedIndex: selectedIndex) { index in
            let next: ReviewSort = switch index {
            case 0: .mostVoted
            case 1: sort == .newest ? .oldest : .newest
            default: sort == .highestScore ? .lowestScore : .highestScore
            }
            onSortChange(next)
        }
    }

    private func sortFlip(_ current: String, _ next: String) -> String {
        String(localized: "\(current). Tap again for \(next)", bundle: #bundle)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Reviews") {
    let model = SubpagePreviews.reviewsModel()
    NavigationStack {
        ReviewsContent(
            model: model,
            reviewActions: ReviewActions(onVote: { _, _ in true }, onDelete: { _ in true }, onReport: { _, _, _ in .sent }),
            onRefresh: {},
            onProfileClick: { _ in },
            onReviewClick: { _ in },
            onWriteReview: { model.openReview(score: $0) },
            onSubmitReview: {}
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Reviews · none yet") {
    let model = SubpagePreviews.reviewsModel(reviews: [])
    NavigationStack {
        ReviewsContent(
            model: model,
            reviewActions: ReviewActions(onVote: { _, _ in true }, onDelete: { _ in true }, onReport: { _, _, _ in .sent }),
            onRefresh: {},
            onProfileClick: { _ in },
            onReviewClick: { _ in },
            onWriteReview: { model.openReview(score: $0) },
            onSubmitReview: {}
        )
    }
    .preferredColorScheme(.dark)
}
#endif
