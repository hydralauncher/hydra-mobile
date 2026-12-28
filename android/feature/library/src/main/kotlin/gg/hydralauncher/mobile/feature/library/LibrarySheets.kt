package gg.hydralauncher.mobile.feature.library

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.R as CoreUiR
import gg.hydralauncher.mobile.core.ui.SheetChip
import gg.hydralauncher.mobile.core.ui.SheetSection
import gg.hydralauncher.mobile.core.ui.SheetTitle
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.hasClassicCover
import kotlinx.coroutines.launch

/**
 * Wraps [HydraBottomSheet] and hands content a `dismiss(then)` that animates the
 * sheet away before running the follow-up action (navigate, open another sheet…).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LibrarySheetHost(
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.(dismiss: (then: () -> Unit) -> Unit) -> Unit,
) {
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    var dismissing by remember { mutableStateOf(false) }
    val dismiss: (() -> Unit) -> Unit = { then ->
        if (!dismissing) {
            dismissing = true
            scope.launch { state.hide() }.invokeOnCompletion {
                onDismiss()
                then()
            }
        }
    }
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = state) {
        content(dismiss)
        Spacer(Modifier.height(16.dp))
    }
}

/**
 * The desktop's game context menu, minus what only works on the PC it runs on (play, shortcuts,
 * folders, files): Collection, Pin, Properties and Remove from library.
 */
@Composable
internal fun GameActionsSheet(
    game: LibraryGame,
    collections: List<GameCollection>,
    onDismiss: () -> Unit,
    onOpenGame: (() -> Unit)?,
    onCollection: () -> Unit,
    onTogglePin: () -> Unit,
    onToggleHiddenFromOthers: () -> Unit,
    onMoveToHidden: () -> Unit,
    onProperties: () -> Unit,
    onRemove: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        val openLabel = stringResource(R.string.library_open_game_page, game.game.title)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .then(
                    if (onOpenGame != null) {
                        Modifier
                            .clickable(role = Role.Button, onClick = { dismiss(onOpenGame) })
                            .semantics(mergeDescendants = true) { contentDescription = openLabel }
                    } else {
                        Modifier
                    },
                )
                .padding(start = 24.dp, end = 20.dp, top = 4.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            GameCover(url = game.game.coverUrl, width = 44.dp, classic = game.hasClassicCover)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    game.game.title,
                    style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(gameMeta(game), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
            if (onOpenGame != null) {
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(20.dp))
            }
        }
        HydraDivider(Modifier.padding(bottom = 6.dp), color = HydraColors.Border)
        if (game.hasSteamImport && game.hasEpicImport) {
            StoreCopies(game)
            HydraDivider(Modifier.padding(vertical = 6.dp), color = HydraColors.Border)
        }

        SheetActionItem(
            icon = HydraIcons.Folder,
            label = stringResource(R.string.library_action_collection),
            onClick = { dismiss(onCollection) },
            trailing = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    val membership = membershipSummary(game, collections)
                    if (membership.isNotEmpty()) {
                        Text(
                            membership,
                            style = MaterialTheme.typography.bodySmall,
                            color = HydraColors.Secondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.widthIn(max = 160.dp),
                        )
                    }
                    Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
                }
            },
        )
        SheetActionItem(
            icon = HydraIcons.Pin,
            label = stringResource(if (game.isPinned) R.string.library_action_unpin else R.string.library_action_pin),
            onClick = { dismiss(onTogglePin) },
        )
        SheetActionItem(
            icon = if (game.isHiddenFromOthers) HydraIcons.Eye else HydraIcons.EyeOff,
            label = stringResource(
                if (game.isHiddenFromOthers) R.string.library_action_show_to_others else R.string.library_action_hide_from_others,
            ),
            onClick = { dismiss(onToggleHiddenFromOthers) },
        )
        SheetActionItem(
            icon = HydraIcons.Lock,
            label = stringResource(R.string.library_action_move_to_hidden),
            onClick = { dismiss(onMoveToHidden) },
        )
        SheetActionItem(
            icon = HydraIcons.Pencil,
            label = stringResource(R.string.library_action_properties),
            onClick = { dismiss(onProperties) },
            trailing = {
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
            },
        )
        HydraDivider(Modifier.padding(vertical = 6.dp), color = HydraColors.Border)
        SheetActionItem(
            icon = HydraIcons.Trash,
            label = stringResource(R.string.library_action_remove),
            onClick = { dismiss(onRemove) },
            destructive = true,
        )
    }
}

/** The game is in both your Steam and Epic libraries: one card, and the time each store reports. */
@Composable
private fun StoreCopies(game: LibraryGame) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(R.string.library_in_your_stores).uppercase(), style = OverlineStyle, color = HydraColors.Secondary)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            StoreTile(HydraIcons.SteamLibrary, stringResource(R.string.library_playtime_steam), game.steamPlaytimeMinutes, Modifier.weight(1f))
            StoreTile(HydraIcons.EpicLogo, stringResource(R.string.library_playtime_epic), game.epicPlaytimeMinutes, Modifier.weight(1f))
        }
    }
}

@Composable
private fun StoreTile(icon: ImageVector, store: String, minutes: Int, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier = modifier
            .background(HydraColors.SurfaceHigh, shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp))
        Column {
            Text(store, style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted)
            Text(formatPlaytime(minutes), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
    }
}

/** "Favorites, Road trip": what the game already belongs to. */
@Composable
private fun membershipSummary(game: LibraryGame, collections: List<GameCollection>): String {
    val names = buildList {
        if (game.isFavorite) add(stringResource(R.string.library_favorites))
        collections.filter { it.id in game.collectionIds }.forEach { add(it.name) }
    }
    return names.joinToString(stringResource(R.string.library_list_separator))
}

@Composable
private fun gameMeta(game: LibraryGame): String {
    val lastPlayed = game.lastPlayedAt
    return if (game.playtimeMinutes == 0 && lastPlayed == null) {
        stringResource(R.string.library_not_played)
    } else {
        val played = stringResource(R.string.library_played, formatPlaytime(game.playtimeMinutes))
        if (lastPlayed == null) {
            played
        } else {
            val last = stringResource(R.string.library_last_played, formatRelativeTime(lastPlayed, inSentence = true))
            stringResource(R.string.library_meta_separator, played, last)
        }
    }
}

/**
 * The desktop's Collection submenu: Favorites first, then each collection. Toggling keeps the
 * sheet open; Create collection adds the game to the new one.
 */
@Composable
internal fun GameCollectionSheet(
    game: LibraryGame,
    collections: List<GameCollection>,
    onDismiss: () -> Unit,
    onToggleFavorite: () -> Unit,
    onToggleCollection: (collectionId: String) -> Unit,
    onCreate: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        SheetTitle(stringResource(R.string.library_action_collection), subtitle = game.game.title)
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
            MembershipRow(
                icon = if (game.isFavorite) HydraIcons.HeartFilled else HydraIcons.Heart,
                iconTint = if (game.isFavorite) HydraColors.Favorite else HydraColors.Secondary,
                label = stringResource(R.string.library_favorites),
                checked = game.isFavorite,
                onToggle = onToggleFavorite,
            )
            collections.forEach { collection ->
                val member = collection.id in game.collectionIds
                MembershipRow(
                    icon = if (member) HydraIcons.FolderFilled else HydraIcons.Folder,
                    iconTint = if (member) HydraColors.Muted else HydraColors.Secondary,
                    label = collection.name,
                    checked = member,
                    onToggle = { onToggleCollection(collection.id) },
                )
            }
        }
        HydraDivider(Modifier.padding(vertical = 6.dp), color = HydraColors.Border)
        SheetActionItem(
            icon = HydraIcons.Plus,
            label = stringResource(R.string.library_create_collection),
            onClick = { dismiss(onCreate) },
        )
        HydraButton(
            text = stringResource(R.string.library_done),
            onClick = { dismiss {} },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        )
    }
}

@Composable
private fun MembershipRow(icon: ImageVector, iconTint: Color, label: String, checked: Boolean, onToggle: () -> Unit) {
    Row(
        modifier = Modifier.padding(start = 24.dp, end = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Icon(icon, contentDescription = null, tint = iconTint, modifier = Modifier.size(20.dp))
        CheckRow(label = label, checked = checked, onToggle = onToggle, modifier = Modifier.weight(1f))
    }
}

/**
 * Sort, view, collection and console filters in one sheet. Every pick applies at once, so the
 * grid behind and the Show button's count follow along; long-press a collection to rename or
 * delete it.
 */
@Composable
internal fun SortFilterSheet(
    uiState: LibraryUiState,
    onSortSelect: (LibrarySort) -> Unit,
    onFavoritesFirstToggle: () -> Unit,
    onViewModeSelect: (LibraryViewMode) -> Unit,
    onCollectionSelect: (CollectionFilter) -> Unit,
    onCollectionOptions: (GameCollection) -> Unit,
    onCreateCollection: () -> Unit,
    onConsolesChange: (Set<String>) -> Unit,
    onSourcesChange: (Set<LibrarySource>) -> Unit,
    onReset: () -> Unit,
    onHiddenGames: () -> Unit,
    onDismiss: () -> Unit,
    onReorder: () -> Unit = {},
) {
    val newCollection = stringResource(R.string.library_new_collection)
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        val canReset = uiState.sort != LibrarySort.TitleAsc || !uiState.favoritesFirst || uiState.sheetFiltersActive
        SheetTitle(
            stringResource(CoreUiR.string.core_ui_sort_and_filter),
            trailing = if (canReset) {
                { HydraTextButton(text = stringResource(R.string.library_reset), onClick = onReset) }
            } else {
                null
            },
        )
        Column(
            modifier = Modifier
                .weight(1f, fill = false)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            SheetSection(
                title = stringResource(CoreUiR.string.core_ui_sort_by),
                footer = if (uiState.sort != LibrarySort.Custom) {
                    { FavoritesFirstSwitch(checked = uiState.favoritesFirst, onToggle = onFavoritesFirstToggle) }
                } else {
                    null
                },
            ) {
                val customCollection = uiState.collectionFilter is CollectionFilter.Custom
                LibrarySort.entries.filter { it != LibrarySort.Custom || customCollection }.forEach { sort ->
                    SheetChip(
                        label = stringResource(sort.labelRes()),
                        selected = sort == uiState.sort,
                        onClick = { onSortSelect(sort) },
                    )
                }
                if (customCollection) {
                    SheetChip(
                        label = stringResource(R.string.library_reorder_games),
                        selected = false,
                        onClick = { dismiss(onReorder) },
                        icon = HydraIcons.GripVertical,
                        role = Role.Button,
                    )
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Overline(stringResource(R.string.library_view_mode))
                ViewModeOptions(selected = uiState.viewMode, onSelect = onViewModeSelect)
            }

            SheetSection(
                title = stringResource(R.string.library_collections),
                action = {
                    HydraTextButton(
                        text = stringResource(R.string.library_new_collection_short),
                        onClick = { dismiss(onCreateCollection) },
                        leadingIcon = HydraIcons.Plus,
                        modifier = Modifier.semantics { contentDescription = newCollection },
                    )
                },
            ) {
                val selected = uiState.collectionFilter
                SheetChip(
                    label = stringResource(R.string.library_all_games),
                    selected = selected == CollectionFilter.All,
                    onClick = { onCollectionSelect(CollectionFilter.All) },
                )
                val favoritesOn = selected == CollectionFilter.Favorites
                SheetChip(
                    label = stringResource(R.string.library_favorites),
                    selected = favoritesOn,
                    onClick = { onCollectionSelect(CollectionFilter.Favorites) },
                    icon = if (favoritesOn) HydraIcons.HeartFilled else HydraIcons.Heart,
                )
                uiState.collections.forEach { collection ->
                    val filter = CollectionFilter.Custom(collection.id, collection.name)
                    val isSelected = selected == filter
                    SheetChip(
                        label = collection.name,
                        selected = isSelected,
                        onClick = { onCollectionSelect(filter) },
                        icon = if (isSelected) HydraIcons.FolderFilled else HydraIcons.Folder,
                        onLongClick = { dismiss { onCollectionOptions(collection) } },
                        onLongClickLabel = stringResource(R.string.library_collection_options, collection.name),
                    )
                }
                SheetChip(
                    label = stringResource(R.string.library_hidden_games),
                    selected = false,
                    onClick = { dismiss(onHiddenGames) },
                    icon = HydraIcons.Lock,
                    role = Role.Button,
                )
            }

            if (uiState.showSources) {
                SheetSection(stringResource(R.string.library_sources)) {
                    val sources = uiState.sources
                    SheetChip(
                        label = stringResource(R.string.library_all_sources),
                        selected = sources.isEmpty(),
                        onClick = { onSourcesChange(emptySet()) },
                        icon = HydraIcons.Layers,
                        role = Role.Checkbox,
                    )
                    LibrarySource.entries.forEach { source ->
                        SheetChip(
                            label = stringResource(source.labelRes()),
                            selected = source in sources,
                            onClick = { onSourcesChange(if (source in sources) sources - source else sources + source) },
                            icon = source.icon,
                            role = Role.Checkbox,
                        )
                    }
                }
            }

            if (uiState.showConsoles) {
                // The desktop's multi-select: unticking the last console means all of them.
                SheetSection(stringResource(R.string.library_consoles)) {
                    val consoles = uiState.consoles
                    SheetChip(
                        label = stringResource(R.string.library_all_consoles),
                        selected = consoles.isEmpty(),
                        onClick = { onConsolesChange(emptySet()) },
                        role = Role.Checkbox,
                    )
                    uiState.availableConsoles.forEach { console ->
                        SheetChip(
                            label = classicsBadgeLabel(console) ?: console,
                            spokenLabel = console,
                            selected = console in consoles,
                            onClick = { onConsolesChange(if (console in consoles) consoles - console else consoles + console) },
                            role = Role.Checkbox,
                        )
                    }
                }
            }
        }
        HydraDivider(Modifier.padding(top = 12.dp), color = HydraColors.Border)
        val count = uiState.games.size
        HydraButton(
            text = pluralStringResource(R.plurals.library_show_games, count, count),
            onClick = { dismiss {} },
            modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp),
        )
    }
}

@Composable
private fun FavoritesFirstSwitch(checked: Boolean, onToggle: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = checked, role = Role.Switch, onValueChange = { onToggle() }),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.library_favorites_first),
            style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
            color = HydraColors.Muted,
            modifier = Modifier.weight(1f),
        )
        Switch(
            checked = checked,
            onCheckedChange = null,
            colors = SwitchDefaults.colors(
                checkedThumbColor = HydraColors.Background,
                checkedTrackColor = HydraColors.Muted,
                checkedBorderColor = HydraColors.Muted,
                uncheckedThumbColor = HydraColors.Secondary,
                uncheckedTrackColor = HydraColors.SurfaceHigh,
                uncheckedBorderColor = HydraColors.BorderStrong,
            ),
        )
    }
}

private fun LibrarySource.labelRes(): Int = when (this) {
    LibrarySource.Steam -> R.string.library_category_steam
    LibrarySource.Epic -> R.string.library_category_epic
}

private val LibrarySource.icon: ImageVector
    get() = when (this) {
        LibrarySource.Steam -> HydraIcons.SteamLibrary
        LibrarySource.Epic -> HydraIcons.EpicLogo
    }

/** Right-click on a desktop collection: Rename collection, Delete collection. */
@Composable
internal fun CollectionOptionsSheet(
    collection: GameCollection,
    gameCount: Int,
    onRename: () -> Unit,
    onDelete: () -> Unit,
    onDismiss: () -> Unit,
    hasCustomOrder: Boolean = false,
    onReorder: () -> Unit = {},
    onResetOrder: () -> Unit = {},
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Box(
                modifier = Modifier.size(48.dp).clip(RoundedCornerShape(8.dp)).background(HydraColors.SurfaceHigh),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.FolderFilled, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(22.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(
                    collection.name,
                    style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    pluralStringResource(R.plurals.library_collection_games, gameCount, gameCount),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        }
        HydraDivider(Modifier.padding(bottom = 6.dp), color = HydraColors.Border)
        SheetActionItem(
            icon = HydraIcons.Pencil,
            label = stringResource(R.string.library_rename_collection),
            onClick = { dismiss(onRename) },
        )
        if (gameCount > 1) {
            SheetActionItem(
                icon = HydraIcons.GripVertical,
                label = stringResource(R.string.library_reorder_games),
                onClick = { dismiss(onReorder) },
            )
        }
        if (hasCustomOrder) {
            SheetActionItem(
                icon = HydraIcons.Sync,
                label = stringResource(R.string.library_reset_custom_order),
                onClick = { dismiss(onResetOrder) },
            )
        }
        SheetActionItem(
            icon = HydraIcons.Trash,
            label = stringResource(R.string.library_delete_collection),
            onClick = { dismiss(onDelete) },
            destructive = true,
        )
    }
}

@StringRes
internal fun LibrarySort.labelRes(): Int = when (this) {
    LibrarySort.TitleAsc -> R.string.library_sort_title_asc
    LibrarySort.RecentlyPlayed -> R.string.library_sort_recently_played
    LibrarySort.MostPlayed -> R.string.library_sort_most_played
    LibrarySort.Achievements -> R.string.library_sort_achievements
    LibrarySort.TitleDesc -> R.string.library_sort_title_desc
    LibrarySort.Custom -> R.string.library_sort_custom
}

/** The desktop's three view buttons, labelled: compact, grid, large. */
@Composable
private fun ViewModeOptions(selected: LibraryViewMode, onSelect: (LibraryViewMode) -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(44.dp)
            .background(HydraColors.Background, shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(3.dp)
            .selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        LibraryViewMode.entries.forEach { mode ->
            val isSelected = mode == selected
            val content = if (isSelected) HydraColors.Background else HydraColors.Secondary
            val (icon, label) = when (mode) {
                LibraryViewMode.Compact -> HydraIcons.Square to R.string.library_view_compact
                LibraryViewMode.Grid -> HydraIcons.Grid to R.string.library_view_grid
                LibraryViewMode.Large -> HydraIcons.Rows to R.string.library_view_large
            }
            Row(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (isSelected) HydraColors.Muted else Color.Transparent)
                    .selectable(selected = isSelected, role = Role.RadioButton, onClick = { onSelect(mode) }),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
            ) {
                Icon(icon, contentDescription = null, tint = content, modifier = Modifier.size(16.dp))
                Text(
                    stringResource(label),
                    style = MaterialTheme.typography.bodySmall,
                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                    color = content,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
