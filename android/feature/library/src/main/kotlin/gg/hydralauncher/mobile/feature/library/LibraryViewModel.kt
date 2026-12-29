package gg.hydralauncher.mobile.feature.library

import androidx.annotation.StringRes
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.LibrarySearchHistoryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.PendingRemoval
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.CollectionResult
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

data class LibraryUiState(
    val isLoading: Boolean = true,
    val me: UserSummary? = null,
    val query: String = "",
    val category: LibraryCategory = LibraryCategory.All,
    val consoles: Set<String> = emptySet(),
    val sources: Set<LibrarySource> = emptySet(),
    /** Consoles the classics in the library run on, A–Z. */
    val availableConsoles: List<String> = emptyList(),
    val sort: LibrarySort = LibrarySort.TitleAsc,
    val favoritesFirst: Boolean = true,
    val collectionFilter: CollectionFilter = CollectionFilter.All,
    val viewMode: LibraryViewMode = LibraryViewMode.Compact,
    /** Filtered and sorted games shown in the grid. */
    val games: List<LibraryGame> = emptyList(),
    /** Every library game, used by sheets and collection counts. */
    val allGames: List<LibraryGame> = emptyList(),
    val collections: List<GameCollection> = emptyList(),
    val recentSearches: List<String> = emptyList(),
    val isSyncing: Boolean = false,
    val hiddenAdultGames: Int = 0,
) {
    val hasActiveFilters: Boolean
        get() = query.isNotBlank() || category != LibraryCategory.All || consoles.isNotEmpty() || sources.isNotEmpty() ||
            collectionFilter != CollectionFilter.All

    val showConsoles: Boolean
        get() = availableConsoles.isNotEmpty() && category.showsConsoles

    val showSources: Boolean
        get() = category.showsSources

    /** A collection or console narrows the grid; the Sort & filter button shows a dot. */
    val sheetFiltersActive: Boolean
        get() = collectionFilter != CollectionFilter.All || consoles.isNotEmpty() || sources.isNotEmpty()
}

/** A snackbar line; [arg] fills a `%1$s` in [text]. */
data class LibraryMessage(@StringRes val text: Int, val arg: String? = null)

private data class SavedFilters(
    val query: String,
    val category: LibraryCategory,
    val consoles: Set<String>,
    val sources: Set<LibrarySource>,
    val sort: LibrarySort,
    val collectionKey: String,
    val viewMode: LibraryViewMode,
)

@HiltViewModel
class LibraryViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    private val libraryRepository: LibraryRepository,
    private val searchHistory: LibrarySearchHistoryRepository,
    profileRepository: ProfileRepository,
    private val networkMonitor: NetworkMonitor,
    private val displayPreferences: DisplayPreferencesRepository,
) : ViewModel() {

    private val syncing = MutableStateFlow(false)
    private val messageChannel = Channel<LibraryMessage>(Channel.BUFFERED)

    val messages: Flow<LibraryMessage> = messageChannel.receiveAsFlow()

    private val savedFilters: Flow<SavedFilters> = combine(
        savedStateHandle.getStateFlow(KEY_QUERY, ""),
        savedStateHandle.getStateFlow(KEY_CATEGORY, LibraryCategory.All.name),
        savedStateHandle.getStateFlow(KEY_CONSOLES, ArrayList<String>()),
        savedStateHandle.getStateFlow(KEY_SORT, displayPreferences.preferences.value.librarySort ?: LibrarySort.TitleAsc.name),
        combine(
            savedStateHandle.getStateFlow(KEY_COLLECTION, COLLECTION_ALL),
            savedStateHandle.getStateFlow(KEY_VIEW, displayPreferences.preferences.value.libraryView ?: LibraryViewMode.Compact.name),
            savedStateHandle.getStateFlow(KEY_SOURCES, ArrayList<String>()),
        ) { collection, view, sources -> Triple(collection, view, sources) },
    ) { query, category, consoles, sort, (collection, view, sources) ->
        SavedFilters(
            query = query,
            category = LibraryCategory.entries.firstOrNull { it.name == category } ?: LibraryCategory.All,
            consoles = consoles.toSet(),
            sources = LibrarySource.entries.filterTo(mutableSetOf()) { it.name in sources },
            sort = LibrarySort.entries.firstOrNull { it.name == sort } ?: LibrarySort.TitleAsc,
            collectionKey = collection,
            viewMode = LibraryViewMode.entries.firstOrNull { it.name == view } ?: LibraryViewMode.Compact,
        )
    }

    private val account = combine(
        profileRepository.me.map { it.user },
        searchHistory.recentSearches,
        syncing,
        displayPreferences.preferences.map { it.libraryFavoritesFirst }.distinctUntilChanged(),
    ) { me, recent, isSyncing, favoritesFirst ->
        LibraryAccount(me, recent, isSyncing, favoritesFirst)
    }

    val uiState: StateFlow<LibraryUiState> = combine(
        libraryRepository.games,
        libraryRepository.collections,
        savedFilters,
        account,
        libraryRepository.hiddenAdultGames,
    ) { games, collections, saved, (me, recent, isSyncing, favoritesFirst), hiddenAdultGames ->
        val collection = resolveCollection(saved.collectionKey, collections)
        val sort = saved.sort.takeUnless { it == LibrarySort.Custom && collection !is CollectionFilter.Custom } ?: LibrarySort.TitleAsc
        val availableConsoles = games.consoles()
        val consoles = saved.consoles.intersect(availableConsoles.toSet())
        val sources = saved.sources
        val filters = LibraryFilters(
            query = saved.query,
            category = saved.category,
            consoles = consoles,
            sources = sources,
            collection = collection,
            sort = sort,
            favoritesFirst = favoritesFirst && sort != LibrarySort.Custom,
        )
        LibraryUiState(
            isLoading = false,
            me = me,
            query = saved.query,
            category = saved.category,
            consoles = consoles,
            sources = sources,
            availableConsoles = availableConsoles,
            sort = sort,
            favoritesFirst = favoritesFirst,
            collectionFilter = collection,
            viewMode = saved.viewMode,
            games = games.filterAndSort(filters),
            allGames = games,
            collections = collections,
            recentSearches = recent,
            isSyncing = isSyncing,
            hiddenAdultGames = hiddenAdultGames,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), LibraryUiState())

    fun onQueryChange(query: String) {
        savedStateHandle[KEY_QUERY] = query
    }

    /** Remembers a search once it's submitted or a suggestion is picked. */
    fun rememberSearch(query: String) {
        viewModelScope.launch { searchHistory.add(query) }
    }

    fun forgetSearch(query: String) {
        viewModelScope.launch { searchHistory.remove(query) }
    }

    fun clearSearchHistory() {
        viewModelScope.launch { searchHistory.clear() }
    }

    fun onCategorySelect(category: LibraryCategory) {
        savedStateHandle[KEY_CATEGORY] = category.name
        if (!category.showsConsoles) savedStateHandle[KEY_CONSOLES] = ArrayList<String>()
        if (!category.showsSources) savedStateHandle[KEY_SOURCES] = ArrayList<String>()
    }

    fun onSourcesChange(sources: Set<LibrarySource>) {
        savedStateHandle[KEY_SOURCES] = ArrayList(sources.map { it.name })
    }

    fun onConsolesChange(consoles: Set<String>) {
        savedStateHandle[KEY_CONSOLES] = ArrayList(consoles)
    }

    fun onSortSelect(sort: LibrarySort) {
        savedStateHandle[KEY_SORT] = sort.name
        if (sort != LibrarySort.Custom) displayPreferences.setLibrarySort(sort.name)
    }

    fun onFavoritesFirstToggle() {
        displayPreferences.setLibraryFavoritesFirst(!displayPreferences.preferences.value.libraryFavoritesFirst)
    }

    fun onCollectionSelect(filter: CollectionFilter) {
        savedStateHandle[KEY_COLLECTION] = when (filter) {
            CollectionFilter.All -> COLLECTION_ALL
            CollectionFilter.Favorites -> COLLECTION_FAVORITES
            is CollectionFilter.Custom -> filter.id
        }
    }

    fun onViewModeSelect(mode: LibraryViewMode) {
        savedStateHandle[KEY_VIEW] = mode.name
        displayPreferences.setLibraryView(mode.name)
    }

    /** The Sort & filter sheet's Reset. The view mode is a display preference, so it stays. */
    fun resetSortAndFilters() {
        savedStateHandle[KEY_SORT] = LibrarySort.TitleAsc.name
        displayPreferences.setLibrarySort(LibrarySort.TitleAsc.name)
        displayPreferences.setLibraryFavoritesFirst(true)
        savedStateHandle[KEY_COLLECTION] = COLLECTION_ALL
        savedStateHandle[KEY_CONSOLES] = ArrayList<String>()
        savedStateHandle[KEY_SOURCES] = ArrayList<String>()
    }

    fun clearFilters() {
        savedStateHandle[KEY_QUERY] = ""
        savedStateHandle[KEY_CATEGORY] = LibraryCategory.All.name
        savedStateHandle[KEY_CONSOLES] = ArrayList<String>()
        savedStateHandle[KEY_SOURCES] = ArrayList<String>()
        savedStateHandle[KEY_COLLECTION] = COLLECTION_ALL
    }

    fun sync() {
        if (syncing.value) return
        viewModelScope.launch {
            if (isOffline()) {
                messageChannel.send(LibraryMessage(R.string.library_offline))
                return@launch
            }
            syncing.value = true
            val synced = try {
                libraryRepository.sync()
            } finally {
                syncing.value = false
            }
            messageChannel.send(LibraryMessage(if (synced) R.string.library_synced else R.string.library_sync_failed))
        }
    }

    fun toggleFavorite(gameId: String) {
        val wasFavorite = gameFor(gameId)?.isFavorite ?: return
        launchEdit(
            ok = if (wasFavorite) R.string.library_favorite_removed else R.string.library_favorite_added,
            failed = R.string.library_favorite_failed,
            edit = EditKey(gameId, "favorite"),
        ) { libraryRepository.toggleFavorite(gameId) }
    }

    fun toggleCollection(gameId: String, collectionId: String) {
        if (gameFor(gameId) == null) return
        launchEdit(
            ok = R.string.library_collection_updated,
            failed = R.string.library_collection_update_failed,
            edit = EditKey(gameId, "collection:$collectionId"),
        ) {
            val current = gameFor(gameId)?.collectionIds ?: return@launchEdit false
            val next = if (collectionId in current) current - collectionId else current + collectionId
            libraryRepository.setCollections(gameId, next)
        }
    }

    fun togglePin(gameId: String) {
        val pinned = gameFor(gameId)?.isPinned ?: return
        launchEdit(
            ok = if (pinned) R.string.library_pin_removed else R.string.library_pin_added,
            failed = R.string.library_pin_failed,
            edit = EditKey(gameId, "pin"),
        ) { libraryRepository.setPinned(gameId, !pinned) }
    }

    /**
     * Creates a collection; [addGameId], when set, goes straight into it. [onResult] gets the
     * outcome so the dialog can show "name in use" inline; the rest become snackbars.
     */
    fun createCollection(name: String, addGameId: String?, onResult: (CollectionResult) -> Unit) {
        viewModelScope.launch {
            if (isOffline()) {
                onResult(CollectionResult.Failed)
                messageChannel.send(LibraryMessage(R.string.library_offline))
                return@launch
            }
            val result = libraryRepository.createCollection(name)
            onResult(result)
            when (result) {
                is CollectionResult.Saved -> {
                    if (addGameId != null) {
                        val game = gameFor(addGameId)
                        if (game != null) {
                            withContext(NonCancellable) {
                                libraryRepository.setCollections(addGameId, game.collectionIds + result.collection.id)
                            }
                        }
                    }
                    messageChannel.send(LibraryMessage(R.string.library_collection_created))
                }
                CollectionResult.LimitReached -> messageChannel.send(LibraryMessage(R.string.library_collection_limit_reached))
                CollectionResult.Failed -> messageChannel.send(LibraryMessage(R.string.library_collection_create_failed))
                CollectionResult.NameInUse -> Unit
            }
        }
    }

    fun renameCollection(collectionId: String, name: String, onResult: (CollectionResult) -> Unit) {
        viewModelScope.launch {
            if (isOffline()) {
                onResult(CollectionResult.Failed)
                messageChannel.send(LibraryMessage(R.string.library_offline))
                return@launch
            }
            val result = libraryRepository.renameCollection(collectionId, name)
            onResult(result)
            when (result) {
                is CollectionResult.Saved -> messageChannel.send(LibraryMessage(R.string.library_collection_renamed))
                CollectionResult.NameInUse -> Unit
                else -> messageChannel.send(LibraryMessage(R.string.library_collection_rename_failed))
            }
        }
    }

    fun deleteCollection(collectionId: String) {
        launchEdit(ok = R.string.library_collection_deleted, failed = R.string.library_collection_delete_failed) {
            libraryRepository.deleteCollection(collectionId)
        }
    }

    fun saveCollectionOrder(collectionId: String, gameIds: List<String>) {
        if ((uiState.value.collectionFilter as? CollectionFilter.Custom)?.id == collectionId) onSortSelect(LibrarySort.Custom)
        launchEdit(ok = R.string.library_custom_order_saved, failed = R.string.library_custom_order_save_failed) {
            libraryRepository.setCollectionOrder(collectionId, gameIds)
        }
    }

    fun resetCollectionOrder(collectionId: String) {
        launchEdit(ok = R.string.library_custom_order_reset, failed = R.string.library_custom_order_save_failed) {
            libraryRepository.setCollectionOrder(collectionId, emptyList())
        }
    }

    fun updatePlaytime(gameId: String, hydraMinutes: Int) {
        launchEdit(ok = R.string.library_playtime_updated, failed = R.string.library_playtime_update_failed) {
            libraryRepository.updatePlaytime(gameId, hydraMinutes)
        }
    }

    fun resetPlaytime(gameId: String) {
        launchEdit(ok = R.string.library_playtime_reset, failed = R.string.library_playtime_reset_failed) {
            libraryRepository.resetPlaytime(gameId)
        }
    }

    fun resetAchievements(gameId: String) {
        launchEdit(ok = R.string.library_achievements_reset, failed = R.string.library_achievements_reset_failed) {
            libraryRepository.resetAchievements(gameId)
        }
    }

    fun requestRemove(gameId: String): PendingRemoval? = libraryRepository.beginRemove(gameId)

    fun commitRemove(pending: PendingRemoval) {
        if (isOffline()) {
            pending.undo()
            messageChannel.trySend(LibraryMessage(R.string.library_offline))
            return
        }
        val removal = pending.commit()
        viewModelScope.launch {
            if (!removal.await()) messageChannel.send(LibraryMessage(R.string.library_remove_failed))
        }
    }

    private fun gameFor(gameId: String): LibraryGame? = uiState.value.allGames.firstOrNull { it.game.id == gameId }

    fun toggleHiddenFromOthers(gameId: String) {
        val hidden = gameFor(gameId)?.isHiddenFromOthers ?: return
        launchEdit(
            ok = if (hidden) R.string.library_shown_to_others else R.string.library_hidden_from_others,
            failed = R.string.library_hide_failed,
            edit = EditKey(gameId, "hide-from-others"),
        ) { libraryRepository.setHiddenFromOthers(gameId, !hidden) }
    }

    fun moveToHiddenGames(gameId: String) {
        launchEdit(ok = R.string.library_moved_to_hidden, failed = R.string.library_hide_failed, edit = EditKey(gameId, "move-to-hidden")) {
            libraryRepository.moveToHiddenGames(gameId)
        }
    }

    /** Offline, edits aren't tried: they'd only show and then roll back. */
    private fun launchEdit(@StringRes ok: Int, @StringRes failed: Int, edit: EditKey? = null, change: suspend () -> Boolean) {
        if (edit != null && !runningEdits.add(edit)) return
        viewModelScope.launch {
            try {
                val text = when {
                    isOffline() -> R.string.library_offline
                    withContext(NonCancellable) {
                        edit?.let { gameLocks.getOrPut(it.gameId) { Mutex() }.withLock { change() } } ?: change()
                    } -> ok
                    else -> failed
                }
                messageChannel.send(LibraryMessage(text))
            } finally {
                if (edit != null) runningEdits.remove(edit)
            }
        }
    }

    private data class EditKey(val gameId: String, val action: String)

    private val runningEdits = mutableSetOf<EditKey>()
    private val gameLocks = mutableMapOf<String, Mutex>()

    private fun isOffline(): Boolean = !networkMonitor.isOnline.value

    /** A collection that no longer exists (deleted elsewhere) falls back to all games. */
    private fun resolveCollection(key: String, collections: List<GameCollection>): CollectionFilter = when (key) {
        COLLECTION_ALL -> CollectionFilter.All
        COLLECTION_FAVORITES -> CollectionFilter.Favorites
        else -> collections.firstOrNull { it.id == key }
            ?.let { CollectionFilter.Custom(it.id, it.name) }
            ?: CollectionFilter.All
    }

    private companion object {
        const val KEY_QUERY = "library_query"
        const val KEY_CATEGORY = "library_category"
        const val KEY_CONSOLES = "library_consoles"
        const val KEY_SOURCES = "library_sources"
        const val KEY_SORT = "library_sort"
        const val KEY_COLLECTION = "library_collection"
        const val KEY_VIEW = "library_view"
        const val COLLECTION_ALL = "all"
        const val COLLECTION_FAVORITES = "favorites"
    }
}

private data class LibraryAccount(
    val me: UserSummary?,
    val recent: List<String>,
    val isSyncing: Boolean,
    val favoritesFirst: Boolean,
)
