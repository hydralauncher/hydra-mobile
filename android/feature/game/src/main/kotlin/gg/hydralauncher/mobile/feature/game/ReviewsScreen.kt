package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ReviewActions
import gg.hydralauncher.mobile.core.ui.ReviewActionsHost
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.formatRating
import gg.hydralauncher.mobile.core.ui.rememberReviewActions
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import kotlinx.coroutines.launch

/** Items before the list end at which the next page starts loading. */
private const val PREFETCH_DISTANCE = 4
private const val TABS_INDEX = 2

@Composable
internal fun ReviewsScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    viewModel: ReviewsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val submittedMessage = stringResource(R.string.game_review_submitted)
    val submitFailedMessage = stringResource(R.string.game_review_submit_failed)
    val refreshFailedMessage = stringResource(R.string.game_reviews_failed)
    val haptics = rememberHydraHaptics()
    LaunchedEffect(viewModel) {
        viewModel.reviewResults.collect { posted ->
            if (posted) haptics.success() else haptics.error()
            snackbar.showSnackbar(if (posted) submittedMessage else submitFailedMessage, duration = SnackbarDuration.Short)
        }
    }
    LaunchedEffect(viewModel) {
        viewModel.refreshFailures.collect { snackbar.showSnackbar(refreshFailedMessage, duration = SnackbarDuration.Short) }
    }
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    val signInToReview = stringResource(R.string.game_sign_in_to_review)

    val reviewActions = rememberReviewActions(onVote = viewModel::voteReview, onDelete = viewModel::deleteReview, onReport = viewModel::reportReview)
    ReviewActionsHost(reviewActions)
    LaunchedEffect(account.signedIn) { viewModel.loadReviewed(account.signedIn) }
    ReviewsContent(
        uiState = uiState,
        reviewActions = reviewActions,
        onBack = onBack,
        onRetry = viewModel::retry,
        onRetryPage = viewModel::retryPage,
        isRefreshing = refreshing,
        onRefresh = viewModel::pullToRefresh,
        onLoadMore = viewModel::loadMore,
        onSortChange = viewModel::setSort,
        onProfileClick = onProfileClick,
        onReviewClick = { reviewId -> onReviewClick(viewModel.gameId, reviewId) },
        onWriteReview = { score ->
            if (account.signedIn) {
                viewModel.openReview()
                viewModel.setReviewScore(score)
            } else {
                promptSignIn(signInToReview)
            }
        },
        onReviewScoreChange = viewModel::setReviewScore,
        onReviewTextChange = viewModel::setReviewText,
        onSubmitReview = viewModel::submitReview,
        onDismissReview = viewModel::dismissReview,
    )
}

@Composable
internal fun ReviewsContent(
    uiState: ReviewsUiState,
    reviewActions: ReviewActions,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onRetryPage: () -> Unit,
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    onLoadMore: () -> Unit,
    onSortChange: (ReviewSort) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onReviewClick: (reviewId: String) -> Unit,
    onWriteReview: (score: Int) -> Unit,
    onReviewScoreChange: (Int) -> Unit,
    onReviewTextChange: (String) -> Unit,
    onSubmitReview: () -> Unit,
    onDismissReview: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val title = stringResource(R.string.game_reviews)
    val signedIn = LocalAccountAccess.current.signedIn
    Box(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        when (uiState) {
            ReviewsUiState.Loading -> {
                SubpageLoading()
                GameTopBar(title = "", onBack = onBack)
            }

            ReviewsUiState.AdultContentHidden -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    AdultContentHiddenState(stringResource(R.string.game_back), onBack)
                }
                GameTopBar(title = "", onBack = onBack)
            }

            ReviewsUiState.NotFound, ReviewsUiState.Error -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    if (uiState == ReviewsUiState.NotFound) {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.game_not_found),
                            message = stringResource(R.string.game_not_found_message),
                        )
                    } else {
                        EmptyState(
                            icon = HydraIcons.Info,
                            title = stringResource(R.string.game_error),
                            message = stringResource(R.string.game_error_message),
                            action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
                        )
                    }
                }
                GameTopBar(title = "", onBack = onBack)
            }

            is ReviewsUiState.Success -> {
                val listState = rememberLazyListState()
                val bar = rememberHeroBarState(listState, HydraTopBar.Height)
                val feed = uiState.feed

                LaunchedEffect(listState) {
                    snapshotFlow {
                        val info = listState.layoutInfo
                        (info.visibleItemsInfo.lastOrNull()?.index ?: 0) to info.totalItemsCount
                    }.collect { (last, total) ->
                        if (total > 0 && last >= total - PREFETCH_DISTANCE) onLoadMore()
                    }
                }
                // A new sort starts from its first page; bring the tabs back into view if the list was deep.
                var shownSort by rememberSaveable { mutableStateOf(feed.sort) }
                LaunchedEffect(feed.sort) {
                    if (feed.sort == shownSort) return@LaunchedEffect
                    shownSort = feed.sort
                    if (listState.firstVisibleItemIndex > TABS_INDEX) listState.scrollToItem(TABS_INDEX - 1)
                }

                HydraPullToRefreshBox(
                    isRefreshing = isRefreshing,
                    onRefresh = onRefresh,
                    modifier = Modifier.fillMaxSize(),
                    indicatorModifier = Modifier.statusBarsPadding().padding(top = HydraTopBar.Height),
                ) {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier.fillMaxSize(),
                        // Drawn over the bottom bar, so it clears the system navigation bar itself.
                        contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
                    ) {
                        item(key = "hero") {
                            SubpageHero(uiState.game, overline = uiState.recompilationName?.let { "$title · $it" } ?: title, bar = bar)
                        }
                        val reviewKnown = !signedIn || uiState.hasReviewed != null
                        val canWrite = reviewKnown && uiState.hasReviewed != true && feed.reviews.none { it.isOwn }
                        val locked = canWrite && signedIn && !hasReviewPlaytime(uiState.playtimeMinutes)
                        if (uiState.summary.count > 0) {
                            item(key = "summary") {
                                Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp)) {
                                    SummaryCard(uiState.summary, framed = false)
                                }
                            }
                        }
                        if (canWrite && !locked) {
                            item(key = "rate") {
                                RatePrompt(onRate = onWriteReview, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp))
                            }
                        }
                        if (locked) {
                            item(key = "locked") { ReviewLockedNotice(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) }
                        }
                        item(key = "tabs") {
                            SortTabs(feed.sort, onSortChange, Modifier.padding(top = 16.dp, bottom = 8.dp))
                        }
                        when {
                            feed.reviews.isEmpty() && feed.status == FeedStatus.Loading -> item(key = "first-page") {
                                PageSpinner(Modifier.padding(top = 32.dp))
                            }

                            feed.reviews.isEmpty() && feed.status == FeedStatus.Error -> item(key = "first-page-error") {
                                EmptyState(
                                    icon = HydraIcons.Info,
                                    title = stringResource(R.string.game_reviews_failed),
                                    message = stringResource(R.string.game_error_message),
                                    action = { HydraButton(stringResource(R.string.game_retry), onRetryPage) },
                                )
                            }

                            feed.reviews.isEmpty() -> item(key = "empty") {
                                EmptyState(
                                    icon = HydraIcons.Message,
                                    title = stringResource(R.string.game_no_reviews),
                                    message = stringResource(R.string.game_no_reviews_message),
                                )
                            }

                            else -> {
                                items(feed.reviews, key = { it.id }) { review ->
                                    ReviewCard(
                                        review = review,
                                        header = ReviewHeader.Author,
                                        onHeaderClick = { onProfileClick(review.author) },
                                        onClick = { onReviewClick(review.id) },
                                        onVote = reviewActions.voteOn(review),
                                        onDelete = reviewActions.deleteOf(review),
                                        onReport = reviewActions.reportOf(review),
                                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                                    )
                                }
                                when (feed.status) {
                                    FeedStatus.Loading -> item(key = "next-page") { PageSpinner() }
                                    FeedStatus.Error -> item(key = "next-page-error") { PageError(onRetryPage) }
                                    FeedStatus.Idle -> Unit
                                }
                            }
                        }
                    }
                }
                SubpageTopBar(title, bar, onBack)
                if (uiState.draft.isOpen) {
                    ReviewSheet(
                        gameTitle = uiState.game.title,
                        draft = uiState.draft,
                        onScoreChange = onReviewScoreChange,
                        onTextChange = onReviewTextChange,
                        onSubmit = onSubmitReview,
                        onDismiss = onDismissReview,
                    )
                }
            }
        }
    }
}

/**
 * Most voted, Newest and Score. Tapping the selected Newest or Score tab again flips its
 * direction (Oldest, lowest score first), shown by the arrow.
 */
@Composable
private fun SortTabs(sort: ReviewSort, onSortChange: (ReviewSort) -> Unit, modifier: Modifier = Modifier) {
    val selectedIndex = when (sort) {
        ReviewSort.MostVoted -> 0
        ReviewSort.Newest, ReviewSort.Oldest -> 1
        ReviewSort.HighestScore, ReviewSort.LowestScore -> 2
    }
    val dateLabel = stringResource(if (sort == ReviewSort.Oldest) R.string.game_sort_oldest else R.string.game_sort_newest)
    val tabs = listOf(
        HydraTab(stringResource(R.string.game_sort_most_voted)),
        HydraTab(
            label = dateLabel,
            icon = HydraIcons.ArrowDown,
            iconRotation = if (sort == ReviewSort.Oldest) 180f else 0f,
            contentDescription = if (selectedIndex == 1) {
                stringResource(
                    R.string.reviews_sort_flip,
                    dateLabel,
                    stringResource(if (sort == ReviewSort.Oldest) R.string.game_sort_newest else R.string.game_sort_oldest),
                )
            } else {
                null
            },
        ),
        HydraTab(
            label = stringResource(R.string.reviews_sort_score),
            icon = HydraIcons.ArrowDown,
            iconRotation = if (sort == ReviewSort.LowestScore) 180f else 0f,
            contentDescription = if (selectedIndex == 2) {
                stringResource(
                    R.string.reviews_sort_flip,
                    stringResource(if (sort == ReviewSort.LowestScore) R.string.game_sort_lowest else R.string.game_sort_highest),
                    stringResource(if (sort == ReviewSort.LowestScore) R.string.game_sort_highest else R.string.game_sort_lowest),
                )
            } else {
                stringResource(R.string.game_sort_highest)
            },
        ),
    )
    HydraTabRow(
        tabs = tabs,
        selectedIndex = selectedIndex,
        onSelect = { index ->
            val next = when (index) {
                0 -> ReviewSort.MostVoted
                1 -> if (sort == ReviewSort.Newest) ReviewSort.Oldest else ReviewSort.Newest
                else -> if (sort == ReviewSort.HighestScore) ReviewSort.LowestScore else ReviewSort.HighestScore
            }
            onSortChange(next)
        },
        modifier = modifier,
    )
}

@Composable
internal fun PageSpinner(modifier: Modifier = Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .height(64.dp),
        contentAlignment = Alignment.Center,
    ) {
        CircularProgressIndicator(
            color = HydraColors.Muted,
            trackColor = HydraColors.BorderStrong,
            strokeWidth = 2.dp,
            modifier = Modifier.size(20.dp),
        )
    }
}

@Composable
private fun PageError(onRetry: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .height(64.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.reviews_page_failed),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
        )
        HydraTextButton(text = stringResource(R.string.game_retry), onClick = onRetry, color = HydraColors.Muted)
    }
}
