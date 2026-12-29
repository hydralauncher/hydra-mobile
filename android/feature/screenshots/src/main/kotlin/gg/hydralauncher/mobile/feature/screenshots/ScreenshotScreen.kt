package gg.hydralauncher.mobile.feature.screenshots

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.takeOrElse
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.BannerBackground
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotComment
import gg.hydralauncher.mobile.core.model.ScreenshotCommentSort
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalAppCoroutineScope
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ScreenshotMedia
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.rememberScreenshotReveal
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import gg.hydralauncher.mobile.core.ui.rememberVoteHaptic
import gg.hydralauncher.mobile.core.ui.screenshotGameTitle
import gg.hydralauncher.mobile.core.ui.screenshotImageCacheKey
import java.text.DateFormat
import java.util.Date
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.launch

private sealed interface ScreenshotDialog {
    data object Settings : ScreenshotDialog
    data object Delete : ScreenshotDialog
    data object Report : ScreenshotDialog
    data class ReportComment(val comment: ScreenshotComment) : ScreenshotDialog
    data class DeleteComment(val comment: ScreenshotComment) : ScreenshotDialog
}

@Composable
internal fun ScreenshotScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onBrowse: (screenshot: ScreenshotRef, browse: List<String>) -> Unit,
    viewModel: ScreenshotViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val appScope = LocalAppCoroutineScope.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = resources.getString(event.message)
            if (event == ScreenshotEvent.Deleted) {
                appScope.launch { snackbar.showSnackbar(message) }
                onBack()
            } else {
                snackbar.showSnackbar(message)
            }
        }
    }
    var dialog by remember { mutableStateOf<ScreenshotDialog?>(null) }
    val screenshot = (state.load as? ScreenshotLoad.Ready)?.screenshot
    val context = LocalContext.current
    val chooserTitle = stringResource(R.string.screenshots_share)
    var exporting by remember { mutableStateOf(false) }
    fun export(save: Boolean) {
        val shot = screenshot ?: return
        val url = shot.imageUrl ?: return
        if (exporting) return
        exporting = true
        appScope.launch {
            val message = try {
                if (save) {
                    saveScreenshotToGallery(context, url, shot.id)
                    R.string.screenshots_saved_to_device
                } else {
                    shareScreenshot(context, url, shot.id, chooserTitle)
                    null
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                R.string.screenshots_export_failed
            } finally {
                exporting = false
            }
            message?.let { snackbar.showSnackbar(resources.getString(it)) }
        }
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = when {
                screenshot != null -> screenshotGameTitle(screenshot)
                state.load == ScreenshotLoad.Loading -> ""
                else -> stringResource(R.string.screenshots_title)
            },
            navigationIcon = {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.screenshots_back),
                    onClick = onBack,
                )
            },
            actions = {
                if (screenshot != null) {
                    ScreenshotMenu(screenshot, onSelect = { dialog = it }, onShare = { export(save = false) }, onSave = { export(save = true) })
                }
            },
        )
        val onPrevious = viewModel.neighbor(-1)?.let { previous -> { onBrowse(previous, viewModel.browseKeys) } }
        val onNext = viewModel.neighbor(1)?.let { next -> { onBrowse(next, viewModel.browseKeys) } }
        when (val load = state.load) {
            ScreenshotLoad.Loading -> ScreenshotSkeleton(onPrevious = onPrevious, onNext = onNext)
            ScreenshotLoad.Unavailable -> EmptyState(
                icon = HydraIcons.Lock,
                title = stringResource(R.string.screenshots_unavailable),
                message = stringResource(R.string.screenshots_unavailable_message),
            )
            ScreenshotLoad.Withheld -> EmptyState(
                icon = HydraIcons.EyeOff,
                title = stringResource(R.string.screenshots_withheld),
                message = stringResource(R.string.screenshots_withheld_message),
            )
            ScreenshotLoad.AdultContentHidden -> AdultContentHiddenState(stringResource(R.string.screenshots_back), onBack)
            ScreenshotLoad.Error -> EmptyState(
                icon = HydraIcons.WifiOff,
                title = stringResource(R.string.screenshots_load_failed),
                message = stringResource(R.string.screenshots_load_failed_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.screenshots_retry),
                        onClick = viewModel::refresh,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            is ScreenshotLoad.Ready -> ScreenshotBody(
                screenshot = load.screenshot,
                state = state,
                viewModel = viewModel,
                onProfileClick = onProfileClick,
                onGameClick = onGameClick,
                onDialog = { dialog = it },
                onPrevious = onPrevious,
                onNext = onNext,
                modifier = Modifier.weight(1f),
            )
        }
    }

    when (val open = dialog) {
        null -> Unit
        ScreenshotDialog.Settings -> screenshot?.let {
            ScreenshotSettingsSheet(
                screenshot = it,
                commentsFeature = state.features.comments,
                onDismiss = { dialog = null },
                onSave = { edit ->
                    dialog = null
                    viewModel.save(edit)
                },
            )
        }
        ScreenshotDialog.Delete -> ConfirmDialog(
            title = stringResource(R.string.screenshots_delete_title),
            text = stringResource(R.string.screenshots_delete_text),
            confirm = stringResource(R.string.screenshots_delete),
            onConfirm = {
                dialog = null
                viewModel.delete()
            },
            onDismiss = { dialog = null },
        )
        ScreenshotDialog.Report -> ScreenshotReportSheet(
            forComment = false,
            onDismiss = { dialog = null },
            onSubmit = { reason, description ->
                dialog = null
                viewModel.report(reason, description)
            },
        )
        is ScreenshotDialog.ReportComment -> ScreenshotReportSheet(
            forComment = true,
            onDismiss = { dialog = null },
            onSubmit = { reason, description ->
                dialog = null
                viewModel.reportComment(open.comment, reason, description)
            },
        )
        is ScreenshotDialog.DeleteComment -> ConfirmDialog(
            title = stringResource(R.string.screenshots_comment_delete_title),
            text = stringResource(R.string.screenshots_comment_delete_text),
            confirm = stringResource(R.string.screenshots_comment_delete),
            onConfirm = {
                dialog = null
                viewModel.deleteComment(open.comment)
            },
            onDismiss = { dialog = null },
        )
    }
}

@Composable
private fun ScreenshotMenu(screenshot: Screenshot, onSelect: (ScreenshotDialog) -> Unit, onShare: () -> Unit, onSave: () -> Unit) {
    val signedIn = LocalAccountAccess.current.signedIn
    val owner = screenshot.isMine
    val exportable = screenshot.imageUrl != null && (owner || screenshot.isApproved)
    val reportable = !owner && signedIn && screenshot.isApproved
    if (!owner && !exportable && !reportable) return
    var open by remember { mutableStateOf(false) }
    Box {
        HydraTopBarButton(
            icon = HydraIcons.MoreVertical,
            contentDescription = stringResource(R.string.screenshots_more),
            onClick = { open = true },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(8.dp), containerColor = HydraColors.SurfaceHigh) {
            if (exportable) {
                MenuItem(HydraIcons.Share, stringResource(R.string.screenshots_share)) {
                    open = false
                    onShare()
                }
                if (canSaveToGallery) {
                    MenuItem(HydraIcons.Download, stringResource(R.string.screenshots_save_to_device)) {
                        open = false
                        onSave()
                    }
                }
            }
            if (owner) {
                MenuItem(HydraIcons.Settings, stringResource(R.string.screenshots_settings)) {
                    open = false
                    onSelect(ScreenshotDialog.Settings)
                }
                MenuItem(HydraIcons.Trash, stringResource(R.string.screenshots_delete), destructive = true) {
                    open = false
                    onSelect(ScreenshotDialog.Delete)
                }
            } else if (reportable) {
                MenuItem(HydraIcons.Flag, stringResource(R.string.screenshots_report)) {
                    open = false
                    onSelect(ScreenshotDialog.Report)
                }
            }
        }
    }
}

@Composable
private fun MenuItem(icon: ImageVector, label: String, destructive: Boolean = false, onClick: () -> Unit) {
    val color = if (destructive) HydraColors.ErrorText else HydraColors.Muted
    DropdownMenuItem(
        text = { Text(label, style = MaterialTheme.typography.bodyMedium, color = color) },
        leadingIcon = { Icon(icon, contentDescription = null, tint = if (destructive) color else HydraColors.Body, modifier = Modifier.size(18.dp)) },
        onClick = onClick,
    )
}

@Composable
private fun ScreenshotBody(
    screenshot: Screenshot,
    state: ScreenshotUiState,
    viewModel: ScreenshotViewModel,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onDialog: (ScreenshotDialog) -> Unit,
    onPrevious: (() -> Unit)?,
    onNext: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val reveal = rememberScreenshotReveal(screenshot)
    var fullscreen by rememberSaveable { mutableStateOf(false) }
    val feed = state.feed
    val signedIn = LocalAccountAccess.current.signedIn
    val promptSignIn = rememberSignInSnackbar()
    val signInToLike = stringResource(R.string.screenshots_sign_in_to_like)
    val signInToVote = stringResource(R.string.screenshots_sign_in_to_vote)
    Column(modifier) {
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(bottom = 16.dp)) {
            item(key = "media") {
                BrowsableMedia(onPrevious = onPrevious, onNext = onNext) {
                    ScreenshotMedia(
                        screenshot = screenshot,
                        reveal = reveal,
                        onClick = { if (screenshot.imageUrl != null) fullscreen = true },
                        large = true,
                    )
                }
            }
            item(key = "details") {
                ScreenshotDetails(
                    screenshot = screenshot,
                    onProfileClick = onProfileClick,
                    onGameClick = onGameClick,
                    onLike = {
                        if (signedIn) {
                            viewModel.toggleLike()
                        } else {
                            promptSignIn(signInToLike)
                            false
                        }
                    },
                )
            }
            if (state.features.comments) {
                item(key = "comments-header") {
                    CommentsHeader(feed, onSort = viewModel::setCommentSort)
                }
                itemsIndexed(feed.comments, key = { _, comment -> comment.id }) { index, comment ->
                    CommentRow(
                        comment = comment,
                        isScreenshotOwner = comment.author.id == screenshot.owner.id,
                        signedIn = signedIn,
                        onProfileClick = { onProfileClick(comment.author) },
                        onVote = { vote ->
                            if (signedIn) {
                                viewModel.vote(comment, vote)
                            } else {
                                promptSignIn(signInToVote)
                                false
                            }
                        },
                        onEdit = { viewModel.startEditing(comment) },
                        onDelete = { onDialog(ScreenshotDialog.DeleteComment(comment)) },
                        onReport = { onDialog(ScreenshotDialog.ReportComment(comment)) },
                        modifier = if (index > 0) Modifier.padding(top = 8.dp) else Modifier,
                    )
                }
                item(key = "comments-footer") {
                    CommentsFooter(feed, onRetry = viewModel::retryComments, onMore = viewModel::loadMoreComments)
                }
            }
        }
        if (state.features.comments) {
            CommentBar(
                screenshot = screenshot,
                draft = state.draft,
                onTextChange = viewModel::updateDraft,
                onCancelEdit = viewModel::cancelEditing,
                onSubmit = viewModel::submit,
            )
        }
    }
    if (fullscreen && screenshot.imageUrl != null) {
        FullscreenImageViewer(
            url = screenshot.imageUrl!!,
            contentDescription = screenshot.description,
            onDismiss = { fullscreen = false },
            closeLabel = stringResource(R.string.screenshots_close),
            cacheKey = screenshotImageCacheKey(screenshot.imageUrl!!),
        )
    }
}

@Composable
private fun ScreenshotSkeleton(onPrevious: (() -> Unit)?, onNext: (() -> Unit)?) {
    val block = HydraColors.SurfaceLow
    Column(Modifier.fillMaxSize()) {
        BrowsableMedia(onPrevious = onPrevious, onNext = onNext) {
            Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(block, RoundedCornerShape(8.dp)))
        }
        Column(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(Modifier.width(200.dp).height(22.dp).background(block, RoundedCornerShape(4.dp)))
            Box(Modifier.width(240.dp).height(20.dp).background(block, RoundedCornerShape(4.dp)))
            Box(Modifier.width(180.dp).height(16.dp).background(block, RoundedCornerShape(4.dp)))
            Box(Modifier.width(64.dp).height(36.dp).background(block, RoundedCornerShape(8.dp)))
        }
    }
}

@Composable
private fun BrowsableMedia(
    onPrevious: (() -> Unit)?,
    onNext: (() -> Unit)?,
    media: @Composable () -> Unit,
) {
    val latestPrevious by rememberUpdatedState(onPrevious)
    val latestNext by rememberUpdatedState(onNext)
    val swipeThreshold = with(LocalDensity.current) { 64.dp.toPx() }
    Box(
        Modifier
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .pointerInput(Unit) {
                var dragged = 0f
                detectHorizontalDragGestures(
                    onDragStart = { dragged = 0f },
                    onDragEnd = {
                        when {
                            dragged > swipeThreshold -> latestPrevious?.invoke()
                            dragged < -swipeThreshold -> latestNext?.invoke()
                        }
                    },
                ) { _, amount -> dragged += amount }
            },
    ) {
        media()
        onPrevious?.let {
            HydraIconButton(
                icon = HydraIcons.ChevronLeft,
                contentDescription = stringResource(R.string.screenshots_previous),
                onClick = it,
                style = HydraIconButtonStyle.Scrim,
                size = 36.dp,
                iconSize = 20.dp,
                modifier = Modifier.align(Alignment.CenterStart).padding(8.dp),
            )
        }
        onNext?.let {
            HydraIconButton(
                icon = HydraIcons.ChevronRight,
                contentDescription = stringResource(R.string.screenshots_next),
                onClick = it,
                style = HydraIconButtonStyle.Scrim,
                size = 36.dp,
                iconSize = 20.dp,
                modifier = Modifier.align(Alignment.CenterEnd).padding(8.dp),
            )
        }
    }
}

@Composable
private fun ScreenshotDetails(
    screenshot: Screenshot,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onLike: () -> Boolean,
) {
    val dates = remember { DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT) }
    Column(
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        screenshot.description?.let {
            Text(it, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold), color = HydraColors.Muted)
        }
        if (screenshot.isMine && screenshot.descriptionHiddenFromOthers) {
            Text(stringResource(R.string.screenshots_description_hidden), style = MaterialTheme.typography.labelMedium, color = HydraColors.Warning)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                modifier = Modifier.clickable(role = Role.Button) { onProfileClick(screenshot.owner) },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                UserAvatar(screenshot.owner, size = 20.dp)
                Text(screenshot.owner.displayName, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = HydraColors.Muted, maxLines = 1)
            }
            Text("·", color = HydraColors.Secondary)
            val gameId = screenshot.game.gameId
            Row(
                modifier = Modifier
                    .weight(1f, fill = false)
                    .then(if (gameId != null) Modifier.clickable(role = Role.Button) { onGameClick(gameId) } else Modifier),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                NetworkImage(screenshot.game.iconUrl, contentDescription = null, modifier = Modifier.size(18.dp).background(HydraColors.SurfaceLow, RoundedCornerShape(4.dp)))
                Text(
                    screenshotGameTitle(screenshot),
                    style = MaterialTheme.typography.bodyMedium,
                    color = HydraColors.Body,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                stringResource(R.string.screenshots_taken_on, dates.format(Date(screenshot.capturedAt))),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
            if (screenshot.isMine) screenshot.visibility?.let { VisibilityTag(it) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PillButton(
                icon = if (screenshot.likedByMe) HydraIcons.HeartFilled else HydraIcons.Heart,
                text = screenshot.likes.toString(),
                selected = screenshot.likedByMe,
                enabled = screenshot.isApproved,
                onClick = onLike,
            )
        }
    }
}

@Composable
private fun VisibilityTag(visibility: ProfileVisibility?) {
    val (icon, label) = when (visibility) {
        ProfileVisibility.Private -> HydraIcons.Lock to R.string.screenshots_visibility_only_me
        ProfileVisibility.FriendsOnly -> HydraIcons.Friends to R.string.screenshots_visibility_friends
        else -> HydraIcons.Globe to R.string.screenshots_visibility_everyone
    }
    Row(
        modifier = Modifier
            .background(HydraColors.Indicator, RoundedCornerShape(4.dp))
            .padding(horizontal = 8.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(12.dp))
        Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = HydraColors.Body)
    }
}

private val PillHeight = 36.dp
private val CommentRowVerticalPadding = 14.dp
private val CommentVotesGap = 12.dp
private val CommentBannerScrim = Brush.horizontalGradient(listOf(Color(0xBF000000), Color(0x99000000)))

@Composable
private fun PillButton(
    icon: ImageVector,
    text: String,
    selected: Boolean,
    onClick: () -> Boolean,
    enabled: Boolean = true,
) {
    val voteHaptic = rememberVoteHaptic()
    OutlinedButton(
        onClick = { if (onClick()) voteHaptic(selected) },
        enabled = enabled,
        modifier = Modifier.heightIn(min = PillHeight),
        shape = RoundedCornerShape(8.dp),
        contentPadding = PaddingValues(horizontal = 12.dp),
        border = BorderStroke(1.dp, if (selected) HydraColors.Muted else HydraColors.Border),
        colors = ButtonDefaults.outlinedButtonColors(
            containerColor = if (selected) HydraColors.Indicator else Color.Transparent,
            contentColor = if (selected) HydraColors.Muted else HydraColors.Body,
            disabledContentColor = HydraColors.Disabled,
        ),
    ) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(16.dp))
        Text(text, style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(start = 6.dp))
    }
}

@Composable
private fun CommentsHeader(feed: CommentFeed, onSort: (ScreenshotCommentSort) -> Unit) {
    Column {
        HydraDivider(Modifier.padding(top = 8.dp), color = HydraColors.Border)
        Row(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(HydraIcons.Message, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
            Text(
                if (feed.total > 0) pluralStringResource(R.plurals.screenshots_comment_count, feed.total, feed.total) else stringResource(R.string.screenshots_comments),
                style = MaterialTheme.typography.titleSmall,
                color = HydraColors.Muted,
                modifier = Modifier.weight(1f),
            )
            if (feed.total > 1) {
                HydraChip(label = stringResource(R.string.screenshots_sort_recent), onClick = { onSort(ScreenshotCommentSort.Newest) }, selected = feed.sort == ScreenshotCommentSort.Newest)
                HydraChip(label = stringResource(R.string.screenshots_sort_top), onClick = { onSort(ScreenshotCommentSort.Top) }, selected = feed.sort == ScreenshotCommentSort.Top)
            }
        }
    }
}

@Composable
private fun CommentsFooter(feed: CommentFeed, onRetry: () -> Unit, onMore: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
        when {
            feed.loading -> CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            feed.failed -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.screenshots_comments_failed), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                HydraTextButton(text = stringResource(R.string.screenshots_retry), onClick = onRetry, color = HydraColors.Muted)
            }
            feed.loaded && feed.comments.isEmpty() -> Text(stringResource(R.string.screenshots_no_comments), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
            feed.nextCursor != null -> HydraButton(
                text = stringResource(R.string.screenshots_more_comments),
                onClick = onMore,
                style = HydraButtonStyle.Outline,
                height = 40.dp,
            )
        }
    }
}

@Composable
private fun CommentRow(
    comment: ScreenshotComment,
    isScreenshotOwner: Boolean,
    signedIn: Boolean,
    onProfileClick: () -> Unit,
    onVote: (Vote) -> Boolean,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onReport: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val body = remember(comment.bodyHtml) {
        val html = AnnotatedString.fromHtml(comment.bodyHtml)
        html.subSequence(0, html.trimEnd().length)
    }
    val pillTouchInset = ((LocalMinimumInteractiveComponentSize.current.takeOrElse { 0.dp } - PillHeight) / 2).coerceAtLeast(0.dp)
    val detailColor = if (comment.authorBannerUrl == null) HydraColors.Secondary else HydraColors.Body
    Column(modifier.padding(start = 8.dp, end = 8.dp, top = 8.dp, bottom = (CommentRowVerticalPadding - pillTouchInset).coerceAtLeast(0.dp))) {
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))) {
            BannerBackground(comment.authorBannerUrl, CommentBannerScrim)
            Row(
                modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Box(Modifier.clickable(role = Role.Button, onClick = onProfileClick)) { UserAvatar(comment.author, size = 32.dp) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            comment.author.displayName,
                            style = MaterialTheme.typography.labelLarge,
                            color = HydraColors.Muted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false).clickable(role = Role.Button, onClick = onProfileClick),
                        )
                        if (isScreenshotOwner) {
                            Text(
                                stringResource(R.string.screenshots_author),
                                style = MaterialTheme.typography.labelSmall,
                                color = HydraColors.Muted,
                                modifier = Modifier.background(HydraColors.Indicator, RoundedCornerShape(4.dp)).padding(horizontal = 4.dp),
                            )
                        }
                    }
                    val time = formatRelativeTime(comment.createdAt)
                    Text(
                        if (comment.editedAt != null) stringResource(R.string.screenshots_edited, time) else time,
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = detailColor,
                        maxLines = 1,
                    )
                }
                CommentMenu(comment, signedIn, detailColor, onEdit, onDelete, onReport)
            }
        }
        Column(Modifier.padding(horizontal = 8.dp)) {
            if (comment.isHidden) {
                Text(
                    stringResource(R.string.screenshots_comment_hidden),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Warning,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
            Text(
                body,
                style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
                color = HydraColors.Muted,
                modifier = Modifier.padding(top = 8.dp),
            )
            val upvoted = comment.votes.myVote == Vote.Up
            val downvoted = comment.votes.myVote == Vote.Down
            Row(modifier = Modifier.padding(top = (CommentVotesGap - pillTouchInset).coerceAtLeast(0.dp)), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PillButton(
                    icon = if (upvoted) HydraIcons.ThumbsUpFilled else HydraIcons.ThumbsUp,
                    text = comment.votes.upvotes.toString(),
                    selected = upvoted,
                    onClick = { onVote(Vote.Up) },
                )
                PillButton(
                    icon = if (downvoted) HydraIcons.ThumbsDownFilled else HydraIcons.ThumbsDown,
                    text = comment.votes.downvotes.toString(),
                    selected = downvoted,
                    onClick = { onVote(Vote.Down) },
                )
            }
        }
    }
}

@Composable
private fun CommentMenu(
    comment: ScreenshotComment,
    signedIn: Boolean,
    tint: Color,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onReport: () -> Unit,
) {
    val canReport = signedIn && !comment.isOwn
    if (!comment.isOwn && !comment.canDelete && !canReport) return
    var open by remember { mutableStateOf(false) }
    Box {
        HydraIconButton(
            icon = HydraIcons.MoreVertical,
            contentDescription = stringResource(R.string.screenshots_comment_options),
            onClick = { open = true },
            style = HydraIconButtonStyle.Plain,
            size = 40.dp,
            iconSize = 18.dp,
            tint = tint,
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(8.dp), containerColor = HydraColors.SurfaceHigh) {
            if (comment.isOwn) {
                MenuItem(HydraIcons.Pencil, stringResource(R.string.screenshots_comment_edit)) {
                    open = false
                    onEdit()
                }
            }
            if (canReport) {
                MenuItem(HydraIcons.Flag, stringResource(R.string.screenshots_comment_report)) {
                    open = false
                    onReport()
                }
            }
            if (comment.canDelete) {
                MenuItem(HydraIcons.Trash, stringResource(R.string.screenshots_comment_delete), destructive = true) {
                    open = false
                    onDelete()
                }
            }
        }
    }
}

@Composable
private fun CommentBar(
    screenshot: Screenshot,
    draft: CommentDraft,
    onTextChange: (String) -> Unit,
    onCancelEdit: () -> Unit,
    onSubmit: () -> Unit,
) {
    val account = LocalAccountAccess.current
    Column(
        Modifier
            .fillMaxWidth()
            .background(HydraColors.NavigationBar)
            .navigationBarsPadding()
            .imePadding(),
    ) {
        HydraDivider()
        Column(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            val notice = when {
                !account.signedIn -> null
                !screenshot.isApproved -> R.string.screenshots_comments_unavailable
                !screenshot.commentsEnabled -> R.string.screenshots_comments_off
                !screenshot.canComment -> R.string.screenshots_comments_limited
                else -> null
            }
            when {
                !account.signedIn -> Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.screenshots_sign_in_to_comment),
                        style = MaterialTheme.typography.bodyMedium,
                        color = HydraColors.Secondary,
                        modifier = Modifier.weight(1f),
                    )
                    HydraTextButton(text = stringResource(R.string.screenshots_sign_in), onClick = account.signIn, color = HydraColors.Muted)
                }
                notice != null -> Text(
                    stringResource(notice),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    modifier = Modifier.heightIn(min = 40.dp).padding(vertical = 10.dp),
                )
                else -> {
                    if (draft.editing != null) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(HydraIcons.Pencil, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
                            Text(
                                stringResource(R.string.screenshots_editing_comment),
                                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                                color = HydraColors.Secondary,
                                modifier = Modifier.weight(1f).padding(start = 6.dp),
                            )
                            HydraTextButton(text = stringResource(R.string.screenshots_cancel), onClick = onCancelEdit, color = HydraColors.Muted)
                        }
                    }
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = draft.text,
                            onValueChange = onTextChange,
                            modifier = Modifier.weight(1f),
                            placeholder = { Text(stringResource(R.string.screenshots_comment_placeholder), color = HydraColors.Placeholder) },
                            textStyle = MaterialTheme.typography.bodyMedium,
                            maxLines = 5,
                            enabled = !draft.submitting,
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                            shape = RoundedCornerShape(8.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = HydraColors.Muted.copy(alpha = 0.45f),
                                unfocusedBorderColor = HydraColors.Border,
                                disabledBorderColor = HydraColors.Border,
                                focusedContainerColor = HydraColors.SurfaceLow,
                                unfocusedContainerColor = HydraColors.SurfaceLow,
                                disabledContainerColor = HydraColors.SurfaceLow,
                                cursorColor = HydraColors.Muted,
                                focusedTextColor = HydraColors.Muted,
                                unfocusedTextColor = HydraColors.Muted,
                                disabledTextColor = HydraColors.Secondary,
                            ),
                        )
                        HydraIconButton(
                            icon = HydraIcons.Send,
                            contentDescription = stringResource(if (draft.editing != null) R.string.screenshots_save_comment else R.string.screenshots_post_comment),
                            onClick = onSubmit,
                            enabled = draft.canSubmit,
                            style = HydraIconButtonStyle.Outline,
                            size = 56.dp,
                            iconSize = 20.dp,
                            tint = HydraColors.Muted,
                        )
                    }
                    if (draft.text.isNotEmpty()) {
                        Text(
                            stringResource(R.string.screenshots_counter, draft.text.length, COMMENT_MAX_LENGTH),
                            style = MaterialTheme.typography.labelMedium,
                            color = HydraColors.Placeholder,
                            modifier = Modifier.align(Alignment.End),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun ConfirmDialog(title: String, text: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = { TextButton(onClick = onConfirm) { Text(confirm, color = HydraColors.ErrorText) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.screenshots_cancel), color = HydraColors.Muted) } },
    )
}

private val ScreenshotEvent.message: Int
    get() = when (this) {
        ScreenshotEvent.LikeFailed -> R.string.screenshots_like_failed
        ScreenshotEvent.Reported -> R.string.screenshots_reported
        ScreenshotEvent.AlreadyReported -> R.string.screenshots_already_reported
        ScreenshotEvent.ReportRateLimited -> R.string.screenshots_report_rate_limited
        ScreenshotEvent.ReportFailed -> R.string.screenshots_report_failed
        ScreenshotEvent.Saved -> R.string.screenshots_saved
        ScreenshotEvent.DescriptionHidden -> R.string.screenshots_description_hidden
        ScreenshotEvent.TitleNotAllowed -> R.string.screenshots_title_not_allowed
        ScreenshotEvent.SaveRateLimited -> R.string.screenshots_save_rate_limited
        ScreenshotEvent.SaveFailed -> R.string.screenshots_save_failed
        ScreenshotEvent.Deleted -> R.string.screenshots_deleted
        ScreenshotEvent.DeleteFailed -> R.string.screenshots_delete_failed
        ScreenshotEvent.CommentPosted -> R.string.screenshots_comment_posted
        ScreenshotEvent.CommentUpdated -> R.string.screenshots_comment_updated
        ScreenshotEvent.CommentHidden -> R.string.screenshots_comment_hidden
        ScreenshotEvent.CommentRateLimited -> R.string.screenshots_comment_rate_limited
        ScreenshotEvent.CommentNotAllowed -> R.string.screenshots_comment_not_allowed
        ScreenshotEvent.CommentFailed -> R.string.screenshots_comment_failed
        ScreenshotEvent.CommentDeleted -> R.string.screenshots_comment_deleted
        ScreenshotEvent.CommentDeleteFailed -> R.string.screenshots_comment_delete_failed
        ScreenshotEvent.VoteFailed -> R.string.screenshots_vote_failed
        ScreenshotEvent.CommentReported -> R.string.screenshots_comment_reported
    }

