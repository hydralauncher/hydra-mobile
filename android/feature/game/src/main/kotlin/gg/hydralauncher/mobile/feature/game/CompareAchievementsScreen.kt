package gg.hydralauncher.mobile.feature.game

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ComparedAchievement
import gg.hydralauncher.mobile.core.model.ComparedPlayer
import gg.hydralauncher.mobile.core.model.ComparedUnlock
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatPercent
import java.text.DateFormat
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private val CompareIconSize = 44.dp
private val CompareIconShape = RoundedCornerShape(6.dp)
private val StatusCellWidth = 60.dp
private val DateInset = 4.dp
private val SmallestDateSize = 5.sp
private val DateSizeStep = 0.25.sp

@Composable
internal fun CompareAchievementsScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    viewModel: CompareAchievementsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    CompareAchievementsContent(
        uiState = uiState,
        onBack = onBack,
        onRetry = viewModel::retry,
        onOpenGame = { onGameClick(viewModel.gameId) },
        onComparingChange = viewModel::setComparing,
        onFilterChange = viewModel::setFilter,
        onSortChange = viewModel::setSort,
        onQueryChange = viewModel::setQuery,
        onReveal = viewModel::reveal,
    )
}

@Composable
internal fun CompareAchievementsContent(
    uiState: CompareUiState,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onOpenGame: () -> Unit,
    onComparingChange: (Boolean) -> Unit,
    onFilterChange: (CompareFilter) -> Unit,
    onSortChange: (CompareSort) -> Unit,
    onQueryChange: (String) -> Unit,
    onReveal: (String) -> Unit,
) {
    val title = stringResource(R.string.compare_title)
    Box(Modifier.fillMaxSize().background(HydraColors.Background)) {
        when (uiState) {
            CompareUiState.Loading -> {
                SubpageLoading()
                GameTopBar(title = "", onBack = onBack)
            }

            CompareUiState.Error, CompareUiState.NeedsCloud, CompareUiState.ProfileHidden, CompareUiState.GameHidden -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = HydraTopBar.Height)) {
                    when (uiState) {
                        CompareUiState.NeedsCloud -> EmptyState(
                            icon = HydraIcons.Cloud,
                            title = stringResource(R.string.compare_needs_cloud),
                            message = stringResource(R.string.compare_needs_cloud_message),
                            action = { HydraButton(stringResource(R.string.compare_open_game), onOpenGame, style = HydraButtonStyle.Outline) },
                        )
                        CompareUiState.ProfileHidden, CompareUiState.GameHidden -> EmptyState(
                            icon = HydraIcons.EyeOff,
                            title = stringResource(R.string.compare_hidden),
                            message = stringResource(R.string.compare_hidden_message),
                            action = { HydraButton(stringResource(R.string.compare_open_game), onOpenGame, style = HydraButtonStyle.Outline) },
                        )
                        else -> EmptyState(
                            icon = HydraIcons.Info,
                            title = stringResource(R.string.game_error),
                            message = stringResource(R.string.game_error_message),
                            action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
                        )
                    }
                }
                GameTopBar(title = "", onBack = onBack)
            }

            is CompareUiState.Ready -> CompareList(
                state = uiState,
                title = title,
                onBack = onBack,
                onOpenGame = onOpenGame,
                onComparingChange = onComparingChange,
                onFilterChange = onFilterChange,
                onSortChange = onSortChange,
                onQueryChange = onQueryChange,
                onReveal = onReveal,
            )
        }
    }
}

@Composable
private fun CompareList(
    state: CompareUiState.Ready,
    title: String,
    onBack: () -> Unit,
    onOpenGame: () -> Unit,
    onComparingChange: (Boolean) -> Unit,
    onFilterChange: (CompareFilter) -> Unit,
    onSortChange: (CompareSort) -> Unit,
    onQueryChange: (String) -> Unit,
    onReveal: (String) -> Unit,
) {
    val listState = rememberLazyListState()
    val bar = rememberHeroBarState(listState, HydraTopBar.Height)
    val locale = LocalConfiguration.current.locales[0]
    val numbers = remember(locale) { NumberFormat.getIntegerInstance(locale) }
    val dates = remember(locale) { shortDateFormat(locale) }
    val comparison = state.comparison
    val owner = comparison.owner?.takeIf { state.showsMine }
    val overline = stringResource(R.string.compare_overline, comparison.target.name)
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
    ) {
        item(key = "hero") {
            val game = state.game
            if (game != null) {
                Box(Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.compare_open_game), onClick = onOpenGame)) {
                    SubpageHero(game, overline = overline, bar = bar)
                }
            } else {
                Text(
                    overline,
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.statusBarsPadding().padding(start = 16.dp, end = 16.dp, top = HydraTopBar.Height + 8.dp),
                )
            }
        }
        item(key = "players") {
            Row(
                modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (owner != null) {
                    PlayerCard(owner.copy(name = stringResource(R.string.compare_you)), numbers, Modifier.weight(1f))
                }
                PlayerCard(comparison.target, numbers, Modifier.weight(1f))
            }
        }
        item(key = "compare-toggle") {
            Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (state.canCompare) {
                        HydraButton(
                            text = stringResource(if (state.comparing) R.string.compare_stop else R.string.compare_with_me),
                            onClick = { onComparingChange(!state.comparing) },
                            style = HydraButtonStyle.Outline,
                            leadingIcon = if (state.comparing) HydraIcons.Close else HydraIcons.Players,
                            height = 40.dp,
                            modifier = Modifier.weight(1f),
                        )
                    }
                    HydraButton(
                        text = stringResource(R.string.compare_game_page),
                        onClick = onOpenGame,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Gamepad,
                        height = 40.dp,
                        modifier = if (state.canCompare) Modifier else Modifier.fillMaxWidth(),
                    )
                }
                if (!state.canCompare) {
                    Text(
                        stringResource(R.string.compare_own_cloud),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                    )
                }
            }
        }
        if (comparison.pointsTotal > 0) {
            item(key = "points") { PointsCard(comparison.pointsTotal, owner, comparison.target, numbers) }
        }
        item(key = "search") {
            HydraSearchField(
                value = state.query,
                onValueChange = onQueryChange,
                placeholder = stringResource(R.string.achievements_search),
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
            )
        }
        item(key = "filters") {
            LazyRow(
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(state.filters, key = { it.first.name }) { (filter, count) ->
                    HydraChip(
                        label = filterLabel(filter, comparison.target.name, state.comparing),
                        onClick = { onFilterChange(filter) },
                        selected = filter == state.filter,
                        count = count,
                    )
                }
            }
        }
        item(key = "sort") {
            Row(
                modifier = Modifier.fillMaxWidth().padding(start = 8.dp, end = 20.dp, top = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CompareSortMenu(state.sort, onSortChange)
                Spacer(Modifier.weight(1f))
                if (owner != null) StatusHeader(stringResource(R.string.compare_you))
                StatusHeader(comparison.target.name)
            }
        }
        if (state.entries.isEmpty()) {
            item(key = "empty") {
                EmptyState(
                    icon = HydraIcons.Search,
                    title = stringResource(R.string.achievements_no_matches),
                    message = stringResource(R.string.achievements_no_matches_message),
                )
            }
        }
        val runs = state.entries.runsOfRows()
        state.entries.forEachIndexed { index, entry ->
            when (entry) {
                is CompareEntry.SetHeader -> item(key = entry.key) { CompareSetHeader(entry, numbers) }
                is CompareEntry.Row -> item(key = entry.key) {
                    CompareRow(
                        achievement = entry.achievement,
                        concealed = entry.concealed,
                        showMine = owner != null,
                        targetName = comparison.target.name,
                        numbers = numbers,
                        formatDate = { dates.format(Date(it)) },
                        onReveal = { onReveal(entry.achievement.key) },
                        isFirst = runs.first[index],
                        isLast = runs.second[index],
                    )
                }
            }
        }
    }
    SubpageTopBar(title, bar, onBack)
}

private fun shortDateFormat(locale: Locale): DateFormat =
    DateFormat.getDateInstance(DateFormat.SHORT, locale).apply {
        if (this is SimpleDateFormat) applyPattern(toPattern().replace(Regex("y+"), "yy"))
    }

private fun List<CompareEntry>.runsOfRows(): Pair<List<Boolean>, List<Boolean>> {
    val first = mapIndexed { index, entry -> entry is CompareEntry.Row && getOrNull(index - 1) !is CompareEntry.Row }
    val last = mapIndexed { index, entry -> entry is CompareEntry.Row && getOrNull(index + 1) !is CompareEntry.Row }
    return first to last
}

@Composable
private fun PlayerCard(player: ComparedPlayer, numbers: NumberFormat, modifier: Modifier = Modifier) {
    val progress = if (player.total == 0) 0f else player.unlocked.toFloat() / player.total
    HydraCard(modifier, contentPadding = PaddingValues(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            UserAvatar(UserSummary(id = "", displayName = player.name, avatarUrl = player.avatarUrl, isCloudSubscriber = false), size = 32.dp)
            Column(Modifier.weight(1f)) {
                Text(player.name, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    stringResource(R.string.compare_progress, numbers.format(player.unlocked), numbers.format(player.total)),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
            Text("${(progress * 100).toInt()}%", style = MaterialTheme.typography.titleSmall)
        }
        HydraProgressBar(progress, Modifier.fillMaxWidth().padding(top = 10.dp))
    }
}

@Composable
private fun PointsCard(total: Int, owner: ComparedPlayer?, target: ComparedPlayer, numbers: NumberFormat) {
    HydraCard(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp), contentPadding = PaddingValues(horizontal = 14.dp, vertical = 12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.compare_points), style = MaterialTheme.typography.titleSmall)
                Text(
                    stringResource(R.string.compare_points_available, numbers.format(total)),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
            if (owner != null) PointsCell(stringResource(R.string.compare_you), owner.points, numbers)
            PointsCell(target.name, target.points, numbers)
        }
    }
}

@Composable
private fun PointsCell(name: String, points: Int?, numbers: NumberFormat) {
    Column(Modifier.width(StatusCellWidth), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(points?.let(numbers::format) ?: stringResource(R.string.game_no_value), style = MaterialTheme.typography.titleSmall)
        Text(name, style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun StatusHeader(name: String) {
    Text(
        name,
        style = MaterialTheme.typography.labelMedium,
        color = HydraColors.Secondary,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        textAlign = TextAlign.Center,
        modifier = Modifier.width(StatusCellWidth).padding(horizontal = 2.dp),
    )
}

@Composable
private fun CompareSortMenu(selected: CompareSort, onSelect: (CompareSort) -> Unit) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    val label = sortLabel(selected)
    val description = stringResource(R.string.achievements_sort_description, label)
    Box {
        TextButton(
            onClick = { expanded = true },
            shape = RoundedCornerShape(8.dp),
            colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Body),
            contentPadding = PaddingValues(horizontal = 8.dp),
            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = description },
        ) {
            Icon(HydraIcons.Sort, contentDescription = null, modifier = Modifier.size(14.dp))
            Spacer(Modifier.size(6.dp))
            Text(label, style = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp))
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            shape = RoundedCornerShape(8.dp),
            containerColor = HydraColors.SurfaceHigh,
        ) {
            CompareSort.entries.forEach { option ->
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
private fun sortLabel(sort: CompareSort): String = stringResource(
    when (sort) {
        CompareSort.MostCommon -> R.string.achievements_sort_most_common
        CompareSort.MostRare -> R.string.achievements_sort_most_rare
        CompareSort.Recent -> R.string.compare_sort_recent
    },
)

@Composable
private fun filterLabel(filter: CompareFilter, friend: String, comparing: Boolean): String = when (filter) {
    CompareFilter.All -> stringResource(R.string.compare_filter_all)
    CompareFilter.Both -> stringResource(R.string.compare_filter_both)
    CompareFilter.Neither -> stringResource(if (comparing) R.string.compare_filter_neither else R.string.compare_filter_locked)
    CompareFilter.Mine -> stringResource(R.string.compare_you)
    CompareFilter.Theirs -> friend
}

@Composable
private fun CompareSetHeader(header: CompareEntry.SetHeader, numbers: NumberFormat) {
    val name = header.set?.let { it.name ?: stringResource(R.string.achievements_set_base) } ?: stringResource(R.string.achievements_set_other)
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted, modifier = Modifier.weight(1f).semantics { heading() })
        val total = numbers.format(header.total)
        val mine = header.mine
        if (mine == null) {
            Text("${numbers.format(header.unlocked)} / $total", style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
        } else {
            SetCount("${numbers.format(mine)} / $total")
            SetCount("${numbers.format(header.unlocked)} / $total")
        }
    }
}

@Composable
private fun SetCount(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = HydraColors.Secondary,
        textAlign = TextAlign.Center,
        maxLines = 1,
        modifier = Modifier.width(StatusCellWidth),
    )
}

@Composable
private fun CompareRow(
    achievement: ComparedAchievement,
    concealed: Boolean,
    showMine: Boolean,
    targetName: String,
    numbers: NumberFormat,
    formatDate: (Long) -> String,
    onReveal: () -> Unit,
    isFirst: Boolean,
    isLast: Boolean,
) {
    val revealLabel = stringResource(R.string.achievements_reveal)
    Column(Modifier.padding(horizontal = 16.dp).cardSegment(isFirst, isLast)) {
        if (!isFirst) HydraDivider(Modifier.padding(start = 70.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (concealed) Modifier.clickable(role = Role.Button, onClickLabel = revealLabel, onClick = onReveal) else Modifier)
                .semantics(mergeDescendants = true) {}
                .padding(start = 12.dp, end = 4.dp, top = 12.dp, bottom = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompareIcon(achievement, concealed, unlocked = achievement.theirs.unlocked || achievement.mine?.unlocked == true)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(
                    if (concealed) stringResource(R.string.achievements_hidden_title) else achievement.name,
                    style = MaterialTheme.typography.titleSmall.copy(fontSize = 14.sp),
                )
                val description = if (concealed) stringResource(R.string.achievements_hidden_message) else achievement.description
                if (!description.isNullOrBlank()) {
                    Text(
                        description,
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                val meta = listOfNotNull(
                    achievement.rarityPercent?.takeIf { !concealed }?.let { stringResource(R.string.game_achievement_rarity, formatPercent(it)) },
                    achievement.points?.let { stringResource(R.string.compare_row_points, numbers.format(it)) },
                ).joinToString(" · ")
                if (meta.isNotEmpty()) {
                    Text(
                        meta,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.Normal,
                        color = HydraColors.Secondary,
                        modifier = Modifier.padding(top = 2.dp),
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (showMine) StatusCell(achievement.mine, stringResource(R.string.compare_you), formatDate)
                StatusCell(achievement.theirs, targetName, formatDate)
            }
        }
    }
}

@Composable
private fun StatusCell(unlock: ComparedUnlock?, who: String, formatDate: (Long) -> String) {
    val unlocked = unlock?.unlocked == true
    val description = stringResource(if (unlocked) R.string.compare_status_unlocked else R.string.compare_status_locked)
    Column(
        modifier = Modifier.width(StatusCellWidth).semantics { contentDescription = "$who: $description" },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Icon(
            if (unlocked) HydraIcons.CheckCircle else HydraIcons.Lock,
            contentDescription = null,
            tint = if (unlocked) HydraColors.Muted else HydraColors.Placeholder,
            modifier = Modifier.size(18.dp),
        )
        unlock?.at?.let {
            Text(
                formatDate(it),
                style = MaterialTheme.typography.labelSmall,
                color = HydraColors.Secondary,
                maxLines = 1,
                autoSize = TextAutoSize.StepBased(SmallestDateSize, MaterialTheme.typography.labelSmall.fontSize, DateSizeStep),
                modifier = Modifier.padding(horizontal = DateInset),
            )
        }
        if (unlock?.hardcoreAt != null) HydraTag(stringResource(R.string.compare_hardcore))
    }
}

@Composable
private fun CompareIcon(achievement: ComparedAchievement, concealed: Boolean, unlocked: Boolean) {
    val greyscale = remember { ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) }
    Box(
        modifier = Modifier
            .size(CompareIconSize)
            .clip(CompareIconShape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.BorderStrong, CompareIconShape),
        contentAlignment = Alignment.Center,
    ) {
        if (concealed) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                AsyncImage(
                    model = achievement.iconUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    colorFilter = greyscale,
                    modifier = Modifier.matchParentSize().blur(7.dp).alpha(0.55f),
                )
            }
            Icon(HydraIcons.EyeOff, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(18.dp))
        } else {
            AsyncImage(
                model = achievement.iconUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                colorFilter = if (unlocked) null else greyscale,
                modifier = Modifier.matchParentSize(),
            )
        }
    }
}
