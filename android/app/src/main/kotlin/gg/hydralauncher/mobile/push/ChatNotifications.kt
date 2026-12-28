package gg.hydralauncher.mobile.push

import android.Manifest
import android.app.Notification
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.StyleSpan
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import androidx.core.content.ContextCompat
import androidx.core.content.LocusIdCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.createBitmap
import androidx.core.graphics.drawable.IconCompat
import coil3.SingletonImageLoader
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.request.transformations
import coil3.size.Scale
import coil3.toBitmap
import coil3.transform.CircleCropTransformation
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.R
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.avatarColor
import gg.hydralauncher.mobile.core.ui.avatarImageUrl
import java.util.concurrent.ConcurrentHashMap
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.runningFold
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

@Singleton
class ChatNotifications @Inject constructor(
    @ApplicationContext private val context: Context,
    private val friends: FriendsRepository,
    private val profile: ProfileRepository,
    private val push: PushRepository,
) {
    private val manager = NotificationManagerCompat.from(context)
    private val shortcutLock = Any()
    private val removed = ConcurrentHashMap.newKeySet<String>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val iconSize = context.resources.getDimensionPixelSize(android.R.dimen.notification_large_icon_width)

    fun start() {
        scope.launch {
            friends.friends
                .map { list -> list.mapTo(HashSet()) { it.user.id } }
                .distinctUntilChanged()
                .runningFold(emptySet<String>() to emptySet<String>()) { (_, previous), current -> previous to current }
                .collect { (previous, current) ->
                    removed.removeAll(current)
                    forget(previous - current)
                }
        }
    }

    fun forgetAll() {
        val matching = ShortcutManagerCompat.FLAG_MATCH_DYNAMIC or ShortcutManagerCompat.FLAG_MATCH_CACHED
        synchronized(shortcutLock) {
            val ids = ShortcutManagerCompat.getShortcuts(context, matching).map { it.id }.filter { it.startsWith(TAG_PREFIX) }
            if (ids.isNotEmpty()) ShortcutManagerCompat.removeLongLivedShortcuts(context, ids)
        }
    }

    fun cancel(friendId: String) = manager.cancel(tag(friendId), NOTIFICATION_ID)

    suspend fun build(data: Map<String, String>, recipientId: String, channel: String): NotificationCompat.Builder? {
        val senderId = data[PushMessage.SENDER_ID] ?: return null
        val name = data.text(PushMessage.TITLE) ?: data.text(PushMessage.SENDER_DISPLAY_NAME) ?: return null
        val avatarUrl = data.text(PushMessage.SENDER_PROFILE_IMAGE_URL) ?: cachedAvatarUrl(senderId)
        val user = UserSummary(senderId, name, avatarUrl, isCloudSubscriber = false)
        val (icon, ownIcon) = coroutineScope {
            val own = async { ownProfile(recipientId)?.let { icon(it) } }
            icon(user) to own.await()
        }
        val sender = Person.Builder().setName(name).setKey(senderId).setIcon(icon).build()
        if (senderId in removed) return null
        val shortcut = shortcut(sender, icon, senderId, name, recipientId)
        val shown = active(tag(senderId))
        val shownSeqs = shown?.extras?.getIntArray(EXTRA_SEQS)?.toList().orEmpty()
        val seq = data[PushMessage.SEQ]?.toIntOrNull()
        if (seq != null && seq in shownSeqs) return null
        val incoming = chatLines(
            data,
            System.currentTimeMillis(),
            context.getString(R.string.push_chat_message),
            context.getString(R.string.push_chat_image),
        )
        val lines = mergeChatLines(shown?.let { linesOf(it, recipientId) }.orEmpty(), incoming)
        val me = Person.Builder().setName(context.getString(R.string.push_chat_you)).setKey(recipientId).setIcon(ownIcon).build()
        val style = NotificationCompat.MessagingStyle(me)
        lines.forEach { line -> style.addMessage(line.text, line.at, if (line.fromMe) me else sender) }
        val seqs = (shownSeqs + listOfNotNull(seq)).sorted().takeLast(MAX_CHAT_LINES)
        val target = ChatActionReceiver.Target(senderId, name, avatarUrl, recipientId, seqs.maxOrNull())
        return NotificationCompat.Builder(context, channel)
            .setStyle(style)
            .setWhen(lines.last().at)
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion(channel))
            .addExtras(Bundle().apply { putIntArray(EXTRA_SEQS, seqs.toIntArray()) })
            .addAction(replyAction(target))
            .addAction(markReadAction(target))
            .apply { if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) shortcut?.let(::setShortcutInfo) }
    }

    fun showReply(friendId: String, text: String?, sent: Boolean) {
        val tag = tag(friendId)
        val shown = active(tag) ?: return
        val style = NotificationCompat.MessagingStyle.extractMessagingStyleFromNotification(shown) ?: return
        val now = System.currentTimeMillis()
        if (text != null) style.addMessage(if (sent) text else failed(text), now, style.user)
        while (style.messages.size > MAX_CHAT_LINES) style.messages.removeAt(0)
        val notification = NotificationCompat.Builder(context, shown)
            .setStyle(style)
            .setOnlyAlertOnce(true)
            .apply { if (text != null) setWhen(now) }
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        manager.notify(tag, NOTIFICATION_ID, notification)
    }

    private fun failed(text: String): CharSequence {
        val note = context.getString(R.string.push_chat_reply_failed)
        return SpannableStringBuilder(text).append('\n').append(note, StyleSpan(Typeface.ITALIC), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    private fun forget(friendIds: Set<String>) {
        if (friendIds.isEmpty()) return
        val tags = friendIds.map(::tag)
        synchronized(shortcutLock) {
            removed.addAll(friendIds)
            ShortcutManagerCompat.removeLongLivedShortcuts(context, tags)
        }
        tags.forEach { manager.cancel(it, NOTIFICATION_ID) }
    }

    private fun active(tag: String): Notification? =
        manager.activeNotifications.firstOrNull { it.tag == tag && it.id == NOTIFICATION_ID }?.notification

    private fun linesOf(notification: Notification, recipientId: String): List<ChatLine> {
        val style = NotificationCompat.MessagingStyle.extractMessagingStyleFromNotification(notification) ?: return emptyList()
        return style.messages.mapNotNull { message ->
            val text = message.text?.toString() ?: return@mapNotNull null
            val from = message.person
            ChatLine(text, message.timestamp, fromMe = from == null || from.key == recipientId)
        }
    }

    private suspend fun cachedAvatarUrl(friendId: String): String? =
        withTimeoutOrNull(FRIEND_LOOKUP_MILLIS) { friends.friends.first { it.isNotEmpty() } }
            ?.firstOrNull { it.user.id == friendId }?.user?.avatarUrl

    private suspend fun ownProfile(userId: String): UserSummary? =
        withTimeoutOrNull(OWN_PROFILE_LOOKUP_MILLIS) { profile.me.map { it.user }.first { it.id == userId } }

    private suspend fun icon(user: UserSummary): IconCompat = IconCompat.createWithBitmap(avatar(user) ?: initialsAvatar(user))

    private suspend fun avatar(user: UserSummary): Bitmap? = withTimeoutOrNull(AVATAR_TIMEOUT_MILLIS) {
        val request = ImageRequest.Builder(context)
            .data(user.avatarImageUrl)
            .size(iconSize)
            .scale(Scale.FILL)
            .transformations(CircleCropTransformation())
            .allowHardware(false)
            .build()
        val image = (SingletonImageLoader.get(context).execute(request) as? SuccessResult)?.image?.toBitmap()
            ?: return@withTimeoutOrNull null
        disc(user) { drawBitmap(image, null, Rect(0, 0, iconSize, iconSize), Paint(Paint.FILTER_BITMAP_FLAG)) }
    }

    private fun initialsAvatar(user: UserSummary): Bitmap = disc(user) {
        val half = iconSize / 2f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (avatarColor(user).luminance() > INITIALS_DARK_TEXT_LUMINANCE) HydraColors.Background.toArgb() else Color.WHITE
            textSize = iconSize * INITIALS_SCALE
            textAlign = Paint.Align.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }
        drawText(initials(user.displayName), half, half - (paint.descent() + paint.ascent()) / 2, paint)
    }

    private fun disc(user: UserSummary, draw: Canvas.() -> Unit): Bitmap {
        val bitmap = createBitmap(iconSize, iconSize)
        val half = iconSize / 2f
        Canvas(bitmap).apply {
            drawCircle(half, half, half, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = avatarColor(user).toArgb() })
            draw()
        }
        return bitmap
    }

    private fun shortcut(sender: Person, icon: IconCompat, senderId: String, name: String, recipientId: String): ShortcutInfoCompat? {
        val id = tag(senderId)
        val shortcut = ShortcutInfoCompat.Builder(context, id)
            .setShortLabel(name)
            .setLongLived(true)
            .setPerson(sender)
            .setIcon(icon)
            .setLocusId(LocusIdCompat(id))
            .setIntent(PushIntents.conversationIntent(context, senderId, name))
            .build()
        return shortcut.takeIf {
            synchronized(shortcutLock) {
                push.isCurrentUser(recipientId) && senderId !in removed && runCatching { ShortcutManagerCompat.pushDynamicShortcut(context, it) }.isSuccess
            }
        }
    }

    private fun publicVersion(channel: String) = NotificationCompat.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_stat_hydra)
        .setContentTitle(context.getString(R.string.push_chat_hidden))
        .setCategory(NotificationCompat.CATEGORY_MESSAGE)
        .build()

    private fun replyAction(target: ChatActionReceiver.Target): NotificationCompat.Action {
        val label = context.getString(R.string.push_chat_reply)
        return NotificationCompat.Action.Builder(null, label, ChatActionReceiver.replyIntent(context, target))
            .addRemoteInput(RemoteInput.Builder(ChatActionReceiver.KEY_REPLY).setLabel(label).build())
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            .setAllowGeneratedReplies(true)
            .build()
    }

    private fun markReadAction(target: ChatActionReceiver.Target) = NotificationCompat.Action.Builder(
        null,
        context.getString(R.string.push_chat_mark_read),
        ChatActionReceiver.markReadIntent(context, target),
    )
        .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_MARK_AS_READ)
        .setShowsUserInterface(false)
        .build()

    private fun Map<String, String>.text(key: String) = this[key]?.takeIf { it.isNotBlank() }

    companion object {
        private const val TAG_PREFIX = "chat:"
        private const val NOTIFICATION_ID = 0
        private const val EXTRA_SEQS = "gg.hydralauncher.mobile.chat.seqs"
        private const val OWN_PROFILE_LOOKUP_MILLIS = 1_000L
        private const val FRIEND_LOOKUP_MILLIS = 1_000L
        private const val AVATAR_TIMEOUT_MILLIS = 2_000L
        private const val INITIALS_SCALE = 0.34f
        private const val INITIALS_DARK_TEXT_LUMINANCE = 0.4f

        fun tag(friendId: String) = "$TAG_PREFIX$friendId"
    }
}
