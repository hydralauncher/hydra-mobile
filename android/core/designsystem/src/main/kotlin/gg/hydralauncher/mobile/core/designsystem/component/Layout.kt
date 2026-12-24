package gg.hydralauncher.mobile.core.designsystem.component

import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import coil3.compose.LocalPlatformContext
import coil3.decode.BitmapFactoryDecoder
import coil3.network.HttpException
import coil3.request.ImageRequest
import gg.hydralauncher.mobile.core.designsystem.R
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import java.io.IOException
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Small M3 top app bar in Hydra colours; titleLarge, 64dp, handles status bar insets.
 * [subtitle] goes under the title in secondary text ("934 games").
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HydraTopAppBar(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    navigationIcon: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
    leading: (@Composable () -> Unit)? = null,
    overline: String? = null,
) {
    TopAppBar(
        title = {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                leading?.invoke()
                Column {
                    if (overline != null) {
                        Text(overline.uppercase(), style = OverlineStyle, color = HydraColors.Secondary, maxLines = 1)
                    }
                    Text(title, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (subtitle != null) {
                        Text(
                            subtitle,
                            style = MaterialTheme.typography.labelMedium,
                            color = HydraColors.Secondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        },
        modifier = modifier,
        navigationIcon = navigationIcon,
        actions = actions,
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = HydraColors.Background,
            scrolledContainerColor = HydraColors.NavigationBar,
            titleContentColor = HydraColors.Muted,
            actionIconContentColor = HydraColors.Body,
            navigationIconContentColor = HydraColors.Muted,
        ),
    )
}

/** Section title row with an optional trailing action (48dp tall). */
@Composable
fun SectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    count: String? = null,
    detail: String? = null,
    action: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(48.dp)
            .padding(start = 16.dp, end = if (action != null) 4.dp else 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = Modifier.semantics(mergeDescendants = true) { heading() },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            if (count != null) CountBadge(count, container = HydraColors.Indicator, content = HydraColors.Body)
            if (detail != null) Text(detail, style = MaterialTheme.typography.titleSmall, color = HydraColors.Secondary)
        }
        Box(Modifier.weight(1f))
        action?.invoke()
    }
}

/** Uppercase overline ("ONLINE · 3"). */
@Composable
fun Overline(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text.uppercase(),
        style = OverlineStyle,
        color = HydraColors.Secondary,
        modifier = modifier.semantics { heading() },
    )
}

/**
 * Expandable list header (Android expandable-list pattern): whole row toggles,
 * chevron shows state, [leading] for status dots, [badge] for counts.
 */
@Composable
fun ExpandableSectionHeader(
    title: String,
    expanded: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    leading: (@Composable () -> Unit)? = null,
    badge: (@Composable () -> Unit)? = null,
) {
    val toggleLabel = stringResource(if (expanded) R.string.designsystem_collapse else R.string.designsystem_expand)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(48.dp)
            .clickable(role = Role.Button, onClickLabel = toggleLabel, onClick = onToggle)
            .padding(start = 16.dp, end = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        leading?.invoke()
        Text(title, style = MaterialTheme.typography.titleSmall, modifier = Modifier.semantics { heading() })
        badge?.invoke()
        Box(Modifier.weight(1f))
        Icon(
            imageVector = if (expanded) HydraIcons.ChevronUp else HydraIcons.ChevronDown,
            contentDescription = null,
            tint = HydraColors.Secondary,
        )
    }
}

/** Status dot used next to section titles. */
@Composable
fun StatusDot(color: Color, modifier: Modifier = Modifier) {
    Box(modifier.size(8.dp).clip(RoundedCornerShape(4.dp)).background(color))
}

/** Bordered card on surfaceContainerLow. */
@Composable
fun HydraCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    /** What TalkBack says a tap does, e.g. "Open review". */
    onClickLabel: String? = null,
    contentPadding: PaddingValues = PaddingValues(0.dp),
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(8.dp)
    Column(
        modifier = modifier
            .clip(shape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, shape)
            .then(if (onClick != null) Modifier.clickable(onClickLabel = onClickLabel, onClick = onClick) else Modifier)
            .padding(contentPadding),
        content = content,
    )
}

data class StatItem(val label: String, val value: String, val icon: ImageVector? = null)

/** Three-up stats card (Games / Playtime / Friends, Downloads / Players / Rating). */
@Composable
fun StatsCard(
    items: List<StatItem>,
    modifier: Modifier = Modifier,
    onItemClick: ((Int) -> Unit)? = null,
) {
    HydraCard(modifier.fillMaxWidth()) {
        Row(Modifier.height(androidx.compose.foundation.layout.IntrinsicSize.Min)) {
            items.forEachIndexed { index, item ->
                if (index > 0) HydraVerticalDivider()
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .then(if (onItemClick != null) Modifier.clickable { onItemClick(index) } else Modifier)
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (item.icon != null) Icon(item.icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
                        Text(item.label, style = MaterialTheme.typography.labelMedium.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Normal), color = HydraColors.Secondary, maxLines = 1)
                    }
                    Text(item.value, style = MaterialTheme.typography.titleMedium)
                }
            }
        }
    }
}

@Composable
fun HydraDivider(modifier: Modifier = Modifier, color: Color = HydraColors.Divider) {
    Box(modifier.fillMaxWidth().height(1.dp).background(color))
}

@Composable
fun HydraVerticalDivider(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxHeight().width(1.dp).background(HydraColors.Divider))
}

/** Thin progress track (achievements, HowLongToBeat). */
@Composable
fun HydraProgressBar(
    progress: Float,
    modifier: Modifier = Modifier,
    height: Dp = 4.dp,
    color: Color = HydraColors.Muted,
    trackColor: Color = Color(0x1FFFFFFF),
) {
    Box(
        modifier
            .fillMaxWidth()
            .height(height)
            .clip(RoundedCornerShape(height / 2))
            .background(trackColor),
    ) {
        Box(
            Modifier
                .fillMaxWidth(progress.coerceIn(0f, 1f))
                .fillMaxHeight()
                .background(color),
        )
    }
}

/** Coil image with Hydra placeholder surface. */
@Composable
fun NetworkImage(
    url: String?,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    alignment: Alignment = Alignment.Center,
    placeholderColor: Color = HydraColors.SurfaceLow,
    colorFilter: ColorFilter? = null,
    onLoaded: (() -> Unit)? = null,
    cacheKey: String? = null,
    fallbackUrls: List<String> = emptyList(),
    still: Boolean = false,
) {
    var attempt by remember(url, fallbackUrls) { mutableIntStateOf(0) }
    val current = if (attempt == 0) url else fallbackUrls.getOrNull(attempt - 1)
    val model = rememberImageModel(current, cacheKey.takeIf { attempt == 0 }, still)
    val context = LocalContext.current
    var retried by remember(model) { mutableStateOf(false) }
    var retryPending by remember(model) { mutableStateOf(false) }
    LaunchedEffect(retryPending) {
        if (retryPending) {
            delay(IMAGE_RETRY_DELAY_MILLIS)
            val connectivity = context.getSystemService(ConnectivityManager::class.java)
            withTimeoutOrNull(IMAGE_RETRY_MAX_WAIT_MILLIS) {
                while (connectivity?.isOnline() == false) delay(IMAGE_RETRY_DELAY_MILLIS)
            }
            retried = true
            retryPending = false
        }
    }
    Box(modifier.background(placeholderColor)) {
        key(model, retried) {
            AsyncImage(
                model = model,
                contentDescription = contentDescription,
                contentScale = contentScale,
                alignment = alignment,
                colorFilter = colorFilter,
                onSuccess = onLoaded?.let { loaded -> { loaded() } },
                onError = { error ->
                    when {
                        !retried && error.result.throwable.isTemporaryNetworkError() -> retryPending = true
                        attempt < fallbackUrls.size -> attempt++
                    }
                },
                modifier = Modifier.matchParentSize(),
            )
        }
    }
}

private const val IMAGE_RETRY_DELAY_MILLIS = 2_000L
private const val IMAGE_RETRY_MAX_WAIT_MILLIS = 30_000L
private const val HTTP_REQUEST_TIMEOUT = 408
private const val HTTP_TOO_MANY_REQUESTS = 429
private const val HTTP_SERVER_ERROR = 500

private fun Throwable.isTemporaryNetworkError(): Boolean = when (this) {
    is IOException -> true
    is HttpException -> response.code == HTTP_REQUEST_TIMEOUT || response.code == HTTP_TOO_MANY_REQUESTS || response.code >= HTTP_SERVER_ERROR
    else -> false
}

private fun ConnectivityManager.isOnline(): Boolean {
    val capabilities = activeNetwork?.let(::getNetworkCapabilities) ?: return false
    return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
        capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
}

@Composable
internal fun rememberImageModel(url: String?, cacheKey: String?, still: Boolean = false): Any? {
    val context = LocalPlatformContext.current
    return remember(url, cacheKey, still) {
        if (url == null || (cacheKey == null && !still)) return@remember url
        val key = cacheKey ?: url
        ImageRequest.Builder(context)
            .data(url)
            .diskCacheKey(key)
            .memoryCacheKey(if (still) "$key#still" else key)
            .apply { if (still) decoderFactory(BitmapFactoryDecoder.Factory()) }
            .build()
    }
}

/** Icon + title + message, optional action; used for empty and error states. */
@Composable
fun EmptyState(
    icon: ImageVector,
    title: String,
    message: String,
    modifier: Modifier = Modifier,
    action: (@Composable () -> Unit)? = null,
) {
    Column(
        modifier = modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(32.dp))
        Text(title, style = MaterialTheme.typography.titleMedium)
        Text(message, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        if (action != null) Box(Modifier.padding(top = 8.dp)) { action() }
    }
}

/** 56dp action row for bottom sheets; [destructive] paints it in the error colour. */
@Composable
fun SheetActionItem(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    destructive: Boolean = false,
    trailing: (@Composable () -> Unit)? = null,
) {
    val tint = if (destructive) HydraColors.ErrorText else HydraColors.Body
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
        Text(
            label,
            style = MaterialTheme.typography.bodyLarge,
            color = if (destructive) HydraColors.ErrorText else HydraColors.Muted,
            modifier = Modifier.weight(1f),
        )
        trailing?.invoke()
    }
}

/** Material 3 modal bottom sheet in Hydra surfaces (28dp top corners, drag handle). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HydraBottomSheet(
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    sheetState: SheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    content: @Composable ColumnScope.() -> Unit,
) {
    val listScroll = remember { ListScrollStaysInList() }
    ModalBottomSheet(
        onDismissRequest = onDismissRequest,
        modifier = modifier,
        sheetState = sheetState,
        sheetGesturesEnabled = !sheetState.isAnimationRunning,
        containerColor = HydraColors.SurfaceLow,
        contentColor = HydraColors.Muted,
        scrimColor = HydraColors.Scrim,
        dragHandle = { BottomSheetDefaults.DragHandle(color = HydraColors.Disabled) },
    ) {
        Column(Modifier.fillMaxWidth().nestedScroll(listScroll), content = content)
    }
}

private class ListScrollStaysInList : NestedScrollConnection {
    private var dragScrolledList = false
    private var listIsPullingSheet = false

    override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
        if (source != NestedScrollSource.UserInput) return Offset.Zero
        if (consumed.y != 0f) dragScrolledList = true
        if (available.y <= 0f) return Offset.Zero
        if (dragScrolledList) return Offset(0f, available.y)
        listIsPullingSheet = true
        return Offset.Zero
    }

    override suspend fun onPreFling(available: Velocity): Velocity {
        dragScrolledList = false
        return Velocity.Zero
    }

    override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
        val sheetTakesFling = listIsPullingSheet
        listIsPullingSheet = false
        return if (sheetTakesFling) Velocity.Zero else available
    }
}
