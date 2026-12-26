package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.chat.ATTACHMENTS_DAILY_LIMIT
import gg.hydralauncher.mobile.core.data.chat.ATTACHMENTS_UNAVAILABLE
import gg.hydralauncher.mobile.core.data.chat.ATTACHMENT_NOT_FOUND
import gg.hydralauncher.mobile.core.data.chat.ChatImagePreparer
import gg.hydralauncher.mobile.core.data.chat.ChatIndexEntry
import gg.hydralauncher.mobile.core.data.chat.NOT_FRIENDS
import gg.hydralauncher.mobile.core.data.chat.PENDING_MESSAGE_NOT_FOUND
import gg.hydralauncher.mobile.core.data.chat.RATE_LIMITED
import gg.hydralauncher.mobile.core.data.chat.RealtimeConnection
import gg.hydralauncher.mobile.core.data.chat.SendWindow
import gg.hydralauncher.mobile.core.data.chat.chatErrorCode
import gg.hydralauncher.mobile.core.data.chat.mergedWith
import gg.hydralauncher.mobile.core.data.chat.pick
import gg.hydralauncher.mobile.core.data.chat.toMessage
import gg.hydralauncher.mobile.core.data.chat.toReactions
import gg.hydralauncher.mobile.core.data.chat.withHidden
import gg.hydralauncher.mobile.core.data.chat.withReaction
import gg.hydralauncher.mobile.core.data.chat.withReactions
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.ChatConversation
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatImagePick
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatPreview
import gg.hydralauncher.mobile.core.model.ChatReactResult
import gg.hydralauncher.mobile.core.model.ChatReply
import gg.hydralauncher.mobile.core.model.ChatReportReason
import gg.hydralauncher.mobile.core.model.ChatReportResult
import gg.hydralauncher.mobile.core.model.ChatSendResult
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.ChatAttachmentRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatConversationDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageEventDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageRejectedEventDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageVisibilityEventDto
import gg.hydralauncher.mobile.core.network.model.ChatMessagesPageDto
import gg.hydralauncher.mobile.core.network.model.ChatPendingMessageDto
import gg.hydralauncher.mobile.core.network.model.ChatReactionEventDto
import gg.hydralauncher.mobile.core.network.model.ChatReactionRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatReportRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatTypingEventDto
import gg.hydralauncher.mobile.core.network.model.FriendPresenceEventDto
import gg.hydralauncher.mobile.core.network.model.MarkChatReadRequestDto
import gg.hydralauncher.mobile.core.network.model.RealtimeEnvelopeDto
import gg.hydralauncher.mobile.core.network.model.SendChatAttachmentDto
import gg.hydralauncher.mobile.core.network.model.SendChatMessageRequestDto
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.updateAndGet
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonObject
import okhttp3.MediaType
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okio.BufferedSink
import okio.source
import retrofit2.HttpException

/**
 * Direct messages, as desktop handles them: pages from `/profile/chats/{friendId}/messages`, and
 * the realtime socket for arriving messages, reactions, typing and moderation while Hydra is in the
 * foreground. Messages are sent optimistically under a client nonce, which the delivered copy and the
 * socket's echo of it both carry, so the three collapse into one. The socket never replays what it
 * missed, so every time it opens the unread counts and the loaded conversations are fetched again.
 *
 * Images go up first, each to its own presigned URL through [client], which carries no Hydra
 * credentials. The API then holds the message while it checks them: the socket says when it's
 * delivered or turned away, and the conversation is looked up again when it doesn't.
 *
 * The Messages list comes from `/profile/chats`, a page at a time, and is kept on the device so it
 * shows offline; live messages update it in between.
 */
@Singleton
internal class NetworkChatRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val account: AccountRepository,
    friends: FriendsRepository,
    private val offline: OfflineStore,
    private val network: NetworkMonitor,
    private val client: OkHttpClient,
    private val imagePreparer: ChatImagePreparer,
    @ApplicationScope private val scope: CoroutineScope,
    private val friendSignals: FriendSignals = FriendSignals(),
) : ChatRepository {

    private val realtime = RealtimeConnection(client, mintToken = { api.realtimeToken() })

    private val incoming = MutableSharedFlow<String>(extraBufferCapacity = 8)
    override val incomingMessages: Flow<String> = incoming.asSharedFlow()

    private val notificationSignalFlow = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    internal val notificationSignals: SharedFlow<Unit> = notificationSignalFlow.asSharedFlow()
    private val friendList = friends.friends.stateIn(scope, SharingStarted.Eagerly, emptyList())

    private val threads = ConcurrentHashMap<String, MutableStateFlow<ChatThread>>()
    private val index = MutableStateFlow<Map<String, ChatIndexEntry>>(emptyMap())
    private val unread = MutableStateFlow<Map<String, Unread>>(emptyMap())
    private val typingState = MutableStateFlow<Set<String>>(emptySet())
    private val foreground = MutableStateFlow(false)
    private val trustedHosts = MutableStateFlow<Set<String>>(emptySet())
    private val imagesFlag = MutableStateFlow(false)
    private val sendWindow = SendWindow()
    private val sessionLock = Any()
    private val endedSessions = AtomicInteger()

    /** Your messages with images not delivered yet, by client nonce. */
    private val outgoing = ConcurrentHashMap<String, Outgoing>()

    /** Held messages waiting for the socket's answer, by client nonce. */
    private val checks = ConcurrentHashMap<String, Job>()

    /** Where the next page of conversations starts; null once they're all loaded. */
    @Volatile private var conversationsCursor: String? = null
    private var conversationsJob: Job? = null
    private val paging = MutableStateFlow(ConversationPaging())

    @Volatile private var visible: String? = null
    private val markJobs = ConcurrentHashMap<String, Job>()
    private val missedWhileLoading = ConcurrentHashMap.newKeySet<String>()
    private val markedSeq = ConcurrentHashMap<String, Int>()
    private val typingJobs = ConcurrentHashMap<String, Job>()
    private val lastTypingPing = ConcurrentHashMap<String, Long>()

    override val conversations: Flow<List<ChatConversation>> =
        combine(index, unread, friendList) { entries, counts, friendList ->
            val byId = friendList.associateBy { it.user.id }
            (entries.keys + counts.keys).mapNotNull { id ->
                val entry = entries[id]
                val count = counts[id]
                val user = byId[id]?.user
                    ?: entry?.let { UserSummary(id, it.displayName, it.avatarUrl, it.isCloudSubscriber) }
                    ?: return@mapNotNull null
                ChatConversation(
                    friend = user,
                    lastMessage = entry?.let { ChatPreview(it.text, it.fromMe, it.imageCount, it.hidden) },
                    lastMessageAt = maxOf(entry?.at ?: 0L, count?.lastAt ?: 0L),
                    unreadCount = count?.count ?: 0,
                )
            }.sortedByDescending { it.lastMessageAt }
        }

    override val totalUnread: StateFlow<Int> = unread
        .map { counts -> counts.values.sumOf { it.count } }
        .stateIn(scope, SharingStarted.Eagerly, 0)

    override val typing: StateFlow<Set<String>> = typingState.asStateFlow()

    override val conversationPaging: StateFlow<ConversationPaging> = paging.asStateFlow()

    override val trustedLinkHosts: StateFlow<Set<String>> = trustedHosts.asStateFlow()

    override val imagesEnabled: StateFlow<Boolean> = imagesFlag.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                synchronized(sessionLock) {
                    if (!signedIn) endedSessions.incrementAndGet()
                    reset()
                }
                if (!signedIn) return@collectLatest
                restoreIndex()
                coroutineScope {
                    launch { refreshUnread() }
                    launch { refreshConversations() }
                    launch { refreshFeatures() }
                    combine(foreground, network.isOnline) { inFront, online -> inFront && online }
                        .distinctUntilChanged()
                        .collectLatest { live -> if (live) stayConnected() }
                }
            }
        }
    }

    private suspend fun stayConnected() = coroutineScope {
        launch(start = CoroutineStart.UNDISPATCHED) {
            realtime.opens.collect {
                notificationSignalFlow.tryEmit(Unit)
                catchUpAll()
            }
        }
        launch(start = CoroutineStart.UNDISPATCHED) { realtime.events.collect { handle(it) } }
        realtime.run()
    }

    override fun thread(friendId: String): StateFlow<ChatThread> = holder(friendId).asStateFlow()

    override suspend fun open(friend: UserSummary) {
        if (!session.signedIn.value) return
        val holder = holder(friend.id)
        if (holder.value.load == ChatThread.Load.Loaded) {
            catchUp(friend.id)
            return
        }
        holder.update { it.copy(load = ChatThread.Load.Loading) }
        val me = myId()
        val page = me?.let { attempt { api.chatMessages(friend.id, take = PAGE_SIZE) } }
        if (me == null || page == null) {
            holder.update { it.copy(load = ChatThread.Load.Error) }
            return
        }
        holder.update {
            it.copy(
                messages = it.messages.mergedWith(page.latest(me)),
                load = ChatThread.Load.Loaded,
                hasMoreBefore = page.hasMore,
                canSend = page.canSend,
                lastReadSeq = page.lastReadSeq,
            )
        }
        settleHeld(friend.id, page)
        setUnread(friend.id, page.unreadCount)
        rememberLast(friend.id, friend)
        if (missedWhileLoading.remove(friend.id)) catchUp(friend.id)
    }

    override suspend fun loadOlder(friendId: String) {
        val holder = threads[friendId] ?: return
        val thread = holder.value
        if (thread.loadingOlder || !thread.hasMoreBefore) return
        val oldest = thread.messages.firstOrNull { it.seq != null }?.seq ?: return
        val me = myId() ?: return
        holder.update { it.copy(loadingOlder = true) }
        try {
            val page = attempt { api.chatMessages(friendId, before = oldest, take = PAGE_SIZE) } ?: return
            holder.update {
                it.copy(
                    messages = it.messages.mergedWith(page.messages.map { dto -> dto.toMessage(me) }),
                    hasMoreBefore = page.hasMore,
                )
            }
        } finally {
            holder.update { it.copy(loadingOlder = false) }
        }
    }

    override suspend fun send(friend: UserSummary, text: String, replyToSeq: Int?, images: List<ChatDraftImage>): ChatSendResult {
        val body = text.trim()
        if ((body.isEmpty() && images.isEmpty()) || !session.signedIn.value) return ChatSendResult.Failed
        val me = myId() ?: return ChatSendResult.Failed
        sendWindow.tryAcquire()?.let { return ChatSendResult.RateLimited(it) }
        val holder = holder(friend.id)
        val original = replyToSeq?.let { seq -> holder.value.messages.firstOrNull { it.seq == seq } }
        val message = ChatMessage(
            id = UUID.randomUUID().toString(),
            seq = null,
            fromMe = true,
            text = body,
            createdAt = System.currentTimeMillis(),
            status = ChatMessage.Status.Pending,
            replyToSeq = replyToSeq,
            reply = original?.let { ChatReply(it.fromMe, it.text, it.hidden, it.images.size) },
            images = images.map { ChatImage(it.id, File(it.path).toURI().toString(), it.width, it.height, it.spoiler) },
        )
        holder.update { it.copy(messages = it.messages + message) }
        rememberLast(friend.id, friend)
        if (images.isNotEmpty()) outgoing[message.id] = Outgoing(friend.id, body, replyToSeq, images.map { it.spoiler }, images)
        return outlivingCaller { if (images.isEmpty()) deliver(friend.id, message, me) else deliverImages(message.id, me) }
    }

    override suspend fun retry(friendId: String, messageId: String): ChatSendResult {
        val me = myId() ?: return ChatSendResult.Failed
        val holder = threads[friendId] ?: return ChatSendResult.Failed
        val message = holder.value.messages.firstOrNull { it.id == messageId && it.status == ChatMessage.Status.Failed }
            ?: return ChatSendResult.Failed
        sendWindow.tryAcquire()?.let { return ChatSendResult.RateLimited(it, kept = true) }
        holder.update { it.copy(messages = it.messages.withStatus(messageId, ChatMessage.Status.Pending)) }
        if (!message.hasImages) return outlivingCaller { deliver(friendId, message, me) }
        // One the API kept from before a restart has its images up already.
        outgoing.getOrPut(messageId) {
            Outgoing(friendId, message.text, message.replyToSeq, message.images.map { it.spoiler }, files = emptyList())
                .also { held -> message.images.forEachIndexed { index, image -> held.ids[index] = image.id } }
        }
        return outlivingCaller { deliverImages(messageId, me) }
    }

    private suspend fun <T> outlivingCaller(block: suspend () -> T): T = scope.async { block() }.await()

    /**
     * Uploads whatever images of the message aren't up yet, then posts it. Every upload settles
     * before the message can fail, so a retry never uploads an image that's still on its way.
     */
    private suspend fun deliverImages(messageId: String, me: String): ChatSendResult {
        val held = outgoing[messageId] ?: return ChatSendResult.Failed
        val friendId = held.friendId
        val holder = holder(friendId)
        val result = attemptResult {
            uploadMissing(held, messageId)
            val ids = held.ids.map { checkNotNull(it) }
            holder.update { thread ->
                thread.copy(
                    messages = thread.messages.map { message ->
                        if (message.id != messageId) return@map message
                        message.copy(uploadProgress = 1f, images = message.images.mapIndexed { index, image -> image.copy(id = ids[index]) })
                    },
                )
            }
            val attachments = ids.mapIndexed { index, id -> SendChatAttachmentDto(id, held.spoilers.getOrElse(index) { false }) }
            val response = api.sendChatImages(friendId, SendChatMessageRequestDto(held.text, messageId, held.replyToSeq, attachments))
            if (!response.isSuccessful) throw HttpException(response)
            response.code() to checkNotNull(response.body())
        }
        result.getOrNull()?.let { (code, body) ->
            if (code == 201) {
                val delivered = HydraJson.decodeFromJsonElement(ChatMessageDto.serializer(), body).toMessage(me)
                holder.update { it.copy(messages = it.messages.mergedWith(listOf(delivered), keepReactions = true)) }
                settled(messageId)
                // Sending moves your read pointer past everything before it.
                setUnread(friendId, 0)
                lastTypingPing.remove(friendId)
            } else {
                val pending = HydraJson.decodeFromJsonElement(ChatPendingMessageDto.serializer(), body).toMessage()
                holder.update { thread ->
                    thread.copy(messages = thread.messages.map { if (it.id == messageId) it.copy(status = pending.status, uploadProgress = 1f) else it })
                }
                if (pending.status == ChatMessage.Status.Checking) watch(friendId, messageId)
            }
            rememberLast(friendId)
            return ChatSendResult.Sent
        }
        val code = result.exceptionOrNull()?.chatErrorCode()
        // Reserved uploads the API no longer has go up again on retry.
        if (code == ATTACHMENT_NOT_FOUND && held.files.isNotEmpty()) held.ids.fill(null)
        if (code == ATTACHMENTS_UNAVAILABLE) imagesFlag.value = false
        holder.update { thread ->
            thread.copy(
                canSend = thread.canSend && code != NOT_FRIENDS,
                messages = thread.messages.map { message ->
                    if (message.id != messageId) return@map message
                    message.copy(
                        status = ChatMessage.Status.Failed,
                        failure = ChatMessage.Failure.DailyImageLimit.takeIf { code == ATTACHMENTS_DAILY_LIMIT },
                    )
                },
            )
        }
        return if (code == RATE_LIMITED) ChatSendResult.RateLimited(sendWindow.rejected(), kept = true) else ChatSendResult.Failed
    }

    /** Reserves and uploads the images of [held] that aren't up yet, side by side. */
    private suspend fun uploadMissing(held: Outgoing, messageId: String) {
        val missing = held.ids.indices.filter { held.ids[it] == null }
        if (missing.isEmpty()) return
        val total = held.files.sumOf { it.bytes }.coerceAtLeast(1L)
        val failures = supervisorScope {
            missing.map { index ->
                async {
                    val image = held.files.getOrNull(index) ?: throw IOException("Image $index of $messageId is gone")
                    held.ids[index] = upload(held.friendId, image) { sent ->
                        held.sent[index] = sent
                        showProgress(held, messageId, total)
                    }
                    held.sent[index] = image.bytes
                }
            }.map { upload -> attemptResult { upload.await() }.exceptionOrNull() }
        }
        failures.firstOrNull { it != null }?.let { throw it }
    }

    private suspend fun upload(friendId: String, image: ChatDraftImage, onProgress: (Long) -> Unit): String {
        val reservation = api.reserveChatAttachment(friendId, ChatAttachmentRequestDto(image.contentType, image.bytes))
        withContext(Dispatchers.IO) {
            val body = FileBody(File(image.path), image.contentType.toMediaType(), onProgress)
            client.newCall(Request.Builder().url(reservation.uploadUrl).put(body).build()).execute().use { response ->
                if (!response.isSuccessful) throw IOException("Chat image upload failed with ${response.code}")
            }
        }
        return reservation.id
    }

    /** Shows upload progress in steps of 2%, so a big image doesn't redraw the list constantly. */
    private fun showProgress(held: Outgoing, messageId: String, total: Long) {
        val progress = (held.sent.sum().toFloat() / total).coerceIn(0f, 1f)
        if (progress - held.shownProgress < PROGRESS_STEP && progress < 1f) return
        held.shownProgress = progress
        threads[held.friendId]?.update { thread ->
            thread.copy(messages = thread.messages.map { if (it.id == messageId) it.copy(uploadProgress = progress) else it })
        }
    }

    /**
     * Waits for the socket to say how the check of a held message went, and looks the conversation
     * up again whenever it's quiet for too long. Out of lookups, Retry and Remove beat "Checking"
     * forever.
     */
    private fun watch(friendId: String, messageId: String) {
        checks.remove(messageId)?.cancel()
        checks[messageId] = scope.launch {
            fun checking() = threads[friendId]?.value?.messages?.any { it.id == messageId && it.status == ChatMessage.Status.Checking } == true
            repeat(PENDING_LOOKUPS) {
                delay(PENDING_LOOKUP_MILLIS)
                if (!checking()) return@launch
                catchUp(friendId)
                if (!checking()) return@launch
            }
            threads[friendId]?.update { it.copy(messages = it.messages.withStatus(messageId, ChatMessage.Status.Failed)) }
        }
    }

    /** A message with images reached the friend or is gone: its local copies can go. */
    private fun settled(messageId: String) {
        checks.remove(messageId)?.cancel()
        outgoing.remove(messageId)?.files?.forEach(imagePreparer::discard)
    }

    /** Settles what a fetched latest page shows delivered, and watches what it shows still held. */
    private fun settleHeld(friendId: String, page: ChatMessagesPageDto) {
        page.messages.forEach { if (outgoing.containsKey(it.clientNonce)) settled(it.clientNonce) }
        page.pendingMessages.forEach { pending ->
            if (pending.status == "checking" && checks[pending.clientNonce]?.isActive != true) watch(friendId, pending.clientNonce)
        }
    }

    override suspend fun dismiss(friendId: String, messageId: String): Boolean {
        val holder = threads[friendId] ?: return false
        val message = holder.value.messages.firstOrNull {
            it.id == messageId && it.seq == null && (it.status == ChatMessage.Status.Failed || it.status == ChatMessage.Status.Blocked)
        } ?: return false
        if (message.hasImages) {
            // One that failed before it was posted isn't held, which is fine too.
            val result = attemptResult { api.dismissChatPending(friendId, messageId) }
            if (result.isFailure && result.exceptionOrNull()?.chatErrorCode() != PENDING_MESSAGE_NOT_FOUND) return false
        }
        holder.update { it.copy(messages = it.messages.filterNot { m -> m.id == messageId }) }
        settled(messageId)
        rememberLast(friendId)
        return true
    }

    override suspend fun prepareImages(uris: List<String>, held: List<ChatDraftImage>): ChatImagePick =
        imagePreparer.pick(uris, held)

    override fun discardImages(images: List<ChatDraftImage>) = images.forEach(imagePreparer::discard)

    override suspend fun report(friendId: String, seq: Int, reason: ChatReportReason, details: String): ChatReportResult {
        val description = details.trim().take(REPORT_DETAILS_MAX_LENGTH).ifEmpty { null }
        val result = attemptResult { api.reportChatMessage(friendId, seq, ChatReportRequestDto(reason.value, description)) }
        return when {
            result.isSuccess -> ChatReportResult.Sent
            result.exceptionOrNull()?.chatErrorCode() == RATE_LIMITED -> ChatReportResult.RateLimited
            else -> ChatReportResult.Failed
        }
    }

    /** Sends [message], or retries it under the same nonce, which the API treats as one message. */
    private suspend fun deliver(friendId: String, message: ChatMessage, me: String): ChatSendResult {
        val holder = holder(friendId)
        val result = attemptResult {
            api.sendChatMessage(friendId, SendChatMessageRequestDto(message.text, message.id, message.replyToSeq))
        }
        result.getOrNull()?.let { delivered ->
            holder.update { it.copy(messages = it.messages.mergedWith(listOf(delivered.toMessage(me)), keepReactions = true)) }
            // Sending moves your read pointer past everything before it.
            setUnread(friendId, 0)
            lastTypingPing.remove(friendId)
            rememberLast(friendId)
            return ChatSendResult.Sent
        }
        return when (result.exceptionOrNull()?.chatErrorCode()) {
            RATE_LIMITED -> {
                holder.update { it.copy(messages = it.messages.filterNot { m -> m.id == message.id }) }
                rememberLast(friendId)
                ChatSendResult.RateLimited(sendWindow.rejected())
            }
            NOT_FRIENDS -> {
                holder.update { it.copy(messages = it.messages.filterNot { m -> m.id == message.id }, canSend = false) }
                rememberLast(friendId)
                ChatSendResult.NotFriends
            }
            else -> {
                holder.update { it.copy(messages = it.messages.withStatus(message.id, ChatMessage.Status.Failed)) }
                ChatSendResult.Failed
            }
        }
    }

    override suspend fun react(friendId: String, seq: Int, emoji: String?): ChatReactResult {
        val me = myId() ?: return ChatReactResult.Failed
        val holder = threads[friendId] ?: return ChatReactResult.Failed
        val before = holder.value.messages.firstOrNull { it.seq == seq }?.reactions ?: return ChatReactResult.Failed
        holder.update { it.copy(messages = it.messages.withReaction(seq, fromMe = true, emoji = emoji, pending = true)) }
        return outlivingCaller {
            val result = attemptResult {
                if (emoji == null) api.removeChatReaction(friendId, seq) else api.setChatReaction(friendId, seq, ChatReactionRequestDto(emoji))
            }
            val saved = result.getOrNull()
            if (saved != null) {
                holder.update { it.copy(messages = it.messages.withReactions(seq, saved.reactions.toReactions(me))) }
                return@outlivingCaller ChatReactResult.Saved
            }
            holder.update { it.copy(messages = it.messages.withReactions(seq, before)) }
            when (result.exceptionOrNull()?.chatErrorCode()) {
                RATE_LIMITED -> ChatReactResult.RateLimited
                NOT_FRIENDS -> {
                    holder.update { it.copy(canSend = false) }
                    ChatReactResult.Failed
                }
                else -> ChatReactResult.Failed
            }
        }
    }

    override fun markRead(friendId: String) {
        markJobs.remove(friendId)?.cancel()
        markJobs[friendId] = scope.launch {
            delay(MARK_READ_DELAY_MILLIS)
            val seq = threads[friendId]?.value?.latestSeq ?: return@launch
            if (seq == 0 || (markedSeq[friendId] ?: -1) >= seq && unread.value[friendId] == null) return@launch
            val result = attempt { api.markChatRead(friendId, MarkChatReadRequestDto(seq)) } ?: return@launch
            markedSeq[friendId] = seq
            threads[friendId]?.update { it.copy(lastReadSeq = maxOf(it.lastReadSeq, seq)) }
            setUnread(friendId, result.unreadCount)
        }
    }

    override suspend fun markRead(friendId: String, seq: Int): Boolean {
        session.restored.first { it }
        val endedBefore = endedSessions.get()
        if (!session.signedIn.value) return false
        val result = attempt { api.markChatRead(friendId, MarkChatReadRequestDto(seq)) } ?: return false
        synchronized(sessionLock) {
            if (endedSessions.get() != endedBefore) return false
            markedSeq.merge(friendId, seq, ::maxOf)
            threads[friendId]?.update { it.copy(lastReadSeq = maxOf(it.lastReadSeq, seq)) }
            setUnread(friendId, result.unreadCount)
        }
        return true
    }

    override fun notifyTyping(friendId: String) {
        val now = System.currentTimeMillis()
        if (now - (lastTypingPing[friendId] ?: 0L) < TYPING_PING_MILLIS) return
        if (threads[friendId]?.value?.canSend == false) return
        lastTypingPing[friendId] = now
        scope.launch { attempt { api.chatTyping(friendId) } }
    }

    override fun setVisibleConversation(friendId: String?) {
        visible = friendId
    }

    override fun setForeground(foreground: Boolean) {
        this.foreground.value = foreground
    }

    override fun trustLinkHost(host: String) {
        val hosts = trustedHosts.updateAndGet { it + host.lowercase() }
        scope.launch { offline.write(Shelf.Account, TRUSTED_HOSTS_KEY, HOSTS, hosts.toList()) }
    }

    /** One realtime event. */
    private suspend fun handle(envelope: RealtimeEnvelopeDto) {
        when (envelope.event) {
            "notification" -> {
                notificationSignalFlow.tryEmit(Unit)
                return
            }
            "friendPresence" -> {
                envelope.payload.decode(FriendPresenceEventDto.serializer())?.let { friendSignals.emit(FriendSignal.Presence(it.friendId, it.isOnline)) }
                return
            }
            "friendGameSession" -> {
                friendSignals.emit(FriendSignal.GameSession)
                return
            }
            "friendRequest" -> {
                friendSignals.emit(FriendSignal.Requests)
                notificationSignalFlow.tryEmit(Unit)
                return
            }
        }
        val me = myId() ?: return
        when (envelope.event) {
            "chatMessage" -> envelope.payload.decode(ChatMessageEventDto.serializer())?.let { onMessage(it, me) }
            "chatReaction" -> envelope.payload.decode(ChatReactionEventDto.serializer())?.let { onReaction(it, me) }
            "chatTyping" -> envelope.payload.decode(ChatTypingEventDto.serializer())?.let { showTyping(it.senderId) }
            "chatMessageHidden" -> envelope.payload.decode(ChatMessageVisibilityEventDto.serializer())?.let { onHidden(it, me) }
            "chatMessageRestored" -> envelope.payload.decode(ChatMessageVisibilityEventDto.serializer())?.let { onRestored(it, me) }
            "chatMessageRejected" -> envelope.payload.decode(ChatMessageRejectedEventDto.serializer())?.let { onRejected(it, me) }
        }
    }

    private fun onMessage(event: ChatMessageEventDto, me: String) {
        val fromMe = event.senderId == me
        val friendId = if (fromMe) event.recipientId else event.senderId
        val message = event.toMessage(me)
        val holder = threads[friendId]
        var isNew = true
        if (holder?.value?.load == ChatThread.Load.Loading) missedWhileLoading += friendId
        if (holder != null && holder.value.load == ChatThread.Load.Loaded) {
            val thread = holder.value
            isNew = thread.messages.none { it.id == message.id && it.seq != null }
            val gap = thread.latestSeq > 0 && event.seq > thread.latestSeq + 1
            holder.update { it.copy(messages = it.messages.mergedWith(listOf(message), keepReactions = true)) }
            if (gap) scope.launch { catchUp(friendId) }
        }
        rememberLast(friendId, latest = message)
        if (fromMe) settled(message.id)
        when {
            // Sent from another device: that moved your read pointer too.
            fromMe -> setUnread(friendId, 0)
            !isNew -> Unit
            else -> {
                stopTyping(friendId)
                if (visible == friendId && foreground.value) {
                    markRead(friendId)
                } else {
                    addUnread(friendId, message.createdAt)
                    incoming.tryEmit(friendId)
                }
            }
        }
    }

    private fun onReaction(event: ChatReactionEventDto, me: String) {
        val fromMe = event.senderId == me
        val friendId = if (fromMe) event.recipientId else event.senderId
        threads[friendId]?.update { it.copy(messages = it.messages.withReaction(event.seq, fromMe, event.emoji)) }
    }

    private fun onHidden(event: ChatMessageVisibilityEventDto, me: String) {
        val friendId = if (event.senderId == me) event.recipientId else event.senderId
        threads[friendId]?.update { it.copy(messages = it.messages.withHidden(event.seq)) }
        rememberLast(friendId)
    }

    /** The event carries no text, so the message is fetched again. */
    private fun onRestored(event: ChatMessageVisibilityEventDto, me: String) {
        val friendId = if (event.senderId == me) event.recipientId else event.senderId
        val holder = threads[friendId] ?: return
        scope.launch {
            val page = attempt { api.chatMessages(friendId, after = event.seq - 1, take = 1) } ?: return@launch
            val restored = page.messages.firstOrNull { it.seq == event.seq && !it.hidden } ?: return@launch
            holder.update { it.copy(messages = it.messages.withHidden(event.seq, restored.toMessage(me))) }
            rememberLast(friendId)
        }
    }

    private fun onRejected(event: ChatMessageRejectedEventDto, me: String) {
        if (event.senderId != me) return
        checks.remove(event.clientNonce)?.cancel()
        val status = if (event.reason == "blocked") ChatMessage.Status.Blocked else ChatMessage.Status.Failed
        threads[event.recipientId]?.update { it.copy(messages = it.messages.withStatus(event.clientNonce, status)) }
    }

    private fun showTyping(friendId: String) {
        typingState.update { it + friendId }
        typingJobs.remove(friendId)?.cancel()
        typingJobs[friendId] = scope.launch {
            delay(TYPING_SHOWN_MILLIS)
            typingState.update { it - friendId }
        }
    }

    private fun stopTyping(friendId: String) {
        typingJobs.remove(friendId)?.cancel()
        typingState.update { it - friendId }
    }

    /** The socket just opened: fetch what it may have missed. */
    private suspend fun catchUpAll() {
        refreshUnread()
        refreshConversations()
        refreshFeatures()
        threads.keys.forEach { catchUp(it) }
    }

    /**
     * Fetches the latest page of a loaded conversation, which also brings reactions up to date. If it
     * doesn't reach what's loaded, the gap is too big to page through, so older messages are dropped.
     */
    private suspend fun catchUp(friendId: String) {
        val holder = threads[friendId] ?: return
        if (holder.value.load != ChatThread.Load.Loaded) return
        val me = myId() ?: return
        val page = attempt { api.chatMessages(friendId, take = PAGE_SIZE) } ?: return
        val fresh = page.latest(me)
        holder.update { thread ->
            val first = fresh.firstOrNull { it.seq != null }?.seq
            val gap = first != null && thread.latestSeq > 0 && first > thread.latestSeq + 1
            val kept = if (gap) thread.messages.filter { it.seq == null } else thread.messages
            thread.copy(
                messages = kept.mergedWith(fresh),
                hasMoreBefore = if (gap) page.hasMore else thread.hasMoreBefore,
                canSend = page.canSend,
                lastReadSeq = maxOf(thread.lastReadSeq, page.lastReadSeq),
            )
        }
        settleHeld(friendId, page)
        setUnread(friendId, page.unreadCount)
        rememberLast(friendId)
    }

    /** The first page of conversations, which also brings the ones on it up to date. */
    private suspend fun refreshConversations() {
        val page = attempt { api.chatConversations(take = CONVERSATIONS_PAGE_SIZE) }
        if (page == null) {
            paging.update { if (it.firstPageLoaded) it else it.copy(firstPageFailed = true) }
            return
        }
        conversationsCursor = page.nextCursor
        addConversations(page.conversations)
        paging.update { it.copy(firstPageLoaded = true, firstPageFailed = false, hasOlder = page.nextCursor != null) }
    }

    override fun loadMoreConversations() {
        if (conversationsJob?.isActive == true) return
        if (!paging.value.firstPageLoaded) {
            paging.update { it.copy(firstPageFailed = false) }
            conversationsJob = scope.launch { refreshConversations() }
            return
        }
        val cursor = conversationsCursor ?: return
        conversationsJob = scope.launch {
            paging.update { it.copy(loadingOlder = true, olderFailed = false) }
            val page = attempt { api.chatConversations(take = CONVERSATIONS_PAGE_SIZE, cursor = cursor) }
            if (page != null && conversationsCursor == cursor) {
                conversationsCursor = page.nextCursor
                addConversations(page.conversations)
            }
            paging.update { it.copy(loadingOlder = false, olderFailed = page == null, hasOlder = conversationsCursor != null) }
        }
    }

    /** Puts listed conversations in the index, unless this device saw something newer. */
    private suspend fun addConversations(listed: List<ChatConversationDto>) {
        if (listed.isEmpty()) return
        val me = myId() ?: return
        index.update { entries ->
            entries + listed.mapNotNull { conversation ->
                val last = conversation.lastMessage
                val at = parseInstant(last.createdAt)
                val known = entries[conversation.friendId]
                if (known != null && known.at > at) return@mapNotNull null
                conversation.friendId to ChatIndexEntry(
                    friendId = conversation.friendId,
                    displayName = conversation.friend.displayName,
                    avatarUrl = conversation.friend.profileImageUrl,
                    isCloudSubscriber = known?.isCloudSubscriber ?: false,
                    text = last.body,
                    fromMe = last.senderId == me,
                    at = at,
                    imageCount = last.attachmentCount,
                    hidden = last.hidden,
                )
            }
        }
        saveIndex()
    }

    private suspend fun refreshFeatures() {
        val features = attempt { api.features() } ?: return
        imagesFlag.value = CHAT_IMAGES in features
    }

    private suspend fun refreshUnread() {
        val summary = attempt { api.chatUnread() } ?: return
        unread.value = summary.conversations.associate { it.friendId to Unread(it.unreadCount, parseInstant(it.lastMessageAt)) }
    }

    private fun setUnread(friendId: String, count: Int) = unread.update { counts ->
        if (count <= 0) {
            counts - friendId
        } else {
            counts + (friendId to Unread(count, counts[friendId]?.lastAt ?: System.currentTimeMillis()))
        }
    }

    private fun addUnread(friendId: String, at: Long) = unread.update { counts ->
        counts + (friendId to Unread((counts[friendId]?.count ?: 0) + 1, at))
    }

    /** Records the conversation's last message for the Messages list; [user] names a new one. */
    private fun rememberLast(friendId: String, user: UserSummary? = null, latest: ChatMessage? = null) {
        val last = latest ?: threads[friendId]?.value?.messages?.lastOrNull()
        index.update { entries ->
            val known = entries[friendId]
            if (last == null) {
                // Nothing to show (yet); still keep the name current.
                return@update if (known != null && user != null) {
                    entries + (friendId to known.copy(displayName = user.displayName, avatarUrl = user.avatarUrl))
                } else {
                    entries
                }
            }
            if (latest == null && known != null && known.at > last.createdAt) return@update entries
            val who = user
                ?: friendList.value.firstOrNull { it.user.id == friendId }?.user
                ?: known?.let { UserSummary(friendId, it.displayName, it.avatarUrl, it.isCloudSubscriber) }
                ?: return@update entries
            entries + (
                friendId to ChatIndexEntry(
                    friendId = friendId,
                    displayName = who.displayName,
                    avatarUrl = who.avatarUrl,
                    isCloudSubscriber = who.isCloudSubscriber,
                    text = last.text,
                    fromMe = last.fromMe,
                    at = last.createdAt,
                    imageCount = last.images.size,
                    hidden = last.hidden,
                )
            )
        }
        scope.launch { saveIndex() }
    }

    private suspend fun saveIndex() {
        val newest = index.value.values.sortedByDescending { it.at }.take(INDEX_SIZE)
        offline.write(Shelf.Account, INDEX_KEY, INDEX, newest)
    }

    private suspend fun restoreIndex() {
        offline.read(Shelf.Account, INDEX_KEY, INDEX)?.let { saved -> index.value = saved.associateBy { it.friendId } }
        offline.read(Shelf.Account, TRUSTED_HOSTS_KEY, HOSTS)?.let { saved -> trustedHosts.value = saved.toSet() }
    }

    private fun reset() {
        threads.clear()
        index.value = emptyMap()
        trustedHosts.value = emptySet()
        unread.value = emptyMap()
        typingState.value = emptySet()
        markedSeq.clear()
        missedWhileLoading.clear()
        lastTypingPing.clear()
        markJobs.values.forEach { it.cancel() }
        markJobs.clear()
        typingJobs.values.forEach { it.cancel() }
        typingJobs.clear()
        checks.values.forEach { it.cancel() }
        checks.clear()
        outgoing.clear()
        conversationsCursor = null
        conversationsJob?.cancel()
        paging.value = ConversationPaging()
        imagesFlag.value = false
        imagePreparer.clear()
    }

    private suspend fun myId(): String? = account.current()?.id

    private fun holder(friendId: String): MutableStateFlow<ChatThread> =
        threads.computeIfAbsent(friendId) { MutableStateFlow(ChatThread(friendId)) }

    private data class Unread(val count: Int, val lastAt: Long)

    /** A message with images on its way: what to post, and how far its uploads got. */
    private class Outgoing(
        val friendId: String,
        val text: String,
        val replyToSeq: Int?,
        val spoilers: List<Boolean>,
        /** The prepared images; empty for one the API kept from before a restart. */
        val files: List<ChatDraftImage>,
    ) {
        /** The API's attachment ids, filled in as uploads are reserved. */
        val ids = arrayOfNulls<String>(spoilers.size)
        val sent = LongArray(spoilers.size)

        @Volatile var shownProgress = 0f
    }

    private companion object {
        const val PAGE_SIZE = 50
        const val MARK_READ_DELAY_MILLIS = 500L
        const val TYPING_PING_MILLIS = 3_000L
        const val TYPING_SHOWN_MILLIS = 5_000L
        const val CONVERSATIONS_PAGE_SIZE = 50
        const val PENDING_LOOKUP_MILLIS = 20_000L
        const val PENDING_LOOKUPS = 6
        const val PROGRESS_STEP = 0.02f
        const val REPORT_DETAILS_MAX_LENGTH = 500
        const val CHAT_IMAGES = "CHAT_IMAGES"
        const val INDEX_SIZE = 100
        const val INDEX_KEY = "chat-conversations"
        val INDEX = ListSerializer(ChatIndexEntry.serializer())
        const val TRUSTED_HOSTS_KEY = "chat-trusted-hosts"
        val HOSTS = ListSerializer(String.serializer())
    }
}

private fun List<ChatMessage>.withStatus(id: String, status: ChatMessage.Status) =
    map { if (it.id == id) it.copy(status = status, failure = null) else it }

/** The latest page with your held messages after it, as the API lists them. */
private fun ChatMessagesPageDto.latest(me: String): List<ChatMessage> =
    messages.map { it.toMessage(me) } + pendingMessages.map { it.toMessage() }

/** A file as an upload body that reports the bytes written so far. */
private class FileBody(
    private val file: File,
    private val type: MediaType,
    private val onProgress: (Long) -> Unit,
) : RequestBody() {
    override fun contentType() = type

    override fun contentLength() = file.length()

    override fun writeTo(sink: BufferedSink) {
        file.source().use { source ->
            var written = 0L
            while (true) {
                val read = source.read(sink.buffer, 64 * 1024L)
                if (read < 0) break
                sink.flush()
                written += read
                onProgress(written)
            }
        }
    }
}

private fun <T> JsonObject.decode(serializer: KSerializer<T>): T? =
    runCatching { HydraJson.decodeFromJsonElement(serializer, this) }.getOrNull()
