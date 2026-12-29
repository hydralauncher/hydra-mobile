package gg.hydralauncher.mobile.feature.game

import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.CloudNote
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchLauncher
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.StatItem
import gg.hydralauncher.mobile.core.designsystem.component.StatsCard
import gg.hydralauncher.mobile.core.designsystem.component.StatusBadge
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.achievementPercent
import gg.hydralauncher.mobile.core.ui.formatPercent
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import java.text.DateFormat
import java.text.NumberFormat
import java.util.Date

private val IconSize = 52.dp
private val IconShape = RoundedCornerShape(6.dp)

@Composable
internal fun AchievementsScreen(
    onBack: () -> Unit,
    viewModel: AchievementsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val addedMessage = stringResource(R.string.game_added_snackbar)
    val addFailedMessage = stringResource(R.string.game_add_failed)
    val undoLabel = stringResource(R.string.game_undo)
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    val signInToAdd = stringResource(R.string.game_sign_in_to_add)
    val haptics = rememberHydraHaptics()

    LaunchedEffect(viewModel) {
        viewModel.addResults.collect { added ->
            if (added == AddResult.Failed) haptics.error() else haptics.success()
            val message = if (added == AddResult.Failed) addFailedMessage else addedMessage
            val result = snackbar.showSnackbar(message, undoLabel.takeIf { added == AddResult.Added }, duration = SnackbarDuration.Short)
            if (result == SnackbarResult.ActionPerformed) viewModel.removeFromLibrary()
        }
    }

    AchievementsContent(
        uiState = uiState,
        onBack = onBack,
        onRetry = viewModel::retry,
        onFilterChange = viewModel::setFilter,
        onSortChange = viewModel::setSort,
        onReveal = viewModel::reveal,
        onQueryChange = viewModel::setQuery,
        onAddToLibrary = {
            if (account.signedIn) {
                viewModel.addToLibrary()
            } else {
                promptSignIn(signInToAdd)
            }
        },
    )
}

@Composable
internal fun AchievementsContent(
    uiState: AchievementsUiState,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onFilterChange: (AchievementFilter) -> Unit,
    onSortChange: (AchievementSectionKind, AchievementSort) -> Unit,
    onReveal: (String) -> Unit,
    onAddToLibrary: () -> Unit,
    modifier: Modifier = Modifier,
    onQueryChange: (String) -> Unit = {},
) {
    val title = stringResource(R.string.game_achievements)
    var souvenir by rememberSaveable { mutableStateOf<String?>(null) }
    var searchOpen by rememberSaveable { mutableStateOf(false) }
    souvenir?.let { url ->
        FullscreenImageViewer(url = url, contentDescription = stringResource(R.string.achievements_view_souvenir), onDismiss = { souvenir = null })
    }
    Box(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        when (uiState) {
            AchievementsUiState.Loading -> {
                SubpageLoading()
                GameTopBar(title = "", onBack = onBack)
            }

            AchievementsUiState.AdultContentHidden -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    AdultContentHiddenState(stringResource(R.string.game_back), onBack)
                }
                GameTopBar(title = "", onBack = onBack)
            }

            AchievementsUiState.NotFound, AchievementsUiState.Error -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    if (uiState == AchievementsUiState.NotFound) {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.game_not_found),
                            message = stringResource(R.string.game_not_found_message),
                        )
                    } else {
                        EmptyState(
                            icon = HydraIcons.Info,
                            title = stringResource(R.string.game_error),
                            message = stringResource(R.string.game_error_message),
                            action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
                        )
                    }
                }
                GameTopBar(title = "", onBack = onBack)
            }

            is AchievementsUiState.Success -> {
                val listState = rememberLazyListState()
                val bar = rememberHeroBarState(listState, HydraTopBar.Height)
                val locale = LocalConfiguration.current.locales[0]
                val numbers = remember(locale) { NumberFormat.getIntegerInstance(locale) }
                val dates = remember(locale) { DateFormat.getDateInstance(DateFormat.MEDIUM, locale) }
                val showHidden = LocalDisplayPreferences.current.showHiddenAchievementDescriptions
                val contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding())
                val results: LazyListScope.() -> Unit = {
                    val searching = uiState.query.isNotBlank()
                    if (searching && uiState.sections.all { it.achievements.isEmpty() }) {
                        item(key = "no-matches") {
                            EmptyState(
                                icon = HydraIcons.Search,
                                title = stringResource(R.string.achievements_no_matches),
                                message = stringResource(R.string.achievements_no_matches_message),
                            )
                        }
                    } else {
                        uiState.sections.forEach { section ->
                            achievementSection(
                                section = section,
                                owned = uiState.inLibrary,
                                revealed = uiState.revealed,
                                showHidden = showHidden,
                                numbers = numbers,
                                formatDate = { dates.format(Date(it)) },
                                onSortChange = onSortChange,
                                onReveal = onReveal,
                                sets = uiState.sets.takeIf { uiState.grouped },
                                searching = searching,
                                onSouvenir = { souvenir = it },
                            )
                        }
                    }
                }
                if (searchOpen) {
                    AchievementSearch(
                        query = uiState.query,
                        onQueryChange = onQueryChange,
                        onClose = {
                            searchOpen = false
                            onQueryChange("")
                        },
                        tabs = { if (uiState.inLibrary) FilterTabs(uiState.filter, uiState.progress, onFilterChange) },
                        contentPadding = contentPadding,
                        results = results,
                    )
                    return@Box
                }
                LazyColumn(
                    state = listState,
                    modifier = Modifier.fillMaxSize(),
                    // Drawn over the bottom bar, so it clears the system navigation bar itself.
                    contentPadding = contentPadding,
                ) {
                    item(key = "hero") {
                        SubpageHero(uiState.game, overline = title, bar = bar)
                    }
                    if (uiState.progress.total == 0) {
                        item(key = "none") {
                            EmptyState(
                                icon = HydraIcons.Trophy,
                                title = stringResource(R.string.achievements_none),
                                message = stringResource(R.string.achievements_none_message),
                            )
                        }
                        return@LazyColumn
                    }
                    if (uiState.inLibrary) {
                        item(key = "progress") { ProgressSummary(uiState.progress, numbers) }
                        if (uiState.showCloudNote) {
                            item(key = "cloud-note") {
                                CloudNote(
                                    stringResource(R.string.achievements_cloud_only),
                                    Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                                )
                            }
                        }
                        item(key = "tabs") {
                            FilterTabs(uiState.filter, uiState.progress, onFilterChange, Modifier.padding(top = 16.dp))
                        }
                    } else {
                        item(key = "stats") { CatalogueSummary(uiState.progress, numbers) }
                        item(key = "track") { TrackProgressCard(onAddToLibrary) }
                    }
                    item(key = "search") {
                        HydraSearchLauncher(
                            placeholder = stringResource(R.string.achievements_search),
                            onClick = { searchOpen = true },
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                        )
                    }
                    results()
                }
                SubpageTopBar(title, bar, onBack)
            }
        }
    }
}

@Composable
private fun AchievementSearch(
    query: String,
    onQueryChange: (String) -> Unit,
    onClose: () -> Unit,
    tabs: @Composable () -> Unit,
    contentPadding: PaddingValues,
    results: LazyListScope.() -> Unit,
) {
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val openedEmpty = remember { query.isEmpty() }
    LaunchedEffect(Unit) {
        if (openedEmpty) focusRequester.requestFocus()
    }
    BackHandler(onBack = onClose)
    Column(Modifier.fillMaxSize().statusBarsPadding().consumeWindowInsets(WindowInsets.navigationBars).imePadding()) {
        HydraTopBarRow {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.achievements_close_search),
                onClick = onClose,
            )
            HydraSearchField(
                value = query,
                onValueChange = onQueryChange,
                placeholder = stringResource(R.string.achievements_search),
                onSearch = { focusManager.clearFocus() },
                modifier = Modifier
                    .weight(1f)
                    .padding(start = HydraTopBar.TitlePadding, end = HydraTopBar.ContentInset)
                    .focusRequester(focusRequester),
            )
        }
        tabs()
        LazyColumn(Modifier.fillMaxSize(), contentPadding = contentPadding, content = results)
    }
}

@Composable
private fun ProgressSummary(progress: AchievementProgress, numbers: NumberFormat) {
    val percent = achievementPercent(progress.unlocked, progress.total)
    val percentLabel = stringResource(R.string.achievements_percent, percent)
    Row(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(18.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val completeLabel = stringResource(R.string.achievements_complete)
        ProgressRing(
            progress = progress.fraction,
            modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = "$percentLabel $completeLabel" },
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(percentLabel, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Text(
                    completeLabel,
                    style = MaterialTheme.typography.labelSmall,
                    fontWeight = FontWeight.Normal,
                    color = HydraColors.Secondary,
                )
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                pluralStringResource(R.plurals.achievements_unlocked_of, progress.total, progress.unlocked, progress.total),
                style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp),
            )
            if (progress.maxPoints > 0) {
                Text(
                    stringResource(R.string.achievements_points_of, EMPHASIS_SLOT, numbers.format(progress.maxPoints))
                        .withEmphasis(numbers.format(progress.points), SpanStyle(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold)),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
            progress.latest?.let { latest ->
                Row(
                    modifier = Modifier.padding(top = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    AsyncImage(
                        model = latest.iconUrl,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(22.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(HydraColors.SurfaceLow),
                    )
                    Text(
                        stringResource(R.string.achievements_latest, EMPHASIS_SLOT, formatRelativeTime(latest.unlockedAt ?: 0L))
                            .withEmphasis(latest.name, SpanStyle(color = HydraColors.Body, fontWeight = FontWeight.SemiBold)),
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.Normal,
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun FilterTabs(
    filter: AchievementFilter,
    progress: AchievementProgress,
    onFilterChange: (AchievementFilter) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs = AchievementFilter.entries.map { entry ->
        when (entry) {
            AchievementFilter.All -> HydraTab(stringResource(R.string.achievements_filter_all), count = progress.total)
            AchievementFilter.Unlocked -> HydraTab(stringResource(R.string.achievements_filter_unlocked), count = progress.unlocked)
            AchievementFilter.Locked -> HydraTab(stringResource(R.string.achievements_filter_locked), count = progress.total - progress.unlocked)
        }
    }
    HydraTabRow(
        tabs = tabs,
        selectedIndex = filter.ordinal,
        onSelect = { onFilterChange(AchievementFilter.entries[it]) },
        modifier = modifier,
    )
}

@Composable
private fun CatalogueSummary(progress: AchievementProgress, numbers: NumberFormat) {
    val items = buildList {
        add(StatItem(stringResource(R.string.game_achievements), numbers.format(progress.total)))
        if (progress.maxPoints > 0) add(StatItem(stringResource(R.string.achievements_points), numbers.format(progress.maxPoints)))
        add(StatItem(stringResource(R.string.achievements_hidden), numbers.format(progress.hidden)))
    }
    StatsCard(items = items, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp))
}

@Composable
private fun TrackProgressCard(onAddToLibrary: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .padding(start = 16.dp, end = 16.dp, top = 8.dp)
            .fillMaxWidth()
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(start = 12.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .background(Color(0x14F0F1F7), RoundedCornerShape(8.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.achievements_track_title), style = MaterialTheme.typography.titleSmall)
            Text(
                stringResource(R.string.achievements_track_message),
                style = MaterialTheme.typography.labelMedium,
                fontWeight = FontWeight.Normal,
                color = HydraColors.Secondary,
            )
        }
        HydraButton(
            text = stringResource(R.string.achievements_track_add),
            onClick = onAddToLibrary,
            leadingIcon = HydraIcons.Plus,
            height = 40.dp,
        )
    }
}

private fun LazyListScope.achievementSection(
    section: AchievementSection,
    owned: Boolean,
    revealed: Set<String>,
    showHidden: Boolean,
    numbers: NumberFormat,
    formatDate: (Long) -> String,
    onSortChange: (AchievementSectionKind, AchievementSort) -> Unit,
    onReveal: (String) -> Unit,
    sets: List<AchievementSetGroup>? = null,
    searching: Boolean = false,
    onSouvenir: (String) -> Unit = {},
) {
    if (searching && section.achievements.isEmpty()) return
    item(key = "header-${section.kind}") {
        SectionTitleRow(section, onSortChange = { onSortChange(section.kind, it) })
    }
    if (section.achievements.isEmpty()) {
        item(key = "empty-${section.kind}") {
            if (section.kind == AchievementSectionKind.Locked) {
                EmptyState(
                    icon = HydraIcons.CheckCircle,
                    title = stringResource(R.string.achievements_all_unlocked),
                    message = stringResource(R.string.achievements_all_unlocked_message),
                )
            } else {
                EmptyState(
                    icon = HydraIcons.Trophy,
                    title = stringResource(R.string.achievements_none_unlocked),
                    message = stringResource(R.string.achievements_none_unlocked_message),
                )
            }
        }
        return
    }
    val groups = if (sets == null) {
        listOf(null to section.achievements)
    } else {
        sets.mapNotNull { group ->
            section.achievements.filter { it.set?.id == group.set?.id }.takeIf { it.isNotEmpty() }?.let { group to it }
        }
    }
    groups.forEach { (group, items) ->
        if (group != null) {
            item(key = "set-${section.kind}-${group.set?.id}") { SetHeader(group) }
        }
        itemsIndexed(items, key = { _, achievement -> "${section.kind}-${achievement.id}" }) { index, achievement ->
            AchievementItem(
                achievement = achievement,
                owned = owned,
                covered = achievement.hidden && !achievement.isUnlocked && !showHidden && achievement.id !in revealed,
                numbers = numbers,
                formatDate = formatDate,
                onReveal = { onReveal(achievement.id) },
                isFirst = index == 0,
                isLast = index == items.lastIndex,
                onSouvenir = onSouvenir,
            )
        }
    }
}

@Composable
private fun SetHeader(group: AchievementSetGroup) {
    val set = group.set
    val name = when {
        set == null -> stringResource(R.string.achievements_set_other)
        else -> set.name ?: stringResource(R.string.achievements_set_base)
    }
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted, modifier = Modifier.weight(1f).semantics { heading() })
        Text("${group.unlocked} / ${group.total}", style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
    }
}

@Composable
private fun SectionTitleRow(section: AchievementSection, onSortChange: (AchievementSort) -> Unit) {
    SectionHeader(
        title = stringResource(
            when (section.kind) {
                AchievementSectionKind.Unlocked -> R.string.achievements_filter_unlocked
                AchievementSectionKind.Locked -> R.string.achievements_filter_locked
                AchievementSectionKind.All -> R.string.achievements_all
            },
        ),
        count = section.achievements.size.toString(),
        modifier = Modifier.padding(top = 16.dp, end = 4.dp, bottom = 4.dp),
        action = {
            if (section.achievements.size > 1) {
                SortMenu(selected = section.sort, options = section.kind.sorts, onSelect = onSortChange)
            }
        },
    )
}

@Composable
private fun SortMenu(
    selected: AchievementSort,
    options: List<AchievementSort>,
    onSelect: (AchievementSort) -> Unit,
) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    val selectedLabel = sortLabel(selected)
    val description = stringResource(R.string.achievements_sort_description, selectedLabel)
    Box {
        TextButton(
            onClick = { expanded = true },
            shape = RoundedCornerShape(8.dp),
            colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Body),
            contentPadding = PaddingValues(horizontal = 8.dp),
            modifier = Modifier
                .heightIn(min = 48.dp)
                .semantics { contentDescription = description },
        ) {
            Icon(HydraIcons.Sort, contentDescription = null, modifier = Modifier.size(14.dp))
            Spacer(Modifier.size(6.dp))
            Text(selectedLabel, style = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp))
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            shape = RoundedCornerShape(8.dp),
            containerColor = HydraColors.SurfaceHigh,
        ) {
            options.forEach { option ->
                DropdownMenuItem(
                    text = { Text(sortLabel(option), style = MaterialTheme.typography.bodyMedium) },
                    onClick = {
                        expanded = false
                        onSelect(option)
                    },
                    trailingIcon = if (option == selected) {
                        { Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp)) }
                    } else {
                        null
                    },
                )
            }
        }
    }
}

@Composable
private fun sortLabel(sort: AchievementSort): String = stringResource(
    when (sort) {
        AchievementSort.Recent -> R.string.achievements_sort_recent
        AchievementSort.GameOrder -> R.string.achievements_sort_game_order
        AchievementSort.MostPoints -> R.string.achievements_sort_most_points
        AchievementSort.FewestPoints -> R.string.achievements_sort_fewest_points
        AchievementSort.MostCommon -> R.string.achievements_sort_most_common
        AchievementSort.MostRare -> R.string.achievements_sort_most_rare
    },
)

/**
 * One row of a section card. [covered] hides a spoiler achievement behind a blurred icon until
 * tapped; [owned] greys out and badges the ones still locked.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AchievementItem(
    achievement: Achievement,
    owned: Boolean,
    covered: Boolean,
    numbers: NumberFormat,
    formatDate: (Long) -> String,
    onReveal: () -> Unit,
    isFirst: Boolean,
    isLast: Boolean,
    onSouvenir: (String) -> Unit = {},
) {
    val locked = owned && !achievement.isUnlocked
    val revealLabel = stringResource(R.string.achievements_reveal)
    Column(
        Modifier
            .padding(horizontal = 16.dp)
            .cardSegment(isFirst, isLast),
    ) {
        if (!isFirst) HydraDivider(Modifier.padding(start = 80.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (covered) Modifier.clickable(role = Role.Button, onClickLabel = revealLabel, onClick = onReveal) else Modifier)
                .semantics(mergeDescendants = true) {}
                .padding(horizontal = 14.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AchievementIcon(achievement, covered = covered, locked = locked, unlocked = owned && achievement.isUnlocked)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        if (covered) stringResource(R.string.achievements_hidden_title) else achievement.name,
                        style = MaterialTheme.typography.titleSmall.copy(fontSize = 15.sp),
                        modifier = Modifier.weight(1f),
                    )
                    achievement.points?.let { points ->
                        Text(
                            buildAnnotatedString {
                                withStyle(
                                    SpanStyle(
                                        fontWeight = if (achievement.isUnlocked) FontWeight.Bold else FontWeight.SemiBold,
                                        color = if (achievement.isUnlocked) HydraColors.Muted else HydraColors.Body,
                                    ),
                                ) { append(numbers.format(points)) }
                                append(" ")
                                withStyle(SpanStyle(fontSize = 11.sp, fontWeight = FontWeight.Normal, color = HydraColors.Secondary)) {
                                    append(stringResource(R.string.achievements_points_unit))
                                }
                            },
                            style = MaterialTheme.typography.titleSmall.copy(fontSize = 15.sp),
                            maxLines = 1,
                        )
                    }
                }
                val description = if (covered) stringResource(R.string.achievements_hidden_message) else achievement.description
                if (!description.isNullOrBlank()) {
                    Text(
                        description,
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                val unlockedAt = achievement.unlockedAt
                val percent = achievement.rarityPercent?.takeIf { !covered }
                if (unlockedAt != null || percent != null) {
                    FlowRow(
                        modifier = Modifier.padding(top = 3.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                        itemVerticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (unlockedAt != null) {
                            Text(
                                stringResource(R.string.achievements_unlocked_on, formatDate(unlockedAt)),
                                style = MaterialTheme.typography.labelMedium,
                                fontWeight = FontWeight.Normal,
                                color = HydraColors.Secondary,
                            )
                        }
                        if (unlockedAt != null && percent != null) {
                            Text("·", style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
                        }
                        if (percent != null) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                Icon(HydraIcons.Players, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(12.dp))
                                Text(
                                    stringResource(R.string.game_achievement_rarity, formatPercent(percent)),
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.Normal,
                                    color = HydraColors.Secondary,
                                )
                            }
                            if (achievement.isRare) {
                                StatusBadge(text = stringResource(R.string.game_achievement_rare), tone = HydraColors.Warning)
                            }
                        }
                    }
                }
            }
            achievement.souvenirUrl?.takeIf { achievement.isUnlocked }?.let { url ->
                NetworkImage(
                    url = url,
                    contentDescription = stringResource(R.string.achievements_souvenir_alt, achievement.name),
                    modifier = Modifier
                        .size(width = 56.dp, height = 36.dp)
                        .clip(RoundedCornerShape(4.dp))
                        .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(4.dp))
                        .clickable(role = Role.Button, onClickLabel = stringResource(R.string.achievements_view_souvenir)) { onSouvenir(url) },
                )
            }
        }
    }
}

@Composable
private fun AchievementIcon(achievement: Achievement, covered: Boolean, locked: Boolean, unlocked: Boolean = false) {
    val greyscale = remember { ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) }
    Box(Modifier.size(IconSize)) {
        Box(
            modifier = Modifier
                .matchParentSize()
                .clip(IconShape)
                .background(HydraColors.SurfaceLowest)
                .border(1.dp, HydraColors.BorderStrong, IconShape),
            contentAlignment = Alignment.Center,
        ) {
            when {
                covered -> {
                    // Blur needs API 31; older devices get the plain placeholder so nothing leaks.
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        AsyncImage(
                            model = achievement.iconUrl,
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            colorFilter = greyscale,
                            modifier = Modifier
                                .matchParentSize()
                                .blur(7.dp)
                                .alpha(0.55f),
                        )
                    }
                    Icon(HydraIcons.EyeOff, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
                }

                locked -> AsyncImage(
                    model = achievement.lockedIconUrl ?: achievement.iconUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    colorFilter = if (achievement.lockedIconUrl == null) greyscale else null,
                    modifier = Modifier.matchParentSize(),
                )

                else -> AsyncImage(
                    model = achievement.iconUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.matchParentSize(),
                )
            }
        }
        if ((locked || unlocked) && !covered) {
            Box(
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .offset(x = 4.dp, y = 4.dp)
                    .size(20.dp)
                    .background(HydraColors.SurfaceLow, IconShape)
                    .border(1.dp, HydraColors.BorderStrong, IconShape),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    if (locked) HydraIcons.Lock else HydraIcons.Check,
                    contentDescription = stringResource(if (locked) R.string.game_achievement_locked else R.string.game_achievement_unlocked),
                    tint = if (locked) HydraColors.Secondary else HydraColors.Muted,
                    modifier = Modifier.size(11.dp),
                )
            }
        }
    }
}
