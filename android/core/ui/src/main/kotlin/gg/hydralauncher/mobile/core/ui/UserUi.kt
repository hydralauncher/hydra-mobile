package gg.hydralauncher.mobile.core.ui

import android.net.Uri
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.Avatar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.WithPresence
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CurrentGame
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope

/** App-wide snackbar host provided by the app shell. */
val LocalSnackbarHostState = compositionLocalOf { SnackbarHostState() }

val LocalAppCoroutineScope = staticCompositionLocalOf<CoroutineScope> { MainScope() }

private val AvatarPalette = listOf(
    Color(0xFFC084FC), Color(0xFF2DD4BF), Color(0xFFFB923C), Color(0xFF38BDF8),
    Color(0xFF94A3B8), Color(0xFFFB7185), Color(0xFFA3E635), Color(0xFFFBBF24),
    Color(0xFFF472B6), Color(0xFF60A5FA), Color(0xFFA78BFA), Color(0xFFFACC15),
)

/** Deterministic tile colour shown behind the avatar while it loads. */
fun avatarColor(user: UserSummary): Color = when (user.id) {
    "me" -> HydraColors.BrandBlue
    else -> AvatarPalette[(user.id.hashCode() and Int.MAX_VALUE) % AvatarPalette.size]
}

private val GeneratedAvatarUrl = "${BuildConfig.HYDRA_API_URL}avatars"

/** Profile picture, or a pixel bug avatar seeded by the user id when they haven't set one. */
val UserSummary.avatarImageUrl: String
    get() = avatarUrl ?: "$GeneratedAvatarUrl?seed=${Uri.encode(id)}"

/**
 * User avatar with an optional presence orb.
 * [presence] null hides the orb. [shared] flies the picture to
 * this user's avatar on the next screen (see [sharedAvatar]); the orb stays put.
 */
@Composable
fun UserAvatar(
    user: UserSummary,
    modifier: Modifier = Modifier,
    size: Dp = 40.dp,
    presence: Presence? = null,
    cornerRadius: Dp = 4.dp,
    ringColor: Color = HydraColors.Background,
    orbSize: Dp = 12.dp,
    shared: Boolean = false,
) {
    val picture = if (shared) Modifier.sharedAvatar(user.id) else Modifier
    WithPresence(
        online = when (presence) {
            null, Presence.Unknown -> null
            Presence.Offline -> false
            Presence.InGame, Presence.Online -> true
        },
        modifier = modifier,
        orbSize = orbSize,
        ringColor = ringColor,
    ) {
        Avatar(
            name = user.displayName,
            background = avatarColor(user),
            imageUrl = user.avatarImageUrl,
            size = size,
            cornerRadius = cornerRadius,
            modifier = picture,
        )
    }
}

@Composable
fun MyAvatarButton(user: UserSummary, contentDescription: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .padding(horizontal = HydraTopBar.AvatarPadding)
            .size(48.dp)
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { this.contentDescription = contentDescription },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = user, size = 40.dp, cornerRadius = 8.dp, shared = true)
    }
}

@Composable
fun GameActivityLine(
    currentGame: CurrentGame,
    modifier: Modifier = Modifier,
    iconSize: Dp = 18.dp,
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        NetworkImage(
            url = currentGame.iconUrl ?: currentGame.game.coverUrl,
            contentDescription = null,
            alignment = Alignment.TopCenter,
            modifier = Modifier.size(iconSize).clip(RoundedCornerShape(2.dp)),
        )
        Text(
            text = currentGame.game.title,
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.Medium,
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        Text(
            text = "· ${formatPlaytime(currentGame.sessionMinutes)}",
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            maxLines = 1,
        )
    }
}
