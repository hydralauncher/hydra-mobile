package gg.hydralauncher.mobile.feature.profile

import android.content.ClipData
import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.Avatar
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraVerticalDivider
import gg.hydralauncher.mobile.core.designsystem.component.MinCoverWidth
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.WideLayoutMinWidth
import gg.hydralauncher.mobile.core.designsystem.component.WithPresence
import gg.hydralauncher.mobile.core.designsystem.component.firstItemScroll
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.NotoSansMono
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ProfileStats
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.RecentGame
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.ref
import gg.hydralauncher.mobile.core.ui.GalleryItem
import gg.hydralauncher.mobile.core.ui.GalleryViewer
import gg.hydralauncher.mobile.core.ui.GalleryViewerActions
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LibraryGameCard
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.PlayingBadge
import gg.hydralauncher.mobile.core.ui.PlaytimeBadge
import gg.hydralauncher.mobile.core.ui.ReviewActions
import gg.hydralauncher.mobile.core.ui.ReviewActionsHost
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.SortFilterAction
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.avatarColor
import gg.hydralauncher.mobile.core.ui.avatarImageUrl
import gg.hydralauncher.mobile.core.ui.formatCompact
import gg.hydralauncher.mobile.core.ui.label
import gg.hydralauncher.mobile.core.ui.rememberLaunchGuard
import gg.hydralauncher.mobile.core.ui.rememberReviewActions
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import gg.hydralauncher.mobile.core.ui.sharedAvatar
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch

private val HeroHeight = 176.dp
private val AvatarOverlap = 44.dp

/** Scroll at which the banner is under the top bar and has faded out. */
private val BannerFadeDistance = HeroHeight - 96.dp

/** Where the name starts in the list: below the hero and [ProfileIdentity]'s top padding. */
private val NameTop = HeroHeight + AvatarOverlap + 12.dp
private val TitleRise = 8.dp

private val CardSpacing = 10.dp
private const val TabsKey = "tabs"
private const val TabsFillerKey = "tabs-filler"
private const val TAB_LANDING_ATTEMPTS = 3
private val TabsTopPadding = 24.dp
private val TabSwipeDistance = 72.dp

/** How close to the end of the list the next page is asked for. */
private const val LOAD_MORE_THRESHOLD = 4

internal enum class ProfileTab { Library, Reviews, Gallery }

private enum class ProfileDialog { UndoFriendship, Block }

/** Everything the profile can ask for; one object keeps the composables' signatures short. */
@Stable
internal class ProfileActions(
    val onBack: () -> Unit,
    val onGameClick: (gameId: String) -> Unit,
    val onLibraryGameClick: (LibraryGame) -> Unit,
    val onFriendsTabClick: () -> Unit,
    val onProfileClick: (UserSummary) -> Unit,
    val onReviewClick: (gameId: String, reviewId: String) -> Unit,
    val onSendRequest: () -> Unit,
    val onCancelRequest: () -> Unit,
    val onAcceptRequest: () -> Unit,
    val onRefuseRequest: () -> Unit,
    val onUndoFriendship: () -> Unit,
    val onBlock: () -> Unit,
    val onRetry: () -> Unit,
    val onRefresh: () -> Unit,
    val onLibrarySort: (ProfileLibrarySort) -> Unit,
    val onLibraryPlatform: (ProfileLibraryPlatform) -> Unit,
    val onLoadMoreLibrary: () -> Unit,
    val onSouvenirSort: (SouvenirSort) -> Unit,
    val onLoadMoreSouvenirs: () -> Unit,
    val onToggleLike: (Souvenir) -> Unit,
    val onViewFriends: () -> Unit,
    val onReportUser: (ReportReason, String) -> Unit,
    val onReportSouvenir: (Souvenir, ReportReason, String) -> Unit,
    val onTogglePinned: (LibraryGame) -> Unit,
    val onToggleFavorite: (LibraryGame) -> Unit,
    val onMessage: (UserSummary) -> Unit,
    val reviewActions: ReviewActions,
    val onEditProfile: () -> Unit,
    val onSetSouvenirVisibility: (Souvenir, ProfileVisibility) -> Unit,
    val onDeleteSouvenir: (Souvenir) -> Unit,
    val onScreenshotSort: (ScreenshotSort) -> Unit,
    val onScreenshotGame: (ScreenshotGameFilter?) -> Unit,
    val onLoadMoreScreenshots: () -> Unit,
    val onRetryScreenshots: () -> Unit,
    val onScreenshotLike: (Screenshot) -> Unit,
    val onScreenshotClick: (Screenshot) -> Unit,
    val onDismissSouvenirNotice: () -> Unit = {},
)

@Composable
internal fun ProfileScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onCompareClick: (gameId: String, userId: String) -> Unit = { gameId, _ -> onGameClick(gameId) },
    onViewFriends: (user: UserSummary, total: Int) -> Unit = { _, _ -> },
    onSettingsClick: () -> Unit = {},
    viewModel: ProfileViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val cloudActive by viewModel.cloudActive.collectAsStateWithLifecycle()
    val latestCloudActive by rememberUpdatedState(cloudActive)
    val latestProfile by rememberUpdatedState((uiState as? ProfileUiState.Success)?.profile)
    val library by viewModel.library.collectAsStateWithLifecycle()
    val souvenirState by viewModel.souvenirs.collectAsStateWithLifecycle()
    val souvenirNotice by viewModel.souvenirNotice.collectAsStateWithLifecycle()
    val souvenirs = souvenirState.copy(visibilityNotice = souvenirNotice)
    val screenshots by viewModel.screenshots.collectAsStateWithLifecycle()
    val screenshotFeatures by viewModel.screenshotFeatures.collectAsStateWithLifecycle()
    val favoriteIds by viewModel.favoriteIds.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val profileSaving by viewModel.profileSaving.collectAsStateWithLifecycle()
    var editingProfile by rememberSaveable { mutableStateOf(false) }
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val haptics = rememberHydraHaptics()

    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            when (event) {
                ProfileEvent.RequestAccepted -> haptics.celebrate()
                ProfileEvent.RequestSent, ProfileEvent.ProfileSaved -> haptics.success()
                ProfileEvent.Offline,
                ProfileEvent.FriendActionFailed,
                ProfileEvent.ProfileSaveFailed,
                ProfileEvent.ReportFailed,
                -> haptics.error()
                else -> Unit
            }
            val message = when (event) {
                ProfileEvent.RequestSent -> R.string.profile_friend_request_sent
                ProfileEvent.RequestCancelled -> R.string.profile_request_cancelled
                ProfileEvent.RequestAccepted -> R.string.profile_request_accepted
                ProfileEvent.RequestRefused -> R.string.profile_request_refused
                ProfileEvent.FriendshipRemoved -> R.string.profile_friendship_removed
                ProfileEvent.UserBlocked -> R.string.profile_user_blocked
                ProfileEvent.Offline -> R.string.profile_offline
                ProfileEvent.FriendActionFailed -> R.string.profile_friend_action_failed
                ProfileEvent.SouvenirsLoadFailed -> R.string.profile_souvenirs_load_failed
                ProfileEvent.LikeFailed -> R.string.profile_like_failed
                ProfileEvent.ProfileReported -> R.string.profile_reported
                ProfileEvent.SouvenirReported -> R.string.profile_souvenir_reported
                ProfileEvent.ReportFailed -> R.string.profile_report_failed
                ProfileEvent.GamePinned -> R.string.profile_game_pinned
                ProfileEvent.GameUnpinned -> R.string.profile_game_unpinned
                ProfileEvent.FavoriteAdded -> R.string.profile_favorite_added
                ProfileEvent.FavoriteRemoved -> R.string.profile_favorite_removed
                ProfileEvent.LibraryEditFailed -> R.string.profile_library_edit_failed
                ProfileEvent.SouvenirVisibilityChanged -> R.string.profile_souvenir_visibility_changed
                ProfileEvent.SouvenirDeleted -> R.string.profile_souvenir_deleted
                ProfileEvent.SouvenirEditFailed -> R.string.profile_souvenir_edit_failed
                ProfileEvent.ProfileSaved -> R.string.profile_saved
                ProfileEvent.ProfileSaveFailed -> R.string.profile_save_failed
                ProfileEvent.BannerNeedsCloud -> R.string.profile_banner_needs_cloud
                ProfileEvent.ImageTooLarge -> R.string.profile_image_too_large
                ProfileEvent.ImageUnsupported -> R.string.profile_image_unsupported
                ProfileEvent.ImageUnreadable -> R.string.profile_image_unreadable
            }
            snackbar.showSnackbar(resources.getString(message))
        }
    }

    val isOwnProfile = (uiState as? ProfileUiState.Success)?.profile?.relation == Relation.Self
    val reviewActions = rememberReviewActions(
        onVote = viewModel::voteReview,
        onDelete = viewModel::deleteReview,
        onReport = viewModel::reportReview,
        canDelete = { isOwnProfile || it.isOwn },
    )
    ReviewActionsHost(reviewActions)
    val actions = remember(viewModel, reviewActions) {
        ProfileActions(
            onBack = onBack,
            onGameClick = onGameClick,
            onLibraryGameClick = { game ->
                val owner = latestProfile
                val canCompare = owner != null && owner.relation != Relation.Self && latestCloudActive &&
                    owner.user.isCloudSubscriber && game.achievementsTotal > 0
                if (canCompare) onCompareClick(game.game.id, owner.user.id) else onGameClick(game.game.id)
            },
            onFriendsTabClick = onFriendsClick,
            onProfileClick = onProfileClick,
            onReviewClick = onReviewClick,
            onSendRequest = viewModel::sendRequest,
            onCancelRequest = viewModel::cancelRequest,
            onAcceptRequest = viewModel::acceptRequest,
            onRefuseRequest = viewModel::refuseRequest,
            onUndoFriendship = viewModel::undoFriendship,
            onBlock = viewModel::blockUser,
            onRetry = viewModel::retry,
            onRefresh = viewModel::pullToRefresh,
            onLibrarySort = viewModel::setLibrarySort,
            onLibraryPlatform = viewModel::setLibraryPlatform,
            onLoadMoreLibrary = viewModel::loadMoreLibrary,
            onSouvenirSort = viewModel::setSouvenirSort,
            onLoadMoreSouvenirs = viewModel::loadMoreSouvenirs,
            onToggleLike = viewModel::toggleSouvenirLike,
            onViewFriends = { latestProfile?.let { onViewFriends(it.user, it.stats.friends) } },
            onReportUser = viewModel::reportUser,
            onReportSouvenir = viewModel::reportSouvenir,
            onTogglePinned = viewModel::togglePinned,
            onToggleFavorite = viewModel::toggleFavorite,
            onMessage = onMessageClick,
            reviewActions = reviewActions,
            onEditProfile = { editingProfile = true },
            onSetSouvenirVisibility = viewModel::setSouvenirVisibility,
            onDeleteSouvenir = viewModel::deleteSouvenir,
            onScreenshotSort = viewModel::setScreenshotSort,
            onScreenshotGame = viewModel::setScreenshotGame,
            onLoadMoreScreenshots = viewModel::loadMoreScreenshots,
            onRetryScreenshots = viewModel::retryScreenshots,
            onScreenshotLike = viewModel::toggleScreenshotLike,
            onScreenshotClick = { onScreenshotClick(it.ref, screenshots.screenshots.map { shot -> shot.ref }) },
            onDismissSouvenirNotice = viewModel::dismissSouvenirNotice,
        )
    }

    val ownProfile = (uiState as? ProfileUiState.Success)?.profile?.takeIf { it.relation == Relation.Self }
    if (editingProfile && ownProfile != null) {
        EditProfileSheet(
            displayName = ownProfile.user.displayName,
            hasBanner = ownProfile.backgroundUrl != null,
            isCloudSubscriber = ownProfile.user.isCloudSubscriber,
            saving = profileSaving,
            onSave = viewModel::saveDisplayName,
            onPickImage = viewModel::uploadProfileImage,
            onPickFailed = viewModel::reportPickFailure,
            onRemoveBanner = viewModel::removeBanner,
            onDismiss = { editingProfile = false },
            avatarUrl = ownProfile.user.avatarImageUrl,
            bannerUrl = ownProfile.backgroundUrl,
            onPrivacyClick = {
                editingProfile = false
                onSettingsClick()
            },
        )
    }

    ProfileContent(
        uiState = uiState,
        library = library,
        souvenirs = souvenirs,
        screenshots = screenshots,
        screenshotFeatures = screenshotFeatures,
        favoriteIds = favoriteIds,
        preview = viewModel.preview,
        actions = actions,
        isRefreshing = refreshing,
        initialSouvenirId = viewModel.initialSouvenirId,
    )
}

@Composable
internal fun ProfileContent(
    uiState: ProfileUiState,
    library: ProfileLibraryState,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    screenshotFeatures: ScreenshotFeatures,
    favoriteIds: Set<String>,
    preview: UserSummary?,
    actions: ProfileActions,
    isRefreshing: Boolean,
    initialSouvenirId: String? = null,
) {
    val signedIn = LocalAccountAccess.current.signedIn
    val signInSnackbar = rememberSignInSnackbar()
    val signInToReport = stringResource(R.string.profile_sign_in_to_report)
    var showMenu by rememberSaveable { mutableStateOf(false) }
    var reporting by rememberSaveable { mutableStateOf(false) }
    var dialog by rememberSaveable { mutableStateOf<ProfileDialog?>(null) }
    val listState = rememberLazyListState()
    var topBarHeightPx by remember { mutableIntStateOf(0) }
    var tabIndex by rememberSaveable { mutableIntStateOf(if (initialSouvenirId != null) ProfileTab.Gallery.ordinal else ProfileTab.Library.ordinal) }
    val profile = (uiState as? ProfileUiState.Success)?.profile
    val share = rememberShareProfile()
    val copyFriendCode = rememberCopyFriendCode()
    val tabsTopPaddingPx = with(LocalDensity.current) { TabsTopPadding.roundToPx() }
    // Hero, identity, stats, then the friends strip when there is one.
    val tabsIndex by rememberUpdatedState(3 + listOf(profile?.recentGames?.isNotEmpty() == true, profile?.showsFriendsStrip == true).count { it })
    // Once the list's tab row slides under the top bar, a copy hangs from the bar instead.
    val tabsStuck by remember {
        derivedStateOf {
            val info = listState.layoutInfo.visibleItemsInfo.firstOrNull { it.key == TabsKey }
            if (info != null) info.offset + tabsTopPaddingPx < topBarHeightPx else listState.firstVisibleItemIndex > tabsIndex
        }
    }
    var scrollToTabs by remember { mutableStateOf(false) }
    val selectTab: (ProfileTab) -> Unit = { selected ->
        // Switching while stuck starts the new tab at its top rather than somewhere in the old one's scroll.
        if (tabsStuck && selected.ordinal != tabIndex) scrollToTabs = true
        tabIndex = selected.ordinal
    }
    LaunchedEffect(tabIndex) {
        if (!scrollToTabs) return@LaunchedEffect
        scrollToTabs = false
        // Wait for the new tab's rows, then land the list's own tab row right under the bar.
        val tabsTop = topBarHeightPx - tabsTopPaddingPx
        repeat(TAB_LANDING_ATTEMPTS) {
            withFrameNanos {}
            listState.scrollToItem(tabsIndex)
            withFrameNanos {}
            listState.scrollBy(-tabsTop.toFloat())
            if (listState.layoutInfo.visibleItemsInfo.firstOrNull { it.key == TabsKey }?.offset == tabsTop) return@LaunchedEffect
        }
    }

    Box(Modifier.fillMaxSize().background(HydraColors.Background)) {
        when (uiState) {
            ProfileUiState.Loading -> if (preview != null) {
                ProfileLoading(preview)
            } else {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = HydraColors.Muted)
                }
            }
            ProfileUiState.NotFound -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                EmptyState(
                    icon = HydraIcons.User,
                    title = stringResource(R.string.profile_not_found),
                    message = stringResource(R.string.profile_not_found_message),
                )
            }
            ProfileUiState.Error -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                EmptyState(
                    icon = HydraIcons.Globe,
                    title = stringResource(R.string.profile_error_title),
                    message = stringResource(R.string.profile_error_message),
                    action = {
                        HydraButton(
                            text = stringResource(R.string.profile_retry),
                            onClick = actions.onRetry,
                            style = HydraButtonStyle.Outline,
                            leadingIcon = HydraIcons.Sync,
                            height = 40.dp,
                        )
                    },
                )
            }
            // Signed out, your own profile is only a placeholder.
            is ProfileUiState.Success if !signedIn && uiState.profile.relation == Relation.Self ->
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    SignInPrompt(
                        icon = HydraIcons.User,
                        title = stringResource(R.string.profile_sign_in_title),
                        message = stringResource(R.string.profile_sign_in_message),
                    )
                }
            is ProfileUiState.Success -> HydraPullToRefreshBox(
                isRefreshing = isRefreshing,
                onRefresh = actions.onRefresh,
                modifier = Modifier.fillMaxSize(),
                indicatorModifier = Modifier.padding(top = with(LocalDensity.current) { topBarHeightPx.toDp() }),
            ) {
                ProfileBody(
                    profile = uiState.profile,
                    library = library,
                    souvenirs = souvenirs,
                    screenshots = screenshots,
                    screenshotFeatures = screenshotFeatures,
                    favoriteIds = favoriteIds,
                    listState = listState,
                    tab = ProfileTab.entries[tabIndex],
                    tabsTop = { topBarHeightPx - tabsTopPaddingPx },
                    onSelectTab = selectTab,
                    actions = actions,
                    onOpenMenu = { showMenu = true },
                    initialSouvenirId = initialSouvenirId,
                )
            }
        }

        // Scrim buttons float over the hero; as it scrolls away the bar fills in and the name rises
        // into it, following the finger like the game page. The overflow menu lives in the hero's
        // action row, so the bar only offers it once that row has scrolled away (LBX-1099).
        val bar = rememberHeroBarState(listState, HydraTopBar.Height)
        val fill = { bar.fill(HeroHeight) }
        val buttonScrim = { 1f - fill() }
        val collapsed by remember { derivedStateOf { bar.title(NameTop) > 0.5f } }
        Column(Modifier.fillMaxWidth().zIndex(1f)) {
            HydraTopBarRow(
                Modifier
                    // Measured outside the insets and padding: the whole bar the list scrolls under.
                    .onSizeChanged { topBarHeightPx = it.height }
                    .drawBehind { drawRect(HydraColors.Background, alpha = fill()) },
            ) {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.profile_back),
                    onClick = actions.onBack,
                    style = HydraIconButtonStyle.Scrim,
                    scrimAlpha = buttonScrim,
                )
                Text(
                    text = profile?.user?.displayName.orEmpty(),
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .weight(1f)
                        .padding(horizontal = HydraTopBar.TitlePadding)
                        .graphicsLayer {
                            val shown = bar.title(NameTop)
                            alpha = shown
                            translationY = (1f - shown) * TitleRise.toPx()
                        },
                )
                if (profile != null && profile.relation == Relation.Self) {
                    HydraTopBarButton(
                        icon = HydraIcons.Share,
                        contentDescription = stringResource(R.string.profile_share),
                        onClick = { share(profile) },
                        style = HydraIconButtonStyle.Scrim,
                        scrimAlpha = buttonScrim,
                    )
                } else if (profile != null && collapsed) {
                    HydraTopBarButton(
                        icon = HydraIcons.MoreVertical,
                        contentDescription = stringResource(R.string.profile_more),
                        onClick = { showMenu = true },
                        modifier = Modifier.graphicsLayer { alpha = bar.title(NameTop) },
                    )
                }
            }
            if (profile != null && tabsStuck && !profile.isPrivate) {
                ProfileTabs(
                    selected = ProfileTab.entries[tabIndex],
                    reviewCount = profile.reviews.size,
                    galleryCount = galleryCount(souvenirs, screenshots, screenshotFeatures),
                    onSelect = selectTab,
                )
            }
        }
    }

    if (showMenu && profile != null) {
        ProfileMenuSheet(
            profile = profile,
            onDismiss = { showMenu = false },
            onShare = {
                showMenu = false
                share(profile)
            },
            onCopyFriendCode = {
                showMenu = false
                copyFriendCode(profile.user.id)
            },
            onReport = {
                showMenu = false
                if (signedIn) reporting = true else signInSnackbar(signInToReport)
            },
            onUndoFriendship = {
                showMenu = false
                dialog = ProfileDialog.UndoFriendship
            },
            onBlock = {
                showMenu = false
                dialog = ProfileDialog.Block
            },
        )
    }

    if (reporting && profile != null) {
        ReportSheet(
            target = ReportTarget.Profile,
            onDismiss = { reporting = false },
            onSubmit = { reason, description ->
                reporting = false
                actions.onReportUser(reason, description)
            },
        )
    }

    if (dialog != null && profile != null) {
        val name = profile.user.displayName
        val isBlock = dialog == ProfileDialog.Block
        AlertDialog(
            onDismissRequest = { dialog = null },
            containerColor = HydraColors.SurfaceHigh,
            titleContentColor = HydraColors.Muted,
            textContentColor = HydraColors.Body,
            title = {
                Text(
                    if (isBlock) stringResource(R.string.profile_block_title, name) else stringResource(R.string.profile_undo_friendship_title),
                )
            },
            text = {
                Text(
                    if (isBlock) stringResource(R.string.profile_block_text, name) else stringResource(R.string.profile_undo_friendship_text, name),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    dialog = null
                    if (isBlock) actions.onBlock() else actions.onUndoFriendship()
                }) {
                    Text(
                        if (isBlock) stringResource(R.string.profile_block_user) else stringResource(R.string.profile_undo_friendship),
                        color = HydraColors.ErrorText,
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { dialog = null }) {
                    Text(stringResource(R.string.profile_cancel), color = HydraColors.Muted)
                }
            },
        )
    }
}

@Composable
private fun ProfileBody(
    profile: UserProfile,
    library: ProfileLibraryState,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    screenshotFeatures: ScreenshotFeatures,
    favoriteIds: Set<String>,
    listState: LazyListState,
    tab: ProfileTab,
    tabsTop: () -> Int,
    onSelectTab: (ProfileTab) -> Unit,
    actions: ProfileActions,
    onOpenMenu: () -> Unit,
    initialSouvenirId: String? = null,
) {
    val isSelf = profile.relation == Relation.Self
    val signedIn = LocalAccountAccess.current.signedIn
    val signInSnackbar = rememberSignInSnackbar()
    val signInToLike = stringResource(R.string.profile_sign_in_to_like)
    var savedFilter by rememberSaveable { mutableStateOf(if (initialSouvenirId != null) GalleryFilter.Souvenirs else GalleryFilter.All) }
    val galleryFilter = if (screenshotFeatures.enabled) savedFilter else GalleryFilter.Souvenirs
    var groupByGame by rememberSaveable { mutableStateOf(false) }
    val gallery = remember(galleryFilter, souvenirs, screenshots, groupByGame) { galleryItems(galleryFilter, souvenirs, screenshots, groupByGame) }
    var viewingKey by rememberSaveable { mutableStateOf<String?>(null) }
    val loadMoreGallery = {
        if (galleryFilter != GalleryFilter.Screenshots) actions.onLoadMoreSouvenirs()
        if (galleryFilter != GalleryFilter.Souvenirs) actions.onLoadMoreScreenshots()
    }
    val selectFilter: (GalleryFilter) -> Unit = { filter ->
        if (filter == GalleryFilter.All) {
            actions.onSouvenirSort(SouvenirSort.Recent)
            actions.onScreenshotGame(null)
            actions.onScreenshotSort(ScreenshotSort.Recent)
        }
        savedFilter = filter
    }
    var linkedSouvenirOpened by rememberSaveable { mutableStateOf(false) }
    var linkedPageRequested by rememberSaveable { mutableStateOf<Int?>(null) }
    LaunchedEffect(initialSouvenirId, souvenirs.souvenirs, souvenirs.loading, souvenirs.nextSkip) {
        if (linkedSouvenirOpened || initialSouvenirId == null || souvenirs.loading) return@LaunchedEffect
        when {
            souvenirs.souvenirs.any { it.id == initialSouvenirId } -> {
                linkedSouvenirOpened = true
                viewingKey = GalleryItem.SouvenirItem(souvenirs.souvenirs.first { it.id == initialSouvenirId }).key
            }
            souvenirs.nextSkip != null && souvenirs.nextSkip != linkedPageRequested -> {
                linkedPageRequested = souvenirs.nextSkip
                actions.onLoadMoreSouvenirs()
            }
            souvenirs.souvenirs.isNotEmpty() -> linkedSouvenirOpened = true
        }
    }
    var reportingSouvenirId by rememberSaveable { mutableStateOf<String?>(null) }
    var visibilitySouvenirId by rememberSaveable { mutableStateOf<String?>(null) }
    var deletingSouvenirId by rememberSaveable { mutableStateOf<String?>(null) }
    var viewingAvatar by rememberSaveable { mutableStateOf(false) }
    var showBadges by rememberSaveable { mutableStateOf(false) }
    var showSort by rememberSaveable { mutableStateOf(false) }
    var viewingBadge by rememberSaveable { mutableStateOf<String?>(null) }
    var actionsGameId by rememberSaveable { mutableStateOf<String?>(null) }
    val onLike: (Souvenir) -> Unit = { souvenir -> if (signedIn) actions.onToggleLike(souvenir) else signInSnackbar(signInToLike) }
    val onScreenshotLike: (Screenshot) -> Unit = { shot -> if (signedIn) actions.onScreenshotLike(shot) else signInSnackbar(signInToLike) }

    val avatarUrl = profile.user.avatarUrl
    if (viewingAvatar && avatarUrl != null) {
        FullscreenImageViewer(
            url = avatarUrl,
            contentDescription = stringResource(R.string.profile_avatar_of, profile.user.displayName),
            onDismiss = { viewingAvatar = false },
            closeLabel = stringResource(R.string.profile_close),
        )
    }
    if (showSort) {
        ProfileSortSheet(
            tab = tab,
            galleryFilter = galleryFilter,
            library = library,
            souvenirs = souvenirs,
            screenshots = screenshots,
            isCloudSubscriber = profile.user.isCloudSubscriber,
            groupByGame = groupByGame,
            actions = actions,
            onGroupByGame = { groupByGame = it },
            onDismiss = { showSort = false },
        )
    }
    if (showBadges && profile.badges.isNotEmpty()) {
        BadgesSheet(
            badges = profile.badges,
            selectedName = viewingBadge,
            onSelect = { viewingBadge = it },
            onDismiss = {
                showBadges = false
                viewingBadge = null
            },
        )
    }
    val viewingIndex = viewingKey?.let { key -> gallery.indexOfFirst { it.key == key } } ?: -1
    if (viewingIndex >= 0) {
        GalleryViewer(
            items = gallery,
            initialIndex = viewingIndex,
            onDismiss = { viewingKey = null },
            onLoadMore = loadMoreGallery,
            actions = GalleryViewerActions(
                onSouvenirLike = onLike,
                onScreenshotLike = onScreenshotLike,
                onScreenshotComments = if (screenshotFeatures.comments) {
                    { shot ->
                        viewingKey = null
                        actions.onScreenshotClick(shot)
                    }
                } else {
                    null
                },
                onScreenshotDetails = { shot ->
                    viewingKey = null
                    actions.onScreenshotClick(shot)
                },
                onReportClick = if (isSelf || !signedIn) null else { souvenir -> reportingSouvenirId = souvenir.id },
                onVisibilityClick = if (isSelf) ({ souvenir -> visibilitySouvenirId = souvenir.id }) else null,
                onDeleteClick = if (isSelf) ({ souvenir -> deletingSouvenirId = souvenir.id }) else null,
                onGameClick = { gameId ->
                    viewingKey = null
                    actions.onGameClick(gameId)
                },
            ),
        )
    }
    visibilitySouvenirId?.let { id ->
        val souvenir = souvenirs.souvenirs.firstOrNull { it.id == id }
        if (souvenir == null) {
            LaunchedEffect(id) { visibilitySouvenirId = null }
        } else {
            SouvenirVisibilityDialog(
                current = souvenir.visibility,
                onSelect = { visibility ->
                    visibilitySouvenirId = null
                    actions.onSetSouvenirVisibility(souvenir, visibility)
                },
                onDismiss = { visibilitySouvenirId = null },
            )
        }
    }
    deletingSouvenirId?.let { id ->
        val souvenir = souvenirs.souvenirs.firstOrNull { it.id == id }
        if (souvenir == null) {
            LaunchedEffect(id) { deletingSouvenirId = null }
        } else {
            DeleteSouvenirDialog(
                onConfirm = {
                    deletingSouvenirId = null
                    if (viewingKey == GalleryItem.SouvenirItem(souvenir).key) viewingKey = null
                    actions.onDeleteSouvenir(souvenir)
                },
                onDismiss = { deletingSouvenirId = null },
            )
        }
    }
    reportingSouvenirId?.let { id ->
        val souvenir = souvenirs.souvenirs.firstOrNull { it.id == id }
        if (souvenir != null) {
            ReportSheet(
                target = ReportTarget.Souvenir,
                onDismiss = { reportingSouvenirId = null },
                onSubmit = { reason, description ->
                    reportingSouvenirId = null
                    actions.onReportSouvenir(souvenir, reason, description)
                },
            )
        }
    }
    actionsGameId?.let { id ->
        val game = (library.pinned + library.games).firstOrNull { it.game.id == id }
        if (game != null) {
            GameActionsSheet(
                game = game,
                isFavorite = game.game.id in favoriteIds,
                onDismiss = { actionsGameId = null },
                onTogglePinned = {
                    actionsGameId = null
                    actions.onTogglePinned(game)
                },
                onToggleFavorite = {
                    actionsGameId = null
                    actions.onToggleFavorite(game)
                },
                onOpen = {
                    actionsGameId = null
                    actions.onGameClick(game.game.id)
                },
            )
        }
    }

    // Library and souvenirs load a page at a time as the list nears its end.
    val currentTab by rememberUpdatedState(tab)
    val currentLoadMoreGallery by rememberUpdatedState(loadMoreGallery)
    val pageCursors by rememberUpdatedState(listOf(tab, library.nextSkip, souvenirs.nextSkip, screenshots.nextCursor))
    LaunchedEffect(listState) {
        snapshotFlow {
            val info = listState.layoutInfo
            val nearEnd = info.totalItemsCount > 0 &&
                (info.visibleItemsInfo.lastOrNull()?.index ?: 0) >= info.totalItemsCount - LOAD_MORE_THRESHOLD
            nearEnd to pageCursors
        }
            .distinctUntilChanged()
            .filter { (nearEnd, _) -> nearEnd }
            .collect {
                when (currentTab) {
                    ProfileTab.Library -> actions.onLoadMoreLibrary()
                    ProfileTab.Gallery -> currentLoadMoreGallery()
                    ProfileTab.Reviews -> Unit
                }
            }
    }

    var tabsFiller by remember { mutableIntStateOf(0) }
    LaunchedEffect(listState) {
        snapshotFlow { tabsFillerHeight(listState.layoutInfo, tabsTop()) }.collect { height -> height?.let { tabsFiller = it } }
    }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        // Three covers a row on a phone, like the Library's compact grid; as many as fit on wider windows.
        val columns = if (maxWidth < WideLayoutMinWidth) {
            3
        } else {
            ((maxWidth - 32.dp + CardSpacing) / (MinCoverWidth + CardSpacing)).toInt().coerceAtLeast(3)
        }
        val currentTabForSwipe by rememberUpdatedState(tab)
        val currentSelectTab by rememberUpdatedState(onSelectTab)
        val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
        LazyColumn(
            state = listState,
            modifier = Modifier
                .fillMaxSize()
                .then(if (profile.isPrivate) Modifier else Modifier.tabSwipe(rtl, { currentTabForSwipe }, { currentSelectTab(it) })),
            // Drawn over the bottom bar, so it clears the system navigation bar itself.
            contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
        ) {
            item(key = "hero") {
                ProfileHero(
                    profile = profile,
                    scrolled = { listState.firstItemScroll() },
                    onAvatarClick = { viewingAvatar = true },
                    onOpenMenu = onOpenMenu,
                    actions = actions,
                )
            }
            item(key = "identity") { ProfileIdentity(profile, onBadgesClick = { showBadges = true }) }
            if (profile.isPrivate) {
                item(key = "locked") { LockedProfile() }
                return@LazyColumn
            }
            item(key = "stats") {
                ProfileStatsCard(
                    stats = profile.stats,
                    showCloudHint = isSelf && !profile.user.isCloudSubscriber,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp),
                )
            }
            if (profile.recentGames.isNotEmpty()) {
                item(key = "recent-games") { RecentGamesStrip(profile.recentGames, onGameClick = actions.onGameClick) }
            }
            if (profile.showsFriendsStrip) {
                item(key = "friends") {
                    FriendsStrip(
                        profile = profile,
                        onFriendClick = actions.onProfileClick,
                        onViewAll = {
                            if (isSelf) {
                                actions.onFriendsTabClick()
                            } else {
                                actions.onViewFriends()
                            }
                        },
                        onAdd = actions.onFriendsTabClick,
                    )
                }
            }
            item(key = TabsKey) {
                ProfileTabs(
                    selected = tab,
                    reviewCount = profile.reviews.size,
                    galleryCount = galleryCount(souvenirs, screenshots, screenshotFeatures),
                    onSelect = onSelectTab,
                    modifier = Modifier.padding(top = TabsTopPadding),
                )
            }
            when (tab) {
                ProfileTab.Library -> libraryTab(
                    profile = profile,
                    state = library,
                    columns = columns,
                    isSelf = isSelf,
                    actions = actions,
                    onSortClick = { showSort = true },
                    onGameLongClick = { actionsGameId = it.game.id },
                )
                ProfileTab.Reviews -> reviewsTab(profile, actions)
                ProfileTab.Gallery -> galleryTab(
                    filter = galleryFilter,
                    showFilters = screenshotFeatures.enabled,
                    souvenirs = souvenirs,
                    screenshots = screenshots,
                    items = gallery,
                    isSelf = isSelf,
                    isRemote = profile.relation == Relation.Unknown,
                    groupByGame = groupByGame,
                    actions = actions,
                    onFilter = selectFilter,
                    onSortClick = { showSort = true },
                    onItemClick = { index -> viewingKey = gallery[index].key },
                )
            }
            item(key = TabsFillerKey) {
                Box(Modifier.fillMaxWidth().layout { _, constraints -> layout(constraints.maxWidth, tabsFiller) {} })
            }
        }
    }
}

private fun Modifier.tabSwipe(rtl: Boolean, current: () -> ProfileTab, onSelect: (ProfileTab) -> Unit): Modifier =
    pointerInput(rtl) {
        var dragged = 0f
        detectHorizontalDragGestures(
            onDragStart = { dragged = 0f },
            onDragEnd = {
                val towardsNext = if (rtl) dragged > 0 else dragged < 0
                if (kotlin.math.abs(dragged) < TabSwipeDistance.toPx()) return@detectHorizontalDragGestures
                val next = current().ordinal + if (towardsNext) 1 else -1
                ProfileTab.entries.getOrNull(next)?.let(onSelect)
            },
        ) { change, amount ->
            change.consume()
            dragged += amount
        }
    }

internal fun tabsFillerHeight(info: LazyListLayoutInfo, tabsTop: Int): Int? {
    val tabs = info.visibleItemsInfo.firstOrNull { it.key == TabsKey } ?: return null
    val filler = info.visibleItemsInfo.firstOrNull { it.key == TabsFillerKey } ?: return 0
    val below = filler.offset - (tabs.offset + tabs.size)
    return (info.viewportSize.height - tabsTop - tabs.size - below - info.afterContentPadding).coerceAtLeast(0)
}

/** Friends show under the stats when there are some to show, and always on your own profile. */
private val UserProfile.showsFriendsStrip: Boolean
    get() = friends.isNotEmpty() || relation == Relation.Self

/**
 * The user as the previous screen showed them, laid out like the loaded page, so their avatar
 * lands where it will stay; the rest loads under it.
 */
@Composable
private fun ProfileLoading(user: UserSummary) {
    val placeholder = UserProfile(
        user = user,
        backgroundUrl = null,
        friendCode = null,
        presence = Presence.Unknown,
        currentGame = null,
        stats = ProfileStats(games = 0, playtimeHours = 0, friends = 0),
        relation = Relation.Unknown,
        recentGames = emptyList(),
        reviews = emptyList(),
        souvenirs = emptyList(),
    )
    Column(Modifier.fillMaxSize()) {
        ProfileHero(
            profile = placeholder,
            scrolled = { 0 },
            onAvatarClick = {},
            onOpenMenu = {},
            actions = null,
        )
        ProfileIdentity(placeholder, onBadgesClick = {})
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = HydraColors.Muted)
        }
    }
}

@Composable
private fun ProfileHero(
    profile: UserProfile,
    scrolled: () -> Int,
    onAvatarClick: () -> Unit,
    onOpenMenu: () -> Unit,
    /** Null while loading: the action row stays empty. */
    actions: ProfileActions?,
) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight + AvatarOverlap),
    ) {
        // The banner stays pinned and fades out while the page scrolls over it.
        Box(Modifier.fillMaxWidth().height(HeroHeight)) {
            if (profile.backgroundUrl != null) {
                Box(Modifier.fillMaxSize().heroScrollFade(scrolled, BannerFadeDistance)) {
                    NetworkImage(
                        url = profile.backgroundUrl,
                        contentDescription = null,
                        modifier = Modifier.fillMaxSize(),
                    )
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    0f to HydraColors.Background.copy(alpha = 0.5f),
                                    0.4f to Color.Transparent,
                                ),
                            ),
                    )
                }
            } else {
                // No banner: the desktop's tint from the avatar colour instead of a flat surface.
                val tint = avatarColor(profile.user)
                Box(
                    Modifier
                        .fillMaxSize()
                        .heroScrollFade(scrolled, BannerFadeDistance)
                        .background(HydraColors.SurfaceLowest)
                        .background(
                            Brush.linearGradient(listOf(tint.copy(alpha = 0.28f), tint.copy(alpha = 0.08f))),
                        ),
                )
            }
            // Rides with the item, so the banner always melts into the page.
            Box(
                Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            0.4f to Color.Transparent,
                            0.7f to HydraColors.Background.copy(alpha = 0.2f),
                            1f to HydraColors.Background,
                        ),
                    ),
            )
        }
        Row(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            ProfileAvatar(profile, onClick = onAvatarClick)
            Spacer(Modifier.weight(1f))
            if (actions != null) {
                HeroActions(
                    user = profile.user,
                    relation = profile.relation,
                    actions = actions,
                    onOpenMenu = onOpenMenu,
                    modifier = Modifier.padding(bottom = 4.dp),
                )
            }
        }
    }
}

@Composable
private fun ProfileAvatar(profile: UserProfile, onClick: () -> Unit) {
    val user = profile.user
    val clickLabel = stringResource(R.string.profile_view_avatar)
    val presence = if (profile.relation == Relation.Self) null else profile.presence
    WithPresence(
        online = when (presence) {
            null, Presence.Unknown -> null
            Presence.Offline -> false
            Presence.InGame, Presence.Online -> true
        },
        orbSize = 18.dp,
        ringColor = HydraColors.Background,
        modifier = Modifier.clickable(
            enabled = user.avatarUrl != null,
            role = Role.Button,
            onClickLabel = clickLabel,
            onClick = onClick,
        ),
    ) {
        FramedAvatar(profile)
    }
}

/** 88dp square avatar with a 4dp border in the page colour, overlapping the hero. */
@Composable
private fun FramedAvatar(profile: UserProfile) {
    Box(
        Modifier
            .size(88.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(HydraColors.Background)
            .padding(4.dp),
    ) {
        Avatar(
            name = profile.user.displayName,
            background = avatarColor(profile.user),
            imageUrl = profile.user.avatarImageUrl,
            size = 80.dp,
            cornerRadius = 5.dp,
            modifier = Modifier.sharedAvatar(profile.user.id),
        )
    }
}

/**
 * The hero's action row: what you can do about this person, then the one overflow menu.
 * "Friends" is a status, not a second way into the same menu (LBX-1099).
 */
@Composable
private fun HeroActions(
    user: UserSummary,
    relation: Relation,
    actions: ProfileActions,
    onOpenMenu: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        when (relation) {
            Relation.Self -> HydraButton(
                text = stringResource(R.string.profile_edit),
                onClick = actions.onEditProfile,
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Pencil,
                height = 40.dp,
                containerColor = HydraColors.SurfaceLow,
            )
            Relation.Friends -> {
                FriendsStatus()
                HydraIconButton(
                    icon = HydraIcons.Message,
                    contentDescription = stringResource(R.string.profile_send_message),
                    onClick = { actions.onMessage(user) },
                    style = HydraIconButtonStyle.Outline,
                    size = 40.dp,
                )
            }
            Relation.None -> HydraButton(
                text = stringResource(R.string.profile_add_friend),
                onClick = actions.onSendRequest,
                leadingIcon = HydraIcons.UserPlus,
                height = 40.dp,
            )
            Relation.RequestSent -> HydraButton(
                text = stringResource(R.string.profile_cancel_request),
                onClick = actions.onCancelRequest,
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Clock,
                height = 40.dp,
                containerColor = HydraColors.SurfaceLow,
            )
            Relation.RequestReceived -> {
                HydraIconButton(
                    icon = HydraIcons.Close,
                    contentDescription = stringResource(R.string.profile_ignore_request),
                    onClick = actions.onRefuseRequest,
                    size = 40.dp,
                    iconSize = 18.dp,
                )
                HydraButton(
                    text = stringResource(R.string.profile_accept_request),
                    onClick = actions.onAcceptRequest,
                    height = 40.dp,
                )
            }
            // Signed out there's no account to befriend them from; the menu still shares and reports.
            Relation.Unknown -> Unit
        }
        if (relation != Relation.Self) {
            HydraIconButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.profile_more),
                onClick = onOpenMenu,
                style = HydraIconButtonStyle.Outline,
                size = 40.dp,
            )
        }
    }
}

/** Teal "✓ Friends" label: says where you stand; the menu next to it holds the actions. */
@Composable
private fun FriendsStatus() {
    val shape = RoundedCornerShape(6.dp)
    Row(
        modifier = Modifier
            .height(40.dp)
            .background(HydraColors.BrandTeal.copy(alpha = 0.14f), shape)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(HydraIcons.Check, contentDescription = null, tint = FriendsTeal, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.profile_friends), style = MaterialTheme.typography.labelLarge, color = FriendsTeal)
    }
}

/** Brand teal lifted for text on the dark page (AA). */
private val FriendsTeal = Color(0xFF3FD3B5)

@Composable
private fun ProfileIdentity(profile: UserProfile, onBadgesClick: () -> Unit) {
    val isSelf = profile.relation == Relation.Self
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            profile.user.displayName,
            style = MaterialTheme.typography.titleLarge,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        val friendCode = profile.friendCode
        if (isSelf && friendCode != null) {
            FriendCodeLine(friendCode)
        } else if (!isSelf) {
            profile.currentGame?.let { GameActivityLine(it) }
        }
        if (profile.bio.isNotBlank()) {
            Text(
                profile.bio.trim(),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (profile.badges.isNotEmpty()) BadgeStrip(profile.badges, onClick = onBadgesClick)
    }
}

/**
 * The desktop's stats box on a card, two to a row: playtime and its rank, achievements, Hydra
 * points and their rank, and karma. Achievements and points only show for Cloud subscribers;
 * your own profile says so when they're missing.
 */
@Composable
private fun ProfileStatsCard(stats: ProfileStats, showCloudHint: Boolean, modifier: Modifier = Modifier) {
    val locale = LocalConfiguration.current.locales[0]
    val cells = buildList {
        add(StatCell(HydraIcons.Clock, stringResource(R.string.profile_stat_playtime), stringResource(R.string.profile_stat_playtime_hours, stats.playtimeHours), stats.playtimeTopPercent))
        stats.achievementsUnlocked?.let {
            add(StatCell(HydraIcons.Trophy, stringResource(R.string.profile_stat_achievements), String.format(locale, "%,d", it), null))
        }
        stats.points?.let { points ->
            val value = if (points >= 100_000) formatCompact(points) else String.format(locale, "%,d", points)
            add(StatCell(HydraIcons.HydraLogo, stringResource(R.string.profile_stat_points), value, stats.pointsTopPercent))
        }
        stats.karma?.let {
            add(StatCell(HydraIcons.Star, stringResource(R.string.profile_stat_karma), String.format(locale, "%,d", it), null))
        }
    }
    HydraCard(modifier.fillMaxWidth()) {
        cells.chunked(2).forEachIndexed { rowIndex, row ->
            if (rowIndex > 0) HydraDivider()
            Row(Modifier.height(androidx.compose.foundation.layout.IntrinsicSize.Min)) {
                row.forEachIndexed { index, cell ->
                    if (index > 0) HydraVerticalDivider()
                    StatCellView(cell, Modifier.weight(1f))
                }
                if (row.size == 1 && cells.size > 1) Spacer(Modifier.weight(1f))
            }
        }
        if (showCloudHint) {
            HydraDivider()
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(HydraColors.CloudTint)
                    .padding(horizontal = 12.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.CloudText, modifier = Modifier.size(width = 15.dp, height = 14.dp))
                Text(
                    stringResource(R.string.profile_stats_cloud_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.CloudText,
                )
            }
        }
    }
}

private data class StatCell(val icon: ImageVector, val label: String, val value: String, val topPercent: Double?)

@Composable
private fun StatCellView(cell: StatCell, modifier: Modifier = Modifier) {
    Column(modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(cell.icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
            Text(
                cell.label,
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                maxLines = 1,
            )
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(cell.value, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            cell.topPercent?.let {
                Text(
                    stringResource(R.string.profile_top_percentile, formatPercentile(it)),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Secondary,
                    modifier = Modifier.padding(bottom = 2.dp),
                )
            }
        }
    }
}

/** "3%", or "0.5%" under one percent. */
private fun formatPercentile(value: Double): String =
    if (value >= 1 || value == 0.0) "${value.toInt()}%" else "${"%.1f".format(value)}%"

/** A row of friends under the stats; "View all" opens everyone (or the Friends tab, on your own). */
@Composable
private fun FriendsStrip(
    profile: UserProfile,
    onFriendClick: (UserSummary) -> Unit,
    onViewAll: () -> Unit,
    onAdd: () -> Unit,
) {
    val isSelf = profile.relation == Relation.Self
    Column(Modifier.padding(top = 24.dp)) {
        SectionHeader(
            title = stringResource(R.string.profile_friends),
            count = profile.stats.friends.takeIf { it > 0 }?.toString(),
            action = if (profile.friends.isNotEmpty()) {
                {
                    TextButton(onClick = onViewAll) {
                        Text(stringResource(R.string.profile_view_all), style = MaterialTheme.typography.labelLarge, color = HydraColors.Body)
                        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(16.dp))
                    }
                }
            } else {
                null
            },
        )
        if (profile.friends.isEmpty()) {
            Row(
                modifier = Modifier.padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (isSelf) AddFriendTile(onClick = onAdd)
                Text(
                    stringResource(R.string.profile_no_friends_yet),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        } else {
            LazyRow(
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (isSelf) {
                    item(key = "add-friend") { AddFriendTile(onClick = onAdd) }
                }
                items(profile.friends, key = { it.user.id }) { friend ->
                    FriendTile(friend, onClick = { onFriendClick(friend.user) })
                }
            }
        }
    }
}

@Composable
private fun RecentGamesStrip(games: List<RecentGame>, onGameClick: (gameId: String) -> Unit) {
    Column(Modifier.padding(top = 24.dp)) {
        SectionHeader(title = stringResource(R.string.profile_recent_activity))
        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(games, key = { it.game.id }) { recent ->
                RecentGameTile(recent, onClick = { onGameClick(recent.game.id) })
            }
        }
    }
}

@Composable
private fun RecentGameTile(recent: RecentGame, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(96.dp)
            .clip(RoundedCornerShape(6.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box {
            GameCover(
                url = recent.game.coverUrl,
                modifier = Modifier.fillMaxWidth(),
                cornerRadius = 4.dp,
                classic = recent.game.isClassic && !recent.hasCustomCover,
            )
            val badgeModifier = Modifier.align(Alignment.TopStart).padding(6.dp)
            if (recent.isPlayingNow) PlayingBadge(badgeModifier) else PlaytimeBadge(recent.playtimeMinutes, short = true, modifier = badgeModifier)
        }
        Text(
            recent.game.title,
            style = MaterialTheme.typography.labelMedium,
            color = HydraColors.Muted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** Sits first in your own friends row, shaped like a friend, so the header only carries "View all". */
@Composable
private fun AddFriendTile(onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(64.dp)
            .clip(RoundedCornerShape(6.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            modifier = Modifier
                .size(56.dp)
                .dashedBorder(HydraColors.BorderStrong, RoundedCornerShape(4.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(HydraIcons.UserPlus, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        }
        Text(
            stringResource(R.string.profile_add_friends),
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun FriendTile(friend: Friend, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(64.dp)
            .clip(RoundedCornerShape(6.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        UserAvatar(friend.user, size = 56.dp)
        Text(
            friend.user.displayName,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun LockedProfile() {
    Column(Modifier.padding(top = 16.dp)) {
        HydraDivider(color = HydraColors.Border)
        EmptyState(
            icon = HydraIcons.Lock,
            title = stringResource(R.string.profile_locked),
            message = stringResource(R.string.profile_locked_message),
        )
    }
}

@Composable
private fun FriendCodeLine(code: String) {
    val copy = rememberCopyFriendCode()
    val label = stringResource(R.string.profile_friend_code)
    val description = stringResource(R.string.profile_copy_friend_code, code)
    Row(
        modifier = Modifier
            .offset(y = (-4).dp)
            .clip(RoundedCornerShape(4.dp))
            .clickable(role = Role.Button) { copy(code) }
            .semantics(mergeDescendants = true) { contentDescription = description }
            .heightIn(min = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(label, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary)
        Text(code, fontFamily = NotoSansMono, fontWeight = FontWeight.Medium, fontSize = 12.sp, letterSpacing = 0.5.sp, color = HydraColors.Body)
        Icon(HydraIcons.Copy, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(13.dp))
    }
}

private fun Modifier.dashedBorder(color: Color, shape: Shape): Modifier = drawWithContent {
    drawContent()
    drawOutline(
        outline = shape.createOutline(size, layoutDirection, this),
        color = color,
        style = Stroke(width = 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
    )
}

/** Copies a friend code (a user's id, as on desktop) and says so. */
@Composable
private fun rememberCopyFriendCode(): (String) -> Unit {
    val clipboard = LocalClipboard.current
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val copied = stringResource(R.string.profile_friend_code_copied)
    val label = stringResource(R.string.profile_friend_code)
    val haptics = rememberHydraHaptics()
    return { code ->
        haptics.success()
        scope.launch {
            clipboard.setClipEntry(ClipEntry(ClipData.newPlainText(label, code)))
            snackbar.showSnackbar(copied)
        }
    }
}

/** Shares your friend code, or someone else's name and code, through the system sheet. */
@Composable
private fun rememberShareProfile(): (UserProfile) -> Unit {
    val context = LocalContext.current
    val resources = LocalResources.current
    val launches = rememberLaunchGuard()
    return { profile ->
        val text = if (profile.relation == Relation.Self) {
            resources.getString(R.string.profile_share_text, profile.user.id)
        } else {
            resources.getString(R.string.profile_share_other_text, profile.user.displayName, profile.user.id)
        }
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        launches.launch { context.startActivity(Intent.createChooser(send, null)) }
    }
}

private fun galleryCount(souvenirs: ProfileSouvenirsState, screenshots: ProfileScreenshotsState, features: ScreenshotFeatures): Int =
    souvenirs.total + if (features.enabled) screenshots.total ?: 0 else 0

@Composable
private fun ProfileTabs(
    selected: ProfileTab,
    reviewCount: Int,
    galleryCount: Int,
    onSelect: (ProfileTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs = ProfileTab.entries.map { tab ->
        when (tab) {
            ProfileTab.Library -> HydraTab(stringResource(R.string.profile_tab_library))
            ProfileTab.Reviews -> HydraTab(stringResource(R.string.profile_tab_reviews), count = reviewCount.takeIf { it > 0 })
            ProfileTab.Gallery -> HydraTab(stringResource(R.string.profile_tab_gallery), count = galleryCount.takeIf { it > 0 })
        }
    }
    HydraTabRow(
        tabs = tabs,
        selectedIndex = selected.ordinal,
        onSelect = { onSelect(ProfileTab.entries[it]) },
        modifier = modifier.background(HydraColors.Background),
        fitContent = true,
    )
}

/**
 * The whole library as cover cards (LBX-1099), like desktop: pinned games, then
 * every game in the chosen order, a page at a time.
 */
private fun LazyListScope.libraryTab(
    profile: UserProfile,
    state: ProfileLibraryState,
    columns: Int,
    isSelf: Boolean,
    actions: ProfileActions,
    onSortClick: () -> Unit,
    onGameLongClick: (LibraryGame) -> Unit,
) {
    val playingId = profile.currentGame?.game?.id
    val showAchievements = profile.user.isCloudSubscriber
    item(key = "library-sort") {
        Row(
            modifier = Modifier.padding(start = 16.dp, end = 4.dp, top = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val filtered = state.platform != ProfileLibraryPlatform.All
            Text(
                listOfNotNull(stringResource(state.sort.label), if (filtered) stringResource(state.platform.label) else null).joinToString(" · "),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
                modifier = Modifier.weight(1f),
            )
            SortFilterAction(active = filtered, onClick = onSortClick)
        }
    }
    if (state.pinned.isNotEmpty()) {
        item(key = "library-pinned-title") {
            LibrarySectionTitle(
                icon = HydraIcons.Pin,
                title = stringResource(R.string.profile_pinned),
                count = state.pinned.size.toString(),
            )
        }
        gameRows(state.pinned, columns, "pinned", isSelf, showAchievements, playingId, actions, onGameLongClick)
    }
    item(key = "library-title") {
        LibrarySectionTitle(
            icon = null,
            title = stringResource(R.string.profile_library),
            count = (state.total ?: profile.stats.games.takeIf { it > 0 })?.toString(),
        )
    }
    gameRows(state.games, columns, "all", isSelf, showAchievements, playingId, actions, onGameLongClick)
    when {
        state.loading -> item(key = "library-loading") { CoverSkeletonRow(columns) }
        state.failed -> item(key = "library-failed") { LoadMoreFailed(onRetry = actions.onLoadMoreLibrary) }
        state.games.isEmpty() -> item(key = "library-empty") {
            EmptyState(
                icon = HydraIcons.Gamepad,
                title = stringResource(R.string.profile_no_recent_title),
                message = stringResource(if (isSelf) R.string.profile_library_empty_self else R.string.profile_library_empty),
            )
        }
    }
}

private fun LazyListScope.gameRows(
    games: List<LibraryGame>,
    columns: Int,
    keyPrefix: String,
    isSelf: Boolean,
    showAchievements: Boolean,
    playingId: String?,
    actions: ProfileActions,
    onGameLongClick: (LibraryGame) -> Unit,
) {
    items(games.chunked(columns), key = { row -> "game-$keyPrefix-${row.first().game.id}" }) { row ->
        Row(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = CardSpacing),
            horizontalArrangement = Arrangement.spacedBy(CardSpacing),
        ) {
            row.forEach { game ->
                LibraryGameCard(
                    // Store badges are the owner's business; desktop only shows them on your own profile.
                    entry = game.copy(
                        hasSteamImport = isSelf && game.hasSteamImport,
                        hasEpicImport = isSelf && game.hasEpicImport,
                        achievementsTotal = if (showAchievements) game.achievementsTotal else 0,
                    ),
                    onClick = { actions.onLibraryGameClick(game) },
                    onLongClick = if (isSelf) ({ onGameLongClick(game) }) else null,
                    playingNow = game.game.id == playingId,
                    modifier = Modifier.weight(1f),
                )
            }
            repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun LibrarySectionTitle(
    icon: ImageVector?,
    title: String,
    count: String?,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp)
            .height(48.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (icon != null) Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
        Row(
            modifier = Modifier.semantics(mergeDescendants = true) { heading() },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            if (count != null) CountBadge(count, container = HydraColors.Indicator, content = HydraColors.Body)
        }
    }
}

/** Covers still loading: a row of placeholders the size of the cards. */
@Composable
private fun CoverSkeletonRow(columns: Int) {
    Row(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = CardSpacing),
        horizontalArrangement = Arrangement.spacedBy(CardSpacing),
    ) {
        repeat(columns) {
            Box(
                Modifier
                    .weight(1f)
                    .aspectRatio(2f / 3f)
                    .clip(RoundedCornerShape(4.dp))
                    .background(HydraColors.SurfaceHighest.copy(alpha = 0.55f)),
            )
        }
    }
}

@Composable
private fun LoadMoreFailed(onRetry: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        Text(stringResource(R.string.profile_load_more_failed), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        TextButton(onClick = onRetry) {
            Text(stringResource(R.string.profile_try_again), style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted)
        }
    }
}

/** Each review opens its thread (LBX-1099); the game in its header opens the game. */
private fun LazyListScope.reviewsTab(profile: UserProfile, actions: ProfileActions) {
    if (profile.reviews.isEmpty()) {
        item(key = "reviews-empty") {
            EmptyState(
                icon = HydraIcons.Star,
                title = stringResource(R.string.profile_no_reviews),
                message = stringResource(R.string.profile_no_reviews_message),
            )
        }
        return
    }
    item(key = "reviews-top") { Spacer(Modifier.height(12.dp)) }
    items(profile.reviews, key = { "review-${it.id}" }) { review ->
        ReviewCard(
            review = review,
            header = ReviewHeader.Game,
            onHeaderClick = { actions.onGameClick(review.game.id) },
            onClick = { actions.onReviewClick(review.game.id, review.id) },
            onVote = actions.reviewActions.voteOn(review),
            onDelete = actions.reviewActions.deleteOf(review),
            onReport = actions.reviewActions.reportOf(review),
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
        )
    }
}

@Composable
private fun SouvenirVisibilityDialog(current: ProfileVisibility?, onSelect: (ProfileVisibility) -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        title = { Text(stringResource(R.string.profile_souvenir_visibility)) },
        text = {
            Column {
                ProfileVisibility.entries.forEach { option ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .selectable(selected = option == current, role = Role.RadioButton, onClick = { onSelect(option) }),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(
                            selected = option == current,
                            onClick = null,
                            colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
                        )
                        Text(option.label(), style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted, modifier = Modifier.padding(start = 12.dp))
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.profile_cancel), color = HydraColors.Muted) }
        },
    )
}

@Composable
private fun DeleteSouvenirDialog(onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
        title = { Text(stringResource(R.string.profile_delete_souvenir_title)) },
        text = { Text(stringResource(R.string.profile_delete_souvenir_text)) },
        confirmButton = {
            TextButton(onClick = onConfirm) { Text(stringResource(R.string.profile_delete), color = HydraColors.ErrorText) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.profile_cancel), color = HydraColors.Muted) }
        },
    )
}
