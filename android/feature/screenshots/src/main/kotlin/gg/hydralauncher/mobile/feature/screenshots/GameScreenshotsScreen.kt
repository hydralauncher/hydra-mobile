package gg.hydralauncher.mobile.feature.screenshots

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotBulkDeleteResult
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.ref
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ScreenshotCard
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Composable
internal fun GameScreenshotsScreen(
    onBack: () -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    viewModel: GameScreenshotsViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val features by viewModel.features.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val signedIn = LocalAccountAccess.current.signedIn
    val promptSignIn = rememberSignInSnackbar()
    val signInToLike = stringResource(R.string.screenshots_sign_in_to_like)
    LaunchedEffect(viewModel) {
        viewModel.likeFailed.collect { snackbar.showSnackbar(resources.getString(R.string.screenshots_like_failed)) }
    }
    LaunchedEffect(viewModel) {
        viewModel.mineDeleted.collect { result ->
            val message = when (result) {
                is ScreenshotBulkDeleteResult.Deleted -> resources.getQuantityString(R.plurals.screenshots_deleted_count, result.count, result.count)
                ScreenshotBulkDeleteResult.RateLimited -> resources.getString(R.string.screenshots_delete_all_rate_limited)
                ScreenshotBulkDeleteResult.Failed -> resources.getString(R.string.screenshots_delete_all_failed)
            }
            snackbar.showSnackbar(message)
        }
    }
    var confirmDeleteAll by rememberSaveable { mutableStateOf(false) }
    if (confirmDeleteAll) {
        ConfirmDialog(
            title = stringResource(R.string.screenshots_delete_all_title),
            text = stringResource(R.string.screenshots_delete_all_text),
            confirm = stringResource(R.string.screenshots_delete_all_confirm),
            onConfirm = {
                confirmDeleteAll = false
                viewModel.deleteAllMine()
            },
            onDismiss = { confirmDeleteAll = false },
        )
    }
    var showCommunityAnyway by rememberSaveable { mutableStateOf(false) }
    val communityHidden = state.tab == GameScreenshotsTab.Community &&
        LocalDisplayPreferences.current.hideCommunityScreenshots && !showCommunityAnyway
    val feed = if (state.tab == GameScreenshotsTab.Community) state.community else state.mine
    val shown = if (state.tab == GameScreenshotsTab.Community && state.hideSpoilers) {
        feed.screenshots.filterNot { it.isSpoiler }
    } else {
        feed.screenshots
    }
    val listState = rememberLazyListState()
    val nearEnd by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            last >= listState.layoutInfo.totalItemsCount - 3
        }
    }
    LaunchedEffect(nearEnd, state.tab, feed.nextCursor, feed.loading, feed.failed, communityHidden) {
        if (nearEnd && !communityHidden && !feed.loading && !feed.failed) viewModel.loadMore()
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.screenshots_title),
            subtitle = state.title.takeUnless { state.adultContentHidden },
            navigationIcon = {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.screenshots_back),
                    onClick = onBack,
                )
            },
        )
        if (state.adultContentHidden) {
            AdultContentHiddenState(stringResource(R.string.screenshots_back), onBack)
            return@Column
        }
        HydraTabRow(
            tabs = listOf(
                HydraTab(stringResource(R.string.screenshots_tab_mine)),
                HydraTab(stringResource(R.string.screenshots_tab_community)),
            ),
            selectedIndex = state.tab.ordinal,
            onSelect = { viewModel.selectTab(GameScreenshotsTab.entries[it]) },
        )
        HydraPullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = viewModel::pullToRefresh,
            modifier = Modifier.weight(1f),
        ) {
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 16.dp, top = 16.dp, end = 16.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                if (state.tab == GameScreenshotsTab.Community && !communityHidden) {
                    item(key = "toolbar") {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            HydraChip(
                                label = stringResource(R.string.screenshots_sort_recent),
                                onClick = { viewModel.setSort(ScreenshotSort.Recent) },
                                selected = state.sort == ScreenshotSort.Recent,
                                leadingIcon = HydraIcons.History,
                            )
                            HydraChip(
                                label = stringResource(R.string.screenshots_sort_top),
                                onClick = { viewModel.setSort(ScreenshotSort.Top) },
                                selected = state.sort == ScreenshotSort.Top,
                                leadingIcon = HydraIcons.StarFilled,
                            )
                            Box(Modifier.weight(1f))
                            Row(
                                modifier = Modifier
                                    .heightIn(min = 48.dp)
                                    .toggleable(value = state.hideSpoilers, role = Role.Checkbox, onValueChange = viewModel::setHideSpoilers),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Checkbox(
                                    checked = state.hideSpoilers,
                                    onCheckedChange = null,
                                    colors = CheckboxDefaults.colors(checkedColor = HydraColors.Muted, checkmarkColor = HydraColors.Background, uncheckedColor = HydraColors.Secondary),
                                )
                                Text(stringResource(R.string.screenshots_hide_spoilers), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body, modifier = Modifier.padding(start = 6.dp))
                            }
                        }
                    }
                }
                if (state.tab == GameScreenshotsTab.Mine && !signedIn) {
                    item(key = "sign-in") {
                        SignInPrompt(
                            icon = HydraIcons.Image,
                            title = stringResource(R.string.screenshots_mine_sign_in),
                            message = stringResource(R.string.screenshots_mine_sign_in_message),
                        )
                    }
                } else if (communityHidden) {
                    item(key = "community-hidden") {
                        EmptyState(
                            icon = HydraIcons.EyeOff,
                            title = stringResource(R.string.screenshots_community_hidden),
                            message = stringResource(R.string.screenshots_community_hidden_message),
                            action = {
                                HydraButton(
                                    text = stringResource(R.string.screenshots_community_show_anyway),
                                    onClick = { showCommunityAnyway = true },
                                    style = HydraButtonStyle.Outline,
                                    height = 40.dp,
                                )
                            },
                        )
                    }
                } else {
                    val days = if (state.tab == GameScreenshotsTab.Mine) shown.groupByCaptureDay() else listOf(null to shown)
                    val browse = days.flatMap { (_, group) -> group.map { it.ref } }
                    days.forEach { (day, group) ->
                        if (day != null) {
                            item(key = "day-$day") { CaptureDayHeader(day) }
                        }
                        items(group, key = { it.id }) { screenshot ->
                            ScreenshotCard(
                                screenshot = screenshot,
                                onClick = { onScreenshotClick(screenshot.ref, browse) },
                                showComments = features.comments,
                                showAuthor = state.tab == GameScreenshotsTab.Community,
                                onLike = {
                                    if (signedIn) {
                                        viewModel.toggleLike(screenshot)
                                    } else {
                                        promptSignIn(signInToLike)
                                        false
                                    }
                                },
                            )
                        }
                    }
                    if (state.tab == GameScreenshotsTab.Mine && features.enabled && feed.loaded && feed.screenshots.isNotEmpty() && !feed.loading) {
                        item(key = "delete-all-mine") {
                            HydraButton(
                                text = stringResource(R.string.screenshots_delete_all),
                                onClick = { confirmDeleteAll = true },
                                enabled = !state.deletingMine,
                                style = HydraButtonStyle.Danger,
                                leadingIcon = HydraIcons.Trash,
                                height = 40.dp,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                    item {
                        Box(Modifier.fillMaxWidth().padding(vertical = 16.dp).navigationBarsPadding(), contentAlignment = Alignment.Center) {
                            when {
                                feed.loading -> CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
                                feed.failed -> EmptyState(
                                    icon = HydraIcons.WifiOff,
                                    title = stringResource(R.string.screenshots_list_failed),
                                    message = stringResource(R.string.screenshots_load_failed_message),
                                    action = {
                                        HydraButton(
                                            text = stringResource(R.string.screenshots_retry),
                                            onClick = viewModel::retry,
                                            style = HydraButtonStyle.Outline,
                                            height = 40.dp,
                                        )
                                    },
                                )
                                feed.loaded && feed.screenshots.isEmpty() -> EmptyState(
                                    icon = HydraIcons.Image,
                                    title = stringResource(
                                        if (state.tab == GameScreenshotsTab.Mine) R.string.screenshots_mine_empty else R.string.screenshots_community_empty,
                                    ),
                                    message = stringResource(
                                        if (state.tab == GameScreenshotsTab.Mine) R.string.screenshots_mine_empty_message else R.string.screenshots_community_empty_message,
                                    ),
                                )
                                feed.loaded && shown.isEmpty() -> Text(
                                    stringResource(R.string.screenshots_all_spoilers),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = HydraColors.Secondary,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun List<Screenshot>.groupByCaptureDay(): List<Pair<LocalDate, List<Screenshot>>> {
    val zone = ZoneId.systemDefault()
    return sortedByDescending { it.capturedAt }
        .groupBy { Instant.ofEpochMilli(it.capturedAt).atZone(zone).toLocalDate() }
        .toList()
}

@Composable
private fun CaptureDayHeader(day: LocalDate) {
    val today = LocalDate.now()
    val label = when (day) {
        today -> stringResource(R.string.screenshots_day_today)
        today.minusDays(1) -> stringResource(R.string.screenshots_day_yesterday)
        else -> {
            val locale = LocalConfiguration.current.locales[0]
            remember(day, locale) {
                val skeleton = if (day.year == today.year) "EEEEMMMMd" else "EEEEMMMMdyyyy"
                val formatted = day.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale))
                formatted.replaceFirstChar { it.titlecase(locale) }
            }
        }
    }
    Text(
        label,
        style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.padding(top = 4.dp).semantics { heading() },
    )
}
