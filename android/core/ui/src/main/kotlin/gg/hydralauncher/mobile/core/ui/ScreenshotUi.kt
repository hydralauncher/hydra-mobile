package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Screenshot

private val GlassShape = RoundedCornerShape(4.dp)
private val MediaShape = RoundedCornerShape(8.dp)
private val GlassBackground = Color(0x8C000000)
private val GlassBorder = Color(0x26FFFFFF)


@Composable
fun rememberScreenshotReveal(screenshot: Screenshot): ScreenshotReveal {
    var spoilerShown by rememberSaveable(screenshot.id) { mutableStateOf(false) }
    return ScreenshotReveal(hidden = screenshot.isSpoiler && !spoilerShown, reveal = { spoilerShown = true })
}

class ScreenshotReveal(val hidden: Boolean, val reveal: () -> Unit)

@Composable
fun ScreenshotMedia(
    screenshot: Screenshot,
    reveal: ScreenshotReveal,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    large: Boolean = false,
) {
    val covered = reveal.hidden
    val openLabel = stringResource(R.string.core_ui_screenshot_open)
    Box(
        modifier
            .fillMaxWidth()
            .aspectRatio(16f / 9f)
            .clip(MediaShape)
            .background(Color(0x0AFFFFFF))
            .border(1.dp, HydraColors.Border, MediaShape)
            .clickable(role = Role.Button, onClickLabel = openLabel) { if (covered) reveal.reveal() else onClick() },
    ) {
        val url = if (large) screenshot.imageUrl ?: screenshot.thumbnailUrl else screenshot.thumbnailUrl
        if (url == null) {
            Icon(
                HydraIcons.Image,
                contentDescription = null,
                tint = HydraColors.Body,
                modifier = Modifier.align(Alignment.Center).size(28.dp),
            )
        } else {
            val imageKey = screenshotImageCacheKey(url)
            var fullLoaded by remember(imageKey) { mutableStateOf(false) }
            val preview = screenshot.thumbnailUrl?.takeIf { large && it != url && !fullLoaded }
            Box(
                Modifier
                    .fillMaxSize()
                    .matureCover(covered, radius = 18.dp, dim = 0.55f),
            ) {
                if (preview != null) {
                    NetworkImage(
                        url = preview,
                        contentDescription = null,
                        cacheKey = screenshotImageCacheKey(preview),
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                NetworkImage(
                    url = url,
                    contentDescription = screenshot.description,
                    placeholderColor = if (preview != null) Color.Transparent else HydraColors.SurfaceLow,
                    onLoaded = { fullLoaded = true },
                    cacheKey = imageKey,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        if (covered) SpoilerLabel(Modifier.align(Alignment.Center))
    }
}

fun screenshotImageCacheKey(url: String): String = url.substringBefore('?')

@Composable
internal fun SpoilerLabel(modifier: Modifier = Modifier) {
    Column(
        modifier = modifier.padding(8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(
            HydraIcons.EyeOff,
            contentDescription = null,
            tint = HydraColors.Muted,
            modifier = Modifier.size(18.dp),
        )
        Text(
            stringResource(R.string.core_ui_screenshot_spoiler),
            style = MaterialTheme.typography.labelMedium,
            color = HydraColors.Muted,
        )
    }
}

@Composable
fun ScreenshotGlassChip(
    text: String,
    icon: ImageVector?,
    modifier: Modifier = Modifier,
    highlighted: Boolean = false,
) {
    Row(
        modifier = modifier
            .height(24.dp)
            .background(GlassBackground, GlassShape)
            .border(1.dp, GlassBorder, GlassShape)
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        val tint = if (highlighted) Color.White else Color(0xD9FFFFFF)
        if (icon != null) Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = tint, maxLines = 1)
    }
}

@Composable
fun ScreenshotStats(
    screenshot: Screenshot,
    showComments: Boolean,
    onLike: (() -> Boolean)?,
    modifier: Modifier = Modifier,
) {
    val likeLabel = stringResource(if (screenshot.likedByMe) R.string.core_ui_screenshot_unlike else R.string.core_ui_screenshot_like)
    val likes = pluralStringResource(R.plurals.core_ui_screenshot_likes, screenshot.likes, screenshot.likes)
    Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        val chip = @Composable {
            ScreenshotGlassChip(
                text = screenshot.likes.toString(),
                icon = if (screenshot.likedByMe) HydraIcons.HeartFilled else HydraIcons.Heart,
                highlighted = screenshot.likedByMe,
            )
        }
        if (onLike != null && screenshot.isApproved) {
            val likeHaptic = rememberVoteHaptic()
            Box(
                Modifier
                    .clip(GlassShape)
                    .toggleable(
                        value = screenshot.likedByMe,
                        role = Role.Switch,
                        onValueChange = { if (onLike()) likeHaptic(screenshot.likedByMe) },
                    )
                    .semantics { contentDescription = "$likeLabel, $likes" },
            ) { chip() }
        } else {
            Box(Modifier.semantics { contentDescription = likes }) { chip() }
        }
        if (showComments) {
            val comments = pluralStringResource(R.plurals.core_ui_screenshot_comments, screenshot.comments, screenshot.comments)
            ScreenshotGlassChip(
                text = screenshot.comments.toString(),
                icon = HydraIcons.Message,
                modifier = Modifier.semantics { contentDescription = comments },
            )
        }
    }
}

@Composable
fun ScreenshotVisibilityBadge(screenshot: Screenshot, modifier: Modifier = Modifier) {
    if (!screenshot.isMine) return
    val badge = when (screenshot.visibility) {
        ProfileVisibility.Private -> HydraIcons.Lock to R.string.core_ui_screenshot_only_me
        ProfileVisibility.FriendsOnly -> HydraIcons.Friends to R.string.core_ui_screenshot_friends_only
        else -> return
    }
    val label = stringResource(badge.second)
    Box(
        modifier
            .size(24.dp)
            .background(GlassBackground, GlassShape)
            .border(1.dp, GlassBorder, GlassShape)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(badge.first, contentDescription = null, tint = Color(0xD9FFFFFF), modifier = Modifier.size(12.dp))
    }
}

@Composable
fun ScreenshotCard(
    screenshot: Screenshot,
    onClick: () -> Unit,
    showComments: Boolean,
    modifier: Modifier = Modifier,
    onLike: (() -> Boolean)? = null,
    showAuthor: Boolean = false,
) {
    val reveal = rememberScreenshotReveal(screenshot)
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box {
            ScreenshotMedia(screenshot, reveal, onClick)
            ScreenshotStats(
                screenshot = screenshot,
                showComments = showComments,
                onLike = onLike,
                modifier = Modifier.align(Alignment.TopEnd).padding(8.dp),
            )
            ScreenshotVisibilityBadge(screenshot, Modifier.align(Alignment.TopStart).padding(8.dp))
            if (showAuthor) {
                Row(
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .fillMaxWidth()
                        .padding(8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Row(
                        modifier = Modifier
                            .height(24.dp)
                            .background(GlassBackground, GlassShape)
                            .border(1.dp, GlassBorder, GlassShape)
                            .padding(start = 2.dp, end = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        NetworkImage(
                            screenshot.owner.avatarUrl,
                            contentDescription = null,
                            modifier = Modifier.size(18.dp).clip(RoundedCornerShape(4.dp)),
                        )
                        Text(
                            screenshot.owner.displayName,
                            style = MaterialTheme.typography.labelMedium,
                            color = Color(0xEBFFFFFF),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    ScreenshotGlassChip(text = formatRelativeTime(screenshot.createdAt), icon = null)
                }
            }
        }
        if (!showAuthor) {
            Row(
                modifier = Modifier.clickable(role = Role.Button, onClick = onClick),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                NetworkImage(
                    screenshot.game.iconUrl,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp).clip(RoundedCornerShape(4.dp)),
                )
                Column(Modifier.weight(1f)) {
                    Text(
                        screenshotGameTitle(screenshot),
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        formatRelativeTime(screenshot.capturedAt),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

@Composable
fun screenshotGameTitle(screenshot: Screenshot): String =
    screenshot.game.title ?: stringResource(if (screenshot.game.isCustom) R.string.core_ui_screenshot_custom_game else R.string.core_ui_screenshot_unknown_game)
