package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.ReplyPage
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReply
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.ui.ActionCooldown
import gg.hydralauncher.mobile.feature.game.navigation.ReviewThreadRoute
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
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** Replies loaded so far, oldest first; [nextSkip] is null once every page is in. */
data class ReplyFeed(
    val replies: List<ReviewReply> = emptyList(),
    val totalCount: Int = 0,
    val nextSkip: Int? = 0,
    val status: FeedStatus = FeedStatus.Loading,
)

data class ReplyDraft(
    val text: String = "",
    val isSubmitting: Boolean = false,
) {
    val canSubmit: Boolean get() = text.isNotBlank() && !isSubmitting
}

sealed interface ReviewThreadUiState {
    data object Loading : ReviewThreadUiState
    data object NotFound : ReviewThreadUiState
    data object AdultContentHidden : ReviewThreadUiState
    data object Error : ReviewThreadUiState
    data class Success(
        val review: Review,
        val feed: ReplyFeed,
        val draft: ReplyDraft,
        /** Enough playtime to reply, as on desktop; being signed in is checked by the screen. */
        val canReply: Boolean,
    ) : ReviewThreadUiState
}

sealed interface ReviewThreadEvent {
    data object VoteFailed : ReviewThreadEvent
    data object ReplyPosted : ReviewThreadEvent
    data object ReplyFailed : ReviewThreadEvent
    data object ReplyDeleted : ReviewThreadEvent
    data object DeleteFailed : ReviewThreadEvent
    data object ReviewDeleted : ReviewThreadEvent
    data object ReviewDeleteFailed : ReviewThreadEvent
}

/** One review with its replies: votes, replying and deleting your own replies. */
@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class ReviewThreadViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    libraryRepository: LibraryRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<ReviewThreadRoute>()
    private val gameId = route.gameId
    private val reviewId = route.reviewId

    private val retry = MutableStateFlow(0)
    private val feed = MutableStateFlow(ReplyFeed())
    private val draft = MutableStateFlow(ReplyDraft())
    private val eventChannel = Channel<ReviewThreadEvent>(Channel.BUFFERED)
    private val votingReview = ActionCooldown<String>()
    private val votingReplies = ActionCooldown<String>()

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    val events: Flow<ReviewThreadEvent> = eventChannel.receiveAsFlow()

    // Votes and reply counts change underneath; the repository keeps the latest copy.
    private val review: Flow<LoadState<Review>> = retry.flatMapLatest {
        flow { emit(catalogueRepository.review(gameId, reviewId, route.recompilationSlug)) }.asLoadState()
    }.combine(catalogueRepository.reviewUpdates) { state, updates ->
        if (state is LoadState.Success) LoadState.Success(updates[reviewId] ?: state.data) else state
    }

    private val playtimeMinutes: Flow<Int> =
        libraryRepository.games.map { games -> games.firstOrNull { it.includes(gameId) }?.playtimeMinutes ?: 0 }

    val uiState: StateFlow<ReviewThreadUiState> =
        combine(review, feed, draft, playtimeMinutes) { review, feed, draft, playtime ->
            when (review) {
                LoadState.Loading -> ReviewThreadUiState.Loading
                is LoadState.Error -> when {
                    review.isAdultContentHidden -> ReviewThreadUiState.AdultContentHidden
                    review.isNotFound -> ReviewThreadUiState.NotFound
                    else -> ReviewThreadUiState.Error
                }
                is LoadState.Success -> ReviewThreadUiState.Success(
                    review = review.data,
                    feed = feed,
                    draft = draft,
                    // Desktop lets reviewers reply whatever their playtime; your own review stands in for that.
                    canReply = playtime >= REPLY_MIN_PLAYTIME_MINUTES || review.data.isOwn,
                )
            }
        }.stateIn(viewModelScope, SharingStarted.Eagerly, ReviewThreadUiState.Loading)

    init {
        loadNextPage()
    }

    fun retry() {
        retry.update { it + 1 }
        if (feed.value.status == FeedStatus.Error) loadNextPage()
    }

    fun loadMore() {
        val current = feed.value
        if (current.status == FeedStatus.Loading || current.nextSkip == null) return
        loadNextPage()
    }

    fun pullToRefresh() {
        if (refreshingState.value || feed.value.status == FeedStatus.Loading) return
        refreshingState.value = true
        feed.update { it.copy(nextSkip = 0) }
        loadNextPage()?.invokeOnCompletion { refreshingState.value = false }
    }

    private fun loadNextPage(): Job? {
        val skip = feed.value.nextSkip ?: return null
        val shown = feed.value.replies.mapTo(HashSet()) { it.id }
        feed.update { it.copy(status = FeedStatus.Loading) }
        return viewModelScope.launch {
            val page = try {
                catalogueRepository.replyPage(gameId, reviewId, skip)
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                feed.update { it.copy(status = FeedStatus.Error) }
                return@launch
            }
            feed.update {
                val pulled = skip == 0 && refreshingState.value
                val replies = when {
                    skip != 0 -> merge(it.replies, page.replies)
                    pulled -> merge(page.replies, it.replies.keptOnRefresh(page, shown))
                    else -> merge(page.replies, it.replies)
                }
                it.copy(
                    replies = replies,
                    totalCount = page.totalCount,
                    nextSkip = if (pulled) page.nextSkip?.let { next -> maxOf(next, replies.size).takeIf { offset -> offset < page.totalCount } } else page.nextSkip,
                    status = FeedStatus.Idle,
                )
            }
        }
    }

    /** Casts [vote] on the review, or takes it back when it's already yours. */
    fun voteReview(vote: Vote): Boolean {
        if (!votingReview.start(reviewId)) return false
        viewModelScope.launch {
            try {
                if (!catalogueRepository.voteReview(gameId, reviewId, vote)) eventChannel.send(ReviewThreadEvent.VoteFailed)
            } finally {
                votingReview.finish(reviewId)
            }
        }
        return true
    }

    /** Like [voteReview] for a reply: counts move at once and roll back if the vote fails. */
    fun voteReply(replyId: String, vote: Vote): Boolean {
        val original = feed.value.replies.firstOrNull { it.id == replyId } ?: return false
        if (!votingReplies.start(replyId)) return false
        replaceReply(original.withTally(original.tally.toggle(vote)))
        viewModelScope.launch {
            try {
                val voted = catalogueRepository.voteReply(gameId, reviewId, original, vote)
                replaceReply(voted ?: original)
                if (voted == null) eventChannel.send(ReviewThreadEvent.VoteFailed)
            } finally {
                votingReplies.finish(replyId)
            }
        }
        return true
    }

    fun setReplyText(text: String) {
        draft.update { it.copy(text = text.take(MAX_REPLY_LENGTH)) }
    }

    fun cancelReply() {
        draft.value = ReplyDraft()
    }

    fun submitReply() {
        val current = draft.value
        if (!current.canSubmit) return
        draft.update { it.copy(isSubmitting = true) }
        viewModelScope.launch {
            val reply = catalogueRepository.postReply(gameId, reviewId, current.text.trim())
            if (reply == null) {
                draft.update { it.copy(isSubmitting = false) }
                eventChannel.send(ReviewThreadEvent.ReplyFailed)
                return@launch
            }
            draft.value = ReplyDraft()
            // Shown at once. With pages still to load it also comes back last from the server;
            // merging by id keeps a single copy, so the offset stays as it is.
            feed.update { it.copy(replies = merge(it.replies, listOf(reply)), totalCount = it.totalCount + 1) }
            eventChannel.send(ReviewThreadEvent.ReplyPosted)
        }
    }

    fun deleteReview() {
        viewModelScope.launch {
            eventChannel.send(
                if (catalogueRepository.deleteReview(gameId, reviewId)) ReviewThreadEvent.ReviewDeleted else ReviewThreadEvent.ReviewDeleteFailed,
            )
        }
    }

    fun deleteReply(replyId: String) {
        viewModelScope.launch {
            if (!catalogueRepository.deleteReply(gameId, reviewId, replyId)) {
                eventChannel.send(ReviewThreadEvent.DeleteFailed)
                return@launch
            }
            feed.update {
                it.copy(
                    replies = it.replies.filterNot { reply -> reply.id == replyId },
                    totalCount = (it.totalCount - 1).coerceAtLeast(0),
                    nextSkip = it.nextSkip?.minus(1)?.coerceAtLeast(0),
                )
            }
            eventChannel.send(ReviewThreadEvent.ReplyDeleted)
        }
    }

    suspend fun reportReview(reason: ReviewReportReason, description: String): ReviewReportResult =
        catalogueRepository.reportReview(gameId, reviewId, reason, description)

    suspend fun reportReply(replyId: String, reason: ReviewReportReason, description: String): ReviewReportResult =
        catalogueRepository.reportReply(gameId, reviewId, replyId, reason, description)

    private fun replaceReply(reply: ReviewReply) {
        feed.update { current -> current.copy(replies = current.replies.map { if (it.id == reply.id) reply else it }) }
    }

    /** Oldest first, one copy per reply (desktop's mergeReplies); the first copy of a reply wins. */
    private fun merge(existing: List<ReviewReply>, incoming: List<ReviewReply>): List<ReviewReply> =
        (existing + incoming).distinctBy { it.id }.sortedBy { it.createdAt }

    private fun List<ReviewReply>.keptOnRefresh(page: ReplyPage, shown: Set<String>): List<ReviewReply> {
        val last = page.replies.lastOrNull()
        return filter { reply ->
            reply.id !in shown || page.nextSkip != null && last != null && reply.createdAt > last.createdAt
        }
    }

    companion object {
        /** Desktop's REVIEW_MIN_PLAYTIME_IN_MS, one hour. */
        const val REPLY_MIN_PLAYTIME_MINUTES = 60

        /** Desktop's MAX_REPLY_CHARS. */
        const val MAX_REPLY_LENGTH = 1000
    }
}
