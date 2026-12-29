package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.RecompilationsRepository
import gg.hydralauncher.mobile.core.data.util.LoadAttempts
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.feature.game.navigation.ReviewsRoute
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
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class FeedStatus { Idle, Loading, Error }

/** Reviews loaded so far for one sort; [nextSkip] is null once every page is in. */
data class ReviewFeed(
    val sort: ReviewSort,
    val reviews: List<Review> = emptyList(),
    val totalCount: Int? = null,
    val nextSkip: Int? = 0,
    val status: FeedStatus = FeedStatus.Loading,
)

sealed interface ReviewsUiState {
    data object Loading : ReviewsUiState
    data object NotFound : ReviewsUiState
    data object AdultContentHidden : ReviewsUiState
    data object Error : ReviewsUiState
    data class Success(
        val game: Game,
        val summary: ReviewSummary,
        val feed: ReviewFeed,
        val draft: ReviewDraft,
        val recompilationName: String? = null,
        val playtimeMinutes: Int = 0,
        val hasReviewed: Boolean? = null,
    ) : ReviewsUiState
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class ReviewsViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    private val recompilationsRepository: RecompilationsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<ReviewsRoute>()
    val gameId = route.gameId
    private val slug = route.recompilationSlug
    private val portSummary = MutableStateFlow<ReviewSummary?>(null)
    private val reviewed = MutableStateFlow<Boolean?>(null)
    private val composer = ReviewComposer()
    private val detailsAttempts = LoadAttempts()
    private val feed = MutableStateFlow(ReviewFeed(ReviewSort.MostVoted))
    private var pageJob: Job? = null

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    private val details = detailsAttempts.load { catalogueRepository.gameDetails(gameId) }

    val uiState: StateFlow<ReviewsUiState> = combine(
        details,
        feed,
        composer.draft,
        combine(catalogueRepository.reviewUpdates, portSummary, reviewed, ::Triple),
    ) { details, feed, draft, (updated, port, hasReviewed) ->
        when (details) {
            LoadState.Loading -> ReviewsUiState.Loading
            is LoadState.Error -> when {
                    details.isAdultContentHidden -> ReviewsUiState.AdultContentHidden
                    details.isNotFound -> ReviewsUiState.NotFound
                    else -> ReviewsUiState.Error
                }
            is LoadState.Success -> {
                val summary = if (slug == null) details.data.reviewSummary else port ?: ReviewSummary(average = null, count = 0)
                ReviewsUiState.Success(
                    game = details.data.game,
                    // The stats count lags behind new reviews; the feed's total is live.
                    summary = feed.totalCount?.let { summary.copy(count = maxOf(summary.count, it)) } ?: summary,
                    // Votes and replies from a thread show here too.
                    feed = if (updated.isEmpty()) feed else feed.copy(reviews = feed.reviews.map { updated[it.id] ?: it }),
                    draft = draft,
                    recompilationName = route.recompilationName,
                    playtimeMinutes = details.data.playtimeMinutes,
                    hasReviewed = hasReviewed,
                )
            }
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, ReviewsUiState.Loading)

    suspend fun voteReview(review: Review, vote: Vote): Boolean = catalogueRepository.voteReview(gameId, review.id, vote)

    suspend fun deleteReview(review: Review): Boolean = catalogueRepository.deleteReview(gameId, review.id)

    suspend fun reportReview(review: Review, reason: ReviewReportReason, description: String): ReviewReportResult =
        catalogueRepository.reportReview(gameId, review.id, reason, description)

    init {
        viewModelScope.launch {
            catalogueRepository.deletedReviews.collect { removed ->
                feed.update { current ->
                    val gone = current.reviews.count { it.id in removed }
                    if (gone == 0) {
                        current
                    } else {
                        current.copy(
                            reviews = current.reviews.filterNot { it.id in removed },
                            totalCount = current.totalCount?.minus(gone)?.coerceAtLeast(0),
                            nextSkip = current.nextSkip?.minus(gone)?.coerceAtLeast(0),
                        )
                    }
                }
            }
        }
        viewModelScope.launch {
            catalogueRepository.deletedReviews.drop(1).collect {
                if (reviewed.value == true) reviewed.value = catalogueRepository.hasReviewed(gameId, slug)
            }
        }
        loadNextPage()
        if (slug != null) loadPortSummary(slug)
    }

    fun loadReviewed(signedIn: Boolean) {
        if (!signedIn) {
            reviewed.value = null
            return
        }
        viewModelScope.launch { catalogueRepository.hasReviewed(gameId, slug)?.let { reviewed.value = it } }
    }

    private fun loadPortSummary(slug: String) {
        viewModelScope.launch {
            val details = try {
                recompilationsRepository.details(gameId.substringAfter(':'), slug)
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                return@launch
            }
            portSummary.value = ReviewSummary(average = details.averageScore, count = details.reviewCount)
        }
    }

    fun retry() {
        detailsAttempts.retry()
        if (feed.value.status == FeedStatus.Error) loadNextPage()
    }

    fun setSort(sort: ReviewSort) {
        if (sort == feed.value.sort) return
        pageJob?.cancel()
        feed.value = ReviewFeed(sort)
        loadNextPage()
    }

    /** Called as the list nears its end; ignored while a page is in flight or after the last one. */
    fun loadMore() {
        val current = feed.value
        if (current.status != FeedStatus.Idle || current.nextSkip == null) return
        loadNextPage()
    }

    fun pullToRefresh() {
        if (refreshingState.value || feed.value.status == FeedStatus.Loading) return
        refreshingState.value = true
        detailsAttempts.refreshQuietly()
        slug?.let(::loadPortSummary)
        if (reviewed.value != null) viewModelScope.launch { catalogueRepository.hasReviewed(gameId, slug)?.let { reviewed.value = it } }
        feed.update { it.copy(nextSkip = 0) }
        loadNextPage()
        pageJob?.invokeOnCompletion {
            refreshingState.value = false
            if (feed.value.status == FeedStatus.Error) refreshFailureChannel.trySend(Unit)
        }
    }

    fun retryPage() {
        if (feed.value.status == FeedStatus.Error) loadNextPage()
    }

    private fun loadNextPage() {
        val current = feed.value
        val skip = current.nextSkip ?: return
        feed.update { it.copy(status = FeedStatus.Loading) }
        pageJob = viewModelScope.launch {
            val page = try {
                catalogueRepository.reviewPage(gameId, current.sort, skip, recompilationSlug = slug)
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                feed.update { if (it.sort == current.sort) it.copy(status = FeedStatus.Error) else it }
                return@launch
            }
            feed.update {
                if (it.sort != current.sort) return@update it
                val removed = catalogueRepository.deletedReviews.value
                val fresh = page.reviews.filterNot { review -> review.id in removed }
                val stale = page.reviews.size - fresh.size
                it.copy(
                    reviews = if (skip == 0) fresh else (it.reviews + fresh).distinctBy { review -> review.id },
                    totalCount = (page.totalCount - stale).coerceAtLeast(0),
                    nextSkip = page.nextSkip?.let { next -> ((it.nextSkip ?: skip) + next - skip - stale).coerceAtLeast(0) },
                    status = FeedStatus.Idle,
                )
            }
        }
    }

    fun openReview() = composer.open()

    fun setReviewScore(score: Int) = composer.setScore(score)

    fun setReviewText(text: String) = composer.setText(text)

    fun dismissReview() = composer.dismiss()

    private val reviewResultChannel = Channel<Boolean>(Channel.BUFFERED)
    val reviewResults: Flow<Boolean> = reviewResultChannel.receiveAsFlow()

    private val refreshFailureChannel = Channel<Unit>(Channel.CONFLATED)
    val refreshFailures: Flow<Unit> = refreshFailureChannel.receiveAsFlow()

    fun submitReview() {
        viewModelScope.launch {
            val posted = composer.submit { score, text -> catalogueRepository.submitReview(gameId, score, text, slug) } ?: return@launch
            reviewResultChannel.send(posted)
            if (!posted) return@launch
            reviewed.value = true
            slug?.let(::loadPortSummary)
            detailsAttempts.refreshQuietly()
            // Start the feed over so the new review is in it.
            pageJob?.cancel()
            feed.value = ReviewFeed(feed.value.sort)
            loadNextPage()
        }
    }
}
