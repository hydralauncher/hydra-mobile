package gg.hydralauncher.mobile.feature.cloud

import android.text.Html
import android.text.format.DateUtils
import android.text.format.Formatter
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.designsystem.component.CloudLogoTile
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CloudGame
import gg.hydralauncher.mobile.core.model.CloudGames
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.HiddenAdultGamesNote
import gg.hydralauncher.mobile.core.ui.LocalAppCoroutineScope
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import java.text.DateFormat
import java.util.Date
import kotlinx.coroutines.launch

private val CardShape = RoundedCornerShape(8.dp)
private const val DATE_FLAGS = DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_ABBREV_MONTH

@Composable
private fun bytes(value: Long): String = Formatter.formatShortFileSize(LocalContext.current, value)

@Composable
private fun dateTime(millis: Long): String = DateUtils.formatDateTime(LocalContext.current, millis, DATE_FLAGS)

@Composable
private fun BackTopBar(title: String, subtitle: String?, onBack: () -> Unit) {
    HydraTopAppBar(
        title = title,
        subtitle = subtitle,
        navigationIcon = {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.cloud_back),
                onClick = onBack,
            )
        },
    )
}

@Composable
private fun SectionTitle(title: String, count: String? = null, modifier: Modifier = Modifier) {
    Row(modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.semantics { heading() })
        if (count != null) {
            Text(
                count,
                style = MaterialTheme.typography.labelMedium,
                color = HydraColors.Body,
                modifier = Modifier
                    .clip(RoundedCornerShape(50))
                    .background(HydraColors.Border)
                    .padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun MetaLine(icon: ImageVector, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun PcNote(modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(HintFill)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(HydraIcons.Monitor, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.cloud_pc_note), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
    }
}

private val HintFill = Color(0x0AFFFFFF)

@Composable
private fun subscriptionLine(subscription: CloudSubscription?): String? {
    subscription ?: return null
    val date = DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(subscription.expiresAt))
    return when {
        subscription.renewing -> stringResource(R.string.cloud_renews_on, date)
        subscription.active -> stringResource(R.string.cloud_active_until, date)
        else -> stringResource(R.string.cloud_expired_on, date)
    }
}

@Composable
private fun NotActive() {
    EmptyState(
        icon = HydraIcons.Cloud,
        title = stringResource(R.string.cloud_inactive_title),
        message = stringResource(R.string.cloud_inactive_message),
    )
}

@Composable
private fun LoadFailed(onRetry: () -> Unit, title: String = stringResource(R.string.cloud_error_title)) {
    EmptyState(
        icon = HydraIcons.Cloud,
        title = title,
        message = stringResource(R.string.cloud_error_message),
        action = { HydraButton(text = stringResource(R.string.cloud_retry), onClick = onRetry, style = HydraButtonStyle.Outline, height = 40.dp) },
    )
}

@Composable
internal fun CloudSavesScreen(
    onBack: () -> Unit,
    viewModel: CloudSavesViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.refreshFailures.collect { snackbar.showSnackbar(resources.getString(R.string.cloud_error_title)) }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        BackTopBar(stringResource(R.string.cloud_saves_title), null, onBack)
        when {
            !state.active -> NotActive()
            else -> when (val games = state.games) {
                CloudLoad.Loading -> Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    repeat(4) { Box(Modifier.fillMaxWidth().height(92.dp).clip(CardShape).background(HydraColors.SurfaceLow)) }
                }
                CloudLoad.Failed -> LoadFailed(viewModel::refresh)
                is CloudLoad.Ready -> HydraPullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = viewModel::pullToRefresh,
                    modifier = Modifier.fillMaxSize(),
                ) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        item(key = "summary") { CloudSummary(games.value, state.subscription) }
                        item(key = "pc-note") { PcNote() }
                        item(key = "title") { SectionTitle(stringResource(R.string.cloud_your_games), games.value.games.size.toString(), Modifier.padding(top = 12.dp)) }
                        if (games.value.games.isEmpty()) {
                            item(key = "empty") {
                                EmptyState(
                                    icon = HydraIcons.Cloud,
                                    title = stringResource(R.string.cloud_empty_title),
                                    message = stringResource(R.string.cloud_empty_message),
                                )
                            }
                        }
                        items(games.value.games, key = { it.gameId + (it.recompilationSlug ?: "") }) { game ->
                            CloudGameCard(game)
                        }
                        if (games.value.hiddenAdultGames > 0) {
                            item(key = "hidden-adult-games") { HiddenAdultGamesNote(games.value.hiddenAdultGames) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CloudSummary(saves: CloudGames, subscription: CloudSubscription?) {
    val games = saves.games
    val total = games.sumOf { (it.snapshot?.sizeBytes ?: 0L) + (it.backups?.sizeBytes ?: 0L) } + saves.hiddenAdultBytes
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, CardShape),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 66.dp).padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(width = 22.dp, height = 20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(stringResource(R.string.cloud_hydra_cloud), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
                subscriptionLine(subscription)?.let { line ->
                    Text(line, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                }
            }
        }
        HydraDivider(Modifier.padding(horizontal = 14.dp), color = HydraColors.Border)
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(top = 12.dp, bottom = 14.dp)) {
            SummaryStat(
                value = games.size.toString(),
                label = pluralStringResource(R.plurals.cloud_games_with_saves, games.size),
                modifier = Modifier.weight(1f).padding(start = 14.dp),
            )
            VerticalDivider(color = HydraColors.Border)
            SummaryStat(
                value = bytes(total),
                label = stringResource(R.string.cloud_in_the_cloud),
                modifier = Modifier.weight(1f).padding(start = 16.dp),
            )
        }
    }
}

@Composable
private fun SummaryStat(value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Text(value, style = MaterialTheme.typography.titleLarge.copy(fontSize = 18.sp), fontWeight = FontWeight.SemiBold)
        Text(label, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
    }
}

@Composable
private fun CloudGameCard(game: CloudGame) {
    HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            GameIcon(game.iconUrl)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        game.title,
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (game.backups != null) BackupsTag()
                }
                val snapshot = game.snapshot
                val backups = game.backups
                val detail = when {
                    snapshot != null -> listOf(
                        pluralStringResource(R.plurals.cloud_files, snapshot.fileCount, snapshot.fileCount),
                        bytes(snapshot.sizeBytes),
                        dateTime(snapshot.updatedAt),
                    )
                    backups != null -> listOf(
                        stringResource(R.string.cloud_backups_count, backups.count, CloudRepository.BACKUPS_PER_GAME),
                        bytes(backups.sizeBytes),
                    )
                    else -> emptyList()
                }
                Text(detail.joinToString(" • "), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                snapshot?.hostname?.let { MetaLine(HydraIcons.Monitor, it) }
            }
        }
    }
}

@Composable
private fun GameIcon(url: String?) {
    Box(
        Modifier.size(48.dp).clip(RoundedCornerShape(6.dp)).background(HydraColors.SurfaceHighest),
        contentAlignment = Alignment.Center,
    ) {
        Icon(HydraIcons.Gamepad, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(22.dp))
        if (url != null) {
            NetworkImage(url = url, contentDescription = null, modifier = Modifier.matchParentSize(), placeholderColor = Color.Transparent)
        }
    }
}

@Composable
private fun BackupsTag() {
    Text(
        stringResource(R.string.cloud_backups_tag),
        style = MaterialTheme.typography.labelSmall,
        color = HydraColors.Muted,
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(Brush.horizontalGradient(listOf(HydraColors.BrandBlue, HydraColors.BrandTeal)))
            .padding(horizontal = 6.dp, vertical = 1.dp),
    )
}

@Composable
internal fun CloudGiftScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    viewModel: CloudGiftViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val appScope = LocalAppCoroutineScope.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            when (event) {
                CloudGiftEvent.Accepted -> {
                    appScope.launch { snackbar.showSnackbar(resources.getString(R.string.cloud_gift_accepted)) }
                    onBack()
                }
                CloudGiftEvent.AcceptFailed -> snackbar.showSnackbar(resources.getString(R.string.cloud_gift_accept_failed))
            }
        }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        BackTopBar(stringResource(R.string.cloud_hydra_cloud), null, onBack)
        when (val gift = state.gift) {
            CloudLoad.Loading -> GiftPlaceholder()
            CloudLoad.Failed -> LoadFailed(viewModel::load, stringResource(R.string.cloud_gift_error_title))
            is CloudLoad.Ready -> GiftContent(
                gift = gift.value,
                accepting = state.accepting,
                onAccept = viewModel::accept,
                onLater = onBack,
                onProfileClick = onProfileClick,
            )
        }
    }
}

@Composable
private fun GiftContent(
    gift: CloudGift,
    accepting: Boolean,
    onAccept: () -> Unit,
    onLater: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        GiftColumn(gift, accepting, onAccept, onLater, onProfileClick, Modifier.heightIn(min = maxHeight).verticalScroll(rememberScrollState()))
    }
}

@Composable
private fun GiftPlaceholder() {
    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
    ) {
        Box(Modifier.size(96.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth(0.7f).height(28.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth().height(96.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth().height(48.dp).clip(CardShape).background(HydraColors.SurfaceLow))
    }
}

@Composable
internal fun GiftColumn(
    gift: CloudGift,
    accepting: Boolean,
    onAccept: () -> Unit,
    onLater: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    modifier: Modifier,
) {
    Column(
        modifier = modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
    ) {
        CloudLogoTile(subscribed = true, size = 96.dp)
        Text(
            pluralStringResource(R.plurals.cloud_gift_title, gift.months, gift.months),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
        gift.messageHtml?.let { html ->
            HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
                Text(
                    "“" + remember(html) { Html.fromHtml(html, Html.FROM_HTML_MODE_COMPACT).toString().trim() } + "”",
                    style = MaterialTheme.typography.bodyMedium,
                    color = HydraColors.Body,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        gift.buyer?.let { buyer ->
            Row(
                modifier = Modifier.clip(CardShape).padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                UserAvatar(user = buyer, size = 40.dp, modifier = Modifier.clip(RoundedCornerShape(4.dp)))
                TextButton(onClick = { onProfileClick(buyer) }) {
                    Text(buyer.displayName, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold, color = HydraColors.Body)
                }
            }
        }
        if (gift.pendingAcceptance) {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                HydraButton(
                    text = stringResource(R.string.cloud_gift_accept),
                    onClick = onAccept,
                    enabled = !accepting,
                    modifier = Modifier.fillMaxWidth(),
                )
                HydraButton(
                    text = stringResource(R.string.cloud_gift_later),
                    onClick = onLater,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        } else {
            Text(
                stringResource(R.string.cloud_gift_resolved),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
                textAlign = TextAlign.Center,
            )
        }
    }
}
