package gg.hydralauncher.mobile.feature.game

import android.os.Build
import android.text.format.DateUtils
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.CloudNote
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraFavoriteButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.MinCoverWidth
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.StatusBadge
import gg.hydralauncher.mobile.core.designsystem.component.WideLayoutMinWidth
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rowItemWidth
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.GameRegion
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.SystemRequirements
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ClassicsArt
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.MatureGameDialog
import gg.hydralauncher.mobile.core.ui.ReviewActions
import gg.hydralauncher.mobile.core.ui.ReviewActionsHost
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.RowPageButtons
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import gg.hydralauncher.mobile.core.ui.formatCompact
import gg.hydralauncher.mobile.core.ui.formatPercent
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRating
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.matureCover
import gg.hydralauncher.mobile.core.ui.rememberReviewActions
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import kotlinx.coroutines.launch
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.unit.toSize
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.animation.core.animateFloatAsState
import gg.hydralauncher.mobile.core.model.GameMedia
import androidx.compose.ui.semantics.contentDescription

private val HeroHeight = 280.dp

/** Scroll at which the hero is under the top bar: the artwork has faded out and the bar turns solid. */
private val HeroCollapse = HeroHeight - 96.dp
private val HeroLogoHeight = 96.dp

/** Where the logo starts in the list; it fades out as it slides under the top bar. */
private val HeroLogoTop = HeroHeight - 8.dp - HeroLogoHeight

/** Where the title starts in the list: below the hero and [GameTitle]'s top padding. */
private val TitleTop = HeroHeight + 12.dp

/** Space between the review balloon and the system navigation bar. */
private val PromptBottomGap = 16.dp
private val TitleRise = 8.dp
private val LibraryLineHeight = 48.dp
private val ManualPillFill = Color(0xFF1F1F1F)
private val ManualPillBorder = Color(0xFF333333)
private val SimilarCoverWidth = 112.dp
private const val PREVIEW_ACHIEVEMENTS = 4
private const val PREVIEW_REVIEWS = 3
internal val SectionGap = 24.dp
private val HeroAlignment = BiasAlignment(0f, -0.4f)

@Composable
internal fun GameScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onAchievementsClick: (gameId: String) -> Unit,
    onReviewsClick: (gameId: String) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (gameId: String, title: String, mine: Boolean) -> Unit,
    onRankingClick: (gameId: String, title: String, coverUrl: String?, period: LeaderboardPeriod, scope: LeaderboardScope, metricId: String) -> Unit,
    onRecompilationClick: (objectId: String, slug: String) -> Unit,
    gameMenu: @Composable (gameId: String, open: Boolean, onOpened: () -> Unit) -> Unit,
    onNextSuggestion: (gameId: String) -> Unit = {},
    viewModel: GameViewModel = hiltViewModel(),
    rankingViewModel: GameRankingViewModel = hiltViewModel(),
    recompilationsViewModel: GameRecompilationsViewModel = hiltViewModel(),
) {
    val recompilations by recompilationsViewModel.recompilations.collectAsStateWithLifecycle()
    val ranking by rankingViewModel.uiState.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val screenshots by viewModel.screenshots.collectAsStateWithLifecycle()
    val unmetered by viewModel.unmetered.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()

    val addedMessage = stringResource(R.string.game_added_snackbar)
    val addFailedMessage = stringResource(R.string.game_add_failed)
    val offlineMessage = stringResource(R.string.game_offline)
    val undoLabel = stringResource(R.string.game_undo)
    val submittedMessage = stringResource(R.string.game_review_submitted)
    val submitFailedMessage = stringResource(R.string.game_review_submit_failed)
    val haptics = rememberHydraHaptics()
    LaunchedEffect(viewModel) {
        viewModel.reviewResults.collect { posted ->
            if (posted) haptics.success() else haptics.error()
            snackbar.showSnackbar(if (posted) submittedMessage else submitFailedMessage)
        }
    }
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    val signInToAdd = stringResource(R.string.game_sign_in_to_add)
    val signInToFavorite = stringResource(R.string.game_sign_in_to_favorite)
    val signInToReview = stringResource(R.string.game_sign_in_to_review)

    val heroUrl = (uiState as? GameUiState.Success)?.details?.game?.heroUrl
    val accent = rememberArtworkAccent(heroUrl)

    fun showSnackbar(message: String, undo: (() -> Unit)? = null) {
        scope.launch {
            val result = snackbar.showSnackbar(
                message = message,
                actionLabel = if (undo != null) undoLabel else null,
                duration = SnackbarDuration.Short,
            )
            if (result == SnackbarResult.ActionPerformed) undo?.invoke()
        }
    }
    LaunchedEffect(viewModel) {
        viewModel.addResults.collect { result ->
            if (result == AddResult.Failed) haptics.error() else haptics.success()
            when (result) {
                AddResult.Added -> showSnackbar(addedMessage, undo = viewModel::undoAdd)
                AddResult.Restored -> showSnackbar(addedMessage)
                AddResult.Failed -> showSnackbar(addFailedMessage)
            }
        }
    }

    val reviewActions = rememberReviewActions(onVote = viewModel::voteReview, onDelete = viewModel::deleteReview, onReport = viewModel::reportReview)
    ReviewActionsHost(reviewActions)
    val hasReviewed by viewModel.hasReviewed.collectAsStateWithLifecycle()
    LifecycleResumeEffect(account.signedIn) {
        viewModel.loadReviewed(account.signedIn)
        onPauseOrDispose {}
    }
    val promptDismissedAt by viewModel.reviewPromptDismissedAt.collectAsStateWithLifecycle()
    val details = (uiState as? GameUiState.Success)?.details
    val reviewGate = details
        ?.let { reviewGateOf(it, account.signedIn, hasReviewed, promptDismissedAt) }
        ?: ReviewGate()
    var menuOpen by remember { mutableStateOf(false) }
    val showReviewPrompt = details != null && reviewGate.showPrompt && details.reviews.none { it.isOwn }
    val rate: (Int) -> Unit = { score -> if (account.signedIn) viewModel.openReview(score) else promptSignIn(signInToReview) }
    // The page scrolls its end clear of the balloon.
    var promptHeightPx by remember { mutableIntStateOf(0) }
    val promptOverlap = with(LocalDensity.current) { promptHeightPx.toDp() } + PromptBottomGap
    Box(Modifier.fillMaxSize()) {
        GameContent(
            uiState = uiState,
            accent = accent,
            reviewActions = reviewActions,
            screenshots = screenshots,
            unmetered = unmetered,
            onScreenshotClick = onScreenshotClick,
            onScreenshotsClick = { title, mine -> onScreenshotsClick(viewModel.gameId, title, mine) },
            recompilationsSection = if (recompilations.isNotEmpty()) {
                { GameRecompilationsSection(recompilations, onClick = { onRecompilationClick(it.objectId, it.slug) }) }
            } else {
                null
            },
            rankingSection = if (ranking.visible) {
                { game ->
                    GameRankingSection(
                        state = ranking,
                        onPeriod = rankingViewModel::setPeriod,
                        onScope = rankingViewModel::setScope,
                        onRetry = rankingViewModel::retry,
                        onMetric = rankingViewModel::selectMetric,
                        onProfileClick = { onProfileClick(it.toSummary()) },
                        onViewFull = {
                            val metricId = (ranking.board as? GameRankingBoard.Ready)?.metric?.id ?: rankingViewModel.metricId
                            onRankingClick(rankingViewModel.gameId, game.title, game.coverUrl, ranking.period, ranking.scope, metricId)
                        },
                    )
                }
            } else {
                null
            },
            onBack = onBack,
            onRetry = {
                viewModel.retry()
                recompilationsViewModel.retry()
            },
            onGameClick = onGameClick,
            onAddToLibrary = {
                if (!account.signedIn) {
                    promptSignIn(signInToAdd)
                } else if (viewModel.isOffline) {
                    showSnackbar(offlineMessage)
                } else {
                    viewModel.addToLibrary()
                }
            },
            onOptionsClick = { menuOpen = true },
            onToggleFavorite = { if (viewModel.isOffline) showSnackbar(offlineMessage) else viewModel.toggleFavorite() },
            // Favoriting a game that isn't in the library adds it first, so the heart always works.
            onAddAsFavorite = {
                if (!account.signedIn) {
                    promptSignIn(signInToFavorite)
                } else if (viewModel.isOffline) {
                    showSnackbar(offlineMessage)
                } else {
                    viewModel.addToLibrary(favorite = true)
                }
            },
            onProfileClick = onProfileClick,
            onSeeAllAchievements = { onAchievementsClick(viewModel.gameId) },
            onSeeAllReviews = { onReviewsClick(viewModel.gameId) },
            onReviewClick = { reviewId -> onReviewClick(viewModel.gameId, reviewId) },
            onRate = rate,
            onReviewScoreChange = viewModel::setReviewScore,
            onReviewTextChange = viewModel::setReviewText,
            onSubmitReview = viewModel::submitReview,
            onDismissReview = viewModel::dismissReview,
            reviewGate = reviewGate,
            bottomOverlap = if (showReviewPrompt) promptOverlap else 0.dp,
        )
        AnimatedVisibility(
            visible = showReviewPrompt,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(start = 12.dp, end = 12.dp, bottom = PromptBottomGap),
        ) {
            ReviewPromptBalloon(
                onLater = viewModel::dismissReviewPrompt,
                onYes = { rate(0) },
                modifier = Modifier.onSizeChanged { promptHeightPx = it.height },
            )
        }
        // The balloon takes the bottom while it shows.
        if (viewModel.fromSurprise && !showReviewPrompt) {
            HydraButton(
                text = stringResource(R.string.game_next_suggestion),
                onClick = { viewModel.takeSuggestion(onNextSuggestion) },
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Shuffle,
                height = 44.dp,
                containerColor = HydraColors.Background,
                modifier = Modifier.align(Alignment.BottomEnd).navigationBarsPadding().padding(16.dp),
            )
        }
        gameMenu(viewModel.gameId, menuOpen) { menuOpen = false }
    }
}

@Composable
internal fun GameContent(
    uiState: GameUiState,
    accent: AccentColors,
    reviewActions: ReviewActions,
    screenshots: GameScreenshotPreview?,
    unmetered: Boolean,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (title: String, mine: Boolean) -> Unit,
    rankingSection: (@Composable (game: Game) -> Unit)?,
    recompilationsSection: (@Composable () -> Unit)?,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onGameClick: (String) -> Unit,
    onAddToLibrary: () -> Unit,
    onOptionsClick: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAddAsFavorite: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onReviewClick: (reviewId: String) -> Unit,
    onRate: (Int) -> Unit,
    onReviewScoreChange: (Int) -> Unit,
    onReviewTextChange: (String) -> Unit,
    onSubmitReview: () -> Unit,
    onDismissReview: () -> Unit,
    modifier: Modifier = Modifier,
    reviewGate: ReviewGate = ReviewGate(),
    bottomOverlap: Dp = 0.dp,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        when (uiState) {
            GameUiState.Loading -> {
                GameLoading()
                GameTopBar(title = "", onBack = onBack)
            }

            GameUiState.NotFound -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    EmptyState(
                        icon = HydraIcons.Search,
                        title = stringResource(R.string.game_not_found),
                        message = stringResource(R.string.game_not_found_message),
                        action = {
                            HydraButton(stringResource(R.string.game_back), onBack, style = HydraButtonStyle.Outline)
                        },
                    )
                }
                GameTopBar(title = "", onBack = onBack)
            }

            GameUiState.Error -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.game_error),
                        message = stringResource(R.string.game_error_message),
                        action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
                    )
                }
                GameTopBar(title = "", onBack = onBack)
            }

            is GameUiState.Success -> {
                val listState = rememberLazyListState()
                val bar = rememberHeroBarState(listState, HydraTopBar.Height)
                var ratingOpen by rememberSaveable { mutableStateOf(false) }
                val display = LocalDisplayPreferences.current
                var matureRevealed by rememberSaveable(uiState.details.game.id) { mutableStateOf(false) }
                val matureBlocked = uiState.details.game.isAdultOnly && !display.disableMatureContentAlert && !matureRevealed
                Box(Modifier.fillMaxSize().matureCover(matureBlocked, radius = 20.dp, dim = 0.3f)) {
                    CompositionLocalProvider(LocalDisplayPreferences provides if (matureBlocked) display.copy(autoplayTrailers = TrailerAutoplay.Off) else display) {
                        GameDetailsList(
                            state = uiState,
                            accent = accent,
                            reviewActions = reviewActions,
                            screenshots = screenshots,
                            unmetered = unmetered,
                            onScreenshotClick = onScreenshotClick,
                            onScreenshotsClick = onScreenshotsClick,
                            rankingSection = rankingSection,
                            recompilationsSection = recompilationsSection,
                            listState = listState,
                            bar = bar,
                            onAddToLibrary = onAddToLibrary,
                            onProfileClick = onProfileClick,
                            onSeeAllAchievements = onSeeAllAchievements,
                            onSeeAllReviews = onSeeAllReviews,
                            onReviewClick = onReviewClick,
                            onRate = onRate,
                            reviewGate = reviewGate,
                            bottomOverlap = bottomOverlap,
                            onGameClick = onGameClick,
                            onRatingClick = { ratingOpen = true },
                        )
                    }
                }
                if (matureBlocked) {
                    MatureGameDialog(uiState.details.game.title, onContinue = { matureRevealed = true }, onGoBack = onBack)
                }
                val details = uiState.details
                val signedIn = LocalAccountAccess.current.signedIn
                GameTopBar(
                    title = details.game.title,
                    onBack = onBack,
                    fill = { bar.fill(HeroHeight) },
                    titleShown = { bar.title(TitleTop) },
                    classic = details.game.shop == LibraryGame.CLASSICS_SHOP && !display.hideClassicsBookmark,
                    action = { scrimAlpha ->
                        HydraFavoriteButton(
                            favorite = details.isFavorite,
                            contentDescription = stringResource(
                                if (details.isFavorite) R.string.game_favorite_remove else R.string.game_favorite_add,
                            ),
                            onClick = if (details.inLibrary) onToggleFavorite else onAddAsFavorite,
                            modifier = Modifier.padding(HydraTopBar.ButtonPadding),
                            enabled = signedIn,
                            size = HydraTopBar.ButtonSize,
                            iconSize = HydraTopBar.IconSize,
                            scrimAlpha = scrimAlpha,
                        )
                        if (details.inLibrary) {
                            HydraTopBarButton(
                                icon = HydraIcons.MoreVertical,
                                contentDescription = stringResource(R.string.game_options),
                                onClick = onOptionsClick,
                                style = HydraIconButtonStyle.Scrim,
                                scrimAlpha = scrimAlpha,
                            )
                        }
                    },
                )
                if (uiState.draft.isOpen) {
                    ReviewSheet(
                        gameTitle = uiState.details.game.title,
                        draft = uiState.draft,
                        onScoreChange = onReviewScoreChange,
                        onTextChange = onReviewTextChange,
                        onSubmit = onSubmitReview,
                        onDismiss = onDismissReview,
                    )
                }
                val pegi = uiState.details.game.pegi
                if (ratingOpen && pegi != null) {
                    PegiSheet(pegi, onDismiss = { ratingOpen = false })
                }
            }
        }
    }
}

@Composable
private fun GameDetailsList(
    state: GameUiState.Success,
    accent: AccentColors,
    reviewActions: ReviewActions,
    screenshots: GameScreenshotPreview?,
    unmetered: Boolean,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (title: String, mine: Boolean) -> Unit,
    rankingSection: (@Composable (game: Game) -> Unit)?,
    recompilationsSection: (@Composable () -> Unit)?,
    listState: androidx.compose.foundation.lazy.LazyListState,
    bar: HeroBarState,
    onAddToLibrary: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onReviewClick: (reviewId: String) -> Unit,
    onRate: (Int) -> Unit,
    onGameClick: (String) -> Unit,
    onRatingClick: () -> Unit,
    reviewGate: ReviewGate = ReviewGate(),
    bottomOverlap: Dp = 0.dp,
) {
    val details = state.details
    // The logo nearly always spells out the title, so the text title only stands in for a missing logo.
    var logoFailed by remember(details.game.logoUrl) { mutableStateOf(false) }
    val display = LocalDisplayPreferences.current
    val classic = details.game.shop == LibraryGame.CLASSICS_SHOP
    val classicsLayout = classic && !display.classicsUseHeroLayout
    var bookmarkPlayed by rememberSaveable(details.game.id) { mutableStateOf(false) }
    val bookmark: (@Composable () -> Unit)? = if (classic && !display.hideClassicsBookmark) {
        { ClassicsBookmark(played = bookmarkPlayed, onPlayed = { bookmarkPlayed = true }, modifier = Modifier.fillMaxSize()) }
    } else {
        null
    }
    var coverOpen by rememberSaveable(details.game.id) { mutableStateOf(false) }
    var coverOrigin by remember { mutableStateOf<Rect?>(null) }
    var coverLifted by remember { mutableStateOf(false) }
    if (coverOpen && classicsLayout) {
        ClassicsCoverViewer(
            game = details.game,
            screenshots = details.media
                .filter { it.type == GameMedia.Type.Screenshot }
                .map { it.thumbnailUrl.ifBlank { it.fullUrl } },
            origin = coverOrigin,
            onSourceHiddenChange = { coverLifted = it },
            onDismiss = { coverOpen = false },
        )
    }
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        // Drawn over the bottom bar, so it clears the system navigation bar itself.
        contentPadding = PaddingValues(bottom = 24.dp + bottomOverlap + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
    ) {
        item(key = "hero") {
            if (classicsLayout) {
                ClassicsHero(
                    game = details.game,
                    bar = bar,
                    bookmark = bookmark,
                    coverHidden = coverLifted,
                    onCoverClick = { coverOpen = true },
                    onCoverPlaced = { coverOrigin = it },
                )
            } else {
                GameHero(details.game, bar, onLogoError = { logoFailed = true }, bookmark = bookmark)
            }
        }
        item(key = "title") {
            GameTitle(
                game = details.game,
                showTitle = !classicsLayout && (details.game.logoUrl == null || logoFailed),
                inLibrary = details.inLibrary,
                accent = accent,
                onAddToLibrary = onAddToLibrary,
                playtimeMinutes = details.playtimeMinutes,
                lastPlayedAt = details.lastPlayedAt,
                manualPlaytime = details.manualPlaytime,
                stats = details.stats,
            )
        }
        if (details.media.isNotEmpty()) {
            item(key = "media") { MediaCarousel(details.media, unmetered, Modifier.padding(top = SectionGap)) }
        }
        if (details.achievementsTotal > 0) {
            item(key = "achievements") {
                AchievementsSection(
                    achievements = details.achievements,
                    total = details.achievementsTotal,
                    inLibrary = details.inLibrary,
                    showCloudNote = state.showCloudNote,
                    onSeeAll = onSeeAllAchievements,
                )
            }
        }
        val description = details.game.description?.takeIf { it.isNotBlank() }
        if (description != null || details.game.genres.isNotEmpty()) {
            item(key = "about") { AboutSection(description, details.game.genres) }
        }
        recompilationsSection?.let { section ->
            item(key = "recompilations") { section() }
        }
        rankingSection?.let { section ->
            item(key = "ranking") { section(details.game) }
        }
        screenshots?.let { preview ->
            item(key = "screenshots") {
                GameScreenshotsSection(
                    preview = preview,
                    onScreenshotClick = onScreenshotClick,
                    onSeeAll = { onScreenshotsClick(details.game.title, preview.mine) },
                )
            }
        }
        item(key = "reviews-header") {
            ReviewsHeader(
                summary = details.reviewSummary,
                onRate = onRate.takeIf { reviewGate.canRate && details.reviews.none { it.isOwn } },
                locked = reviewGate.locked && details.reviews.none { it.isOwn },
                modifier = Modifier.padding(top = SectionGap),
            )
        }
        if (details.reviews.isEmpty()) {
            item(key = "reviews-empty") {
                EmptyState(
                    icon = HydraIcons.Message,
                    title = stringResource(R.string.game_no_reviews),
                    message = stringResource(R.string.game_no_reviews_message),
                )
            }
        } else {
            items(details.reviews.take(PREVIEW_REVIEWS), key = { it.id }) { review ->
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
            item(key = "reviews-all") {
                val reviewCount = maxOf(details.reviewSummary.count, details.reviews.size)
                HydraButton(
                    text = pluralStringResource(R.plurals.game_see_all_reviews, reviewCount, reviewCount),
                    onClick = onSeeAllReviews,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 16.dp, end = 16.dp, top = 8.dp),
                )
            }
        }
        if (details.similar.isNotEmpty()) {
            item(key = "similar") { SimilarGamesSection(details.similar, onGameClick) }
        }
        if (details.languages.isNotEmpty()) {
            item(key = "languages") { LanguagesSection(details.languages) }
        }
        details.requirements?.let { requirements ->
            item(key = "requirements") { RequirementsSection(requirements) }
        }
        item(key = "details") { DetailsSection(details.game, onRatingClick, regions = details.regions) }
    }
}

/**
 * Back, title and an optional trailing [action] over the hero. [fill] is how solid the bar is and
 * [titleShown] how far its title has faded in, both 0 to 1 and read at draw time so they follow
 * the scroll; the scrim behind the buttons fades out as the bar fills in, and [action] gets that
 * scrim's alpha for its own button. A [classic] game's bar shows the rainbow strip along its
 * bottom once it is solid.
 */
@Composable
internal fun GameTopBar(
    title: String,
    onBack: () -> Unit,
    fill: () -> Float = { 0f },
    titleShown: () -> Float = { 0f },
    classic: Boolean = false,
    action: @Composable (scrimAlpha: () -> Float) -> Unit = {},
) {
    val buttonScrim = { 1f - fill() }
    Column(Modifier.fillMaxWidth()) {
        HydraTopBarRow(Modifier.drawBehind { drawRect(HydraColors.Background, alpha = fill()) }) {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.game_back),
                onClick = onBack,
                style = HydraIconButtonStyle.Scrim,
                scrimAlpha = buttonScrim,
            )
            Text(
                text = title,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .weight(1f)
                    .padding(horizontal = HydraTopBar.TitlePadding)
                    // Rises into place as the page's own title slides under the bar.
                    .graphicsLayer {
                        val shown = titleShown()
                        alpha = shown
                        translationY = (1f - shown) * TitleRise.toPx()
                    },
            )
            action(buttonScrim)
        }
        Box(Modifier.fillMaxWidth()) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(TopBarFade)
                    .drawBehind { drawRect(TopBarFadeBrush, alpha = fill()) },
            )
            if (classic) ClassicsStrip(fill = fill)
        }
    }
}

private val TopBarFade = 12.dp
private const val DescriptionCollapsedLines = 5
private val DescriptionFade = 24.dp
private val TopBarFadeBrush = Brush.verticalGradient(listOf(HydraColors.Background, Color.Transparent))

/**
 * Artwork pinned under the page, fading out as it scrolls; the logo scrolls with the content and
 * fades out as it slides under the top bar.
 */
@Composable
private fun GameHero(game: Game, bar: HeroBarState, onLogoError: () -> Unit, bookmark: (@Composable () -> Unit)?) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(bar::scrolled, HeroCollapse)) {
            NetworkImage(
                url = game.heroUrl,
                contentDescription = null,
                alignment = HeroAlignment,
                modifier = Modifier.fillMaxSize(),
            )
            // Status bar scrim stays with the artwork.
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.verticalGradient(0f to Color(0x8C151515), 0.3f to Color.Transparent)),
            )
            bookmark?.invoke()
        }
        // The bottom fade rides with the item, so the artwork always melts into the content.
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to HydraColors.Background)),
        )
        if (game.logoUrl != null) {
            AsyncImage(
                model = game.logoUrl,
                contentDescription = game.title,
                contentScale = ContentScale.Fit,
                alignment = Alignment.BottomStart,
                onError = { onLogoError() },
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(start = 16.dp, bottom = 8.dp)
                    .size(width = 200.dp, height = HeroLogoHeight)
                    .graphicsLayer { alpha = 1f - bar.slidUnder(HeroLogoTop, HeroLogoHeight) }
                    .semantics { heading() },
            )
        }
    }
}

@Composable
private fun ClassicsHero(
    game: Game,
    bar: HeroBarState,
    bookmark: (@Composable () -> Unit)?,
    coverHidden: Boolean,
    onCoverClick: () -> Unit,
    onCoverPlaced: (Rect) -> Unit,
) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(bar::scrolled, HeroCollapse)) {
            NetworkImage(
                url = game.coverUrl.takeIf { it.isNotBlank() },
                contentDescription = null,
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = 1.1f
                        scaleY = 1.1f
                    }
                    .blur(24.dp),
            )
            val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
            Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = if (blurs) 0.48f else 0.72f)))
            bookmark?.invoke()
        }
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.6f to Color.Transparent, 1f to HydraColors.Background)),
        )
        Row(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(start = 16.dp, end = 64.dp, top = 48.dp, bottom = 12.dp)
                .graphicsLayer { alpha = 1f - bar.slidUnder(HeroLogoTop, HeroLogoHeight) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            if (game.coverUrl.isNotBlank()) {
                val press = remember { MutableInteractionSource() }
                val pressed by press.collectIsPressedAsState()
                val pressScale by animateFloatAsState(if (pressed) 0.95f else 1f, label = "coverPress")
                val openLabel = stringResource(R.string.game_cover_open)
                ClassicsArt(
                    game.coverUrl,
                    Modifier
                        .size(width = 110.dp, height = 132.dp)
                        .onGloballyPositioned { onCoverPlaced(Rect(it.localToScreen(Offset.Zero), it.size.toSize())) }
                        .graphicsLayer {
                            // The cover viewer holds the art while it's out, so it's never in two places.
                            alpha = if (coverHidden) 0f else 1f
                            scaleX = pressScale
                            scaleY = pressScale
                        }
                        .semantics { contentDescription = openLabel }
                        .clickable(interactionSource = press, indication = null, role = Role.Button, onClick = onCoverClick),
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    game.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = HydraColors.Muted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.semantics { heading() },
                )
                val platform = classicsBadgeLabel(game.platform) ?: game.platform
                if (!platform.isNullOrBlank()) {
                    Box(
                        Modifier
                            .height(24.dp)
                            .background(Color.Black.copy(alpha = 0.24f), RoundedCornerShape(4.dp))
                            .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(4.dp))
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(platform, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1)
                    }
                }
            }
        }
    }
}

/**
 * The text title when there's no logo, then the byline, stats and one line: "Add to library", or
 * your playtime once the game is in the library. Both are as tall, so adding the game moves nothing.
 */
@Composable
private fun GameTitle(
    game: Game,
    showTitle: Boolean,
    inLibrary: Boolean,
    accent: AccentColors,
    onAddToLibrary: () -> Unit,
    playtimeMinutes: Int = 0,
    lastPlayedAt: Long? = null,
    manualPlaytime: Boolean = false,
    stats: GameStats? = null,
) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (showTitle) {
            Text(
                game.title,
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.semantics { heading() },
            )
        }
        if (game.byline.isNotEmpty()) {
            Text(
                game.byline,
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (stats != null) StatsLine(stats)
        Crossfade(inLibrary, label = "library") { owned ->
            if (owned) {
                PlaytimeLine(playtimeMinutes, lastPlayedAt, manualPlaytime, Modifier.fillMaxWidth().heightIn(min = LibraryLineHeight))
            } else {
                AddToLibraryButton(accent, enabled = !inLibrary, onClick = onAddToLibrary)
            }
        }
    }
}

@Composable
private fun StatsLine(stats: GameStats) {
    Row(
        modifier = Modifier.semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(HydraIcons.Players, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
        Text(
            stringResource(R.string.game_stat_players_inline, formatCompact(stats.activePlayers)),
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
            color = HydraColors.Secondary,
            maxLines = 1,
        )
        stats.rating?.let { rating ->
            Icon(HydraIcons.Star, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.padding(start = 6.dp).size(14.dp))
            Text(
                stringResource(R.string.game_stat_rating_inline, formatRating(rating)),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun PlaytimeLine(playtimeMinutes: Int, lastPlayedAt: Long?, manualPlaytime: Boolean, modifier: Modifier = Modifier) {
    val played = playtimeMinutes > 0
    val lastPlayed = lastPlayedAt?.takeIf { played }?.let {
        stringResource(R.string.game_last_played, formatRelativeTime(it, resolution = DateUtils.DAY_IN_MILLIS, inSentence = true))
    }
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(14.dp))
        Column(Modifier.weight(1f, fill = false)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    if (played) stringResource(R.string.game_played_for, formatPlaytime(playtimeMinutes)) else stringResource(R.string.game_not_played_yet),
                    style = MaterialTheme.typography.bodyMedium,
                    color = HydraColors.Body,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (manualPlaytime && played) ManualPlaytimePill()
            }
            if (lastPlayed != null) {
                Text(
                    lastPlayed,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun ManualPlaytimePill() {
    Box(
        Modifier
            .height(22.dp)
            .background(ManualPillFill, RoundedCornerShape(11.dp))
            .border(1.dp, ManualPillBorder, RoundedCornerShape(11.dp))
            .padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            stringResource(R.string.game_playtime_manual),
            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Medium),
            color = HydraColors.Secondary,
            maxLines = 1,
        )
    }
}

@Composable
private fun AddToLibraryButton(accent: AccentColors, enabled: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .heightIn(min = LibraryLineHeight)
            .clip(RoundedCornerShape(8.dp))
            .background(accent.container)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(HydraIcons.Plus, contentDescription = null, tint = accent.content, modifier = Modifier.size(16.dp))
        Text(
            stringResource(R.string.game_add_to_library),
            style = MaterialTheme.typography.labelLarge,
            color = accent.content,
            maxLines = 1,
        )
    }
}

/** The genres head the section, which keeps the top of the page to the logo and the library toggle. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AboutSection(description: String?, genres: List<String>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    var overflowing by remember { mutableStateOf(false) }
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(stringResource(R.string.game_about))
        Column(Modifier.padding(horizontal = 16.dp)) {
            if (genres.isNotEmpty()) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    genres.forEach { HydraTag(it) }
                }
            }
            if (description != null) {
                val fades = overflowing && !expanded
                Text(
                    text = description,
                    style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
                    color = HydraColors.Body,
                    maxLines = if (expanded) Int.MAX_VALUE else DescriptionCollapsedLines,
                    overflow = TextOverflow.Clip,
                    onTextLayout = { if (!expanded) overflowing = it.hasVisualOverflow },
                    modifier = Modifier
                        .padding(top = if (genres.isNotEmpty()) 10.dp else 0.dp)
                        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                        .drawWithContent {
                            drawContent()
                            if (fades) {
                                val fade = DescriptionFade.toPx()
                                drawRect(
                                    Brush.verticalGradient(listOf(Color.Black, Color.Transparent), startY = size.height - fade, endY = size.height),
                                    topLeft = Offset(0f, size.height - fade),
                                    blendMode = BlendMode.DstIn,
                                )
                            }
                        },
                )
                if (overflowing || expanded) {
                    HydraTextButton(
                        text = stringResource(if (expanded) R.string.game_show_less else R.string.game_read_more),
                        onClick = { expanded = !expanded },
                        color = HydraColors.Muted,
                        trailingIcon = if (expanded) HydraIcons.ChevronUp else HydraIcons.ChevronDown,
                        modifier = Modifier.offset(x = (-12).dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun AchievementsSection(
    achievements: List<Achievement>,
    total: Int,
    inLibrary: Boolean,
    showCloudNote: Boolean,
    onSeeAll: () -> Unit,
) {
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(
            title = stringResource(R.string.game_achievements),
            detail = pluralStringResource(R.plurals.game_achievements_count, total, total),
        )
        Column(Modifier.padding(horizontal = 16.dp)) {
            val unlocked = achievements.count { it.isUnlocked }
            val showHidden = LocalDisplayPreferences.current.showHiddenAchievementDescriptions
            Row(
                modifier = Modifier.padding(bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                HydraProgressBar(
                    progress = if (inLibrary && total > 0) unlocked.toFloat() / total else 0f,
                    modifier = Modifier.weight(1f),
                    trackColor = Color(0x14FFFFFF),
                )
                Text(
                    text = if (inLibrary) {
                        pluralStringResource(R.plurals.achievements_unlocked_of, total, unlocked, total)
                    } else if (LocalAccountAccess.current.signedIn) {
                        stringResource(R.string.game_achievements_track_hint)
                    } else {
                        stringResource(R.string.game_achievements_sign_in_hint)
                    },
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                )
            }
            if (showCloudNote) {
                CloudNote(stringResource(R.string.achievements_cloud_only), Modifier.padding(bottom = 8.dp))
            }
            // Latest unlocks first when owned; spoilers stay on the full page.
            achievements
                .filterNot { it.hidden && !it.isUnlocked && !showHidden }
                .let { visible -> if (inLibrary) visible.sortedByDescending { it.unlockedAt ?: Long.MIN_VALUE } else visible }
                .take(PREVIEW_ACHIEVEMENTS)
                .takeIf { it.isNotEmpty() }
                ?.let { preview ->
                    HydraCard(Modifier.fillMaxWidth()) {
                        preview.forEachIndexed { index, achievement ->
                            if (index > 0) HydraDivider()
                            AchievementRow(achievement, locked = inLibrary && !achievement.isUnlocked, unlocked = inLibrary && achievement.isUnlocked)
                        }
                    }
                }
            HydraButton(
                text = stringResource(R.string.game_see_all_achievements),
                onClick = onSeeAll,
                style = HydraButtonStyle.Outline,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp),
            )
        }
    }
}

@Composable
private fun AchievementRow(achievement: Achievement, locked: Boolean, unlocked: Boolean = false) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(64.dp)
            .padding(horizontal = 14.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(44.dp)) {
            AsyncImage(
                model = achievement.iconUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                colorFilter = if (locked) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.2f) }) else null,
                modifier = Modifier
                    .fillMaxSize()
                    .clip(RoundedCornerShape(4.dp))
                    .background(HydraColors.SurfaceLow)
                    .alpha(if (locked) 0.6f else 1f),
            )
            if (locked || unlocked) {
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .offset(x = 4.dp, y = 4.dp)
                        .size(18.dp)
                        .background(HydraColors.Background, RoundedCornerShape(4.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        if (locked) HydraIcons.Lock else HydraIcons.Check,
                        contentDescription = stringResource(if (locked) R.string.game_achievement_locked else R.string.game_achievement_unlocked),
                        tint = if (locked) HydraColors.Secondary else HydraColors.Muted,
                        modifier = Modifier.size(11.dp),
                    )
                }
            }
        }
        Column(Modifier.weight(1f)) {
            Text(achievement.name, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val secondary = achievement.rarityPercent?.let { stringResource(R.string.game_achievement_rarity, formatPercent(it)) }
                ?: achievement.description
            if (!secondary.isNullOrBlank()) {
                Text(
                    secondary,
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        when {
            achievement.isRare -> StatusBadge(
                text = stringResource(R.string.game_achievement_rare),
                tone = HydraColors.Warning,
            )
            achievement.rarityPercent == null && achievement.points != null -> StatusBadge(
                text = stringResource(R.string.game_achievement_points, achievement.points!!),
                tone = HydraColors.Muted,
                textColor = HydraColors.Body,
            )
        }
    }
}

@Composable
private fun DetailsSection(game: Game, onRatingClick: () -> Unit, regions: List<GameRegion> = emptyList()) {
    val regionNames = regions.map { stringResource(it.labelRes) }.joinToString(", ").takeIf { it.isNotEmpty() }
    val rows = listOf(
        // Classics only: the console this release is for.
        stringResource(R.string.game_platform) to game.platform,
        stringResource(R.string.game_regions) to regionNames,
        stringResource(R.string.game_developer) to game.developer,
        stringResource(R.string.game_publisher) to game.publisher,
        stringResource(R.string.game_release_date) to game.releaseDate,
    ).mapNotNull { (label, value) -> value?.takeIf { it.isNotBlank() }?.let { label to it } }
    if (rows.isEmpty() && game.pegi == null) return
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(stringResource(R.string.game_details))
        HydraCard(
            Modifier
                .padding(horizontal = 16.dp)
                .fillMaxWidth(),
        ) {
            rows.forEachIndexed { index, (label, value) ->
                if (index > 0) HydraDivider()
                Row(
                    Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(label, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                    Spacer(Modifier.weight(1f))
                    Text(value, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            game.pegi?.let { pegi ->
                if (rows.isNotEmpty()) HydraDivider()
                AgeRatingRow(pegi, onClick = onRatingClick)
            }
        }
    }
}

private val GameRegion.labelRes: Int
    get() = when (this) {
        GameRegion.Usa -> R.string.game_region_usa
        GameRegion.Europe -> R.string.game_region_europe
        GameRegion.Japan -> R.string.game_region_japan
        GameRegion.Korea -> R.string.game_region_korea
        GameRegion.Asia -> R.string.game_region_asia
    }

private enum class RequirementLevel { Minimum, Recommended }

@Composable
private fun RequirementsSection(requirements: SystemRequirements) {
    val levels = listOfNotNull(
        RequirementLevel.Minimum.takeIf { requirements.minimumHtml != null },
        RequirementLevel.Recommended.takeIf { requirements.recommendedHtml != null },
    )
    var level by rememberSaveable { mutableStateOf(levels.first()) }
    var expanded by rememberSaveable { mutableStateOf(false) }
    val html = (if (level == RequirementLevel.Minimum) requirements.minimumHtml else requirements.recommendedHtml).orEmpty()
    val text = remember(html) { AnnotatedString.fromHtml(html.trim()) }
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(
            title = stringResource(R.string.game_requirements),
            action = {
                Icon(
                    if (expanded) HydraIcons.ChevronUp else HydraIcons.ChevronDown,
                    contentDescription = null,
                    tint = HydraColors.Secondary,
                    modifier = Modifier.padding(end = 12.dp).size(20.dp),
                )
            },
            modifier = Modifier.clickable(
                role = Role.Button,
                onClickLabel = stringResource(if (expanded) R.string.game_show_less else R.string.game_requirements_show),
            ) { expanded = !expanded },
        )
        if (expanded) {
            // Clear of the header's press highlight, which fills its whole row.
            Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (levels.size > 1) {
                    HydraSegmented(
                        options = levels,
                        selected = level,
                        label = { stringResource(if (it == RequirementLevel.Minimum) R.string.game_requirements_minimum else R.string.game_requirements_recommended) },
                        onSelect = { level = it },
                    )
                }
                HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(14.dp)) {
                    Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
                }
            }
        }
    }
}

/** Horizontal row of 2:3 covers, like the desktop's "Similar games". */
@Composable
private fun SimilarGamesSection(games: List<Game>, onGameClick: (String) -> Unit) {
    val rowState = rememberLazyListState()
    BoxWithConstraints(Modifier.padding(top = SectionGap)) {
        // Tablets size covers from the width so a page of them fills the row, with ‹ › to page.
        val wide = maxWidth >= WideLayoutMinWidth
        val coverWidth = rowItemWidth(maxWidth, SimilarCoverWidth, MinCoverWidth, edgePadding = 16.dp, spacing = 12.dp)
        Column {
            SectionHeader(
                title = stringResource(R.string.game_similar),
                action = if (wide) {
                    { RowPageButtons(rowState, Modifier.padding(end = 12.dp)) }
                } else {
                    null
                },
            )
            LazyRow(
                state = rowState,
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                items(games, key = { it.id }) { game ->
                    Column(
                        modifier = Modifier
                            .width(coverWidth)
                            .clip(RoundedCornerShape(6.dp))
                            .clickable(role = Role.Button, onClickLabel = game.title) { onGameClick(game.id) },
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        GameCover(url = game.coverUrl, width = coverWidth, classic = game.isClassic)
                        Text(
                            game.title,
                            style = MaterialTheme.typography.bodySmall,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

/** Shimmer-free skeleton that mirrors the page layout while details load. */
@Composable
private fun GameLoading() {
    val block = HydraColors.SurfaceLow
    Column(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(HeroHeight)
                .background(block),
        )
        Column(
            Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(Modifier.width(220.dp).height(28.dp).background(block, RoundedCornerShape(6.dp)))
            Box(Modifier.width(160.dp).height(18.dp).background(block, RoundedCornerShape(4.dp)))
            Box(Modifier.fillMaxWidth().height(48.dp).background(block, RoundedCornerShape(8.dp)))
            Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(block, RoundedCornerShape(8.dp)))
            Box(Modifier.fillMaxWidth().height(72.dp).background(block, RoundedCornerShape(8.dp)))
        }
    }
}
