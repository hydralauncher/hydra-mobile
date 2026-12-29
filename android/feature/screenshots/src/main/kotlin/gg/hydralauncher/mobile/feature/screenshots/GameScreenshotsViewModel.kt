package gg.hydralauncher.mobile.feature.screenshots

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotBulkDeleteResult
import gg.hydralauncher.mobile.core.model.ScreenshotChange
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotPage
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.applying
import gg.hydralauncher.mobile.core.ui.ActionCooldown
import gg.hydralauncher.mobile.feature.screenshots.navigation.GameScreenshotsRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class GameScreenshotsTab { Mine, Community }

data class ScreenshotFeed(
    val screenshots: List<Screenshot> = emptyList(),
    val nextCursor: String? = null,
    val loading: Boolean = false,
    val failed: Boolean = false,
    val loaded: Boolean = false,
)

data class GameScreenshotsUiState(
    val title: String,
    val tab: GameScreenshotsTab = GameScreenshotsTab.Community,
    val sort: ScreenshotSort = ScreenshotSort.Recent,
    val hideSpoilers: Boolean = true,
    val community: ScreenshotFeed = ScreenshotFeed(),
    val mine: ScreenshotFeed = ScreenshotFeed(),
    val deletingMine: Boolean = false,
    val adultContentHidden: Boolean = false,
)

@HiltViewModel
class GameScreenshotsViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: ScreenshotsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<GameScreenshotsRoute>()
    private val gameId = route.gameId

    private val _uiState = MutableStateFlow(
        GameScreenshotsUiState(
            title = route.title,
            tab = if (route.mine) GameScreenshotsTab.Mine else GameScreenshotsTab.Community,
        ),
    )
    val uiState: StateFlow<GameScreenshotsUiState> = _uiState.asStateFlow()

    val features: StateFlow<ScreenshotFeatures> = repository.features

    private val likeFailures = Channel<Unit>(Channel.BUFFERED)
    val likeFailed: Flow<Unit> = likeFailures.receiveAsFlow()

    private val deleteResults = Channel<ScreenshotBulkDeleteResult>(Channel.BUFFERED)
    val mineDeleted: Flow<ScreenshotBulkDeleteResult> = deleteResults.receiveAsFlow()

    fun deleteAllMine() {
        if (_uiState.value.deletingMine) return
        _uiState.update { it.copy(deletingMine = true) }
        viewModelScope.launch {
            val result = repository.deleteMyGameScreenshots(gameId)
            if (result is ScreenshotBulkDeleteResult.Deleted) loadMine(reset = true)
            _uiState.update { it.copy(deletingMine = false) }
            deleteResults.send(result)
        }
    }

    private var communityJob: Job? = null
    private var mineJob: Job? = null
    private val liking = ActionCooldown<String>()

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    init {
        if (route.mine) loadMine(reset = true) else loadCommunity(reset = true)
        viewModelScope.launch {
            repository.changes.collect { change -> apply(change) }
        }
    }

    fun selectTab(tab: GameScreenshotsTab) {
        _uiState.update { it.copy(tab = tab) }
        val state = _uiState.value
        when (tab) {
            GameScreenshotsTab.Mine -> if (!state.mine.loaded && !state.mine.loading) loadMine(reset = true)
            GameScreenshotsTab.Community -> if (!state.community.loaded && !state.community.loading) loadCommunity(reset = true)
        }
    }

    fun setSort(sort: ScreenshotSort) {
        if (sort == _uiState.value.sort) return
        _uiState.update { it.copy(sort = sort) }
        loadCommunity(reset = true)
    }

    fun setHideSpoilers(hide: Boolean) = _uiState.update { it.copy(hideSpoilers = hide) }

    fun loadMore() {
        val state = _uiState.value
        when (state.tab) {
            GameScreenshotsTab.Community -> if (!state.community.loading && state.community.nextCursor != null) loadCommunity(reset = false)
            GameScreenshotsTab.Mine -> if (!state.mine.loading && state.mine.nextCursor != null) loadMine(reset = false)
        }
    }

    fun retry() {
        val state = _uiState.value
        when (state.tab) {
            GameScreenshotsTab.Community -> loadCommunity(reset = !state.community.loaded, keepShown = state.community.screenshots.isNotEmpty())
            GameScreenshotsTab.Mine -> loadMine(reset = !state.mine.loaded, keepShown = state.mine.screenshots.isNotEmpty())
        }
    }

    fun pullToRefresh() {
        val community = _uiState.value.tab == GameScreenshotsTab.Community
        val feed = if (community) _uiState.value.community else _uiState.value.mine
        if (refreshingState.value || feed.loading) return
        refreshingState.value = true
        val job = if (community) loadCommunity(reset = true, keepShown = true) else loadMine(reset = true, keepShown = true)
        job.invokeOnCompletion { refreshingState.value = false }
    }

    fun toggleLike(screenshot: Screenshot): Boolean {
        if (!screenshot.isApproved || !liking.start(screenshot.id)) return false
        val liked = !screenshot.likedByMe
        replace(screenshot.copy(likedByMe = liked, likes = (screenshot.likes + if (liked) 1 else -1).coerceAtLeast(0)))
        viewModelScope.launch {
            val result = repository.setLiked(screenshot.owner.id, screenshot.id, liked)
            liking.finish(screenshot.id)
            val latest = find(screenshot.id)
            if (result == null) {
                latest?.let { replace(it.copy(likedByMe = screenshot.likedByMe, likes = screenshot.likes)) }
                likeFailures.send(Unit)
            } else {
                latest?.let { replace(it.copy(likedByMe = result.likedByMe, likes = result.likes ?: it.likes)) }
            }
        }
        return true
    }

    private fun find(id: String): Screenshot? = _uiState.value.let { state ->
        state.community.screenshots.firstOrNull { it.id == id } ?: state.mine.screenshots.firstOrNull { it.id == id }
    }

    private fun loadCommunity(reset: Boolean, keepShown: Boolean = false): Job {
        val state = _uiState.value
        communityJob?.cancel()
        _uiState.update { it.copy(community = it.community.starting(reset && !keepShown)) }
        return viewModelScope.launch {
            val page = fetch { repository.gameScreenshots(gameId, state.sort, if (reset) null else state.community.nextCursor) }
            _uiState.update { it.copy(community = it.community.merge(page, reset)) }
        }.also { communityJob = it }
    }

    private fun loadMine(reset: Boolean, keepShown: Boolean = false): Job {
        val state = _uiState.value
        mineJob?.cancel()
        _uiState.update { it.copy(mine = it.mine.starting(reset && !keepShown)) }
        return viewModelScope.launch {
            val page = fetch { repository.myGameScreenshots(gameId, if (reset) null else state.mine.nextCursor) }
            _uiState.update { it.copy(mine = it.mine.merge(page, reset)) }
        }.also { mineJob = it }
    }

    private fun replace(screenshot: Screenshot) {
        apply(ScreenshotChange.Updated(screenshot))
        repository.publish(screenshot)
    }

    private fun apply(change: ScreenshotChange) = _uiState.update { state ->
        state.copy(
            community = state.community.copy(screenshots = state.community.screenshots.applying(change)),
            mine = state.mine.copy(screenshots = state.mine.screenshots.applying(change)),
        )
    }

    private suspend inline fun fetch(block: () -> ScreenshotPage?): ScreenshotPage? = try {
        block()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (failure: Exception) {
        if (failure.isAdultContentHidden) _uiState.update { it.copy(adultContentHidden = true) }
        null
    }

    private fun ScreenshotFeed.starting(reset: Boolean): ScreenshotFeed =
        if (reset) ScreenshotFeed(loading = true) else copy(loading = true, failed = false)

    private fun ScreenshotFeed.merge(page: ScreenshotPage?, reset: Boolean): ScreenshotFeed = when {
        page == null -> copy(loading = false, failed = true, loaded = loaded && !reset)
        reset -> ScreenshotFeed(page.screenshots, page.nextCursor, loading = false, loaded = true)
        else -> copy(
            screenshots = (screenshots + page.screenshots).distinctBy { it.id },
            nextCursor = page.nextCursor,
            loading = false,
            loaded = true,
        )
    }
}
