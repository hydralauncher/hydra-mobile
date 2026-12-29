package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReply
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.BlockedNotice
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalAppCoroutineScope
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ReviewReportSheet
import gg.hydralauncher.mobile.core.ui.ReviewScoreTag
import gg.hydralauncher.mobile.core.ui.TranslatableBody
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.formatReviewDate
import gg.hydralauncher.mobile.core.ui.messageRes
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import gg.hydralauncher.mobile.core.ui.rememberVoteHaptic
import kotlinx.coroutines.launch

@Composable
internal fun ReviewThreadScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    viewModel: ReviewThreadViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val appScope = LocalAppCoroutineScope.current
    val resources = LocalResources.current
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    val signInToVote = stringResource(R.string.thread_sign_in_to_vote)
    val replyFocus = remember { FocusRequester() }
    var reportTarget by remember { mutableStateOf<ReportTarget?>(null) }

    reportTarget?.let { target ->
        ReviewReportSheet(
            forReply = target is ReportTarget.Reply,
            onDismiss = { reportTarget = null },
            onSubmit = { reason, description ->
                if (reportTarget != null) {
                    reportTarget = null
                    appScope.launch {
                        val result = when (target) {
                            ReportTarget.Review -> viewModel.reportReview(reason, description)
                            is ReportTarget.Reply -> viewModel.reportReply(target.id, reason, description)
                        }
                        snackbar.showSnackbar(resources.getString(result.messageRes), duration = SnackbarDuration.Short)
                    }
                }
            },
        )
    }

    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                ReviewThreadEvent.VoteFailed -> R.string.thread_vote_failed
                ReviewThreadEvent.ReplyPosted -> R.string.thread_reply_posted
                ReviewThreadEvent.ReplyFailed -> R.string.thread_reply_failed
                ReviewThreadEvent.ReplyDeleted -> R.string.thread_reply_deleted
                ReviewThreadEvent.DeleteFailed -> R.string.thread_delete_failed
                ReviewThreadEvent.ReviewDeleted -> R.string.thread_review_deleted
                ReviewThreadEvent.ReviewDeleteFailed -> R.string.thread_review_delete_failed
            }
            if (event == ReviewThreadEvent.ReviewDeleted) {
                onBack()
                appScope.launch { snackbar.showSnackbar(resources.getString(message), duration = SnackbarDuration.Short) }
            } else {
                snackbar.showSnackbar(resources.getString(message), duration = SnackbarDuration.Short)
            }
        }
    }

    ReviewThreadContent(
        uiState = uiState,
        signedIn = account.signedIn,
        replyFocus = replyFocus,
        onBack = onBack,
        onRetry = viewModel::retry,
        isRefreshing = refreshing,
        onRefresh = viewModel::pullToRefresh,
        onLoadMore = viewModel::loadMore,
        onProfileClick = onProfileClick,
        onVoteReview = { vote ->
            if (account.signedIn) {
                viewModel.voteReview(vote)
            } else {
                promptSignIn(signInToVote)
                false
            }
        },
        onVoteReply = { reply, vote ->
            if (account.signedIn) {
                viewModel.voteReply(reply.id, vote)
            } else {
                promptSignIn(signInToVote)
                false
            }
        },
        onReply = { replyFocus.requestFocus() },
        onSignIn = account.signIn,
        onReplyTextChange = viewModel::setReplyText,
        onCancelReply = viewModel::cancelReply,
        onSubmitReply = viewModel::submitReply,
        onDeleteReply = { reply -> viewModel.deleteReply(reply.id) },
        onDeleteReview = viewModel::deleteReview,
        onReportReply = { reply -> reportTarget = ReportTarget.Reply(reply.id) },
        onReportReview = { reportTarget = ReportTarget.Review },
    )
}

private sealed interface ReportTarget {
    data object Review : ReportTarget
    data class Reply(val id: String) : ReportTarget
}

@Composable
internal fun ReviewThreadContent(
    uiState: ReviewThreadUiState,
    signedIn: Boolean,
    replyFocus: FocusRequester,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    onLoadMore: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onVoteReview: (Vote) -> Boolean,
    onVoteReply: (ReviewReply, Vote) -> Boolean,
    onReply: () -> Unit,
    onSignIn: () -> Unit,
    onReplyTextChange: (String) -> Unit,
    onCancelReply: () -> Unit,
    onSubmitReply: () -> Unit,
    onDeleteReply: (ReviewReply) -> Unit,
    onDeleteReview: () -> Unit,
    onReportReply: (ReviewReply) -> Unit,
    onReportReview: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        val gameTitle = (uiState as? ReviewThreadUiState.Success)?.review?.game?.title?.takeIf { it.isNotBlank() }
        HydraTopAppBar(
            title = gameTitle ?: stringResource(R.string.thread_title),
            overline = gameTitle?.let { stringResource(R.string.thread_title) },
            navigationIcon = {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.game_back),
                    onClick = onBack,
                )
            },
        )
        HydraDivider()
        when (uiState) {
            ReviewThreadUiState.Loading -> PageSpinner(Modifier.padding(top = 32.dp))
            ReviewThreadUiState.NotFound -> EmptyState(
                icon = HydraIcons.Message,
                title = stringResource(R.string.thread_not_found),
                message = stringResource(R.string.thread_not_found_message),
            )
            ReviewThreadUiState.AdultContentHidden -> AdultContentHiddenState(stringResource(R.string.game_back), onBack)
            ReviewThreadUiState.Error -> EmptyState(
                icon = HydraIcons.Info,
                title = stringResource(R.string.game_error),
                message = stringResource(R.string.game_error_message),
                action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
            )
            is ReviewThreadUiState.Success -> {
                val feed = uiState.feed
                // One flying avatar per person: the review's author, then each replier's first reply.
                val sharedAvatarReplies = remember(feed.replies, uiState.review.author.id) {
                    val seen = mutableSetOf(uiState.review.author.id)
                    feed.replies.filter { seen.add(it.author.id) }.mapTo(HashSet()) { it.id }
                }
                HydraPullToRefreshBox(
                    isRefreshing = isRefreshing,
                    onRefresh = onRefresh,
                    modifier = Modifier.weight(1f),
                ) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 24.dp),
                    ) {
                        item(key = "review") {
                            ThreadReview(
                                review = uiState.review,
                                onProfileClick = { onProfileClick(uiState.review.author) },
                                onVote = onVoteReview,
                                onReply = if (signedIn && uiState.canReply) onReply else null,
                                onDelete = if (uiState.review.isOwn) onDeleteReview else null,
                                onReport = if (signedIn && !uiState.review.isOwn) onReportReview else null,
                            )
                        }
                        item(key = "replies-header") {
                            Column {
                                HydraDivider(Modifier.padding(top = 20.dp, bottom = 8.dp))
                                RepliesHeader(count = maxOf(feed.totalCount, uiState.review.replyCount, feed.replies.size))
                            }
                        }
                        items(feed.replies, key = { it.id }) { reply ->
                            ReplyItem(
                                reply = reply,
                                sharedAvatar = reply.id in sharedAvatarReplies,
                                onProfileClick = { onProfileClick(reply.author) },
                                onVote = { vote -> onVoteReply(reply, vote) },
                                onDelete = if (reply.isOwn) ({ onDeleteReply(reply) }) else null,
                                onReport = if (signedIn && !reply.isOwn) ({ onReportReply(reply) }) else null,
                            )
                        }
                        item(key = "replies-footer") {
                            when {
                                feed.status == FeedStatus.Loading -> PageSpinner()
                                feed.status == FeedStatus.Error -> RepliesError(onLoadMore)
                                feed.nextSkip != null -> HydraButton(
                                    text = stringResource(R.string.thread_load_more),
                                    onClick = onLoadMore,
                                    style = HydraButtonStyle.Outline,
                                    height = 40.dp,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 12.dp),
                                )
                                feed.replies.isEmpty() -> EmptyState(
                                    icon = HydraIcons.Message,
                                    title = stringResource(R.string.thread_no_replies),
                                    message = stringResource(R.string.thread_no_replies_message, uiState.review.author.displayName),
                                )
                            }
                        }
                    }
                }
                ReplyBar(
                    draft = uiState.draft,
                    signedIn = signedIn,
                    canReply = uiState.canReply,
                    focusRequester = replyFocus,
                    onSignIn = onSignIn,
                    onTextChange = onReplyTextChange,
                    onCancel = onCancelReply,
                    onSubmit = onSubmitReply,
                )
            }
        }
    }
}

@Composable
private fun ThreadReview(
    review: Review,
    onProfileClick: () -> Unit,
    onVote: (Vote) -> Boolean,
    onReply: (() -> Unit)?,
    onDelete: (() -> Unit)?,
    onReport: (() -> Unit)?,
) {
    var blockedShown by rememberSaveable(review.id) { mutableStateOf(false) }
    if (review.isBlocked && !blockedShown) {
        BlockedNotice(stringResource(R.string.game_review_blocked), onShow = { blockedShown = true })
        return
    }
    var confirmDelete by rememberSaveable(review.id) { mutableStateOf(false) }
    if (confirmDelete && onDelete != null) {
        DeleteReviewDialog(
            onConfirm = {
                confirmDelete = false
                onDelete()
            },
            onDismiss = { confirmDelete = false },
        )
    }
    Column {
        Row(
            modifier = Modifier.clickable(role = Role.Button, onClick = onProfileClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            UserAvatar(review.author, size = 48.dp, shared = true)
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        review.author.displayName,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        formatReviewDate(review.createdAt),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                        maxLines = 1,
                    )
                }
                Row(
                    modifier = Modifier.padding(top = 4.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    ReviewScoreTag(review.score)
                    if (review.playtimeMinutes > 0) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(12.dp))
                            Text(formatPlaytime(review.playtimeMinutes), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
                        }
                    }
                }
            }
        }
        TranslatableBody(
            key = review.id,
            content = review.content,
            originalContent = review.originalContent,
            originalLanguage = review.originalLanguage,
            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal, lineHeight = 24.sp),
            modifier = Modifier.padding(top = 16.dp),
        )
        HydraDivider(Modifier.padding(top = 12.dp), color = HydraColors.Divider)
        Row(
            modifier = Modifier.fillMaxWidth().padding(top = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            VotePill(Vote.Up, review.upvotes, selected = review.myVote == Vote.Up, onClick = { onVote(Vote.Up) })
            VotePill(Vote.Down, review.downvotes, selected = review.myVote == Vote.Down, onClick = { onVote(Vote.Down) })
            Spacer(Modifier.weight(1f))
            if (onReply != null) {
                HydraTextButton(
                    text = stringResource(R.string.thread_reply),
                    onClick = onReply,
                    color = HydraColors.Muted,
                    leadingIcon = HydraIcons.Reply,
                )
            }
            if (onDelete != null) {
                HydraIconButton(
                    icon = HydraIcons.Trash,
                    contentDescription = stringResource(R.string.thread_delete_review),
                    onClick = { confirmDelete = true },
                    style = HydraIconButtonStyle.Plain,
                    size = 40.dp,
                    iconSize = 18.dp,
                    tint = HydraColors.Secondary,
                )
            }
            if (onReport != null) {
                HydraIconButton(
                    icon = HydraIcons.Flag,
                    contentDescription = stringResource(R.string.thread_report_review),
                    onClick = onReport,
                    style = HydraIconButtonStyle.Plain,
                    size = 40.dp,
                    iconSize = 18.dp,
                    tint = HydraColors.Secondary,
                )
            }
        }
    }
}

@Composable
private fun RepliesHeader(count: Int) {
    Row(
        modifier = Modifier.padding(vertical = 8.dp),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(R.string.thread_replies), style = MaterialTheme.typography.titleMedium)
        if (count > 0) {
            Text(count.toString(), style = MaterialTheme.typography.labelLarge, color = HydraColors.Secondary)
        }
    }
}

@Composable
private fun ReplyItem(
    reply: ReviewReply,
    sharedAvatar: Boolean,
    onProfileClick: () -> Unit,
    onVote: (Vote) -> Boolean,
    onDelete: (() -> Unit)?,
    onReport: (() -> Unit)?,
) {
    var blockedShown by rememberSaveable(reply.id) { mutableStateOf(false) }
    if (reply.isBlocked && !blockedShown) {
        Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.game_reply_blocked),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.weight(1f),
            )
            HydraTextButton(stringResource(R.string.game_reply_blocked_show), { blockedShown = true })
        }
        return
    }
    var confirmDelete by rememberSaveable(reply.id) { mutableStateOf(false) }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        UserAvatar(
            reply.author,
            size = 32.dp,
            shared = sharedAvatar,
            modifier = Modifier.clickable(role = Role.Button, onClickLabel = reply.author.displayName, onClick = onProfileClick),
        )
        Column(Modifier.weight(1f)) {
            ReplyHeader(reply, onProfileClick, onDelete = onDelete?.let { { confirmDelete = true } }, onReport = onReport)
            TranslatableBody(
                key = reply.id,
                content = reply.content,
                originalContent = reply.originalContent,
                originalLanguage = reply.originalLanguage,
                style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
                modifier = Modifier.padding(top = 2.dp),
            )
            Row(
                modifier = Modifier.padding(top = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                VotePill(Vote.Up, reply.upvotes, selected = reply.myVote == Vote.Up, onClick = { onVote(Vote.Up) })
                VotePill(Vote.Down, reply.downvotes, selected = reply.myVote == Vote.Down, onClick = { onVote(Vote.Down) })
            }
        }
    }
    if (confirmDelete && onDelete != null) {
        DeleteReplyDialog(
            onConfirm = {
                confirmDelete = false
                onDelete()
            },
            onDismiss = { confirmDelete = false },
        )
    }
}

@Composable
private fun ReplyHeader(reply: ReviewReply, onProfileClick: () -> Unit, onDelete: (() -> Unit)?, onReport: (() -> Unit)?) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Row(
            modifier = Modifier.weight(1f),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                reply.author.displayName,
                style = MaterialTheme.typography.titleSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .weight(1f, fill = false)
                    .clickable(role = Role.Button, onClick = onProfileClick),
            )
            if (reply.isOwn) YouTag()
            Text(
                formatRelativeTime(reply.createdAt),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                maxLines = 1,
            )
        }
        if (onDelete != null || onReport != null) {
            var menuOpen by remember { mutableStateOf(false) }
            Box {
                HydraIconButton(
                    icon = HydraIcons.MoreVertical,
                    contentDescription = stringResource(R.string.thread_reply_options),
                    onClick = { menuOpen = true },
                    style = HydraIconButtonStyle.Plain,
                    size = 40.dp,
                    iconSize = 18.dp,
                    tint = HydraColors.Secondary,
                )
                DropdownMenu(
                    expanded = menuOpen,
                    onDismissRequest = { menuOpen = false },
                    shape = RoundedCornerShape(8.dp),
                    containerColor = HydraColors.SurfaceHigh,
                ) {
                    if (onReport != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.thread_report_reply), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Muted) },
                            leadingIcon = { Icon(HydraIcons.Flag, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                menuOpen = false
                                onReport()
                            },
                        )
                    }
                    if (onDelete != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.thread_delete_reply), style = MaterialTheme.typography.bodyMedium, color = HydraColors.ErrorText) },
                            leadingIcon = { Icon(HydraIcons.Trash, contentDescription = null, tint = HydraColors.ErrorText, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                menuOpen = false
                                onDelete()
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun YouTag() {
    Text(
        stringResource(R.string.thread_you),
        style = MaterialTheme.typography.labelSmall,
        color = HydraColors.Body,
        modifier = Modifier
            .background(HydraColors.Background, RoundedCornerShape(4.dp))
            .padding(horizontal = 6.dp),
    )
}

/** Outlined count button under the review; the selected vote is filled. */
@Composable
private fun VotePill(vote: Vote, count: Int, selected: Boolean, onClick: () -> Boolean) {
    val label = voteLabel(vote, count)
    val state = stringResource(if (selected) R.string.thread_voted else R.string.thread_not_voted)
    val voteHaptic = rememberVoteHaptic()
    OutlinedButton(
        onClick = { if (onClick()) voteHaptic(selected) },
        modifier = Modifier
            .heightIn(min = 36.dp)
            .semantics {
                contentDescription = label
                stateDescription = state
            },
        shape = RoundedCornerShape(8.dp),
        contentPadding = PaddingValues(horizontal = 12.dp),
        border = BorderStroke(1.dp, if (selected) androidx.compose.ui.graphics.Color.White else HydraColors.Border),
        colors = ButtonDefaults.outlinedButtonColors(
            containerColor = if (selected) HydraColors.Indicator else androidx.compose.ui.graphics.Color.Transparent,
            contentColor = if (selected) androidx.compose.ui.graphics.Color.White else HydraColors.Body,
        ),
    ) {
        Icon(vote.icon(filled = selected), contentDescription = null, modifier = Modifier.size(16.dp))
        Text(count.toString(), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(start = 6.dp))
    }
}

private fun Vote.icon(filled: Boolean): ImageVector = when (this) {
    Vote.Up -> if (filled) HydraIcons.ThumbsUpFilled else HydraIcons.ThumbsUp
    Vote.Down -> if (filled) HydraIcons.ThumbsDownFilled else HydraIcons.ThumbsDown
}

@Composable
private fun voteLabel(vote: Vote, count: Int): String = when (vote) {
    Vote.Up -> pluralStringResource(R.plurals.thread_upvotes, count, count)
    Vote.Down -> pluralStringResource(R.plurals.thread_downvotes, count, count)
}

@Composable
private fun RepliesError(onRetry: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.thread_replies_failed),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
        )
        HydraTextButton(text = stringResource(R.string.game_retry), onClick = onRetry, color = HydraColors.Muted)
    }
}

/**
 * Pinned above the keyboard. Guests get a sign-in link; players under an hour get desktop's
 * playtime reason inline, since Android has no hover tooltip. Otherwise a field that grows into
 * the composer (who you're answering, Cancel, Reply) once you type or focus it.
 */
@Composable
private fun ReplyBar(
    draft: ReplyDraft,
    signedIn: Boolean,
    canReply: Boolean,
    focusRequester: FocusRequester,
    onSignIn: () -> Unit,
    onTextChange: (String) -> Unit,
    onCancel: () -> Unit,
    onSubmit: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(HydraColors.NavigationBar)
            // Docked at the screen bottom: above the system navigation bar, or the keyboard when open.
            .navigationBarsPadding()
            .imePadding(),
    ) {
        HydraDivider()
        Column(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            when {
                !signedIn -> Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.thread_sign_in_to_reply),
                        style = MaterialTheme.typography.bodyMedium,
                        color = HydraColors.Secondary,
                        modifier = Modifier.weight(1f),
                    )
                    HydraTextButton(text = stringResource(R.string.thread_sign_in), onClick = onSignIn, color = HydraColors.Muted)
                }

                !canReply -> Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
                    Text(
                        pluralStringResource(
                            R.plurals.thread_reply_requires_playtime,
                            ReviewThreadViewModel.REPLY_MIN_PLAYTIME_MINUTES / 60,
                            ReviewThreadViewModel.REPLY_MIN_PLAYTIME_MINUTES / 60,
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                    )
                }

                else -> Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = draft.text,
                        onValueChange = onTextChange,
                        modifier = Modifier
                            .weight(1f)
                            .focusRequester(focusRequester),
                        placeholder = { Text(stringResource(R.string.thread_reply_placeholder), color = HydraColors.Placeholder) },
                        textStyle = MaterialTheme.typography.bodyMedium,
                        trailingIcon = if (draft.text.isNotEmpty() && !draft.isSubmitting) {
                            {
                                HydraIconButton(
                                    icon = HydraIcons.Close,
                                    contentDescription = stringResource(R.string.thread_cancel),
                                    onClick = onCancel,
                                    style = HydraIconButtonStyle.Plain,
                                    size = 40.dp,
                                    iconSize = 18.dp,
                                    tint = HydraColors.Secondary,
                                )
                            }
                        } else {
                            null
                        },
                        minLines = 1,
                        maxLines = 5,
                        enabled = !draft.isSubmitting,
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
                    SendReplyButton(enabled = draft.canSubmit, onClick = onSubmit, modifier = Modifier.padding(bottom = 4.dp))
                }
            }
        }
    }
}

@Composable
private fun SendReplyButton(enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Surface(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.size(48.dp),
        shape = RoundedCornerShape(8.dp),
        color = if (enabled) HydraColors.Muted else HydraColors.SurfaceHighest,
        contentColor = if (enabled) HydraColors.Background else HydraColors.Placeholder,
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(HydraIcons.Send, contentDescription = stringResource(R.string.thread_post_reply), modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun DeleteReviewDialog(onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.thread_delete_review_title)) },
        text = { Text(stringResource(R.string.thread_delete_review_text), style = MaterialTheme.typography.bodyMedium) },
        confirmButton = {
            TextButton(
                onClick = onConfirm,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.ErrorText),
            ) { Text(stringResource(R.string.thread_delete), style = MaterialTheme.typography.labelLarge) }
        },
        dismissButton = {
            TextButton(
                onClick = onDismiss,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Muted),
            ) { Text(stringResource(R.string.thread_cancel), style = MaterialTheme.typography.labelLarge) }
        },
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
    )
}

@Composable
private fun DeleteReplyDialog(onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.thread_delete_reply_title)) },
        text = { Text(stringResource(R.string.thread_delete_reply_text), style = MaterialTheme.typography.bodyMedium) },
        confirmButton = {
            TextButton(
                onClick = onConfirm,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.ErrorText),
            ) { Text(stringResource(R.string.thread_delete), style = MaterialTheme.typography.labelLarge) }
        },
        dismissButton = {
            TextButton(
                onClick = onDismiss,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Muted),
            ) { Text(stringResource(R.string.thread_cancel), style = MaterialTheme.typography.labelLarge) }
        },
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
    )
}
