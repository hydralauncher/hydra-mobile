package gg.hydralauncher.mobile.feature.library

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SecondaryScrollableTabRow
import androidx.compose.material3.SecondaryTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.TabIndicatorScope
import androidx.compose.material3.TabRowDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.WideLayoutMinWidth
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.HydraTheme
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.HiddenAdultGamesNote
import gg.hydralauncher.mobile.core.ui.LibraryGameCard
import gg.hydralauncher.mobile.core.ui.LibraryGameLargeCard
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.MyAvatarButton
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.SortFilterAction
import gg.hydralauncher.mobile.core.ui.hasClassicCover

/** Bottom sheets the Library tab can show; one at a time. */
private sealed interface LibrarySheet {
    data object SortFilter : LibrarySheet
    data class CollectionOptions(val collectionId: String) : LibrarySheet
    data class ReorderCollection(val collectionId: String) : LibrarySheet
}

/** Dialogs the Library tab can show; one at a time, over any sheet or Properties. */
private sealed interface LibraryDialog {
    data class RenameCollection(val collectionId: String) : LibraryDialog
    data class DeleteCollection(val collectionId: String) : LibraryDialog
    data class ResetCollectionOrder(val collectionId: String) : LibraryDialog
}

@Composable
internal fun LibraryScreen(
    onGameClick: (gameId: String) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onHiddenGamesClick: () -> Unit,
    viewModel: LibraryViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    var sheet by remember { mutableStateOf<LibrarySheet?>(null) }
    var dialog by remember { mutableStateOf<LibraryDialog?>(null) }
    val menu = remember { GameMenuState() }

    fun collectionFor(id: String) = uiState.collections.firstOrNull { it.id == id }

    Box(Modifier.fillMaxSize()) {
        LibraryContent(
            uiState = uiState,
            onQueryChange = viewModel::onQueryChange,
            onSearchSubmit = viewModel::rememberSearch,
            onForgetSearch = viewModel::forgetSearch,
            onClearSearchHistory = viewModel::clearSearchHistory,
            onCategorySelect = viewModel::onCategorySelect,
            onSortFilterClick = { sheet = LibrarySheet.SortFilter },
            onClearFilters = viewModel::clearFilters,
            onGameClick = onGameClick,
            onGameActions = { menu.sheet = GameMenuSheet.Actions(it) },
            onRefresh = viewModel::sync,
            onMyProfileClick = onMyProfileClick,
        )

        GameMenuHost(menu, uiState, viewModel, onOpenGame = onGameClick)
    }

    when (val current = sheet) {
        LibrarySheet.SortFilter -> SortFilterSheet(
            uiState = uiState,
            onSortSelect = viewModel::onSortSelect,
            onFavoritesFirstToggle = viewModel::onFavoritesFirstToggle,
            onViewModeSelect = viewModel::onViewModeSelect,
            onCollectionSelect = viewModel::onCollectionSelect,
            onCollectionOptions = { sheet = LibrarySheet.CollectionOptions(it.id) },
            onCreateCollection = { menu.dialog = GameMenuDialog.CreateCollection(addGameId = null) },
            onConsolesChange = viewModel::onConsolesChange,
            onSourcesChange = viewModel::onSourcesChange,
            onReset = viewModel::resetSortAndFilters,
            onHiddenGames = onHiddenGamesClick,
            onDismiss = { sheet = null },
            onReorder = {
                (uiState.collectionFilter as? CollectionFilter.Custom)?.let { sheet = LibrarySheet.ReorderCollection(it.id) }
            },
        )
        is LibrarySheet.CollectionOptions -> {
            val collection = collectionFor(current.collectionId)
            if (collection == null) {
                LaunchedEffect(current) { sheet = null }
            } else {
                CollectionOptionsSheet(
                    collection = collection,
                    gameCount = uiState.allGames.count { collection.id in it.collectionIds },
                    onRename = { dialog = LibraryDialog.RenameCollection(collection.id) },
                    onDelete = { dialog = LibraryDialog.DeleteCollection(collection.id) },
                    onDismiss = { sheet = null },
                    hasCustomOrder = uiState.allGames.any { collection.id in it.collectionPositions },
                    onReorder = { sheet = LibrarySheet.ReorderCollection(collection.id) },
                    onResetOrder = { dialog = LibraryDialog.ResetCollectionOrder(collection.id) },
                )
            }
        }
        is LibrarySheet.ReorderCollection -> {
            val collection = collectionFor(current.collectionId)
            if (collection == null) {
                LaunchedEffect(current) { sheet = null }
            } else {
                val members = uiState.allGames
                    .filter { collection.id in it.collectionIds }
                    .sortedWith(comparatorFor(LibrarySort.Custom, CollectionFilter.Custom(collection.id, collection.name)))
                CollectionOrderSheet(
                    collectionName = collection.name,
                    games = members,
                    onSave = { ids ->
                        sheet = null
                        viewModel.saveCollectionOrder(collection.id, ids)
                    },
                    onDismiss = { sheet = null },
                )
            }
        }
        null -> Unit
    }

    val dismissDialog = { dialog = null }
    when (val current = dialog) {
        is LibraryDialog.RenameCollection -> collectionFor(current.collectionId)?.let { collection ->
            CollectionNameDialog(
                title = stringResource(R.string.library_rename_collection),
                description = stringResource(R.string.library_rename_collection_description),
                confirmLabel = stringResource(R.string.library_rename_collection),
                busyLabel = stringResource(R.string.library_renaming),
                takenNames = uiState.collections.filter { it.id != collection.id }.map { it.name },
                onSubmit = { name, onResult -> viewModel.renameCollection(collection.id, name, onResult) },
                onDismiss = dismissDialog,
                initialName = collection.name,
            )
        }
        is LibraryDialog.DeleteCollection -> collectionFor(current.collectionId)?.let { collection ->
            ConfirmDialog(
                title = stringResource(R.string.library_delete_collection_title),
                message = stringResource(R.string.library_delete_collection_message, collection.name),
                confirmLabel = stringResource(R.string.library_delete_collection),
                icon = HydraIcons.Trash,
                onConfirm = {
                    dialog = null
                    viewModel.deleteCollection(collection.id)
                },
                onDismiss = dismissDialog,
            )
        }
        is LibraryDialog.ResetCollectionOrder -> ConfirmDialog(
            title = stringResource(R.string.library_reset_custom_order_title),
            message = stringResource(R.string.library_reset_custom_order_message),
            confirmLabel = stringResource(R.string.library_reset_custom_order_confirm),
            icon = HydraIcons.Sync,
            onConfirm = {
                dialog = null
                viewModel.resetCollectionOrder(current.collectionId)
            },
            onDismiss = dismissDialog,
        )
        null -> Unit
    }
}

@Composable
internal fun LibraryContent(
    uiState: LibraryUiState,
    onQueryChange: (String) -> Unit,
    onSearchSubmit: (String) -> Unit,
    onForgetSearch: (String) -> Unit,
    onClearSearchHistory: () -> Unit,
    onCategorySelect: (LibraryCategory) -> Unit,
    onSortFilterClick: () -> Unit,
    onClearFilters: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onGameActions: (gameId: String) -> Unit,
    onRefresh: () -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    modifier: Modifier = Modifier,
) {
    val signedIn = LocalAccountAccess.current.signedIn
    val ready = signedIn && !uiState.isLoading
    // Search opens from the top bar and stays open while it holds a query.
    var searchOpen by rememberSaveable { mutableStateOf(false) }
    val showSearch = ready && (searchOpen || uiState.query.isNotEmpty())
    val closeSearch = {
        searchOpen = false
        onQueryChange("")
    }
    BackHandler(enabled = showSearch, onBack = closeSearch)

    Column(modifier.fillMaxSize()) {
        HydraTopAppBar(
            title = stringResource(R.string.library_title),
            subtitle = if (ready) {
                stringResource(
                    R.string.library_count_and_sort,
                    pluralStringResource(R.plurals.library_game_count, uiState.games.size, uiState.games.size),
                    stringResource(uiState.sort.labelRes()),
                )
            } else {
                null
            },
            actions = {
                if (ready) {
                    if (!showSearch) {
                        HydraTopBarButton(
                            icon = HydraIcons.Search,
                            contentDescription = stringResource(R.string.library_search_placeholder),
                            onClick = { searchOpen = true },
                            tint = HydraColors.Body,
                        )
                    }
                    SortFilterAction(active = uiState.sheetFiltersActive, onClick = onSortFilterClick)
                }
                if (signedIn) {
                    uiState.me?.let { me -> MyAvatarButton(me, stringResource(R.string.library_your_profile), onClick = { onMyProfileClick(me) }) }
                }
            },
        )

        if (!signedIn) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                SignInPrompt(
                    icon = HydraIcons.Library,
                    title = stringResource(R.string.library_sign_in_title),
                    message = stringResource(R.string.library_sign_in_message),
                )
            }
            return@Column
        }

        if (uiState.isLoading) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Body, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
            }
            return@Column
        }

        if (showSearch) {
            LibrarySearch(
                uiState = uiState,
                onQueryChange = onQueryChange,
                onSubmit = onSearchSubmit,
                onForget = onForgetSearch,
                onClearHistory = onClearSearchHistory,
                onSuggestionClick = onGameClick,
                onClose = closeSearch,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp),
            )
        }

        BoxWithConstraints(Modifier.fillMaxSize()) {
            val width = maxWidth
            val compact = uiState.viewMode == LibraryViewMode.Compact
            val gap = if (compact) 10.dp else 12.dp
            val largeCardHeight = if (width >= 900.dp) 300.dp else 188.dp
            // TalkBack can't pull to refresh, so each card offers the sync as an action too.
            val syncAction = listOf(
                CustomAccessibilityAction(stringResource(R.string.library_sync)) {
                    onRefresh()
                    true
                },
            )
            val gridState = rememberLazyGridState()
            ScrollToTopOnTabReselect(gridState)
            var shownCategory by remember { mutableStateOf(uiState.category) }
            LaunchedEffect(uiState.category) {
                if (uiState.category != shownCategory) {
                    shownCategory = uiState.category
                    gridState.scrollToItem(0)
                }
            }
            Column(Modifier.fillMaxSize()) {
                CategoryTabs(
                    selected = uiState.category,
                    onSelect = onCategorySelect,
                    scrollable = width >= WideLayoutMinWidth,
                )
                HydraPullToRefreshBox(
                    isRefreshing = uiState.isSyncing,
                    onRefresh = onRefresh,
                    modifier = Modifier.fillMaxSize(),
                ) {
                    LazyVerticalGrid(
                        state = gridState,
                        // The desktop's column counts for the list's width: 3 compact, 2 grid or 1 large on phones.
                        columns = GridCells.Fixed(libraryColumns(uiState.viewMode, width)),
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 24.dp),
                        horizontalArrangement = Arrangement.spacedBy(gap),
                        verticalArrangement = Arrangement.spacedBy(gap),
                    ) {
                        if (uiState.games.isEmpty()) {
                            fullWidthItem("empty") { LibraryEmptyState(uiState, onClearFilters) }
                        } else {
                            items(uiState.games, key = { it.game.id }) { entry ->
                                val cardModifier = Modifier.animateItem(fadeInSpec = null, fadeOutSpec = null).semantics { customActions = syncAction }
                                if (uiState.viewMode == LibraryViewMode.Large) {
                                    LibraryGameLargeCard(
                                        entry = entry,
                                        onClick = { onGameClick(entry.game.id) },
                                        onLongClick = { onGameActions(entry.game.id) },
                                        height = largeCardHeight,
                                        modifier = cardModifier,
                                    )
                                } else {
                                    LibraryGameCard(
                                        entry = entry,
                                        onClick = { onGameClick(entry.game.id) },
                                        onLongClick = { onGameActions(entry.game.id) },
                                        modifier = cardModifier,
                                    )
                                }
                            }
                        }
                        if (uiState.hiddenAdultGames > 0) {
                            fullWidthItem("hidden-adult-games") { HiddenAdultGamesNote(uiState.hiddenAdultGames) }
                        }
                    }
                }
            }
        }
    }
}

/** The desktop's empty states: no games, no favorites, an empty collection, or nothing matching. */
@Composable
private fun LibraryEmptyState(uiState: LibraryUiState, onClearFilters: () -> Unit) {
    val filter = uiState.collectionFilter
    val (icon, title, message) = when {
        uiState.allGames.isEmpty() ->
            Triple(HydraIcons.Library, R.string.library_empty_library_title, R.string.library_empty_library_message)
        filter == CollectionFilter.Favorites && uiState.allGames.none { it.isFavorite } ->
            Triple(HydraIcons.Heart, R.string.library_no_favorites_title, R.string.library_no_favorites_message)
        filter is CollectionFilter.Custom && uiState.allGames.none { filter.id in it.collectionIds } ->
            Triple(HydraIcons.Folder, R.string.library_empty_collection_title, R.string.library_empty_collection_message)
        else -> Triple(HydraIcons.Search, R.string.library_no_results_title, R.string.library_no_results_message)
    }
    val showClear = icon == HydraIcons.Search && uiState.hasActiveFilters
    EmptyState(
        icon = icon,
        title = stringResource(title),
        message = stringResource(message),
        action = if (showClear) {
            {
                HydraButton(
                    text = stringResource(R.string.library_clear_filters),
                    onClick = onClearFilters,
                    style = HydraButtonStyle.Outline,
                    height = 44.dp,
                )
            }
        } else {
            null
        },
    )
}

private fun LazyGridScope.fullWidthItem(
    key: String,
    content: @Composable () -> Unit,
) {
    item(key = key, span = { GridItemSpan(maxLineSpan) }) { content() }
}

/**
 * The desktop's library search: fuzzy title match, up to 3 recent searches and, from 2
 * characters, up to 3 of your games as suggestions while the field has focus. [onClose]
 * clears the query and folds the field back into the top bar's search button.
 */
@Composable
private fun LibrarySearch(
    uiState: LibraryUiState,
    onQueryChange: (String) -> Unit,
    onSubmit: (String) -> Unit,
    onForget: (String) -> Unit,
    onClearHistory: () -> Unit,
    onSuggestionClick: (gameId: String) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var focused by remember { mutableStateOf(false) }
    val focusManager = LocalFocusManager.current
    val focusRequester = remember { FocusRequester() }
    val suggestions = uiState.searchSuggestions()

    // Opened from the top bar: straight to the keyboard. Restored with a query: leave it shut.
    val openedEmpty = remember { uiState.query.isEmpty() }
    LaunchedEffect(Unit) {
        if (openedEmpty) focusRequester.requestFocus()
    }

    fun submit(text: String) {
        onQueryChange(text)
        onSubmit(text)
        focusManager.clearFocus()
    }

    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(contentAlignment = Alignment.CenterEnd) {
            HydraSearchField(
                value = uiState.query,
                onValueChange = { onQueryChange(it.take(SearchMaxLength)) },
                placeholder = stringResource(R.string.library_search_placeholder),
                onSearch = ::submit,
                modifier = Modifier
                    .focusRequester(focusRequester)
                    .onFocusChanged { focused = it.isFocused },
            )
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.library_close_search),
                onClick = {
                    focusManager.clearFocus()
                    onClose()
                },
                style = HydraIconButtonStyle.Plain,
                size = 40.dp,
                iconSize = 18.dp,
                tint = HydraColors.Secondary,
                modifier = Modifier.padding(end = 4.dp),
            )
        }
        if (focused && !suggestions.isEmpty) {
            val shape = RoundedCornerShape(8.dp)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(HydraColors.SurfaceHigh, shape)
                    .border(1.dp, HydraColors.BorderStrong, shape)
                    .padding(vertical = 6.dp),
            ) {
                if (suggestions.recents.isNotEmpty()) {
                    Row(Modifier.padding(start = 14.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Overline(stringResource(R.string.library_recent_searches), Modifier.weight(1f))
                        HydraTextButton(text = stringResource(R.string.library_clear), onClick = onClearHistory)
                    }
                    suggestions.recents.forEach { recent ->
                        Row(
                            modifier = Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { submit(recent) }.padding(start = 14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Icon(HydraIcons.History, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
                            Text(recent, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body, modifier = Modifier.weight(1f))
                            HydraIconButton(
                                icon = HydraIcons.Close,
                                contentDescription = stringResource(R.string.library_remove_from_history),
                                onClick = { onForget(recent) },
                                style = HydraIconButtonStyle.Plain,
                                size = 40.dp,
                                iconSize = 16.dp,
                                tint = HydraColors.Placeholder,
                            )
                        }
                    }
                }
                if (suggestions.games.isNotEmpty()) {
                    Overline(stringResource(R.string.library_suggestions), Modifier.padding(start = 14.dp, top = 8.dp, bottom = 4.dp))
                    suggestions.games.forEach { entry ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    onSubmit(uiState.query)
                                    focusManager.clearFocus()
                                    onSuggestionClick(entry.game.id)
                                }
                                .padding(horizontal = 14.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            GameCover(url = entry.game.coverUrl, width = 26.dp, cornerRadius = 3.dp, classic = entry.hasClassicCover)
                            Text(
                                entry.game.title,
                                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }
}

/**
 * The desktop's category switch (All, PC, Steam, Epic, Classics) as tabs. Fixed on phones;
 * from [WideLayoutMinWidth] they keep their natural widths from the start edge.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CategoryTabs(selected: LibraryCategory, onSelect: (LibraryCategory) -> Unit, scrollable: Boolean) {
    val index = LibraryCategory.entries.indexOf(selected)
    val haptics = rememberHydraHaptics()
    val indicator: @Composable TabIndicatorScope.() -> Unit = {
        TabRowDefaults.SecondaryIndicator(
            modifier = Modifier.tabIndicatorOffset(index, matchContentSize = false),
            color = HydraColors.Muted,
        )
    }
    val divider = @Composable { HydraDivider(color = HydraColors.Border) }
    val tabs = @Composable {
        LibraryCategory.entries.forEach { category ->
            val isSelected = category == selected
            Tab(
                selected = isSelected,
                onClick = {
                    haptics.tap()
                    onSelect(category)
                },
                modifier = Modifier.height(48.dp),
                selectedContentColor = HydraColors.Muted,
                unselectedContentColor = HydraColors.Secondary,
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = if (scrollable) 16.dp else 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (category == LibraryCategory.Classics) {
                        ClassicsIcon(Modifier.size(16.dp))
                    } else {
                        Icon(category.icon, contentDescription = null, modifier = Modifier.size(16.dp))
                    }
                    Text(
                        stringResource(category.labelRes()),
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
    if (scrollable) {
        SecondaryScrollableTabRow(
            selectedTabIndex = index,
            containerColor = HydraColors.Background,
            contentColor = HydraColors.Muted,
            edgePadding = 16.dp,
            indicator = indicator,
            divider = divider,
            tabs = tabs,
        )
    } else {
        SecondaryTabRow(
            selectedTabIndex = index,
            containerColor = HydraColors.Background,
            contentColor = HydraColors.Muted,
            indicator = indicator,
            divider = divider,
            tabs = tabs,
        )
    }
}

private val LibraryCategory.icon: ImageVector
    get() = when (this) {
        LibraryCategory.All -> HydraIcons.Layers
        LibraryCategory.Pc -> HydraIcons.Monitor
        LibraryCategory.Classics -> HydraIcons.Gamepad
    }

@Composable
private fun ClassicsIcon(modifier: Modifier = Modifier) {
    Icon(
        HydraIcons.Gamepad,
        contentDescription = null,
        modifier = modifier
            .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
            .drawWithContent {
                drawContent()
                drawRect(ClassicsIconGradient, blendMode = BlendMode.SrcAtop)
            },
    )
}

private val ClassicsIconGradient = Brush.linearGradient(
    0f to Color(0xFFF8C802),
    0.25f to Color(0xFFFC5812),
    0.5f to Color(0xFFFB0026),
    0.75f to Color(0xFFC80078),
    1f to Color(0xFF7300A4),
)

private fun LibraryCategory.labelRes(): Int = when (this) {
    LibraryCategory.All -> R.string.library_category_all
    LibraryCategory.Pc -> R.string.library_category_pc
    LibraryCategory.Classics -> R.string.library_category_classics
}

/** The desktop header search's limit. */
private const val SearchMaxLength = 255

@Preview(showBackground = true, backgroundColor = 0xFF151515, widthDp = 412, heightDp = 915)
@Composable
private fun LibraryContentPreview() {
    fun game(id: Int, title: String) = Game(id = "steam:$id", title = title, coverUrl = "")
    val games = listOf(
        LibraryGame(game(1, "Elden Ring"), 1080, null, 21, 42, true, emptySet(), hasSteamImport = true),
        LibraryGame(game(2, "Kingdom Come: Deliverance II"), 90, null, 10, 67, false, emptySet(), hasManuallyUpdatedPlaytime = true),
    )
    HydraTheme {
        LibraryContent(
            uiState = LibraryUiState(
                isLoading = false,
                me = UserSummary("me", "nightowl", null, isCloudSubscriber = true),
                games = games,
                allGames = games,
            ),
            onQueryChange = {},
            onSearchSubmit = {},
            onForgetSearch = {},
            onClearSearchHistory = {},
            onCategorySelect = {},
            onSortFilterClick = {},
            onClearFilters = {},
            onGameClick = {},
            onGameActions = {},
            onRefresh = {},
            onMyProfileClick = {},
        )
    }
}
