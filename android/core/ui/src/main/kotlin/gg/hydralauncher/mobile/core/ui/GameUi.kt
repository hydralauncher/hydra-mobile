package gg.hydralauncher.mobile.core.ui

import android.os.Build
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.compose.LocalPlatformContext
import coil3.request.ImageRequest
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LibraryGame
import kotlin.math.roundToInt

/** 2:3 cover art with Hydra's hairline border. */
@Composable
fun GameCover(
    url: String,
    modifier: Modifier = Modifier,
    width: Dp? = null,
    cornerRadius: Dp = 6.dp,
    classic: Boolean = false,
) {
    val shape = RoundedCornerShape(cornerRadius)
    Box(
        modifier = modifier
            .then(if (width != null) Modifier.width(width) else Modifier)
            .aspectRatio(2f / 3f)
            .clip(shape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, shape),
        contentAlignment = Alignment.Center,
    ) {
        if (classic) {
            ClassicsCover(url)
            return@Box
        }
        CoverPlaceholderIcon()
        if (url.isNotBlank()) {
            val urls = steamCoverUrls(url, preferSmall = false)
            NetworkImage(
                url = urls.first(),
                contentDescription = null,
                placeholderColor = Color.Transparent,
                fallbackUrls = urls.drop(1),
                modifier = Modifier.matchParentSize(),
            )
        }
    }
}

private const val STEAM_COVER = "library_600x900.jpg"
private const val STEAM_COVER_2X = "library_600x900_2x.jpg"

fun steamCoverUrls(url: String, preferSmall: Boolean): List<String> {
    if (!url.endsWith(STEAM_COVER_2X)) return listOf(url)
    val base = url.removeSuffix(STEAM_COVER_2X)
    val sizes = if (preferSmall) listOf(base + STEAM_COVER, url) else listOf(url, base + STEAM_COVER)
    return sizes + "${base}header.jpg"
}

@Composable
private fun CoverPlaceholderIcon(modifier: Modifier = Modifier) {
    Icon(
        HydraIcons.Gamepad,
        contentDescription = null,
        tint = HydraColors.Disabled,
        modifier = modifier.fillMaxWidth(0.4f).widthIn(max = 40.dp).aspectRatio(1f),
    )
}

@Composable
private fun ClassicsCover(url: String) {
    Box(Modifier.fillMaxSize().background(ClassicsCoverBackground), contentAlignment = Alignment.Center) {
        CoverPlaceholderIcon()
        val backdrop = Modifier
            .fillMaxSize()
            .graphicsLayer {
                scaleX = ClassicsBackdropScale
                scaleY = ClassicsBackdropScale
                alpha = ClassicsBackdropAlpha
            }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            NetworkImage(
                url = url,
                contentDescription = null,
                placeholderColor = Color.Transparent,
                modifier = backdrop.blur(ClassicsBackdropBlur),
            )
        } else {
            TinyBackdrop(url, backdrop)
        }
        ClassicsArt(url, Modifier.fillMaxSize(ClassicsArtFraction))
    }
}

@Composable
fun ClassicsArt(url: String, modifier: Modifier = Modifier) {
    var ratio by remember(url) { mutableStateOf<Float?>(null) }
    val shape = RoundedCornerShape(ClassicsArtCorner)
    AsyncImage(
        model = url,
        contentDescription = null,
        contentScale = ContentScale.Fit,
        onSuccess = { success ->
            val size = success.painter.intrinsicSize
            if (size.isSpecified && size.width > 0f && size.height > 0f) ratio = size.width / size.height
        },
        modifier = modifier.then(
            ratio?.let {
                Modifier
                    .wrapContentSize()
                    .aspectRatio(it)
                    .shadow(ClassicsArtShadow, shape)
                    .clip(shape)
                    .border(1.dp, ClassicsArtBorder, shape)
            } ?: Modifier,
        ),
    )
}

@Composable
private fun TinyBackdrop(url: String, modifier: Modifier) {
    val context = LocalPlatformContext.current
    val request = remember(url, context) {
        ImageRequest.Builder(context).data(url).size(TINY_BACKDROP_PX).memoryCacheKey("$url#backdrop").build()
    }
    AsyncImage(model = request, contentDescription = null, contentScale = ContentScale.Crop, modifier = modifier)
}

private const val TINY_BACKDROP_PX = 12
private val ClassicsCoverBackground = Color(0xFF0A0A0A)
private const val ClassicsBackdropScale = 1.25f
private const val ClassicsBackdropAlpha = 0.65f
private val ClassicsBackdropBlur = 16.dp
private const val ClassicsArtFraction = 0.8f
private val ClassicsArtCorner = 4.dp
private val ClassicsArtShadow = 6.dp
private val ClassicsArtBorder = Color.White.copy(alpha = 0.12f)

val LibraryGame.hasClassicCover: Boolean get() = isClassic && customArtwork.cover == null

/**
 * Library compact and grid card, like the desktop's: cover, playtime pill, Steam and console
 * badges, and achievement progress. No title; long-press, when given, opens the game's actions.
 * Profiles add [playingNow] and [showPlatinum], which rings fully completed games in cyan.
 */
@Composable
fun LibraryGameCard(
    entry: LibraryGame,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    playingNow: Boolean = false,
) {
    val shape = RoundedCornerShape(4.dp)
    val platinum = entry.isPlatinum
    BoxWithConstraints(
        modifier = modifier
            .aspectRatio(2f / 3f)
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape)
            .libraryCardClicks(entry, onClick, onLongClick, platinum),
    ) {
        if (entry.hasClassicCover) {
            ClassicsCover(entry.game.coverUrl)
        } else {
            Box(Modifier.fillMaxSize().background(HydraColors.SurfaceLow), contentAlignment = Alignment.Center) {
                CoverPlaceholderIcon()
                val urls = steamCoverUrls(entry.game.coverUrl, preferSmall = true)
                NetworkImage(
                    url = urls.first(),
                    contentDescription = null,
                    placeholderColor = Color.Transparent,
                    fallbackUrls = urls.drop(1),
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        // The desktop's breakpoints: short playtime under 200 wide.
        if (playingNow) {
            PlayingBadge(Modifier.align(Alignment.TopStart).padding(6.dp))
        } else {
            PlaytimeBadge(entry, short = maxWidth < 200.dp, modifier = Modifier.align(Alignment.TopStart).padding(6.dp))
        }
        Column(
            modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
            horizontalAlignment = Alignment.End,
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            LibraryBadges(entry)
        }
        if (entry.achievementsTotal > 0) {
            AchievementProgress(entry, compact = true, platinum = platinum, modifier = Modifier.align(Alignment.BottomCenter))
        }
    }
}

/** Every achievement unlocked. */
private val LibraryGame.isPlatinum: Boolean
    get() = achievementsTotal > 0 && achievementsUnlocked >= achievementsTotal

/**
 * Library large card: hero art with the game's logo (or title) in the middle, badges on top
 * and achievement progress at the bottom.
 */
@Composable
fun LibraryGameLargeCard(
    entry: LibraryGame,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
    height: Dp = 188.dp,
) {
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(height)
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape)
            .libraryCardClicks(entry, onClick, onLongClick, entry.isPlatinum),
    ) {
        NetworkImage(url = entry.game.heroUrl ?: entry.game.coverUrl, contentDescription = null, modifier = Modifier.fillMaxSize())
        Box(
            modifier = Modifier.align(Alignment.Center).fillMaxWidth(0.6f).heightIn(max = height * 0.45f),
            contentAlignment = Alignment.Center,
        ) {
            val logo = entry.game.logoUrl
            if (logo != null) {
                NetworkImage(
                    url = logo,
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    placeholderColor = Color.Transparent,
                    modifier = Modifier.fillMaxWidth().height(height * 0.45f),
                )
            } else {
                Text(
                    entry.game.title,
                    style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.Bold),
                    color = HydraColors.Muted,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Row(
            modifier = Modifier.align(Alignment.TopEnd).padding(10.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            StoreBadge(entry)
            PlaytimeBadge(entry, short = false)
            classicsBadgeLabel(entry)?.let { PlatformBadge(it) }
        }
        if (entry.achievementsTotal > 0) {
            AchievementProgress(entry, compact = false, platinum = entry.isPlatinum, modifier = Modifier.align(Alignment.BottomCenter))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Modifier.libraryCardClicks(
    entry: LibraryGame,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
    platinum: Boolean = false,
): Modifier {
    val played = libraryPlaytime(entry.playtimeMinutes, short = false)
    val base = stringResource(R.string.core_ui_library_card_description, entry.game.title, played)
    val achievements = if (entry.achievementsTotal > 0) {
        ", " + stringResource(R.string.core_ui_library_card_achievements, entry.achievementsUnlocked, entry.achievementsTotal)
    } else {
        ""
    }
    val platinumLabel = if (platinum) ", " + stringResource(R.string.core_ui_platinum) else ""
    val actions = stringResource(R.string.core_ui_library_card_actions)
    return combinedClickable(
        role = Role.Button,
        onClick = onClick,
        onLongClick = onLongClick,
        onLongClickLabel = if (onLongClick != null) actions else null,
    ).semantics(mergeDescendants = true) { contentDescription = base + achievements + platinumLabel }
}

/** Store, then console, badges for the compact and grid cards' top-right column. */
@Composable
private fun LibraryBadges(entry: LibraryGame) {
    StoreBadge(entry)
    classicsBadgeLabel(entry)?.let { PlatformBadge(it) }
}

@Composable
fun PlaytimeBadge(entry: LibraryGame, short: Boolean, modifier: Modifier = Modifier) {
    PlaytimeBadge(entry.playtimeMinutes, short, modifier, manual = entry.hasManuallyUpdatedPlaytime)
}

@Composable
fun PlaytimeBadge(minutes: Int, short: Boolean, modifier: Modifier = Modifier, manual: Boolean = false) {
    OverlayBadge(modifier) {
        if (manual) {
            val manual = stringResource(R.string.core_ui_library_manual_playtime)
            Icon(
                HydraIcons.AlertTriangle,
                contentDescription = manual,
                tint = HydraColors.Warning,
                modifier = Modifier.size(11.dp),
            )
        } else {
            Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(11.dp))
        }
        Text(libraryPlaytime(minutes, short), style = BadgeText, color = HydraColors.Muted)
    }
}

/** Green "Playing" pill in place of the playtime while the game is running. */
@Composable
fun PlayingBadge(modifier: Modifier = Modifier) {
    OverlayBadge(modifier) {
        Box(Modifier.size(6.dp).clip(RoundedCornerShape(3.dp)).background(HydraColors.SuccessText))
        Text(stringResource(R.string.core_ui_library_playing), style = BadgeText, color = HydraColors.SuccessText)
    }
}

/**
 * The linked-library badge, as on desktop: Steam's logo when the game came from Steam, else
 * Epic's, with a "+" when both libraries have it.
 */
@Composable
private fun StoreBadge(entry: LibraryGame) {
    if (!entry.hasSteamImport && !entry.hasEpicImport) return
    val both = entry.hasSteamImport && entry.hasEpicImport
    val label = stringResource(
        when {
            both -> R.string.core_ui_library_steam_and_epic_badge
            entry.hasSteamImport -> R.string.core_ui_library_steam_badge
            else -> R.string.core_ui_library_epic_badge
        },
    )
    OverlayBadge(Modifier.semantics { contentDescription = label }, square = !both) {
        Icon(
            if (entry.hasSteamImport) HydraIcons.SteamLibrary else HydraIcons.EpicLibrary,
            contentDescription = null,
            tint = HydraColors.Muted,
            modifier = Modifier.size(12.dp),
        )
        if (both) Text("+", style = BadgeText, color = HydraColors.Muted)
    }
}

/** Console label with the desktop's rainbow outline, e.g. "PS2". */
@Composable
private fun PlatformBadge(label: String) {
    val shape = RoundedCornerShape(6.dp)
    Box(
        modifier = Modifier
            .height(20.dp)
            .background(HydraColors.SurfaceLowest, shape)
            .border(1.dp, ClassicsRainbow, shape)
            .padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = BadgeText.copy(fontWeight = FontWeight.Bold), color = HydraColors.Muted)
    }
}

@Composable
private fun OverlayBadge(
    modifier: Modifier = Modifier,
    square: Boolean = false,
    content: @Composable () -> Unit,
) {
    val shape = RoundedCornerShape(6.dp)
    Row(
        modifier = modifier
            .height(20.dp)
            .then(if (square) Modifier.width(20.dp) else Modifier)
            .background(HydraColors.OverlayPill, shape)
            .border(1.dp, HydraColors.BorderStrong, shape)
            .padding(horizontal = if (square) 0.dp else 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally),
    ) {
        content()
    }
}

/**
 * Trophy, "X / Y", then the percentage, or a gold trophy once everything is unlocked. With
 * [platinum] a completed game gets the desktop's platinum look: cyan trophy and gradient bar.
 */
@Composable
private fun AchievementProgress(entry: LibraryGame, compact: Boolean, modifier: Modifier = Modifier, platinum: Boolean = false) {
    val complete = entry.achievementsUnlocked >= entry.achievementsTotal
    val iconSize = if (compact) 11.dp else 13.dp
    Column(
        modifier = modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0xE6000000))))
            .padding(
                start = if (compact) 7.dp else 12.dp,
                end = if (compact) 7.dp else 12.dp,
                top = 22.dp,
                bottom = if (compact) 7.dp else 10.dp,
            ),
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(iconSize))
            val textStyle = if (compact) BadgeText else MaterialTheme.typography.labelMedium
            Text(
                "${entry.achievementsUnlocked} / ${entry.achievementsTotal}",
                style = textStyle,
                color = HydraColors.Body,
                modifier = Modifier.weight(1f),
                maxLines = 1,
            )
            if (complete) {
                val tint = if (platinum) HydraColors.Platinum else HydraColors.Warning
                Icon(HydraIcons.Trophy, contentDescription = null, tint = tint, modifier = Modifier.size(iconSize + 1.dp))
            } else {
                Text("${achievementPercent(entry.achievementsUnlocked, entry.achievementsTotal)}%", style = textStyle, color = HydraColors.Body)
            }
        }
        val barHeight = if (compact) 3.dp else 4.dp
        if (platinum) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(barHeight)
                    .clip(RoundedCornerShape(barHeight / 2))
                    .background(PlatinumGradient),
            )
        } else {
            HydraProgressBar(progress = entry.achievementProgress, height = barHeight, trackColor = Color(0x33FFFFFF))
        }
    }
}

fun achievementPercent(unlocked: Int, total: Int): Int = when {
    total <= 0 || unlocked <= 0 -> 0
    unlocked >= total -> 100
    else -> (unlocked * 100f / total).roundToInt().coerceIn(1, 99)
}

/** The desktop's platinum bar: teal into cyan, with a pale sheen at the end. */
val PlatinumGradient = Brush.horizontalGradient(listOf(HydraColors.BrandTeal, HydraColors.Platinum, Color(0xFFD9FFF6)))

/** The desktop's card playtime: minutes under 2 hours, whole hours after; "45m" / "18h" when short. */
@Composable
fun libraryPlaytime(minutes: Int, short: Boolean): String {
    val hours = minutes / 60
    return when {
        minutes < 120 && short -> stringResource(R.string.core_ui_library_minutes_short, minutes)
        minutes < 120 -> pluralStringResource(R.plurals.core_ui_library_minutes, minutes, minutes)
        short -> stringResource(R.string.core_ui_library_hours_short, hours)
        else -> pluralStringResource(R.plurals.core_ui_library_hours, hours, hours)
    }
}

/**
 * The desktop's console badge for a classic: "PS", "PS2", "PS3", "PSP", "GC", "Wii", or the
 * RetroArch systems ("NES", "SNES", "N64", "GB", "GBC", "GBA"); null for anything else.
 */
fun classicsBadgeLabel(entry: LibraryGame): String? = if (entry.isClassic) classicsBadgeLabel(entry.platform) else null

fun classicsBadgeLabel(platform: String?): String? {
    val p = platform?.lowercase()?.trim() ?: return null
    return when {
        Regex("""playstation\s*portable|\bpsp\b""").containsMatchIn(p) -> "PSP"
        Regex("""playstation\s*4|\bps4\b""").containsMatchIn(p) -> "PS4"
        Regex("""playstation\s*3|\bps3\b""").containsMatchIn(p) -> "PS3"
        Regex("""playstation\s*2|\bps2\b""").containsMatchIn(p) -> "PS2"
        Regex("""playstation|\bps1\b|\bpsx\b""").containsMatchIn(p) -> "PS"
        Regex("""game\s*cube""").containsMatchIn(p) -> "GC"
        Regex("""^(nintendo\s+)?wii$""").containsMatchIn(p) -> "Wii"
        Regex("""game\s*boy\s*advance|\bgba\b""").containsMatchIn(p) -> "GBA"
        Regex("""game\s*boy\s*color|\bgbc\b""").containsMatchIn(p) -> "GBC"
        Regex("""game\s*boy|\bgb\b""").containsMatchIn(p) -> "GB"
        Regex("""nintendo\s*64|\bn64\b""").containsMatchIn(p) -> "N64"
        Regex("""super\s*nintendo|\bsnes\b""").containsMatchIn(p) -> "SNES"
        Regex("""nintendo\s*entertainment\s*system|\bnes\b|\bfamicom\b""").containsMatchIn(p) -> "NES"
        else -> null
    }
}

private val BadgeText: TextStyle
    @Composable get() = MaterialTheme.typography.labelSmall.copy(fontSize = 10.sp, lineHeight = 14.sp)

val ClassicsRainbow = Brush.sweepGradient(
    0f to Color(0xFFFB0026),
    0.18f to Color(0xFFC80078),
    0.4f to Color(0xFF7300A4),
    0.61f to Color(0xFFF8C802),
    0.8f to Color(0xFFFC5812),
    1f to Color(0xFFFB0026),
)

@Composable
fun MetaItem(icon: ImageVector, text: String, color: Color = HydraColors.Secondary) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(12.dp))
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = color)
    }
}
