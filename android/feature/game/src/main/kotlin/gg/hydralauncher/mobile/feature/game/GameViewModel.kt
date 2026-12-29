package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.util.LoadAttempts
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.model.applying
import gg.hydralauncher.mobile.feature.game.navigation.GameRoute
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.updateAndGet
import kotlinx.coroutines.launch

data class GameScreenshotPreview(
    val mine: Boolean,
    val screenshots: List<Screenshot>,
    val showComments: Boolean,
)

sealed interface GameUiState {
    data object Loading : GameUiState
    data object NotFound : GameUiState
    data object AdultContentHidden : GameUiState
    data object Error : GameUiState
    data class Success(
        val details: GameDetails,
        val draft: ReviewDraft,
        val showCloudNote: Boolean = false,
    ) : GameUiState
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class GameViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    private val libraryRepository: LibraryRepository,
    private val networkMonitor: NetworkMonitor,
    private val screenshotsRepository: ScreenshotsRepository,
    private val displayPreferences: DisplayPreferencesRepository,
    cloudRepository: CloudRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<GameRoute>()
    val gameId = route.gameId
    val fromSurprise = route.fromSurprise

    private val prefetchedSuggestion = MutableStateFlow<String?>(null)
    private var suggestionJob: Job? = null

    private val reviewed = MutableStateFlow<Boolean?>(null)
    private val libraryBusy = AtomicBoolean(false)
    val hasReviewed: StateFlow<Boolean?> = reviewed.asStateFlow()
    val reviewPromptDismissedAt: StateFlow<Long> = displayPreferences.preferences
        .map { it.reviewPromptDismissedAt }
        .stateIn(viewModelScope, SharingStarted.Eagerly, displayPreferences.preferences.value.reviewPromptDismissedAt)

    fun loadReviewed(signedIn: Boolean) {
        if (!signedIn) {
            reviewed.value = null
            return
        }
        viewModelScope.launch { catalogueRepository.hasReviewed(gameId)?.let { reviewed.value = it } }
    }

    fun dismissReviewPrompt() = displayPreferences.dismissReviewPrompt(System.currentTimeMillis())

    fun takeSuggestion(onReady: (gameId: String) -> Unit) {
        prefetchedSuggestion.value?.let { return onReady(it) }
        if (suggestionJob?.isActive == true) return
        suggestionJob = viewModelScope.launch {
            val next = pickSuggestion()
            prefetchedSuggestion.value = next
            next?.let(onReady)
        }
    }

    private suspend fun pickSuggestion(): String? {
        repeat(SUGGESTION_ATTEMPTS) {
            catalogueRepository.surpriseGameId()?.takeIf { it != gameId }?.let { return it }
        }
        return null
    }
    private val composer = ReviewComposer()
    private val detailsAttempts = LoadAttempts()

    private val details: Flow<LoadState<GameDetails>> = detailsAttempts.load { catalogueRepository.gameDetails(gameId) }

    val uiState: StateFlow<GameUiState> = combine(details, composer.draft, cloudRepository.confirmedMembership) { details, draft, cloudMember ->
        when (details) {
            LoadState.Loading -> GameUiState.Loading
            is LoadState.Error -> when {
                    details.isAdultContentHidden -> GameUiState.AdultContentHidden
                    details.isNotFound -> GameUiState.NotFound
                    else -> GameUiState.Error
                }
            is LoadState.Success -> GameUiState.Success(
                details = details.data,
                draft = draft,
                showCloudNote = showsCloudNote(details.data.inLibrary, details.data.achievementsTotal, cloudMember),
            )
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, GameUiState.Loading)

    private val _screenshots = MutableStateFlow<GameScreenshotPreview?>(null)
    val screenshots: StateFlow<GameScreenshotPreview?> = _screenshots.asStateFlow()
    private val previewReloads = MutableStateFlow(0)

    init {
        if (fromSurprise) viewModelScope.launch { prefetchedSuggestion.value = pickSuggestion() }
        viewModelScope.launch {
            catalogueRepository.deletedReviews.drop(1).collect {
                if (reviewed.value == true) reviewed.value = catalogueRepository.hasReviewed(gameId)
            }
        }
        viewModelScope.launch { refreshAfterAchievementsReset() }
        viewModelScope.launch {
            combine(screenshotsRepository.features, previewReloads) { features, _ -> features }.collectLatest { features ->
                _screenshots.value = if (features.enabled) loadScreenshotPreview(features.comments) else null
            }
        }
        viewModelScope.launch {
            screenshotsRepository.changes.collect { change ->
                val preview = _screenshots.updateAndGet { preview -> preview?.copy(screenshots = preview.screenshots.applying(change)) }
                if (preview != null && preview.mine && preview.screenshots.isEmpty()) previewReloads.update { it + 1 }
            }
        }
    }

    private suspend fun refreshAfterAchievementsReset() {
        var achievementsUnlocked: Int? = null
        libraryRepository.games.collect { games ->
            val before = achievementsUnlocked
            val now = games.firstOrNull { it.includes(gameId) }?.achievementsUnlocked
            achievementsUnlocked = now
            if (before != null && now != null && now < before && uiState.value is GameUiState.Success) detailsAttempts.refreshQuietly()
        }
    }

    private suspend fun loadScreenshotPreview(showComments: Boolean): GameScreenshotPreview? {
        val mine = attemptPage { screenshotsRepository.myGameScreenshots(gameId, null)?.screenshots }.orEmpty()
        if (mine.isNotEmpty()) return GameScreenshotPreview(mine = true, screenshots = mine.take(SCREENSHOT_PREVIEW_SIZE), showComments = showComments)
        val community = attemptPage { screenshotsRepository.gameScreenshots(gameId, ScreenshotSort.Top, null).screenshots } ?: return null
        return GameScreenshotPreview(mine = false, screenshots = community.take(SCREENSHOT_PREVIEW_SIZE), showComments = showComments)
    }

    private suspend inline fun <T> attemptPage(block: () -> T): T? = try {
        block()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Exception) {
        null
    }

    /** Library edits aren't tried offline: they'd only show and then roll back. */
    val isOffline: Boolean get() = !networkMonitor.isOnline.value

    val unmetered: StateFlow<Boolean> = networkMonitor.unmetered

    fun retry() = detailsAttempts.retry()

    /** With [favorite], also favorites it once it's in, as the heart does for a game not yet added. */
    fun addToLibrary(favorite: Boolean = false) {
        val game = (uiState.value as? GameUiState.Success)?.details?.game ?: return
        libraryAct {
            val result = libraryRepository.addToLibrary(game)
            addResultChannel.send(result)
            if (result != AddResult.Failed && favorite) {
                val entry = libraryRepository.games.first().firstOrNull { it.includes(gameId) }
                if (entry?.isFavorite == false) libraryRepository.toggleFavorite(gameId)
            }
        }
    }

    private val addResultChannel = Channel<AddResult>(Channel.BUFFERED)
    val addResults: Flow<AddResult> = addResultChannel.receiveAsFlow()

    fun toggleFavorite(): Boolean = libraryAct { libraryRepository.toggleFavorite(gameId) }

    fun undoAdd() {
        libraryAct(queue = true) { libraryRepository.removeFromLibrary(gameId) }
    }

    private fun libraryAct(queue: Boolean = false, block: suspend () -> Unit): Boolean {
        if (!libraryBusy.compareAndSet(false, true)) {
            if (queue) queuedLibraryAction = block
            return false
        }
        viewModelScope.launch {
            try {
                block()
                while (true) {
                    val next = queuedLibraryAction ?: break
                    queuedLibraryAction = null
                    next()
                }
            } finally {
                libraryBusy.set(false)
            }
        }
        return true
    }

    private var queuedLibraryAction: (suspend () -> Unit)? = null

    fun openReview(score: Int) = composer.open(score)

    fun setReviewScore(score: Int) = composer.setScore(score)

    fun setReviewText(text: String) = composer.setText(text)

    fun dismissReview() = composer.dismiss()

    fun submitReview() {
        viewModelScope.launch {
            val posted = composer.submit { score, text -> catalogueRepository.submitReview(gameId, score, text) } ?: return@launch
            if (posted) {
                reviewed.value = true
                detailsAttempts.refreshQuietly()
            }
            reviewResultChannel.send(posted)
        }
    }

    private val reviewResultChannel = Channel<Boolean>(Channel.BUFFERED)
    val reviewResults: Flow<Boolean> = reviewResultChannel.receiveAsFlow()

    suspend fun voteReview(review: Review, vote: Vote): Boolean = catalogueRepository.voteReview(gameId, review.id, vote)

    suspend fun deleteReview(review: Review): Boolean = catalogueRepository.deleteReview(gameId, review.id)

    suspend fun reportReview(review: Review, reason: ReviewReportReason, description: String): ReviewReportResult =
        catalogueRepository.reportReview(gameId, review.id, reason, description)

    private companion object {
        const val SUGGESTION_ATTEMPTS = 3
        const val SCREENSHOT_PREVIEW_SIZE = 4
    }
}
