package gg.hydralauncher.mobile.feature.screenshots

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ContentWithheldException
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotComment
import gg.hydralauncher.mobile.core.model.ScreenshotCommentResult
import gg.hydralauncher.mobile.core.model.ScreenshotCommentSort
import gg.hydralauncher.mobile.core.model.ScreenshotEdit
import gg.hydralauncher.mobile.core.model.ScreenshotEditResult
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.ScreenshotReportReason
import gg.hydralauncher.mobile.core.model.ScreenshotReportResult
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.ui.ActionCooldown
import gg.hydralauncher.mobile.feature.screenshots.navigation.ScreenshotRoute
import gg.hydralauncher.mobile.feature.screenshots.navigation.screenshotRefFromRouteKey
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface ScreenshotLoad {
    data object Loading : ScreenshotLoad
    data object Unavailable : ScreenshotLoad
    data object Withheld : ScreenshotLoad
    data object AdultContentHidden : ScreenshotLoad
    data object Error : ScreenshotLoad
    data class Ready(val screenshot: Screenshot) : ScreenshotLoad
}

data class CommentFeed(
    val comments: List<ScreenshotComment> = emptyList(),
    val total: Int = 0,
    val sort: ScreenshotCommentSort = ScreenshotCommentSort.Newest,
    val nextCursor: String? = null,
    val loading: Boolean = false,
    val failed: Boolean = false,
    val loaded: Boolean = false,
)

data class CommentDraft(
    val text: String = "",
    val editing: ScreenshotComment? = null,
    val submitting: Boolean = false,
) {
    val canSubmit: Boolean get() = text.isNotBlank() && text.trim().length <= COMMENT_MAX_LENGTH && !submitting
}

data class ScreenshotUiState(
    val load: ScreenshotLoad = ScreenshotLoad.Loading,
    val feed: CommentFeed = CommentFeed(),
    val draft: CommentDraft = CommentDraft(),
    val features: ScreenshotFeatures = ScreenshotFeatures(enabled = false, comments = false),
)

enum class ScreenshotEvent {
    LikeFailed,
    Reported,
    AlreadyReported,
    ReportRateLimited,
    ReportFailed,
    Saved,
    DescriptionHidden,
    TitleNotAllowed,
    SaveRateLimited,
    SaveFailed,
    Deleted,
    DeleteFailed,
    CommentPosted,
    CommentUpdated,
    CommentHidden,
    CommentRateLimited,
    CommentNotAllowed,
    CommentFailed,
    CommentDeleted,
    CommentDeleteFailed,
    VoteFailed,
    CommentReported,
}

internal const val COMMENT_MAX_LENGTH = 500

@HiltViewModel
class ScreenshotViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: ScreenshotsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<ScreenshotRoute>()
    private val ownerId = route.ownerId
    private val screenshotId = route.screenshotId

    val browseKeys: List<String> = route.browse
    val position: Int = route.browse.map(::screenshotRefFromRouteKey).indexOfFirst { it.ownerId == ownerId && it.screenshotId == screenshotId }

    fun neighbor(offset: Int): ScreenshotRef? =
        browseKeys.getOrNull(position + offset)?.takeIf { position >= 0 }?.let(::screenshotRefFromRouteKey)

    private val load = MutableStateFlow(
        repository.cached(ownerId, screenshotId)?.let { ScreenshotLoad.Ready(it) } ?: ScreenshotLoad.Loading,
    )
    private val feed = MutableStateFlow(CommentFeed())
    private val draft = MutableStateFlow(CommentDraft())
    private val eventChannel = Channel<ScreenshotEvent>(Channel.BUFFERED)
    private var commentsJob: Job? = null
    private val liking = ActionCooldown<String>()
    private val voting = ActionCooldown<String>()

    val events: Flow<ScreenshotEvent> = eventChannel.receiveAsFlow()

    val uiState: StateFlow<ScreenshotUiState> = combine(load, feed, draft, repository.features) { load, feed, draft, features ->
        ScreenshotUiState(load, feed, draft, features)
    }.stateIn(
        viewModelScope,
        SharingStarted.WhileSubscribed(5_000),
        ScreenshotUiState(load = load.value, features = repository.features.value),
    )

    private val current: Screenshot? get() = (load.value as? ScreenshotLoad.Ready)?.screenshot

    init {
        refresh(quietly = current != null)
        viewModelScope.launch {
            repository.features.map { it.comments }.distinctUntilChanged().collect { enabled ->
                if (!enabled) {
                    commentsJob?.cancel()
                    feed.update { it.copy(loading = false) }
                } else if (current != null && !feed.value.loaded && !feed.value.loading) {
                    loadComments(reset = true)
                }
            }
        }
    }

    fun refresh() = refresh(quietly = false)

    private fun refresh(quietly: Boolean) {
        if (!quietly) load.value = ScreenshotLoad.Loading
        val started = load.value
        viewModelScope.launch {
            val result = try {
                ScreenshotLoad.Ready(repository.screenshot(ownerId, screenshotId))
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: ContentWithheldException) {
                ScreenshotLoad.Withheld
            } catch (_: NotFoundException) {
                ScreenshotLoad.Unavailable
            } catch (failure: Exception) {
                if (failure.isAdultContentHidden) ScreenshotLoad.AdultContentHidden else ScreenshotLoad.Error
            }
            if (quietly && load.value !== started) {
                current?.let(repository::publish)
                return@launch
            }
            if (quietly && result == ScreenshotLoad.Error) return@launch
            load.value = result
            current?.let { shot ->
                repository.publish(shot)
                val commentsPending = !quietly || (!feed.value.loaded && !feed.value.loading)
                if (repository.features.value.comments && commentsPending) loadComments(reset = true)
            }
        }
    }

    fun toggleLike(): Boolean {
        val shot = current ?: return false
        if (!shot.isApproved || !liking.start(shot.id)) return false
        val liked = !shot.likedByMe
        replace(shot.copy(likedByMe = liked, likes = (shot.likes + if (liked) 1 else -1).coerceAtLeast(0)))
        viewModelScope.launch {
            val result = repository.setLiked(ownerId, screenshotId, liked)
            liking.finish(shot.id)
            if (result == null) {
                current?.let { replace(it.copy(likedByMe = shot.likedByMe, likes = shot.likes)) }
                eventChannel.send(ScreenshotEvent.LikeFailed)
            } else {
                current?.let { replace(it.copy(likedByMe = result.likedByMe, likes = result.likes ?: it.likes)) }
            }
        }
        return true
    }

    fun report(reason: ScreenshotReportReason, description: String) {
        viewModelScope.launch {
            eventChannel.send(reportEvent(repository.report(ownerId, screenshotId, reason, description)))
        }
    }

    fun save(edit: ScreenshotEdit) {
        val shot = current ?: return
        viewModelScope.launch {
            when (val result = repository.update(shot, edit)) {
                is ScreenshotEditResult.Saved -> {
                    replace(result.screenshot.copy(likedByMe = shot.likedByMe, owner = shot.owner))
                    eventChannel.send(
                        when {
                            result.titleHidden -> ScreenshotEvent.TitleNotAllowed
                            result.descriptionHidden -> ScreenshotEvent.DescriptionHidden
                            else -> ScreenshotEvent.Saved
                        },
                    )
                }
                ScreenshotEditResult.RateLimited -> eventChannel.send(ScreenshotEvent.SaveRateLimited)
                ScreenshotEditResult.Failed -> eventChannel.send(ScreenshotEvent.SaveFailed)
            }
        }
    }

    fun delete() {
        viewModelScope.launch {
            eventChannel.send(if (repository.delete(screenshotId)) ScreenshotEvent.Deleted else ScreenshotEvent.DeleteFailed)
        }
    }

    fun setCommentSort(sort: ScreenshotCommentSort) {
        if (sort == feed.value.sort) return
        feed.update { it.copy(sort = sort) }
        loadComments(reset = true)
    }

    fun loadMoreComments() {
        val state = feed.value
        if (state.loading || state.nextCursor == null) return
        loadComments(reset = false)
    }

    fun retryComments() = loadComments(reset = !feed.value.loaded)

    private fun loadComments(reset: Boolean) {
        val state = feed.value
        commentsJob?.cancel()
        feed.update { if (reset) it.copy(comments = emptyList(), nextCursor = null, loaded = false, loading = true, failed = false) else it.copy(loading = true, failed = false) }
        commentsJob = viewModelScope.launch {
            val page = try {
                repository.comments(ownerId, screenshotId, state.sort, if (reset) null else state.nextCursor)
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                null
            }
            feed.update {
                when {
                    page == null -> it.copy(loading = false, failed = true)
                    reset -> it.copy(comments = page.comments, total = page.total, nextCursor = page.nextCursor, loading = false, loaded = true)
                    else -> it.copy(
                        comments = (it.comments + page.comments).distinctBy { comment -> comment.id },
                        total = page.total,
                        nextCursor = page.nextCursor,
                        loading = false,
                        loaded = true,
                    )
                }
            }
        }
    }

    fun updateDraft(text: String) = draft.update { it.copy(text = text.take(COMMENT_MAX_LENGTH)) }

    fun startEditing(comment: ScreenshotComment) =
        draft.update { CommentDraft(text = commentText(comment.bodyHtml), editing = comment) }

    fun cancelEditing() = draft.update { CommentDraft() }

    fun submit() {
        val state = draft.value
        if (!state.canSubmit) return
        draft.update { it.copy(submitting = true) }
        val html = commentHtml(state.text)
        viewModelScope.launch {
            val editing = state.editing
            val result = if (editing != null) {
                repository.editComment(ownerId, screenshotId, editing.id, html)
            } else {
                repository.postComment(ownerId, screenshotId, html)
            }
            when (result) {
                is ScreenshotCommentResult.Posted -> {
                    draft.value = CommentDraft()
                    if (editing != null) {
                        val shift = (if (result.hidden) 0 else 1) - (if (editing.isHidden) 0 else 1)
                        feed.update {
                            it.copy(
                                comments = it.comments.map { comment -> if (comment.id == editing.id) result.comment else comment },
                                total = (it.total + shift).coerceAtLeast(0),
                            )
                        }
                        if (shift != 0) current?.let { replace(it.copy(comments = (it.comments + shift).coerceAtLeast(0))) }
                    } else {
                        feed.update { it.copy(comments = listOf(result.comment) + it.comments, total = it.total + if (result.hidden) 0 else 1) }
                        if (!result.hidden) current?.let { replace(it.copy(comments = it.comments + 1)) }
                    }
                    eventChannel.send(
                        when {
                            result.hidden -> ScreenshotEvent.CommentHidden
                            editing != null -> ScreenshotEvent.CommentUpdated
                            else -> ScreenshotEvent.CommentPosted
                        },
                    )
                }
                ScreenshotCommentResult.RateLimited -> fail(ScreenshotEvent.CommentRateLimited)
                ScreenshotCommentResult.NotAllowed -> fail(ScreenshotEvent.CommentNotAllowed)
                ScreenshotCommentResult.Failed -> fail(ScreenshotEvent.CommentFailed)
            }
        }
    }

    private suspend fun fail(event: ScreenshotEvent) {
        draft.update { it.copy(submitting = false) }
        eventChannel.send(event)
    }

    fun deleteComment(comment: ScreenshotComment) {
        viewModelScope.launch {
            if (repository.deleteComment(ownerId, screenshotId, comment.id)) {
                feed.update { it.copy(comments = it.comments.filterNot { item -> item.id == comment.id }, total = (it.total - if (comment.isHidden) 0 else 1).coerceAtLeast(0)) }
                if (!comment.isHidden) current?.let { replace(it.copy(comments = (it.comments - 1).coerceAtLeast(0))) }
                if (draft.value.editing?.id == comment.id) draft.value = CommentDraft()
                eventChannel.send(ScreenshotEvent.CommentDeleted)
            } else {
                eventChannel.send(ScreenshotEvent.CommentDeleteFailed)
            }
        }
    }

    fun vote(comment: ScreenshotComment, vote: Vote): Boolean {
        if (!voting.start(comment.id)) return false
        val before = comment.votes
        replaceComment(comment.id) { it.copy(votes = before.toggle(vote)) }
        viewModelScope.launch {
            val tally = repository.voteComment(ownerId, screenshotId, comment.id, vote)
            voting.finish(comment.id)
            if (tally == null) {
                replaceComment(comment.id) { it.copy(votes = before) }
                eventChannel.send(ScreenshotEvent.VoteFailed)
            } else {
                replaceComment(comment.id) { it.copy(votes = tally) }
            }
        }
        return true
    }

    fun reportComment(comment: ScreenshotComment, reason: ScreenshotReportReason, description: String) {
        viewModelScope.launch {
            val result = repository.reportComment(ownerId, screenshotId, comment.id, reason, description)
            eventChannel.send(if (result == ScreenshotReportResult.Sent) ScreenshotEvent.CommentReported else reportEvent(result))
        }
    }

    private fun replace(screenshot: Screenshot) {
        load.update { if (it is ScreenshotLoad.Ready) ScreenshotLoad.Ready(screenshot) else it }
        repository.publish(screenshot)
    }

    private fun replaceComment(id: String, transform: (ScreenshotComment) -> ScreenshotComment) =
        feed.update { state -> state.copy(comments = state.comments.map { if (it.id == id) transform(it) else it }) }

    private fun reportEvent(result: ScreenshotReportResult) = when (result) {
        ScreenshotReportResult.Sent -> ScreenshotEvent.Reported
        ScreenshotReportResult.AlreadyReported -> ScreenshotEvent.AlreadyReported
        ScreenshotReportResult.RateLimited -> ScreenshotEvent.ReportRateLimited
        ScreenshotReportResult.Failed -> ScreenshotEvent.ReportFailed
    }
}

internal fun commentHtml(text: String): String = text.trim().lines().joinToString("") { line ->
    val escaped = line.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    "<p>$escaped</p>"
}

private val TagPattern = Regex("<[^>]+>")
private val BreakPattern = Regex("</p>\\s*<p>|<br\\s*/?>", RegexOption.IGNORE_CASE)

internal fun commentText(html: String): String = html
    .replace(BreakPattern, "\n")
    .replace(TagPattern, "")
    .replace("&lt;", "<")
    .replace("&gt;", ">")
    .replace("&quot;", "\"")
    .replace("&#39;", "'")
    .replace("&nbsp;", " ")
    .replace("&amp;", "&")
    .trim()
