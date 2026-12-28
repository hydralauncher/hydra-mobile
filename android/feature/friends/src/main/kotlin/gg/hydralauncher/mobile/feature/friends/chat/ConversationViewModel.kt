package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImageError
import gg.hydralauncher.mobile.core.model.ChatReactResult
import gg.hydralauncher.mobile.core.model.ChatReportReason
import gg.hydralauncher.mobile.core.model.ChatReportResult
import gg.hydralauncher.mobile.core.model.ChatSendResult
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ActionCooldown
import gg.hydralauncher.mobile.feature.friends.navigation.ConversationRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/** Why the composer's hint line shows what it does, besides typing and offline. */
internal enum class ReactionHint { Failed, RateLimited }

@HiltViewModel
internal class ConversationViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val chat: ChatRepository,
    private val friends: FriendsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<ConversationRoute>()

    val friend = UserSummary(route.friendId, route.displayName, route.avatarUrl, route.isCloudSubscriber)

    val thread: StateFlow<ChatThread> = chat.thread(friend.id)

    private val friendActionChannel = Channel<Boolean>(Channel.BUFFERED)
    val friendActionResults: Flow<Boolean> = friendActionChannel.receiveAsFlow()

    fun undoFriendship() = friendAction { friends.undoFriendship(friend.id) }

    fun blockFriend() = friendAction { friends.blockUser(friend.id) }

    private fun friendAction(block: suspend () -> Boolean) {
        viewModelScope.launch {
            val done = try {
                block()
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                false
            }
            friendActionChannel.send(done)
        }
    }

    /** The friend as the friends list has them now: presence, game. Null once you're not friends. */
    val friendState: StateFlow<Friend?> = friends.friends
        .map { list -> list.firstOrNull { it.user.id == friend.id } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val typing: StateFlow<Boolean> = chat.typing
        .map { friend.id in it }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    val trustedHosts: StateFlow<Set<String>> = chat.trustedLinkHosts

    /** The API takes images right now. */
    val imagesEnabled: StateFlow<Boolean> = chat.imagesEnabled

    /** Images waiting in the composer, sent with the draft. */
    val draftImages = mutableStateListOf<ChatDraftImage>()

    /** Picked images are being scaled down; the image button waits meanwhile. */
    var preparingImages by mutableStateOf(false)
        private set

    /** Why picked images weren't all added, for a few seconds. */
    var imageError by mutableStateOf<ChatImageError?>(null)
        private set

    /** The message being reported, by seq; null when the report sheet is closed. */
    var reportSeq by mutableStateOf<Int?>(null)
        private set

    var reportSending by mutableStateOf(false)
        private set

    /** Why the last report wasn't sent: [ChatReportResult.Failed] or [ChatReportResult.RateLimited]. */
    var reportError by mutableStateOf<ChatReportResult?>(null)
        private set

    private val reportsSent = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** A report went through: confirm it. */
    val reportSent: SharedFlow<Unit> = reportsSent.asSharedFlow()

    var draft by mutableStateOf("")
        private set

    var replyToSeq by mutableStateOf<Int?>(null)
        private set

    /** Sending waits until then (epoch millis) after the rate limit is hit. */
    var cooldownUntil by mutableLongStateOf(0L)
        private set

    var reactionHint by mutableStateOf<ReactionHint?>(null)
        private set

    /** Your recent emoji picks, newest first; this session only. */
    val recentEmoji = mutableStateListOf<String>().apply { addAll(DefaultRecentEmoji) }

    private val shakes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** The composer refused a send (too long, cooling down): shake it. */
    val composerShakes: SharedFlow<Unit> = shakes.asSharedFlow()

    private var hintJob: Job? = null
    private var imageErrorJob: Job? = null

    init {
        viewModelScope.launch { chat.open(friend) }
    }

    fun retryLoad() {
        viewModelScope.launch { chat.open(friend) }
    }

    fun onDraftChange(text: String) {
        draft = text
        if (text.isNotBlank()) chat.notifyTyping(friend.id)
    }

    fun send() {
        val text = draft.trim()
        val images = draftImages.toList()
        if ((text.isEmpty() && images.isEmpty()) || preparingImages || !thread.value.canSend) return
        if (text.length > MESSAGE_MAX_LENGTH || System.currentTimeMillis() < cooldownUntil) {
            shakes.tryEmit(Unit)
            return
        }
        val reply = replyToSeq
        draft = ""
        replyToSeq = null
        draftImages.clear()
        viewModelScope.launch {
            when (val result = chat.send(friend, text, reply, images)) {
                is ChatSendResult.RateLimited -> {
                    if (!result.kept) restore(text, reply, images)
                    cooldownUntil = result.untilMillis
                    shakes.tryEmit(Unit)
                }
                ChatSendResult.NotFriends -> restore(text, reply, images)
                ChatSendResult.Sent, ChatSendResult.Failed -> Unit
            }
        }
    }

    /** Puts a message the API turned away back in the composer, unless something new was written. */
    private fun restore(text: String, reply: Int?, images: List<ChatDraftImage>) {
        if (draft.isNotBlank() || draftImages.isNotEmpty()) {
            chat.discardImages(images)
            return
        }
        draft = text
        replyToSeq = reply
        draftImages.addAll(images)
    }

    fun retry(messageId: String) {
        viewModelScope.launch {
            val result = chat.retry(friend.id, messageId)
            if (result is ChatSendResult.RateLimited) cooldownUntil = result.untilMillis
        }
    }

    /** Drops one of your messages with images that wasn't sent. */
    fun dismiss(messageId: String) {
        viewModelScope.launch { chat.dismiss(friend.id, messageId) }
    }

    /** Adds picked images (content URIs) to the composer, scaled down and stripped of metadata. */
    fun addImages(uris: List<String>, onRead: () -> Unit = {}) {
        if (uris.isEmpty() || preparingImages) return onRead()
        preparingImages = true
        viewModelScope.launch {
            try {
                val pick = chat.prepareImages(uris, draftImages.toList())
                draftImages.addAll(pick.images)
                pick.error?.let(::showImageError)
            } finally {
                preparingImages = false
                onRead()
            }
        }
    }

    fun toggleSpoiler(imageId: String) {
        val index = draftImages.indexOfFirst { it.id == imageId }
        if (index >= 0) draftImages[index] = draftImages[index].let { it.copy(spoiler = !it.spoiler) }
    }

    fun removeImage(imageId: String) {
        val image = draftImages.firstOrNull { it.id == imageId } ?: return
        draftImages.remove(image)
        chat.discardImages(listOf(image))
    }

    private fun showImageError(error: ChatImageError) {
        imageError = error
        imageErrorJob?.cancel()
        imageErrorJob = viewModelScope.launch {
            delay(HINT_MILLIS)
            imageError = null
        }
    }

    fun startReport(seq: Int) {
        reportSeq = seq
        reportError = null
    }

    /** A report on its way can't be called back, so the sheet stays until it settles. */
    fun cancelReport() {
        if (!reportSending) reportSeq = null
    }

    fun sendReport(reason: ChatReportReason, details: String) {
        val seq = reportSeq ?: return
        if (reportSending) return
        reportSending = true
        reportError = null
        viewModelScope.launch {
            val result = chat.report(friend.id, seq, reason, details)
            reportSending = false
            if (result == ChatReportResult.Sent) {
                reportSeq = null
                reportsSent.tryEmit(Unit)
            } else {
                reportError = result
            }
        }
    }

    /** Editing the report clears a failure, but not the limit: that only passes with time. */
    fun clearReportError() {
        if (reportError == ChatReportResult.Failed) reportError = null
    }

    /** Picking your current reaction takes it back; any other replaces it. */
    fun react(seq: Int, emoji: String): Boolean {
        if (!reacting.start(seq)) return false
        rememberEmoji(emoji)
        val mine = thread.value.messages.firstOrNull { it.seq == seq }?.reactions?.firstOrNull { it.fromMe }?.emoji
        viewModelScope.launch {
            try {
                when (chat.react(friend.id, seq, emoji.takeIf { it != mine })) {
                    ChatReactResult.Saved -> Unit
                    ChatReactResult.RateLimited -> showHint(ReactionHint.RateLimited)
                    ChatReactResult.Failed -> showHint(ReactionHint.Failed)
                }
            } finally {
                reacting.finish(seq)
            }
        }
        return true
    }

    private val reacting = ActionCooldown<Int>()

    fun insertEmoji(emoji: String) {
        rememberEmoji(emoji)
        onDraftChange(draft + emoji)
    }

    private fun rememberEmoji(emoji: String) {
        recentEmoji.remove(emoji)
        recentEmoji.add(0, emoji)
        while (recentEmoji.size > RECENT_EMOJI) recentEmoji.removeAt(recentEmoji.lastIndex)
    }

    private fun showHint(hint: ReactionHint) {
        reactionHint = hint
        hintJob?.cancel()
        hintJob = viewModelScope.launch {
            delay(HINT_MILLIS)
            reactionHint = null
        }
    }

    fun replyTo(seq: Int) {
        replyToSeq = seq
    }

    fun cancelReply() {
        replyToSeq = null
    }

    fun loadOlder() {
        viewModelScope.launch { chat.loadOlder(friend.id) }
    }

    fun markRead() = chat.markRead(friend.id)

    fun onVisible(visible: Boolean) = chat.setVisibleConversation(if (visible) friend.id else null)

    fun trustHost(host: String) = chat.trustLinkHost(host)

    override fun onCleared() {
        chat.setVisibleConversation(null)
        chat.discardImages(draftImages.toList())
    }

    private companion object {
        const val RECENT_EMOJI = 16
        const val HINT_MILLIS = 5_000L
    }
}
