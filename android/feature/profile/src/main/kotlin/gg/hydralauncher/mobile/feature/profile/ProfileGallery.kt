package gg.hydralauncher.mobile.feature.profile

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotsHidden
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.SouvenirsHidden
import gg.hydralauncher.mobile.core.ui.GalleryItem
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.ScreenshotVisibilityBadge
import gg.hydralauncher.mobile.core.ui.SortFilterAction
import gg.hydralauncher.mobile.core.ui.matureCover
import gg.hydralauncher.mobile.core.ui.screenshotGameTitle
import gg.hydralauncher.mobile.core.ui.thumbnailUrl

private const val GALLERY_COLUMNS = 3
private val GalleryGap = 3.dp

private val ChipFade = 16.dp

internal enum class GalleryFilter(@StringRes val label: Int) {
    All(R.string.profile_gallery_all),
    Souvenirs(R.string.profile_tab_souvenirs),
    Screenshots(R.string.profile_tab_screenshots),
}

internal fun mergeGallery(
    souvenirs: List<Souvenir>,
    moreSouvenirs: Boolean,
    screenshots: List<Screenshot>,
    moreScreenshots: Boolean,
): List<GalleryItem> {
    val cutoff = listOfNotNull(
        if (moreSouvenirs) souvenirs.minOfOrNull { it.capturedAt } ?: Long.MAX_VALUE else null,
        if (moreScreenshots) screenshots.minOfOrNull { it.capturedAt } ?: Long.MAX_VALUE else null,
    ).maxOrNull() ?: Long.MIN_VALUE
    return (souvenirs.map(GalleryItem::SouvenirItem) + screenshots.map(GalleryItem::ScreenshotItem))
        .filter { it.capturedAt >= cutoff }
        .sortedWith(compareByDescending<GalleryItem> { it.capturedAt }.thenBy { it.key })
}

internal fun galleryItems(
    filter: GalleryFilter,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    groupByGame: Boolean,
): List<GalleryItem> =
    when (filter) {
        GalleryFilter.Souvenirs -> souvenirs.souvenirs
            .let { list -> if (groupByGame) list.groupBy { it.game.id }.values.flatten() else list }
            .map(GalleryItem::SouvenirItem)
        GalleryFilter.Screenshots -> screenshots.screenshots.map(GalleryItem::ScreenshotItem)
        GalleryFilter.All -> mergeGallery(
            souvenirs = souvenirs.souvenirs.takeIf { souvenirs.sort == SouvenirSort.Recent }.orEmpty(),
            moreSouvenirs = souvenirs.sort == SouvenirSort.Recent &&
                (souvenirs.nextSkip != null || (souvenirs.loading && souvenirs.souvenirs.isEmpty())),
            screenshots = screenshots.screenshots,
            moreScreenshots = screenshots.nextCursor != null || (screenshots.loading && screenshots.screenshots.isEmpty()),
        )
    }

internal fun LazyListScope.galleryTab(
    filter: GalleryFilter,
    showFilters: Boolean,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    items: List<GalleryItem>,
    isSelf: Boolean,
    isRemote: Boolean,
    groupByGame: Boolean,
    actions: ProfileActions,
    onFilter: (GalleryFilter) -> Unit,
    onSortClick: () -> Unit,
    onItemClick: (Int) -> Unit,
) {
    val showsSouvenirs = filter != GalleryFilter.Screenshots
    val showsScreenshots = filter != GalleryFilter.Souvenirs && showFilters
    if (isSelf && showsSouvenirs) souvenirNotices(souvenirs, actions.onDismissSouvenirNotice)
    val souvenirsHidden = souvenirs.hidden.takeIf { !isSelf }
    val hidden = when (filter) {
        GalleryFilter.Souvenirs -> souvenirsHidden?.let(::souvenirsHiddenTitle)
        GalleryFilter.Screenshots -> screenshots.hidden?.let(::screenshotsHiddenTitle)
        GalleryFilter.All -> souvenirsHidden?.takeIf { !showsScreenshots || screenshots.hidden != null }?.let(::souvenirsHiddenTitle)
    }
    val canSort = filter != GalleryFilter.All && hidden == null
    if (showFilters || canSort) {
        item(key = "gallery-filters") {
            Row(
                modifier = Modifier.heightIn(min = 60.dp).padding(end = 4.dp, top = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (showFilters) {
                    GalleryFilterChips(
                        filter = filter,
                        souvenirCount = souvenirs.total,
                        screenshotCount = screenshots.total ?: 0,
                        canSort = canSort,
                        onFilter = onFilter,
                        modifier = Modifier.weight(1f),
                    )
                } else {
                    Spacer(Modifier.weight(1f))
                }
                if (canSort) {
                    SortFilterAction(active = filter == GalleryFilter.Screenshots && screenshots.game != null, onClick = onSortClick)
                }
            }
        }
    }
    if (hidden != null) {
        item(key = "gallery-hidden") {
            EmptyState(
                icon = HydraIcons.Lock,
                title = stringResource(hidden),
                message = stringResource(
                    if (filter == GalleryFilter.Screenshots) R.string.profile_screenshots_hidden_message else R.string.profile_souvenirs_hidden_message,
                ),
            )
        }
        return
    }
    item(key = "gallery-top") { Spacer(Modifier.height(12.dp)) }
    galleryGrid(items, grouped = filter == GalleryFilter.Souvenirs && groupByGame, onItemClick = onItemClick)
    val loading = (showsSouvenirs && souvenirs.loading) || (showsScreenshots && screenshots.loading)
    val more = (showsSouvenirs && souvenirs.nextSkip != null) || (showsScreenshots && screenshots.nextCursor != null)
    item(key = "gallery-footer") {
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            }
            showsScreenshots && screenshots.failed -> EmptyState(
                icon = HydraIcons.WifiOff,
                title = stringResource(R.string.profile_screenshots_failed),
                message = stringResource(R.string.profile_error_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.profile_retry),
                        onClick = actions.onRetryScreenshots,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            items.isEmpty() && !more -> GalleryEmpty(filter, screenshots, isSelf, isRemote, souvenirs.sort)
        }
    }
}

@Composable
private fun GalleryFilterChips(
    filter: GalleryFilter,
    souvenirCount: Int,
    screenshotCount: Int,
    canSort: Boolean,
    onFilter: (GalleryFilter) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    LaunchedEffect(filter, canSort, souvenirCount, screenshotCount) { listState.animateScrollToItem(filter.ordinal) }
    LazyRow(
        modifier = modifier
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
            .drawWithContent {
                drawContent()
                val ltr = layoutDirection == LayoutDirection.Ltr
                val fade = ChipFade.toPx()
                val moreOnLeft = if (ltr) listState.canScrollBackward else listState.canScrollForward
                val moreOnRight = if (ltr) listState.canScrollForward else listState.canScrollBackward
                if (moreOnLeft) fadeEdge(edge = 0f, inner = fade)
                if (moreOnRight) fadeEdge(edge = size.width, inner = size.width - fade)
            },
        state = listState,
        contentPadding = PaddingValues(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(GalleryFilter.entries) { entry ->
            HydraChip(
                label = stringResource(entry.label),
                onClick = { onFilter(entry) },
                selected = entry == filter,
                count = when (entry) {
                    GalleryFilter.All -> 0
                    GalleryFilter.Souvenirs -> souvenirCount
                    GalleryFilter.Screenshots -> screenshotCount
                }.takeIf { it > 0 },
            )
        }
    }
}

private fun DrawScope.fadeEdge(edge: Float, inner: Float) = drawRect(
    Brush.horizontalGradient(colors = listOf(Color.Black, Color.Transparent), startX = inner, endX = edge),
    blendMode = BlendMode.DstIn,
)

private fun LazyListScope.souvenirNotices(state: ProfileSouvenirsState, onDismissNotice: () -> Unit) {
    if (state.limitReached) {
        item(key = "souvenirs-limit") {
            SouvenirNotice(
                icon = HydraIcons.AlertTriangle,
                title = stringResource(R.string.profile_souvenir_limit_title),
                message = stringResource(R.string.profile_souvenir_limit_message),
            )
        }
    }
    val notice = state.visibilityNotice ?: return
    item(key = "souvenirs-visibility-notice") {
        SouvenirNotice(
            icon = if (notice == ProfileVisibility.FriendsOnly) HydraIcons.Friends else HydraIcons.Lock,
            title = stringResource(if (notice == ProfileVisibility.FriendsOnly) R.string.profile_souvenirs_visibility_friends_title else R.string.profile_souvenirs_visibility_private_title),
            message = stringResource(if (notice == ProfileVisibility.FriendsOnly) R.string.profile_souvenirs_visibility_friends_message else R.string.profile_souvenirs_visibility_private_message),
            onDismiss = onDismissNotice,
        )
    }
}

private fun souvenirsHiddenTitle(hidden: SouvenirsHidden): Int =
    if (hidden == SouvenirsHidden.FriendsOnly) R.string.profile_souvenirs_friends_only else R.string.profile_souvenirs_private

private fun screenshotsHiddenTitle(hidden: ScreenshotsHidden): Int =
    if (hidden == ScreenshotsHidden.FriendsOnly) R.string.profile_screenshots_friends_only else R.string.profile_screenshots_private

@Composable
private fun GalleryEmpty(filter: GalleryFilter, screenshots: ProfileScreenshotsState, isSelf: Boolean, isRemote: Boolean, souvenirSort: SouvenirSort) {
    val (icon, title, message) = when (filter) {
        GalleryFilter.Souvenirs -> {
            if (souvenirSort != SouvenirSort.Recent) return
            Triple(
                HydraIcons.Trophy,
                when {
                    isSelf -> R.string.profile_no_souvenirs
                    isRemote -> R.string.profile_no_public_souvenirs
                    else -> R.string.profile_no_user_souvenirs
                },
                when {
                    isSelf -> R.string.profile_no_souvenirs_message
                    isRemote -> R.string.profile_no_public_souvenirs_message
                    else -> R.string.profile_no_user_souvenirs_message
                },
            )
        }
        GalleryFilter.Screenshots -> {
            if (!screenshots.loaded) return
            Triple(
                HydraIcons.Image,
                if (screenshots.game != null) R.string.profile_screenshots_none_for_game else R.string.profile_screenshots_empty,
                when {
                    screenshots.game != null -> R.string.profile_screenshots_none_for_game_message
                    isSelf -> R.string.profile_screenshots_empty_self
                    else -> R.string.profile_screenshots_empty_other
                },
            )
        }
        GalleryFilter.All -> {
            if (!screenshots.loaded) return
            Triple(
                HydraIcons.Image,
                R.string.profile_gallery_empty,
                if (isSelf) R.string.profile_gallery_empty_self else R.string.profile_gallery_empty_other,
            )
        }
    }
    EmptyState(icon = icon, title = stringResource(title), message = stringResource(message))
}

private fun LazyListScope.galleryGrid(items: List<GalleryItem>, grouped: Boolean, onItemClick: (Int) -> Unit) {
    if (!grouped) {
        galleryRows(items.withIndex().toList(), onItemClick)
        return
    }
    items.withIndex()
        .groupBy { (_, item) -> (item as? GalleryItem.SouvenirItem)?.souvenir?.game?.id }
        .forEach { (gameId, group) ->
            val souvenir = (group.first().value as? GalleryItem.SouvenirItem)?.souvenir
            val game = souvenir?.game
            item(key = "gallery-group-$gameId") {
                Row(
                    modifier = Modifier
                        .semantics(mergeDescendants = true) { heading() }
                        .padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    NetworkImage(souvenir?.gameIconUrl ?: game?.coverUrl, contentDescription = null, modifier = Modifier.size(20.dp).clip(RoundedCornerShape(4.dp)))
                    Text(
                        game?.title.orEmpty(),
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    CountBadge(count = group.size, container = HydraColors.Indicator, content = HydraColors.Body)
                }
            }
            galleryRows(group, onItemClick)
        }
}

private fun LazyListScope.galleryRows(items: List<IndexedValue<GalleryItem>>, onItemClick: (Int) -> Unit) {
    val rows = items.chunked(GALLERY_COLUMNS)
    items(rows, key = { row -> "gallery-${row.first().value.key}" }) { row ->
        Row(
            modifier = Modifier.padding(bottom = GalleryGap),
            horizontalArrangement = Arrangement.spacedBy(GalleryGap),
        ) {
            row.forEach { (index, item) ->
                GalleryTile(item, onClick = { onItemClick(index) }, modifier = Modifier.weight(1f))
            }
            repeat(GALLERY_COLUMNS - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun GalleryTile(item: GalleryItem, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val warnMature = !LocalDisplayPreferences.current.disableMatureContentAlert
    val souvenir = (item as? GalleryItem.SouvenirItem)?.souvenir
    val screenshot = (item as? GalleryItem.ScreenshotItem)?.screenshot
    val covered = (souvenir?.isAdultOnly == true && warnMature) || screenshot?.isSpoiler == true
    val label = souvenir?.achievementName ?: screenshot?.let { screenshotGameTitle(it) }.orEmpty()
    Box(
        modifier
            .aspectRatio(1f)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
    ) {
        NetworkImage(
            url = item.thumbnailUrl,
            contentDescription = null,
            modifier = Modifier
                .fillMaxSize()
                .matureCover(covered, radius = 12.dp, dim = 0.45f),
        )
        if (souvenir != null) {
            val tier = when {
                souvenir.isPlatinum -> HydraColors.PlatinumBorder to HydraColors.Platinum
                souvenir.isRare -> HydraColors.RareBorder to HydraColors.Rare
                else -> null
            }
            if (tier != null) Box(Modifier.fillMaxSize().border(2.dp, tier.first))
            Box(
                Modifier
                    .padding(6.dp)
                    .height(22.dp)
                    .background(HydraColors.OverlayPill, RoundedCornerShape(6.dp))
                    .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(6.dp))
                    .padding(horizontal = 5.dp),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Trophy, contentDescription = null, tint = tier?.second ?: HydraColors.Muted, modifier = Modifier.size(12.dp))
            }
        }
        if (screenshot != null) ScreenshotVisibilityBadge(screenshot, Modifier.align(Alignment.TopEnd).padding(6.dp))
    }
}

@Composable
private fun SouvenirNotice(icon: ImageVector, title: String, message: String, onDismiss: (() -> Unit)? = null) {
    Row(
        modifier = Modifier
            .padding(start = 16.dp, end = 16.dp, top = 16.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, RoundedCornerShape(8.dp))
            .padding(start = 12.dp, top = 12.dp, bottom = 12.dp, end = if (onDismiss == null) 12.dp else 0.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.padding(top = 1.dp).size(18.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(message, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        if (onDismiss != null) {
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.profile_souvenirs_notice_dismiss),
                onClick = onDismiss,
                style = HydraIconButtonStyle.Plain,
                size = 40.dp,
                iconSize = 16.dp,
                tint = HydraColors.Secondary,
                modifier = Modifier.offset(y = (-10).dp),
            )
        }
    }
}
