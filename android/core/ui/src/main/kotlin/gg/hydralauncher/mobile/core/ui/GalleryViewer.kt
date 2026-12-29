package gg.hydralauncher.mobile.core.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import gg.hydralauncher.mobile.core.designsystem.component.DrawDialogUnderDisplayCutout
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.Souvenir
import kotlinx.coroutines.launch

private const val MAX_ZOOM = 5f
private const val DOUBLE_TAP_ZOOM = 2.5f
private const val DOT_COUNT = 5

/** How far from the end the viewer asks for the next page of souvenirs. */
private const val LOAD_MORE_THRESHOLD = 3

sealed interface GalleryItem {
    val key: String
    val capturedAt: Long

    data class SouvenirItem(val souvenir: Souvenir) : GalleryItem {
        override val key: String get() = "souvenir-${souvenir.id}"
        override val capturedAt: Long get() = souvenir.capturedAt
    }

    data class ScreenshotItem(val screenshot: Screenshot) : GalleryItem {
        override val key: String get() = "screenshot-${screenshot.id}"
        override val capturedAt: Long get() = screenshot.capturedAt
    }
}

val GalleryItem.thumbnailUrl: String?
    get() = when (this) {
        is GalleryItem.SouvenirItem -> souvenir.screenshotUrl
        is GalleryItem.ScreenshotItem -> screenshot.thumbnailUrl ?: screenshot.imageUrl
    }

private val GalleryItem.fullUrl: String?
    get() = when (this) {
        is GalleryItem.SouvenirItem -> souvenir.screenshotUrl
        is GalleryItem.ScreenshotItem -> screenshot.imageUrl ?: screenshot.thumbnailUrl
    }

class GalleryViewerActions(
    val onSouvenirLike: ((Souvenir) -> Unit)? = null,
    val onScreenshotLike: ((Screenshot) -> Unit)? = null,
    val onScreenshotComments: ((Screenshot) -> Unit)? = null,
    val onScreenshotDetails: ((Screenshot) -> Unit)? = null,
    val onReportClick: ((Souvenir) -> Unit)? = null,
    val onVisibilityClick: ((Souvenir) -> Unit)? = null,
    val onDeleteClick: ((Souvenir) -> Unit)? = null,
    val onGameClick: ((gameId: String) -> Unit)? = null,
)

@Composable
fun GalleryViewer(
    items: List<GalleryItem>,
    initialIndex: Int,
    onDismiss: () -> Unit,
    actions: GalleryViewerActions,
    onLoadMore: () -> Unit = {},
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DrawDialogUnderDisplayCutout()
        val pagerState = rememberPagerState(initialPage = initialIndex.coerceIn(0, (items.size - 1).coerceAtLeast(0))) { items.size }
        var chromeVisible by rememberSaveable { mutableStateOf(true) }
        val zoom = remember { ZoomState() }
        val toggleLabel = stringResource(if (chromeVisible) R.string.core_ui_souvenir_hide_details else R.string.core_ui_souvenir_show_details)
        val revealed = remember { mutableStateListOf<String>() }
        val isSpoiler = { item: GalleryItem -> item is GalleryItem.ScreenshotItem && item.screenshot.isSpoiler && item.key !in revealed }
        val scope = rememberCoroutineScope()

        // A new page always opens at 1×; nearing the end asks for more.
        val currentItems by rememberUpdatedState(items)
        val currentOnLoadMore by rememberUpdatedState(onLoadMore)
        LaunchedEffect(pagerState) {
            snapshotFlow { pagerState.currentPage }.collect { zoom.reset() }
        }
        LaunchedEffect(pagerState) {
            snapshotFlow { pagerState.currentPage to currentItems.size }
                .collect { (page, size) -> if (page >= size - LOAD_MORE_THRESHOLD) currentOnLoadMore() }
        }

        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            HorizontalPager(
                state = pagerState,
                key = { items[it].key },
                userScrollEnabled = !zoom.zoomed,
                modifier = Modifier.fillMaxSize(),
            ) { page ->
                val item = items[page]
                val spoiler = isSpoiler(item)
                val current = page == pagerState.currentPage && !spoiler
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    NetworkImage(
                        url = item.fullUrl,
                        contentDescription = item.description(),
                        contentScale = ContentScale.Fit,
                        placeholderColor = Color.Transparent,
                        modifier = Modifier
                            .fillMaxSize()
                            .then(
                                when {
                                    current -> Modifier.zoomable(zoom, onTap = { chromeVisible = !chromeVisible }, tapLabel = toggleLabel)
                                    spoiler -> Modifier.clickable(role = Role.Button) { revealed += item.key }
                                    else -> Modifier
                                },
                            )
                            .graphicsLayer {
                                if (current) {
                                    scaleX = zoom.scale
                                    scaleY = zoom.scale
                                    translationX = zoom.offset.x
                                    translationY = zoom.offset.y
                                }
                            }
                            .matureCover(spoiler, radius = 24.dp, dim = 0.45f),
                    )
                    if (spoiler) SpoilerLabel()
                }
            }

            val item = items.getOrNull(pagerState.currentPage)
            AnimatedVisibility(visible = chromeVisible, enter = fadeIn(), exit = fadeOut()) {
                Column(
                    Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    ViewerTopBar(
                        souvenir = (item as? GalleryItem.SouvenirItem)?.souvenir,
                        screenshot = (item as? GalleryItem.ScreenshotItem)?.screenshot,
                        position = pagerState.currentPage + 1,
                        count = items.size,
                        onDismiss = onDismiss,
                        actions = actions,
                    )
                    if (zoom.zoomed) ZoomPill(zoom.scale)
                }
            }

            if (item != null) {
                AnimatedVisibility(
                    visible = chromeVisible,
                    enter = fadeIn(),
                    exit = fadeOut(),
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    Column {
                        PageDots(page = pagerState.currentPage, count = items.size)
                        Filmstrip(
                            items = items,
                            selected = pagerState.currentPage,
                            isCovered = isSpoiler,
                            onSelect = { scope.launch { pagerState.animateScrollToPage(it) } },
                        )
                        GalleryInfo(item, actions)
                    }
                }
            }
        }
    }
}

@Composable
private fun GalleryItem.description(): String? = when (this) {
    is GalleryItem.SouvenirItem -> stringResource(R.string.core_ui_souvenir_screenshot, souvenir.achievementName)
    is GalleryItem.ScreenshotItem -> screenshot.description
}

@Stable
private class ZoomState {
    var scale by mutableFloatStateOf(1f)
    var offset by mutableStateOf(Offset.Zero)
    val zoomed: Boolean get() = scale > 1.01f

    fun reset() {
        scale = 1f
        offset = Offset.Zero
    }

    /** Keeps the zoomed image covering the frame it sits in. */
    fun set(newScale: Float, newOffset: Offset, frame: IntSize) {
        scale = newScale.coerceIn(1f, MAX_ZOOM)
        val maxX = frame.width * (scale - 1f) / 2f
        val maxY = frame.height * (scale - 1f) / 2f
        offset = if (scale > 1f) Offset(newOffset.x.coerceIn(-maxX, maxX), newOffset.y.coerceIn(-maxY, maxY)) else Offset.Zero
    }
}

/**
 * Two fingers zoom; one finger pans only while zoomed, so at 1× it is left to the pager's swipe.
 * Double-tap zooms towards the finger, or back out.
 */
private fun Modifier.zoomable(zoom: ZoomState, onTap: () -> Unit, tapLabel: String): Modifier = this
    .pointerInput(zoom) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false)
            do {
                val event = awaitPointerEvent()
                val fingers = event.changes.count { it.pressed }
                if (fingers > 1 || zoom.zoomed) {
                    zoom.set(zoom.scale * event.calculateZoom(), zoom.offset + event.calculatePan(), size)
                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                }
            } while (event.changes.any { it.pressed })
        }
    }
    .pointerInput(zoom) {
        detectTapGestures(
            onTap = { onTap() },
            onDoubleTap = { tap ->
                if (zoom.zoomed) {
                    zoom.reset()
                } else {
                    val centre = Offset(size.width / 2f, size.height / 2f)
                    zoom.set(DOUBLE_TAP_ZOOM, (centre - tap) * (DOUBLE_TAP_ZOOM - 1f), size)
                }
            },
        )
    }
    .semantics {
        onClick(label = tapLabel) {
            onTap()
            true
        }
    }

@Composable
private fun ViewerTopBar(
    souvenir: Souvenir?,
    screenshot: Screenshot?,
    position: Int,
    count: Int,
    onDismiss: () -> Unit,
    actions: GalleryViewerActions,
) {
    HydraTopBarRow {
        HydraTopBarButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.core_ui_close),
            onClick = onDismiss,
        )
        Text(
            text = if (count > 1) stringResource(R.string.core_ui_souvenir_counter, position, count) else "",
            style = MaterialTheme.typography.titleSmall,
            color = HydraColors.Muted,
            modifier = Modifier.weight(1f).padding(horizontal = HydraTopBar.TitlePadding),
        )
        val onScreenshotDetails = actions.onScreenshotDetails
        if (screenshot != null && onScreenshotDetails != null) {
            HydraTopBarButton(
                icon = HydraIcons.Info,
                contentDescription = stringResource(R.string.core_ui_screenshot_details),
                onClick = { onScreenshotDetails(screenshot) },
            )
        }
        if (souvenir == null) return@HydraTopBarRow
        val onReportClick = actions.onReportClick
        val onVisibilityClick = actions.onVisibilityClick
        val onDeleteClick = actions.onDeleteClick
        if (onReportClick == null && onVisibilityClick == null && onDeleteClick == null) return@HydraTopBarRow
        var menuOpen by remember { mutableStateOf(false) }
        Box {
            HydraTopBarButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.core_ui_souvenir_more),
                onClick = { menuOpen = true },
            )
            DropdownMenu(
                expanded = menuOpen,
                onDismissRequest = { menuOpen = false },
                containerColor = HydraColors.SurfaceHigh,
            ) {
                if (onVisibilityClick != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.core_ui_souvenir_visibility), color = HydraColors.Muted) },
                        leadingIcon = { Icon(HydraIcons.Lock, contentDescription = null, tint = HydraColors.Body) },
                        onClick = {
                            menuOpen = false
                            onVisibilityClick(souvenir)
                        },
                    )
                }
                if (onDeleteClick != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.core_ui_souvenir_delete), color = HydraColors.ErrorText) },
                        leadingIcon = { Icon(HydraIcons.Trash, contentDescription = null, tint = HydraColors.ErrorText) },
                        onClick = {
                            menuOpen = false
                            onDeleteClick(souvenir)
                        },
                    )
                }
                if (onReportClick != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.core_ui_souvenir_report), color = HydraColors.Muted) },
                        leadingIcon = { Icon(HydraIcons.Flag, contentDescription = null, tint = HydraColors.Body) },
                        onClick = {
                            menuOpen = false
                            onReportClick(souvenir)
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun PageDots(page: Int, count: Int) {
    if (count < 2) return
    val first = (page - DOT_COUNT / 2).coerceIn(0, (count - DOT_COUNT).coerceAtLeast(0))
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        (first until minOf(count, first + DOT_COUNT)).forEach { index ->
            val selected = index == page
            Box(
                Modifier
                    .size(width = if (selected) 18.dp else 6.dp, height = 6.dp)
                    .background(if (selected) HydraColors.Muted else HydraColors.Muted.copy(alpha = 0.35f), CircleShape),
            )
        }
    }
}

@Composable
private fun Filmstrip(
    items: List<GalleryItem>,
    selected: Int,
    isCovered: (GalleryItem) -> Boolean,
    onSelect: (Int) -> Unit,
) {
    if (items.size < 2) return
    val state = rememberLazyListState(initialFirstVisibleItemIndex = (selected - 2).coerceAtLeast(0))
    LaunchedEffect(selected) { state.animateScrollToItem((selected - 2).coerceAtLeast(0)) }
    val shape = RoundedCornerShape(4.dp)
    LazyRow(
        state = state,
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        itemsIndexed(items, key = { _, item -> item.key }) { index, item ->
            val label = stringResource(R.string.core_ui_souvenir_counter, index + 1, items.size)
            Box(
                Modifier
                    .size(width = 72.dp, height = 41.dp)
                    .clip(shape)
                    .alpha(if (index == selected) 1f else 0.6f)
                    .clickable(role = Role.Button, onClickLabel = label) { onSelect(index) }
                    .semantics { contentDescription = label },
            ) {
                NetworkImage(
                    url = item.thumbnailUrl,
                    contentDescription = null,
                    modifier = Modifier
                        .fillMaxSize()
                        .matureCover(isCovered(item), radius = 6.dp, dim = 0.45f),
                )
                if (index == selected) Box(Modifier.fillMaxSize().border(2.dp, HydraColors.Muted, shape))
            }
        }
    }
}

@Composable
private fun GalleryInfo(item: GalleryItem, actions: GalleryViewerActions) {
    val iconShape = RoundedCornerShape(8.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .background(HydraColors.Background)
            .topBorder()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
            .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 28.dp),
    ) {
        val souvenir = (item as? GalleryItem.SouvenirItem)?.souvenir
        val screenshot = (item as? GalleryItem.ScreenshotItem)?.screenshot
        val gameId = souvenir?.game?.id ?: screenshot?.game?.gameId
        val gameIcon = souvenir?.gameIconUrl ?: souvenir?.game?.coverUrl
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            NetworkImage(
                url = souvenir?.achievementIconUrl ?: screenshot?.game?.iconUrl,
                contentDescription = null,
                modifier = Modifier
                    .size(44.dp)
                    .clip(iconShape)
                    .border(1.dp, HydraColors.Border, iconShape),
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    souvenir?.achievementName ?: screenshot?.let { screenshotGameTitle(it) }.orEmpty(),
                    style = MaterialTheme.typography.titleSmall,
                    color = HydraColors.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                val onGameClick = actions.onGameClick
                Row(
                    modifier = if (gameId != null && onGameClick != null) {
                        Modifier.clickable(role = Role.Button) { onGameClick(gameId) }
                    } else {
                        Modifier
                    },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (souvenir != null) {
                        NetworkImage(gameIcon, contentDescription = null, modifier = Modifier.size(16.dp).clip(RoundedCornerShape(3.dp)))
                    }
                    Text(
                        if (souvenir != null) {
                            "${souvenir.game.title} · ${formatRelativeTime(souvenir.unlockedAt)}"
                        } else {
                            stringResource(R.string.core_ui_gallery_screenshot_line, formatRelativeTime(item.capturedAt))
                        },
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (souvenir != null) SouvenirTierPill(souvenir)
        }
        souvenir?.achievementDescription?.takeIf { it.isNotBlank() }?.let {
            Text(
                it,
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Body,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 10.dp),
            )
        }
        Row(
            modifier = Modifier.padding(top = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (souvenir != null) {
                LikeButton(
                    liked = souvenir.likedByMe,
                    likes = souvenir.likes,
                    label = stringResource(if (souvenir.likedByMe) R.string.core_ui_souvenir_unlike else R.string.core_ui_souvenir_like),
                    likesText = pluralStringResource(R.plurals.core_ui_souvenir_likes, souvenir.likes, souvenir.likes),
                    onClick = actions.onSouvenirLike?.let { like -> { like(souvenir) } },
                )
            }
            if (screenshot != null) {
                LikeButton(
                    liked = screenshot.likedByMe,
                    likes = screenshot.likes,
                    label = stringResource(if (screenshot.likedByMe) R.string.core_ui_screenshot_unlike else R.string.core_ui_screenshot_like),
                    likesText = pluralStringResource(R.plurals.core_ui_screenshot_likes, screenshot.likes, screenshot.likes),
                    onClick = actions.onScreenshotLike?.takeIf { screenshot.isApproved }?.let { like -> { like(screenshot) } },
                )
                val onComments = actions.onScreenshotComments
                if (onComments != null) {
                    val comments = pluralStringResource(R.plurals.core_ui_screenshot_comments, screenshot.comments, screenshot.comments)
                    OutlineAction(
                        modifier = Modifier
                            .clickable(role = Role.Button) { onComments(screenshot) }
                            .semantics(mergeDescendants = true) { contentDescription = comments },
                    ) {
                        Icon(HydraIcons.Message, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
                        Text(screenshot.comments.toString(), style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted)
                    }
                }
            }
        }
    }
}

private fun Modifier.topBorder(): Modifier = drawBehind {
    drawRect(HydraColors.Border, size = Size(size.width, 1.dp.toPx()))
}

@Composable
private fun LikeButton(liked: Boolean, likes: Int, label: String, likesText: String, onClick: (() -> Unit)?) {
    val content: @Composable () -> Unit = {
        Icon(
            if (liked) HydraIcons.HeartFilled else HydraIcons.Heart,
            contentDescription = null,
            tint = if (liked) HydraColors.Favorite else HydraColors.Muted,
            modifier = Modifier.size(16.dp),
        )
        Text(likes.toString(), style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted)
    }
    if (onClick == null) {
        OutlineAction(Modifier.semantics(mergeDescendants = true) { contentDescription = likesText }) { content() }
    } else {
        OutlineAction(
            Modifier
                .toggleable(value = liked, role = Role.Switch, onValueChange = { onClick() })
                .semantics(mergeDescendants = true) { contentDescription = "$label, $likesText" },
        ) { content() }
    }
}

@Composable
private fun OutlineAction(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .height(40.dp)
            .clip(shape)
            .border(1.dp, HydraColors.BorderStrong, shape)
            .then(modifier)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) { content() }
}

@Composable
private fun ZoomPill(scale: Float) {
    val locale = LocalConfiguration.current.locales[0]
    Row(
        modifier = Modifier
            .height(32.dp)
            .background(HydraColors.OverlayPill, CircleShape)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(HydraIcons.Maximize, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(14.dp))
        Text(
            stringResource(R.string.core_ui_souvenir_zoom, String.format(locale, "%.1f", scale)),
            style = MaterialTheme.typography.labelMedium,
            color = HydraColors.Muted,
        )
        Text(stringResource(R.string.core_ui_souvenir_zoom_reset), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
    }
}
