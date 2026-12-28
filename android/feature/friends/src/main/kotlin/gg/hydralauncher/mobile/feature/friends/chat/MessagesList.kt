package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.CountBadgeMax
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatConversation
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.dateFormatter
import gg.hydralauncher.mobile.feature.friends.R
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Date
import java.util.Locale
import javax.inject.Inject
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

/** A Messages row: the conversation, plus what the friends list says about the friend now. */
internal data class ConversationItem(
    val conversation: ChatConversation,
    /** Null when they aren't (or are no longer) your friend. */
    val presence: Presence?,
    val typing: Boolean,
)

@HiltViewModel
internal class MessagesViewModel @Inject constructor(
    private val chat: ChatRepository,
    friends: FriendsRepository,
    officialChat: OfficialChatRepository,
) : ViewModel() {
    /** Null until the first list is ready, so the empty state doesn't flash. */
    val conversations: StateFlow<List<ConversationItem>?> =
        combine(chat.conversations, friends.friends, chat.typing) { conversations, friendList, typing ->
            val presence = friendList.associate { it.user.id to it.presence }
            conversations.map { ConversationItem(it, presence[it.friend.id], it.friend.id in typing) }
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val official: StateFlow<OfficialConversation?> =
        combine(officialChat.thread, officialChat.unreadCount) { thread, unread ->
            thread.messages.lastOrNull()?.let { OfficialConversation(it, unread) }
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val paging: StateFlow<ConversationPaging> = chat.conversationPaging

    fun loadMore() = chat.loadMoreConversations()
}

@Composable
internal fun OlderLoading() {
    val description = stringResource(R.string.messages_loading_older_cd)
    Box(
        Modifier
            .fillMaxWidth()
            .height(48.dp)
            .clearAndSetSemantics { contentDescription = description },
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
internal fun OlderFailed(onRetry: () -> Unit, message: String = stringResource(R.string.messages_older_failed)) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            message,
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
        )
        HydraTextButton(text = stringResource(R.string.chat_retry), onClick = onRetry, color = HydraColors.Muted)
    }
}

@Composable
internal fun ConversationRow(item: ConversationItem, onClick: () -> Unit, onLongClick: (() -> Unit)?) {
    val conversation = item.conversation
    val unread = conversation.unreadCount
    val offline = item.presence == Presence.Offline || item.presence == null
    val preview = when {
        item.typing -> null
        conversation.lastMessage != null -> conversation.lastMessage!!.let { last ->
            val text = when {
                last.hidden -> stringResource(R.string.chat_message_removed)
                last.text.isEmpty() && last.imageCount > 0 -> pluralStringResource(R.plurals.chat_images, last.imageCount, last.imageCount)
                else -> last.text
            }
            if (last.fromMe) stringResource(R.string.messages_you_prefix, text) else text
        }
        else -> pluralStringResource(R.plurals.messages_new, unread, unread)
    }
    val name = conversation.friend.displayName
    val description = if (unread > 0) stringResource(R.string.messages_unread_cd, name, unread) else name
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .heightIn(min = 72.dp)
            .clip(RoundedCornerShape(8.dp))
            .combinedClickable(
                role = Role.Button,
                onClickLabel = description,
                onClick = onClick,
                onLongClickLabel = if (onLongClick != null) stringResource(R.string.friends_more_cd, name) else null,
                onLongClick = onLongClick,
            )
            .clearAndSetSemantics { contentDescription = listOfNotNull(description, preview).joinToString(". ") }
            .padding(start = 8.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        UserAvatar(user = conversation.friend, size = 48.dp, presence = item.presence, cornerRadius = 6.dp, shared = true)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                name,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = if (unread > 0) FontWeight.Bold else FontWeight.SemiBold,
                color = HydraColors.Muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (preview == null) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    TypingDots(HydraColors.SuccessText)
                    Text(
                        stringResource(R.string.chat_typing_short),
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = FontWeight.Medium,
                        color = HydraColors.SuccessText,
                    )
                }
            } else {
                Text(
                    preview,
                    style = MaterialTheme.typography.bodySmall,
                    color = if (unread > 0) HydraColors.Body else HydraColors.Placeholder,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                listTime(conversation.lastMessageAt),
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

/** Today: the time. Yesterday, this week's day names, then dates. */
@Composable
internal fun listTime(millis: Long): String {
    val context = LocalContext.current
    val yesterday = stringResource(R.string.chat_yesterday)
    return remember(millis, yesterday) {
        val zone = ZoneId.systemDefault()
        val date = Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()
        val today = LocalDate.now(zone)
        when {
            millis <= 0L -> ""
            date == today -> android.text.format.DateFormat.getTimeFormat(context).format(Date(millis))
            date == today.minusDays(1) -> yesterday
            date.isAfter(today.minusDays(7)) -> date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())
            date.year == today.year -> date.format(dateFormatter("MMMd"))
            else -> date.format(dateFormatter("MMMdyyyy"))
        }
    }
}
