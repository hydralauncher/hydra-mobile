package gg.hydralauncher.mobile.feature.friends.chat

import android.content.ClipData
import android.os.Build
import android.view.inputmethod.InputContentInfo
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickMultipleVisualMedia
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.content.MediaType
import androidx.compose.foundation.content.consume
import androidx.compose.foundation.content.contentReceiver
import androidx.compose.foundation.content.hasMediaType
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsBottomHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.os.BundleCompat
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.dateFormatter
import gg.hydralauncher.mobile.core.ui.rememberLaunchGuard
import gg.hydralauncher.mobile.feature.friends.ConfirmationDialog
import gg.hydralauncher.mobile.feature.friends.ConfirmationType
import gg.hydralauncher.mobile.feature.friends.FriendActionsSheet
import gg.hydralauncher.mobile.feature.friends.FriendGameLine
import gg.hydralauncher.mobile.feature.friends.R
import java.text.NumberFormat
import java.time.LocalDate
import kotlin.math.ceil
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

private val FallbackKeyboardHeight = 300.dp
private val ChatBarRadius = 24.dp
private val ComposerDimming = Brush.verticalGradient(listOf(HydraColors.Background.copy(alpha = 0f), HydraColors.Background))
private const val JUMP_BUTTON_MILLIS = 220
private const val JUMP_BUTTON_HIDDEN_SCALE = 0.6f
private const val KEYBOARD_START_MILLIS = 600L
private const val KEYBOARD_RISE_MILLIS = 1_000L

private enum class EmojiPanelState { Closed, Open, ToKeyboard }
private enum class FloatingComposerSlot { Composer, Content }
private const val KEYBOARD_CONTENT_GRANT = "EXTRA_INPUT_CONTENT_INFO"

@Composable
internal fun ConversationScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (String) -> Unit,
    clearChatNotifications: (friendId: String) -> Unit,
    viewModel: ConversationViewModel = hiltViewModel(),
) {
    val thread by viewModel.thread.collectAsStateWithLifecycle()
    val friendState by viewModel.friendState.collectAsStateWithLifecycle()
    val typing by viewModel.typing.collectAsStateWithLifecycle()
    val trustedHosts by viewModel.trustedHosts.collectAsStateWithLifecycle()
    val imagesEnabled by viewModel.imagesEnabled.collectAsStateWithLifecycle()
    val friend = friendState?.user ?: viewModel.friend
    val snackbar = LocalSnackbarHostState.current
    val clipboard = LocalClipboard.current
    val uriHandler = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    val haptics = rememberHydraHaptics()

    /** Ticks as a reaction lands; picking your current one takes it back, silently. */
    fun react(seq: Int, emoji: String) {
        val mine = thread.messages.firstOrNull { it.seq == seq }?.reactions?.firstOrNull { it.fromMe }?.emoji
        if (emoji != mine) haptics.toggle(on = true)
        viewModel.react(seq, emoji)
    }
    val copiedMessage = stringResource(R.string.chat_copied)
    val reportSentMessage = stringResource(R.string.chat_report_sent)

    LaunchedEffect(viewModel) {
        viewModel.reportSent.collect { snackbar.showSnackbar(reportSentMessage) }
    }

    val imagePickerLaunches = rememberLaunchGuard()
    val imagePicker = rememberLauncherForActivityResult(PickMultipleVisualMedia(IMAGES_PER_MESSAGE)) { uris ->
        imagePickerLaunches.release()
        viewModel.addImages(uris.map { it.toString() })
    }

    // Spoiler images you uncovered, and the image open full screen.
    var revealed by rememberSaveable { mutableStateOf(listOf<String>()) }
    var openImage by remember { mutableStateOf<Pair<ChatMessage, ChatImage>?>(null) }

    LifecycleResumeEffect(viewModel) {
        viewModel.onVisible(true)
        clearChatNotifications(viewModel.friend.id)
        onPauseOrDispose { viewModel.onVisible(false) }
    }

    var actionsFor by rememberSaveable { mutableStateOf<String?>(null) }
    var friendOptions by rememberSaveable { mutableStateOf(false) }
    var confirming by rememberSaveable { mutableStateOf<ConfirmationType?>(null) }
    val friendActionFailed = stringResource(R.string.friends_action_failed)
    LaunchedEffect(viewModel) {
        viewModel.friendActionResults.collect { done ->
            if (done) onBack() else snackbar.showSnackbar(friendActionFailed)
        }
    }
    var pickerFor by rememberSaveable { mutableStateOf<Int?>(null) }
    var emojiPanel by rememberSaveable { mutableStateOf(EmojiPanelState.Closed) }
    var leavingUrl by rememberSaveable { mutableStateOf<String?>(null) }
    var flashSeq by remember { mutableStateOf<Int?>(null) }
    val composerFocus = remember { FocusRequester() }

    // "New messages" sits before the first one that came in unread, until you send something.
    var dividerSeq by rememberSaveable { mutableStateOf<Int?>(null) }
    var dividerPlaced by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(thread.load) {
        if (!dividerPlaced && thread.load == ChatThread.Load.Loaded) {
            dividerPlaced = true
            dividerSeq = thread.messages.firstOrNull { !it.fromMe && (it.seq ?: 0) > thread.lastReadSeq }?.seq
        }
    }

    val rows = remember(thread.messages, dividerSeq) { chatRows(thread.messages, dividerSeq).asReversed() }
    val listState = rememberLazyListState()
    val atBottom by remember { derivedStateOf { listState.firstVisibleItemIndex == 0 && listState.firstVisibleItemScrollOffset < 200 } }

    // Friend messages that came in while scrolled up: counted on the jump button.
    var unseenFrom by remember { mutableStateOf<Int?>(null) }
    var latestSeen by remember { mutableStateOf<Int?>(null) }
    val latestFriendSeq = thread.messages.lastOrNull { !it.fromMe && it.seq != null }?.seq
    LaunchedEffect(latestFriendSeq) {
        val previous = latestSeen
        latestSeen = latestFriendSeq
        if (previous == null || latestFriendSeq == null || latestFriendSeq <= previous) return@LaunchedEffect
        if (listState.firstVisibleItemIndex <= 1) {
            listState.animateScrollToItem(0)
        } else {
            val first = thread.messages.first { !it.fromMe && (it.seq ?: 0) > previous }.seq
            if (unseenFrom == null) unseenFrom = first
            if (dividerSeq == null) dividerSeq = first
        }
    }
    val unseen = unseenFrom?.let { from -> thread.messages.count { !it.fromMe && (it.seq ?: 0) >= from } } ?: 0

    LaunchedEffect(atBottom, thread.latestSeq, thread.load) {
        if (atBottom && thread.load == ChatThread.Load.Loaded) {
            unseenFrom = null
            viewModel.markRead()
        }
    }

    // Your own new message (from here or another device): back to the bottom, and the
    // "New messages" line has done its job. The first load isn't new.
    val newest = thread.messages.lastOrNull()
    var newestSeen by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(newest?.id) {
        val previous = newestSeen
        newestSeen = newest?.id
        if (previous != null && newest != null && newest.fromMe) {
            dividerSeq = null
            unseenFrom = null
            listState.animateScrollToItem(0)
        }
    }

    LoadOlderMessages(listState, thread, rows.size, viewModel::loadOlder)

    fun jumpTo(seq: Int) {
        val index = rows.indexOfFirst { it is ChatRow.Message && it.message.seq == seq }
        if (index < 0) return
        scope.launch {
            listState.animateScrollToItem(index)
            flashSeq = seq
            delay(1_600)
            flashSeq = null
        }
    }

    fun openLink(url: String) {
        if (linkHost(url) in trustedHosts) runCatching { uriHandler.openUri(url) } else leavingUrl = url
    }

    LaunchedEffect(viewModel.replyToSeq) {
        if (viewModel.replyToSeq != null) runCatching { composerFocus.requestFocus() }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        ConversationTopBar(
            friend = friend,
            friendState = friendState,
            typing = typing,
            onBack = onBack,
            onProfileClick = { onProfileClick(friend) },
            onGameClick = onGameClick,
            onOptionsClick = { friendOptions = true },
        )
        FloatingComposerLayout(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
            composer = {
                var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
                LaunchedEffect(viewModel.cooldownUntil) {
                    while (System.currentTimeMillis() < viewModel.cooldownUntil) {
                        now = System.currentTimeMillis()
                        delay(100)
                    }
                    now = System.currentTimeMillis()
                }
                val coolingDown = now < viewModel.cooldownUntil
                val draft = viewModel.draft
                val length = draft.trim().length
                val tooLongBy = length - MESSAGE_MAX_LENGTH
                val images = viewModel.draftImages
                val imageError = viewModel.imageError
                val hint: Pair<String, Boolean>? = when {
                    !thread.canSend -> stringResource(R.string.chat_cannot_send_hint, friend.displayName) to false
                    coolingDown -> stringResource(R.string.chat_rate_limited_hint) to true
                    imageError != null -> imageErrorText(imageError) to true
                    viewModel.reactionHint == ReactionHint.RateLimited -> stringResource(R.string.chat_reaction_rate_limited_hint) to true
                    viewModel.reactionHint == ReactionHint.Failed -> stringResource(R.string.chat_reaction_failed_hint) to true
                    tooLongBy > 0 -> pluralStringResource(R.plurals.chat_message_too_long, tooLongBy, tooLongBy) to true
                    typing -> stringResource(R.string.chat_typing, friend.displayName) to false
                    else -> null
                }
                val replyTo = viewModel.replyToSeq?.let { seq -> thread.messages.firstOrNull { it.seq == seq } }
                Composer(
                    friendName = friend.displayName,
                    draft = draft,
                    onDraftChange = viewModel::onDraftChange,
                    canSend = thread.canSend,
                    replyTo = replyTo,
                    onShowReply = { replyTo?.seq?.let(::jumpTo) },
                    onCancelReply = viewModel::cancelReply,
                    emojiPanel = emojiPanel,
                    onEmojiPanelChange = { emojiPanel = it },
                    recentEmoji = viewModel.recentEmoji,
                    onEmojiPick = viewModel::insertEmoji,
                    images = images,
                    imagesEnabled = imagesEnabled,
                    preparingImages = viewModel.preparingImages,
                    onAddImages = { imagePickerLaunches.launch { imagePicker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) } },
                    onPasteImages = viewModel::addImages,
                    onToggleSpoiler = viewModel::toggleSpoiler,
                    onRemoveImage = viewModel::removeImage,
                    onSend = viewModel::send,
                    sendable = (length in 1..MESSAGE_MAX_LENGTH || (images.isNotEmpty() && length <= MESSAGE_MAX_LENGTH)) &&
                        !coolingDown && !viewModel.preparingImages,
                    cooldownSeconds = if (coolingDown) ceil((viewModel.cooldownUntil - now) / 1_000.0).toInt() else 0,
                    cooldownProgress = if (coolingDown) ((viewModel.cooldownUntil - now) / COOLDOWN_SPAN).coerceIn(0f, 1f) else 0f,
                    overLimitFrom = if (tooLongBy > 0) draft.length - draft.trimStart().length + MESSAGE_MAX_LENGTH else null,
                    hint = hint,
                    typingHint = typing && thread.canSend && !coolingDown && imageError == null && viewModel.reactionHint == null && tooLongBy <= 0,
                    counter = if (length >= MESSAGE_COUNTER_FROM) {
                        val format = NumberFormat.getIntegerInstance()
                        stringResource(R.string.chat_counter, format.format(length), format.format(MESSAGE_MAX_LENGTH))
                    } else {
                        null
                    },
                    counterError = tooLongBy > 0,
                    shakes = viewModel.composerShakes,
                    focusRequester = composerFocus,
                )
            },
        ) { width, composerHeight ->
            Box(Modifier.fillMaxSize()) {
                val maxBubbleWidth = (width - 24.dp) * 0.78f
                when {
                    thread.messages.isEmpty() && thread.load == ChatThread.Load.Error -> LoadFailed(onRetry = viewModel::retryLoad, modifier = Modifier.padding(bottom = composerHeight))
                    thread.messages.isEmpty() && thread.load != ChatThread.Load.Loaded -> Box(Modifier.padding(bottom = composerHeight).fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = HydraColors.Muted)
                    }
                    thread.messages.isEmpty() -> NoMessages(friend.displayName, Modifier.padding(bottom = composerHeight))
                    else -> LazyColumn(
                        state = listState,
                        reverseLayout = true,
                        contentPadding = PaddingValues(start = 12.dp, end = 12.dp, top = 4.dp, bottom = composerHeight + 12.dp),
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        items(rows, key = { it.key }, contentType = { it::class }) { row ->
                            when (row) {
                                is ChatRow.Day -> DayDivider(row.date)
                                ChatRow.NewMessages -> NewMessagesDivider()
                                is ChatRow.Message -> {
                                    val message = row.message
                                    MessageRow(
                                        row = row,
                                        friendName = friend.displayName,
                                        maxBubbleWidth = maxBubbleWidth,
                                        highlight = when {
                                            message.seq != null && message.seq == flashSeq -> Highlight.Flash
                                            message.id == actionsFor -> Highlight.Active
                                            message.seq != null && (message.seq == viewModel.replyToSeq || message.seq == pickerFor) -> Highlight.Active
                                            else -> Highlight.None
                                        },
                                        canSend = thread.canSend,
                                        revealedImages = revealed.toSet(),
                                        onLongPress = { actionsFor = message.id },
                                        onSwipeReply = { message.seq?.let(viewModel::replyTo) },
                                        onQuoteClick = { message.replyToSeq?.let(::jumpTo) },
                                        onLinkClick = ::openLink,
                                        onReactionClick = { emoji -> message.seq?.let { react(it, emoji) } },
                                        onRevealImage = { id -> revealed = revealed + id },
                                        onOpenImage = { image -> openImage = message to image },
                                        onRetry = { viewModel.retry(message.id) },
                                        onRemove = { viewModel.dismiss(message.id) },
                                    )
                                }
                            }
                        }
                        if (thread.loadingOlder) {
                            item(key = "older") {
                                Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                                    CircularProgressIndicator(color = HydraColors.Secondary, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                                }
                            }
                        }
                    }
                }
                JumpToLatest(
                    visible = !atBottom && thread.messages.isNotEmpty(),
                    unseen = unseen,
                    onClick = { scope.launch { listState.animateScrollToItem(0) } },
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 12.dp, bottom = composerHeight + 4.dp),
                )
            }
        }
    }

    val optionsFriend = friendState
    if (friendOptions && optionsFriend != null) {
        FriendActionsSheet(
            friend = optionsFriend,
            onDismiss = { friendOptions = false },
            onViewProfile = { onProfileClick(friend) },
            onSendMessage = {},
            onOpenGame = onGameClick,
            onUndoFriendship = { confirming = ConfirmationType.UndoFriendship },
            onBlock = { confirming = ConfirmationType.Block },
            showSendMessage = false,
        )
    }
    confirming?.let { type ->
        ConfirmationDialog(
            type = type,
            user = friend,
            onDismiss = { confirming = null },
            onConfirm = {
                confirming = null
                when (type) {
                    ConfirmationType.UndoFriendship -> viewModel.undoFriendship()
                    ConfirmationType.Block -> viewModel.blockFriend()
                }
            },
        )
    }

    val actionsMessage = actionsFor?.let { id -> thread.messages.firstOrNull { it.id == id } }
    if (actionsMessage != null) {
        MessageActionsSheet(
            message = actionsMessage,
            friendName = friend.displayName,
            canSend = thread.canSend,
            onReact = { emoji ->
                actionsMessage.seq?.let { react(it, emoji) }
                actionsFor = null
            },
            onMoreReactions = {
                pickerFor = actionsMessage.seq
                actionsFor = null
            },
            onReply = {
                actionsMessage.seq?.let(viewModel::replyTo)
                actionsFor = null
            },
            onCopy = {
                actionsFor = null
                scope.launch {
                    clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Hydra message", actionsMessage.text)))
                    // Android 13 and up confirm copies themselves.
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) snackbar.showSnackbar(copiedMessage)
                }
            },
            onReport = {
                actionsMessage.seq?.let(viewModel::startReport)
                actionsFor = null
            },
            onDismiss = { actionsFor = null },
        )
    }

    if (viewModel.reportSeq != null) {
        ReportMessageSheet(
            sending = viewModel.reportSending,
            error = viewModel.reportError,
            onSend = viewModel::sendReport,
            onEdit = viewModel::clearReportError,
            onDismiss = viewModel::cancelReport,
        )
    }

    openImage?.let { (message, image) ->
        val url = image.url
        if (url == null) {
            openImage = null
        } else {
            val sender = if (message.fromMe) stringResource(R.string.chat_you) else friend.displayName
            FullscreenImageViewer(
                url = url,
                contentDescription = stringResource(R.string.chat_image_from, sender, formatTime(message.createdAt)),
                onDismiss = { openImage = null },
                closeLabel = stringResource(R.string.chat_close_image),
            )
        }
    }

    val pickerTarget = pickerFor
    if (pickerTarget != null) {
        EmojiPickerSheet(
            title = stringResource(R.string.chat_choose_reaction),
            recent = viewModel.recentEmoji,
            selected = thread.messages.firstOrNull { it.seq == pickerTarget }?.reactions?.firstOrNull { it.fromMe }?.emoji,
            onPick = { emoji ->
                react(pickerTarget, emoji)
                pickerFor = null
            },
            onDismiss = { pickerFor = null },
        )
    }

    val url = leavingUrl
    if (url != null) {
        LeavingHydraSheet(
            url = url,
            onOpen = { trust ->
                if (trust) viewModel.trustHost(linkHost(url))
                leavingUrl = null
                runCatching { uriHandler.openUri(url) }
            },
            onDismiss = { leavingUrl = null },
        )
    }
}

/** Cooldowns last up to the API's 10-second window; the ring drains over that. */
private const val COOLDOWN_SPAN = 10_000f

@Composable
private fun ConversationTopBar(
    friend: UserSummary,
    friendState: Friend?,
    typing: Boolean,
    onBack: () -> Unit,
    onProfileClick: () -> Unit,
    onGameClick: (String) -> Unit,
    onOptionsClick: () -> Unit,
) {
    Column(Modifier.background(HydraColors.Background)) {
        HydraTopBarRow {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.chat_back),
                onClick = onBack,
            )
            Row(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(onClickLabel = stringResource(R.string.chat_view_profile_of, friend.displayName), onClick = onProfileClick)
                    .padding(horizontal = HydraTopBar.TitlePadding),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                UserAvatar(user = friend, size = 36.dp, presence = friendState?.presence, orbSize = 10.dp, shared = true)
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        friend.displayName,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val game = friendState?.currentGame
                    when {
                        typing -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            TypingDots(HydraColors.SuccessText)
                            Text(stringResource(R.string.chat_typing_short), style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium, color = HydraColors.SuccessText)
                        }
                        friendState?.presence == Presence.InGame && game != null -> FriendGameLine(
                            currentGame = game,
                            modifier = Modifier
                                .clip(RoundedCornerShape(4.dp))
                                .clickable(onClickLabel = stringResource(R.string.chat_open_game, game.game.title)) { onGameClick(game.game.id) },
                        )
                        friendState?.presence == Presence.Online || friendState?.presence == Presence.InGame -> Text(
                            stringResource(R.string.chat_online),
                            style = MaterialTheme.typography.bodySmall,
                            fontWeight = FontWeight.Medium,
                            color = HydraColors.Secondary,
                        )
                        friendState?.presence == Presence.Offline -> Text(
                            stringResource(R.string.chat_offline),
                            style = MaterialTheme.typography.bodySmall,
                            color = HydraColors.Placeholder,
                        )
                    }
                }
            }
            if (friendState != null) {
                HydraTopBarButton(
                    icon = HydraIcons.MoreVertical,
                    contentDescription = stringResource(R.string.chat_friend_options, friend.displayName),
                    onClick = onOptionsClick,
                )
            }
        }
        HydraDivider()
    }
}

@Composable
internal fun TypingDots(color: Color, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        if (rememberAnimationsEnabled()) {
            val bounce = rememberInfiniteTransition(label = "typing")
            repeat(3) { index ->
                val lift by bounce.animateFloat(
                    initialValue = 0f,
                    targetValue = 1f,
                    animationSpec = infiniteRepeatable(tween(400), RepeatMode.Reverse, StartOffset(index * 150)),
                    label = "dot",
                )
                Box(
                    Modifier
                        .size(4.dp)
                        .graphicsLayer {
                            alpha = 0.4f + 0.6f * lift
                            translationY = -3.dp.toPx() * lift
                        }
                        .background(color, CircleShape),
                )
            }
        } else {
            listOf(1f, 0.7f, 0.4f).forEach { alpha ->
                Box(Modifier.size(4.dp).background(color.copy(alpha = alpha), CircleShape))
            }
        }
    }
}

@Composable
internal fun DayDivider(date: LocalDate) {
    val today = LocalDate.now()
    val label = when (date) {
        today -> stringResource(R.string.chat_today)
        today.minusDays(1) -> stringResource(R.string.chat_yesterday)
        else -> remember(date) {
            date.format(dateFormatter(if (date.year == today.year) "MMMd" else "MMMdyyyy"))
        }
    }
    Divider(label.uppercase(), MetaText, HydraColors.Border, letterSpaced = true)
}

@Composable
internal fun NewMessagesDivider() {
    Divider(stringResource(R.string.chat_new_messages), HydraColors.Muted, HydraColors.Muted.copy(alpha = 0.4f), letterSpaced = false)
}

@Composable
private fun Divider(label: String, textColor: Color, lineColor: Color, letterSpaced: Boolean) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 4.dp, end = 4.dp, top = 16.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.weight(1f).height(1.dp).background(lineColor))
        Text(
            label,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = if (letterSpaced) 0.5.sp else 0.sp,
            color = textColor,
        )
        Box(Modifier.weight(1f).height(1.dp).background(lineColor))
    }
}

@Composable
private fun FloatingComposerLayout(
    composer: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable (width: Dp, composerHeight: Dp) -> Unit,
) {
    SubcomposeLayout(modifier) { constraints ->
        val composerPlaceables = subcompose(FloatingComposerSlot.Composer, composer).map { it.measure(constraints.copy(minHeight = 0)) }
        val composerHeight = composerPlaceables.maxOfOrNull { it.height } ?: 0
        val contentPlaceables = subcompose(FloatingComposerSlot.Content) { content(constraints.maxWidth.toDp(), composerHeight.toDp()) }.map { it.measure(constraints) }
        layout(constraints.maxWidth, constraints.maxHeight) {
            contentPlaceables.forEach { it.place(0, 0) }
            composerPlaceables.forEach { it.place(0, constraints.maxHeight - it.height) }
        }
    }
}

@Composable
private fun JumpToLatest(visible: Boolean, unseen: Int, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val label = if (unseen > 0) {
        pluralStringResource(R.plurals.chat_jump_to_new, unseen, unseen)
    } else {
        stringResource(R.string.chat_jump_to_latest)
    }
    AnimatedVisibility(
        visible = visible,
        modifier = modifier,
        enter = fadeIn(tween(JUMP_BUTTON_MILLIS)) + scaleIn(tween(JUMP_BUTTON_MILLIS), initialScale = JUMP_BUTTON_HIDDEN_SCALE),
        exit = fadeOut(tween(JUMP_BUTTON_MILLIS)) + scaleOut(tween(JUMP_BUTTON_MILLIS), targetScale = JUMP_BUTTON_HIDDEN_SCALE),
    ) {
        Box {
            Box(
                modifier = Modifier
                    .size(48.dp)
                    .clip(CircleShape)
                    .background(HydraColors.SurfaceLow)
                    .border(1.dp, HydraColors.BorderStrong, CircleShape)
                    .clickable(onClick = onClick)
                    .semantics { contentDescription = label },
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.ChevronDown, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(24.dp))
            }
            if (unseen > 0) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .heightIn(min = 18.dp)
                        .background(HydraColors.Muted, RoundedCornerShape(9.dp))
                        .padding(horizontal = 5.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(if (unseen > 99) "99+" else unseen.toString(), fontSize = 10.sp, fontWeight = FontWeight.Bold, color = HydraColors.Background)
                }
            }
        }
    }
}

@Composable
private fun NoMessages(friendName: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .fillMaxSize()
            .padding(horizontal = 40.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
    ) {
        Box(
            modifier = Modifier
                .padding(bottom = 8.dp)
                .size(56.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(HydraColors.SurfaceLow)
                .border(1.dp, HydraColors.Border, RoundedCornerShape(14.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(HydraIcons.Message, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(28.dp))
        }
        Text(stringResource(R.string.chat_no_messages), style = MaterialTheme.typography.titleMedium)
        Text(
            stringResource(R.string.chat_empty_description, friendName),
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Secondary,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
internal fun LoadFailed(onRetry: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier.fillMaxSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
    ) {
        Text(stringResource(R.string.chat_load_failed), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
        HydraButton(text = stringResource(R.string.chat_retry), onClick = onRetry, style = HydraButtonStyle.Outline, height = 40.dp)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Composer(
    friendName: String,
    draft: String,
    onDraftChange: (String) -> Unit,
    canSend: Boolean,
    replyTo: ChatMessage?,
    onShowReply: () -> Unit,
    onCancelReply: () -> Unit,
    emojiPanel: EmojiPanelState,
    onEmojiPanelChange: (EmojiPanelState) -> Unit,
    recentEmoji: List<String>,
    onEmojiPick: (String) -> Unit,
    images: List<ChatDraftImage>,
    imagesEnabled: Boolean,
    preparingImages: Boolean,
    onAddImages: () -> Unit,
    onPasteImages: (uris: List<String>, onRead: () -> Unit) -> Unit,
    onToggleSpoiler: (String) -> Unit,
    onRemoveImage: (String) -> Unit,
    onSend: () -> Unit,
    sendable: Boolean,
    cooldownSeconds: Int,
    cooldownProgress: Float,
    overLimitFrom: Int?,
    hint: Pair<String, Boolean>?,
    typingHint: Boolean,
    counter: String?,
    counterError: Boolean,
    shakes: SharedFlow<Unit>,
    focusRequester: FocusRequester,
) {
    val shake = remember { Animatable(0f) }
    LaunchedEffect(shakes) {
        shakes.collect {
            for (x in listOf(8f, -8f, 6f, -6f, 3f, 0f)) shake.animateTo(x, tween(40))
        }
    }
    val field = rememberTextFieldState(draft)
    val reported = remember { mutableListOf(draft) }
    val latestOnDraftChange by rememberUpdatedState(onDraftChange)
    LaunchedEffect(draft) {
        if (draft != reported[0]) {
            reported[0] = draft
            field.setTextAndPlaceCursorAtEnd(draft)
        }
    }
    LaunchedEffect(field) {
        snapshotFlow { field.text.toString() }.collect { text ->
            if (text != reported[0]) {
                reported[0] = text
                latestOnDraftChange(text)
            }
        }
    }
    val canPaste = imagesEnabled && canSend && !preparingImages && images.size < IMAGES_PER_MESSAGE
    val latestCanPaste by rememberUpdatedState(canPaste)
    val latestOnPasteImages by rememberUpdatedState(onPasteImages)
    val boxShape = RoundedCornerShape(ChatBarRadius)
    val border = when {
        overLimitFrom != null -> HydraColors.Error
        replyTo != null || draft.isNotEmpty() || images.isNotEmpty() -> HydraColors.BorderStrong
        else -> HydraColors.Border
    }
    val keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(canSend) {
        if (!canSend) onEmojiPanelChange(EmojiPanelState.Closed)
    }
    BackHandler(enabled = emojiPanel == EmojiPanelState.Open) { onEmojiPanelChange(EmojiPanelState.Closed) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(ComposerDimming),
    ) {
        Column(Modifier.padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 12.dp)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Column(
                    modifier = Modifier
                        .offset { IntOffset(shake.value.dp.roundToPx(), 0) }
                        .weight(1f)
                        .clip(boxShape)
                        .background(HydraColors.SurfaceLow)
                        .border(1.dp, border, boxShape)
                        .pointerInput(Unit) {},
                ) {
                    if (replyTo != null) ReplyStrip(replyTo, friendName, onShowReply, onCancelReply)
                    if (images.isNotEmpty()) ComposerImages(images, onToggleSpoiler, onRemoveImage)
                    Row(
                        modifier = Modifier.padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.Bottom,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        val panelOpen = emojiPanel == EmojiPanelState.Open
                        Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
                            HydraIconButton(
                                icon = if (panelOpen) HydraIcons.Keyboard else HydraIcons.Smile,
                                contentDescription = stringResource(if (panelOpen) R.string.chat_show_keyboard else R.string.chat_add_emoji),
                                onClick = {
                                    if (panelOpen) {
                                        onEmojiPanelChange(EmojiPanelState.ToKeyboard)
                                        runCatching { focusRequester.requestFocus() }
                                        keyboard?.show()
                                    } else {
                                        onEmojiPanelChange(EmojiPanelState.Open)
                                        keyboard?.hide()
                                    }
                                },
                                enabled = canSend,
                                style = HydraIconButtonStyle.Plain,
                                size = 40.dp,
                                iconSize = 22.dp,
                                tint = HydraColors.Secondary,
                            )
                        }
                        val placeholder = stringResource(R.string.chat_message_placeholder, friendName)
                        val overLimit = remember(overLimitFrom) { overLimitFrom?.let(::shadeOverLimit) }
                        BasicTextField(
                            state = field,
                            enabled = canSend,
                            lineLimits = TextFieldLineLimits.MultiLine(maxHeightInLines = 5),
                            textStyle = TextStyle(color = HydraColors.Muted, fontSize = 15.sp, lineHeight = 21.sp),
                            cursorBrush = SolidColor(HydraColors.Muted),
                            outputTransformation = overLimit,
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                            modifier = Modifier
                                .weight(1f)
                                .heightIn(min = 48.dp)
                                .focusRequester(focusRequester)
                                .contentReceiver { content ->
                                    if (!latestCanPaste || !content.hasMediaType(MediaType.Image)) return@contentReceiver content
                                    val pasted = mutableListOf<String>()
                                    val rest = content.consume { item ->
                                        val uri = item.uri ?: return@consume false
                                        pasted += uri.toString()
                                        true
                                    }
                                    val keyboardGrant = content.platformTransferableContent?.extras
                                        ?.let { BundleCompat.getParcelable(it, KEYBOARD_CONTENT_GRANT, InputContentInfo::class.java) }
                                    latestOnPasteImages(pasted) { keyboardGrant?.releasePermission() }
                                    rest
                                }
                                .semantics { contentDescription = placeholder },
                            decorator = { innerField ->
                                Box(Modifier.heightIn(min = 48.dp).padding(horizontal = 4.dp, vertical = 13.dp), contentAlignment = Alignment.CenterStart) {
                                    if (draft.isEmpty()) Text(placeholder, color = HydraColors.Placeholder, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    innerField()
                                }
                            },
                        )
                        if (imagesEnabled) {
                            Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
                                HydraIconButton(
                                    icon = HydraIcons.Image,
                                    contentDescription = stringResource(R.string.chat_add_images),
                                    onClick = onAddImages,
                                    enabled = canSend && !preparingImages && images.size < IMAGES_PER_MESSAGE,
                                    style = HydraIconButtonStyle.Plain,
                                    size = 40.dp,
                                    iconSize = 22.dp,
                                    tint = HydraColors.Secondary,
                                )
                                if (preparingImages) {
                                    CircularProgressIndicator(color = HydraColors.Secondary, strokeWidth = 2.dp, modifier = Modifier.size(30.dp))
                                }
                            }
                        }
                    }
                }
                AnimatedVisibility(
                    visible = draft.isNotEmpty() || images.isNotEmpty() || cooldownSeconds > 0,
                    enter = expandHorizontally(expandFrom = Alignment.Start, clip = false) + scaleIn(initialScale = 0.4f) + fadeIn(),
                    exit = shrinkHorizontally(shrinkTowards = Alignment.Start, clip = false) + scaleOut(targetScale = 0.4f) + fadeOut(),
                ) {
                    Box(Modifier.padding(start = 8.dp)) {
                        SendButton(
                            enabled = canSend && (draft.isNotBlank() || images.isNotEmpty()),
                            sendable = sendable,
                            cooldownSeconds = cooldownSeconds,
                            cooldownProgress = cooldownProgress,
                            onClick = onSend,
                        )
                    }
                }
            }
            if (hint != null || counter != null) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 4.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(Modifier.weight(1f)) {
                        if (hint != null) {
                            Row(Modifier.hintSurface(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (typingHint) TypingDots(HydraColors.Secondary)
                                Text(hint.first, fontSize = 12.sp, lineHeight = 16.sp, color = if (hint.second) HydraColors.ErrorText else HydraColors.Secondary)
                            }
                        }
                    }
                    if (counter != null) {
                        Text(
                            counter,
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            fontWeight = if (counterError) FontWeight.Bold else FontWeight.Normal,
                            color = if (counterError) HydraColors.ErrorText else HydraColors.Secondary,
                            modifier = Modifier.hintSurface(),
                        )
                    }
                }
            }
        }
        KeyboardArea(
            state = emojiPanel,
            onStateChange = onEmojiPanelChange,
        ) { modifier -> EmojiPanel(recentEmoji, onEmojiPick, modifier) }
    }
}

private fun Modifier.hintSurface() = background(HydraColors.Background, RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 2.dp)

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun KeyboardArea(
    state: EmojiPanelState,
    onStateChange: (EmojiPanelState) -> Unit,
    panel: @Composable (Modifier) -> Unit,
) {
    val density = LocalDensity.current
    val ime = WindowInsets.ime
    val imeTarget = WindowInsets.imeAnimationTarget
    var keyboardHeightDp by rememberSaveable { mutableFloatStateOf(0f) }
    LaunchedEffect(imeTarget, density) {
        snapshotFlow { imeTarget.getBottom(density) }.collect { if (it > 0) keyboardHeightDp = with(density) { it.toDp().value } }
    }
    val latestOnStateChange by rememberUpdatedState(onStateChange)
    val imeVisible by rememberUpdatedState(WindowInsets.isImeVisible)
    LaunchedEffect(state) {
        when (state) {
            EmojiPanelState.Open -> {
                snapshotFlow { imeVisible || imeTarget.getBottom(density) > 0 }.distinctUntilChanged().drop(1).first { it }
                latestOnStateChange(EmojiPanelState.ToKeyboard)
            }
            EmojiPanelState.ToKeyboard -> {
                val started = withTimeoutOrNull(KEYBOARD_START_MILLIS) {
                    snapshotFlow { imeTarget.getBottom(density) }.first { it > 0 }
                }
                if (started != null) {
                    withTimeoutOrNull(KEYBOARD_RISE_MILLIS) {
                        snapshotFlow { ime.getBottom(density) >= imeTarget.getBottom(density) }.first { it }
                    }
                }
                latestOnStateChange(EmojiPanelState.Closed)
            }
            EmojiPanelState.Closed -> Unit
        }
    }
    if (state == EmojiPanelState.Closed) {
        Spacer(Modifier.fillMaxWidth().windowInsetsBottomHeight(ime.union(WindowInsets.navigationBars)))
    } else {
        val reserved = with(density) {
            keyboardHeightDp.dp.takeIf { keyboardHeightDp > 0f }
                ?: (FallbackKeyboardHeight + WindowInsets.navigationBars.getBottom(this).toDp())
        }
        val height = maxOf(reserved, with(density) { ime.getBottom(this).toDp() })
        panel(Modifier.fillMaxWidth().height(height).pointerInput(Unit) {})
    }
}

@Composable
private fun ReplyStrip(replyTo: ChatMessage, friendName: String, onShow: () -> Unit, onCancel: () -> Unit) {
    val heading = if (replyTo.fromMe) {
        boldLast(stringResource(R.string.chat_replying_to_self), stringResource(R.string.chat_replying_to_self).substringAfter("to ").trim())
    } else {
        boldLast(stringResource(R.string.chat_replying_to, friendName), friendName)
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(52.dp)
            .background(HydraColors.SurfaceLow)
            .padding(start = 12.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight()
                .clickable(onClickLabel = stringResource(R.string.chat_show_replied_message), onClick = onShow),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(HydraIcons.Reply, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
            Column {
                Text(heading, fontSize = 12.sp, lineHeight = 16.sp, color = HydraColors.Secondary, maxLines = 1)
                Text(
                    replyTo.text.ifEmpty { pluralStringResource(R.plurals.chat_images, replyTo.images.size, replyTo.images.size) },
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = HydraColors.Body,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        HydraIconButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.chat_cancel_reply),
            onClick = onCancel,
            style = HydraIconButtonStyle.Plain,
            size = 44.dp,
            iconSize = 18.dp,
            tint = HydraColors.Secondary,
        )
    }
    HydraDivider(color = HydraColors.Border)
}

/** `stringResource` drops the `<b>` around the name, so it's bolded here. */
private fun boldLast(text: String, bold: String): AnnotatedString = buildAnnotatedString {
    val start = text.lastIndexOf(bold)
    if (start < 0 || bold.isEmpty()) {
        append(text)
        return@buildAnnotatedString
    }
    append(text.substring(0, start))
    withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = HydraColors.Muted)) { append(bold) }
    append(text.substring(start + bold.length))
}

@Composable
private fun SendButton(enabled: Boolean, sendable: Boolean, cooldownSeconds: Int, cooldownProgress: Float, onClick: () -> Unit) {
    val label = stringResource(R.string.chat_send)
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .background(if (cooldownSeconds == 0 && sendable) HydraColors.Muted else HydraColors.SurfaceLow)
            .clickable(enabled = enabled, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        if (cooldownSeconds > 0) {
            CircularProgressIndicator(
                progress = { cooldownProgress },
                color = HydraColors.Error,
                trackColor = Color(0x1FFFFFFF),
                strokeWidth = 2.5.dp,
                modifier = Modifier.size(30.dp),
            )
            Text(cooldownSeconds.toString(), fontSize = 12.sp, fontWeight = FontWeight.Bold, color = HydraColors.ErrorText)
        } else {
            Icon(
                HydraIcons.Send,
                contentDescription = null,
                tint = if (sendable) HydraColors.Background else HydraColors.Secondary,
                modifier = Modifier.size(20.dp),
            )
        }
    }
}

/** Shades what's past the 2,000-character limit, as desktop does. */
private fun shadeOverLimit(from: Int) = OutputTransformation {
    if (from < length) addStyle(SpanStyle(background = HydraColors.Error.copy(alpha = 0.35f)), from, length)
}
