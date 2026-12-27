package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.CountBadgeMax
import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.feature.friends.R
import javax.inject.Inject
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

internal data class OfficialConversation(val last: ChatMessage, val unreadCount: Int)

@HiltViewModel
internal class OfficialChatViewModel @Inject constructor(
    private val officialChat: OfficialChatRepository,
) : ViewModel() {
    val thread: StateFlow<ChatThread> = officialChat.thread

    init {
        open()
    }

    fun open() {
        viewModelScope.launch { officialChat.open() }
    }

    fun loadOlder() {
        viewModelScope.launch { officialChat.loadOlder() }
    }

    fun markRead() = officialChat.markRead()
}

@Composable
internal fun OfficialChatScreen(
    onBack: () -> Unit,
    viewModel: OfficialChatViewModel = hiltViewModel(),
) {
    val thread by viewModel.thread.collectAsStateWithLifecycle()
    val uriHandler = LocalUriHandler.current
    val name = stringResource(R.string.chat_official_name)
    var revealed by rememberSaveable { mutableStateOf(listOf<String>()) }
    var openImage by remember { mutableStateOf<Pair<ChatMessage, ChatImage>?>(null) }
    var visible by remember { mutableStateOf(false) }
    LifecycleResumeEffect(viewModel) {
        visible = true
        onPauseOrDispose { visible = false }
    }

    var dividerSeq by rememberSaveable { mutableStateOf<Int?>(null) }
    var dividerPlaced by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(thread.load) {
        if (!dividerPlaced && thread.load == ChatThread.Load.Loaded) {
            dividerPlaced = true
            dividerSeq = thread.messages.firstOrNull { (it.seq ?: 0) > thread.lastReadSeq }?.seq
        }
    }
    val rows = remember(thread.messages, dividerSeq) { chatRows(thread.messages, dividerSeq).asReversed() }
    val listState = rememberLazyListState()
    val atBottom by remember { derivedStateOf { listState.firstVisibleItemIndex == 0 && listState.firstVisibleItemScrollOffset < 200 } }
    LaunchedEffect(atBottom, visible, thread.latestSeq, thread.load) {
        if (atBottom && visible && thread.load == ChatThread.Load.Loaded) viewModel.markRead()
    }
    LoadOlderMessages(listState, thread, rows.size, viewModel::loadOlder)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        OfficialTopBar(onBack)
        BoxWithConstraints(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) {
            val maxBubbleWidth = (maxWidth - 24.dp) * 0.78f
            when {
                thread.messages.isEmpty() && thread.load == ChatThread.Load.Error -> LoadFailed(onRetry = viewModel::open)
                thread.messages.isEmpty() && thread.load != ChatThread.Load.Loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = HydraColors.Muted)
                }
                thread.messages.isEmpty() -> OfficialEmpty()
                else -> LazyColumn(
                    state = listState,
                    reverseLayout = true,
                    contentPadding = PaddingValues(start = 12.dp, end = 12.dp, top = 4.dp, bottom = 12.dp),
                    modifier = Modifier.fillMaxSize(),
                ) {
                    items(rows, key = { it.key }, contentType = { it::class }) { row ->
                        when (row) {
                            is ChatRow.Day -> DayDivider(row.date)
                            ChatRow.NewMessages -> NewMessagesDivider()
                            is ChatRow.Message -> MessageRow(
                                row = row,
                                friendName = name,
                                maxBubbleWidth = maxBubbleWidth,
                                highlight = Highlight.None,
                                canSend = false,
                                revealedImages = revealed.toSet(),
                                onLongPress = {},
                                onSwipeReply = {},
                                onQuoteClick = {},
                                onLinkClick = { url -> runCatching { uriHandler.openUri(url) } },
                                onReactionClick = {},
                                onRevealImage = { id -> revealed = revealed + id },
                                onOpenImage = { image -> openImage = row.message to image },
                                onRetry = {},
                                onRemove = {},
                            )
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
        }
        HydraDivider()
        Text(
            stringResource(R.string.chat_official_read_only),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp, vertical = 16.dp),
        )
    }

    openImage?.let { (message, image) ->
        val url = image.url
        if (url == null) {
            openImage = null
        } else {
            FullscreenImageViewer(
                url = url,
                contentDescription = stringResource(R.string.chat_image_from, name, formatTime(message.createdAt)),
                onDismiss = { openImage = null },
                closeLabel = stringResource(R.string.chat_close_image),
            )
        }
    }
}

@Composable
private fun OfficialTopBar(onBack: () -> Unit) {
    Column(Modifier.background(HydraColors.Background)) {
        HydraTopBarRow {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.chat_back),
                onClick = onBack,
            )
            Row(
                modifier = Modifier.padding(horizontal = HydraTopBar.TitlePadding),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                OfficialAvatar(36.dp)
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    OfficialName(MaterialTheme.typography.titleMedium.fontSize.value, Modifier.semantics { heading() })
                    Text(
                        stringResource(R.string.chat_official_subtitle),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        HydraDivider()
    }
}

@Composable
private fun OfficialEmpty() {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 40.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
    ) {
        OfficialAvatar(56.dp, Modifier.padding(bottom = 8.dp))
        Text(stringResource(R.string.chat_no_messages), style = MaterialTheme.typography.titleMedium)
        Text(
            stringResource(R.string.chat_official_empty_description),
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Secondary,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
internal fun OfficialAvatar(size: Dp, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(OfficialAvatarSurface),
        contentAlignment = Alignment.Center,
    ) {
        Icon(HydraIcons.HydraLogo, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.5f))
    }
}

@Composable
private fun OfficialName(fontSize: Float, modifier: Modifier = Modifier, bold: Boolean = true) {
    val badgeLabel = stringResource(R.string.chat_official_account)
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            stringResource(R.string.chat_official_name),
            fontSize = fontSize.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.SemiBold,
            color = HydraColors.Muted,
            maxLines = 1,
        )
        Icon(
            HydraIcons.CheckCircle,
            contentDescription = badgeLabel,
            tint = HydraColors.Muted,
            modifier = Modifier.size(14.dp),
        )
    }
}

@Composable
internal fun OfficialConversationRow(official: OfficialConversation, time: String, onClick: () -> Unit) {
    val unread = official.unreadCount
    val name = stringResource(R.string.chat_official_name)
    val last = official.last
    val preview = when {
        last.text.isEmpty() && last.images.isNotEmpty() -> pluralStringResource(R.plurals.chat_images, last.images.size, last.images.size)
        last.text.isEmpty() -> stringResource(R.string.chat_official_subtitle)
        else -> last.text.lineSequence().first()
    }
    val description = if (unread > 0) stringResource(R.string.messages_unread_cd, name, unread) else name
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .heightIn(min = 72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClickLabel = description, onClick = onClick)
            .clearAndSetSemantics { contentDescription = listOf(description, preview).joinToString(". ") }
            .padding(start = 8.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        OfficialAvatar(48.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            OfficialName(MaterialTheme.typography.bodyLarge.fontSize.value, bold = unread > 0)
            Text(
                preview,
                style = MaterialTheme.typography.bodySmall,
                color = if (unread > 0) HydraColors.Body else HydraColors.Placeholder,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                time,
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = if (unread > 0) FontWeight.SemiBold else FontWeight.Normal,
                color = if (unread > 0) HydraColors.Muted else HydraColors.Placeholder,
            )
            Box(Modifier.heightIn(min = 20.dp), contentAlignment = Alignment.Center) {
                if (unread > 0) CountBadge(count = unread.coerceAtMost(CountBadgeMax))
            }
        }
    }
}

private val OfficialAvatarSurface = Color(0xFF1C1C1C)
