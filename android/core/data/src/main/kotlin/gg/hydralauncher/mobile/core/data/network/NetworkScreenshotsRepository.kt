package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.AdultContentHiddenException
import gg.hydralauncher.mobile.core.data.repository.ContentWithheldException
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotBulkDeleteResult
import gg.hydralauncher.mobile.core.model.ScreenshotChange
import gg.hydralauncher.mobile.core.model.ScreenshotComment
import gg.hydralauncher.mobile.core.model.ScreenshotCommentPage
import gg.hydralauncher.mobile.core.model.ScreenshotCommentResult
import gg.hydralauncher.mobile.core.model.ScreenshotCommentSort
import gg.hydralauncher.mobile.core.model.ScreenshotEdit
import gg.hydralauncher.mobile.core.model.ScreenshotEditResult
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotGame
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotLike
import gg.hydralauncher.mobile.core.model.ScreenshotModeration
import gg.hydralauncher.mobile.core.model.ScreenshotPage
import gg.hydralauncher.mobile.core.model.ScreenshotReportReason
import gg.hydralauncher.mobile.core.model.ScreenshotReportResult
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.ScreenshotsHidden
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.model.VoteTally
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.ReportRequestDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentRequestDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotPageDto
import gg.hydralauncher.mobile.core.network.model.UpdateScreenshotRequestDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import retrofit2.HttpException

@Singleton
internal class NetworkScreenshotsRepository @Inject constructor(
    private val api: HydraApi,
    private val account: AccountRepository,
    featureFlags: FeatureFlags,
    @ApplicationScope scope: CoroutineScope,
) : ScreenshotsRepository {

    override val features: StateFlow<ScreenshotFeatures> = featureFlags.enabled
        .map { it.toScreenshotFeatures() }
        .stateIn(scope, SharingStarted.Eagerly, featureFlags.enabled.value.toScreenshotFeatures())

    private val changeEvents = MutableSharedFlow<ScreenshotChange>(extraBufferCapacity = CHANGE_BUFFER)
    override val changes: SharedFlow<ScreenshotChange> = changeEvents.asSharedFlow()

    private val cache = object : LinkedHashMap<String, CachedScreenshot>(CACHE_SIZE, CACHE_LOAD_FACTOR, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CachedScreenshot>) = size > CACHE_SIZE
    }

    init {
        scope.launch { account.showsAdultGames.drop(1).collect { synchronized(cache) { cache.clear() } } }
    }

    override fun publish(screenshot: Screenshot) {
        val key = cacheKey(screenshot.owner.id, screenshot.id)
        synchronized(cache) { cache[key]?.let { cache[key] = CachedScreenshot(it.viewer, screenshot) } }
        changeEvents.tryEmit(ScreenshotChange.Updated(screenshot))
    }

    override fun cached(ownerId: String, screenshotId: String): Screenshot? {
        val entry = synchronized(cache) { cache[cacheKey(ownerId, screenshotId)] } ?: return null
        return entry.screenshot.takeIf { entry.viewer == Viewer(account.me.value?.id, account.showsAdultGames.value) }
    }

    private suspend fun viewer() = Viewer(myId(), account.showsAdultGames.value)

    private fun keep(screenshots: List<Screenshot>, viewer: Viewer) {
        synchronized(cache) {
            screenshots.forEach { cache[cacheKey(it.owner.id, it.id)] = CachedScreenshot(viewer, it) }
        }
    }

    private fun ScreenshotPage.kept(viewer: Viewer): ScreenshotPage = also { keep(screenshots, viewer) }

    override suspend fun userScreenshots(
        userId: String,
        sort: ScreenshotSort,
        game: ScreenshotGameFilter?,
        cursor: String?,
    ): ScreenshotPage {
        val viewer = viewer()
        return visibleScreenshotPage(cursor, viewer.id) { from ->
            notFoundOn404 {
                api.userScreenshots(
                    userId = userId,
                    sort = sort.apiValue,
                    cursor = from,
                    shop = game?.shop,
                    objectId = game?.objectId,
                )
            }
        }.kept(viewer)
    }

    override suspend fun userScreenshotGames(userId: String): List<ScreenshotGameFilter> =
        notFoundOn404 { api.userScreenshotGames(userId) }.items.map {
            ScreenshotGameFilter(it.shop, it.objectId, it.title, it.iconUrl, it.count)
        }

    override suspend fun screenshot(ownerId: String, screenshotId: String): Screenshot {
        val viewer = viewer()
        val screenshot = notFoundOn404 { api.screenshot(ownerId, screenshotId) }.toModel(viewer.id)
        if (screenshot.isWithheld) throw ContentWithheldException("Screenshot $screenshotId is sensitive")
        return screenshot.also { keep(listOf(it), viewer) }
    }

    override suspend fun gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?): ScreenshotPage {
        val shop = gameId.substringBefore(':')
        val objectId = gameId.substringAfter(':')
        val viewer = viewer()
        return visibleScreenshotPage(cursor, viewer.id) { from -> api.gameScreenshots(shop, objectId, sort.apiValue, from) }
            .kept(viewer)
    }

    override suspend fun myGameScreenshots(gameId: String, cursor: String?): ScreenshotPage? {
        val myId = myId() ?: return null
        val game = ScreenshotGameFilter(gameId.substringBefore(':'), gameId.substringAfter(':'), null, null, 0)
        return userScreenshots(myId, ScreenshotSort.Recent, game, cursor)
    }

    override suspend fun setLiked(ownerId: String, screenshotId: String, liked: Boolean): ScreenshotLike? = attempt {
        val result = if (liked) api.likeScreenshot(ownerId, screenshotId) else api.unlikeScreenshot(ownerId, screenshotId)
        ScreenshotLike(result.likeCount, result.likedByMe)
    }

    override suspend fun report(
        ownerId: String,
        screenshotId: String,
        reason: ScreenshotReportReason,
        description: String,
    ): ScreenshotReportResult = sendReport {
        api.reportScreenshot(ownerId, screenshotId, ReportRequestDto(reason.apiValue, description.trim().ifBlank { null }))
    }

    override suspend fun update(screenshot: Screenshot, edit: ScreenshotEdit): ScreenshotEditResult {
        val request = UpdateScreenshotRequestDto(
            description = edit.description?.trim(),
            visibility = edit.visibility?.apiValue,
            isSpoiler = edit.isSpoiler,
            commentsEnabled = edit.commentsEnabled,
            customGameTitle = edit.customGameTitle?.let { title -> title.trim().takeIf { it.isNotEmpty() }?.let(::JsonPrimitive) ?: JsonNull },
        )
        return try {
            val saved = api.updateScreenshot(screenshot.id, request)
            ScreenshotEditResult.Saved(
                screenshot = saved.toModel(myId()),
                descriptionHidden = saved.textModeration?.description == HIDDEN,
                titleHidden = saved.textModeration?.title == HIDDEN,
            )
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: HttpException) {
            if (error.code() == 429) ScreenshotEditResult.RateLimited else ScreenshotEditResult.Failed
        } catch (_: Exception) {
            ScreenshotEditResult.Failed
        }
    }

    private suspend fun myId(): String? = account.current()?.id

    override suspend fun delete(screenshotId: String): Boolean {
        attempt { api.deleteScreenshot(screenshotId) } ?: return false
        synchronized(cache) { cache.values.removeAll { it.screenshot.id == screenshotId } }
        changeEvents.tryEmit(ScreenshotChange.Deleted(screenshotId))
        return true
    }

    override suspend fun deleteMyGameScreenshots(gameId: String): ScreenshotBulkDeleteResult = try {
        val deleted = api.deleteGameScreenshots(gameId.substringBefore(':'), gameId.substringAfter(':')).deleted
        synchronized(cache) { cache.values.removeAll { it.screenshot.game.gameId == gameId } }
        myId()?.let { changeEvents.emit(ScreenshotChange.GameCleared(it, gameId, deleted)) }
        ScreenshotBulkDeleteResult.Deleted(deleted)
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (error: HttpException) {
        val rateLimited = error.code() == 429 || error.response()?.errorBody()?.string()?.contains(GAME_DELETION_RATE_LIMITED) == true
        if (rateLimited) ScreenshotBulkDeleteResult.RateLimited else ScreenshotBulkDeleteResult.Failed
    } catch (_: Exception) {
        ScreenshotBulkDeleteResult.Failed
    }

    override suspend fun comments(
        ownerId: String,
        screenshotId: String,
        sort: ScreenshotCommentSort,
        cursor: String?,
    ): ScreenshotCommentPage {
        val page = api.screenshotComments(ownerId, screenshotId, sort.apiValue, cursor)
        return ScreenshotCommentPage(page.items.map { it.toModel() }, page.total, page.nextCursor)
    }

    override suspend fun postComment(ownerId: String, screenshotId: String, bodyHtml: String): ScreenshotCommentResult =
        sendComment { api.postScreenshotComment(ownerId, screenshotId, ScreenshotCommentRequestDto(bodyHtml)) }

    override suspend fun editComment(
        ownerId: String,
        screenshotId: String,
        commentId: String,
        bodyHtml: String,
    ): ScreenshotCommentResult =
        sendComment { api.editScreenshotComment(ownerId, screenshotId, commentId, ScreenshotCommentRequestDto(bodyHtml)) }

    override suspend fun deleteComment(ownerId: String, screenshotId: String, commentId: String): Boolean =
        attempt { api.deleteScreenshotComment(ownerId, screenshotId, commentId) } != null

    override suspend fun voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote): VoteTally? =
        attempt {
            val counts = api.voteScreenshotComment(ownerId, screenshotId, commentId, vote.apiValue)
            VoteTally(counts.upvotes, counts.downvotes, voteOf(counts.myVote))
        }

    override suspend fun reportComment(
        ownerId: String,
        screenshotId: String,
        commentId: String,
        reason: ScreenshotReportReason,
        description: String,
    ): ScreenshotReportResult = sendReport {
        api.reportScreenshotComment(ownerId, screenshotId, commentId, ReportRequestDto(reason.apiValue, description.trim().ifBlank { null }))
    }

    private suspend inline fun <T> notFoundOn404(block: () -> T): T = try {
        block()
    } catch (error: HttpException) {
        if (error.isAdultContentHidden) throw AdultContentHiddenException()
        when (error.code()) {
            403, 404 -> throw NotFoundException("Screenshots unavailable (${error.code()})")
            else -> throw error
        }
    }

    private suspend inline fun sendReport(send: () -> Unit): ScreenshotReportResult = try {
        send()
        ScreenshotReportResult.Sent
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (error: HttpException) {
        when (error.code()) {
            409 -> ScreenshotReportResult.AlreadyReported
            429 -> ScreenshotReportResult.RateLimited
            else -> ScreenshotReportResult.Failed
        }
    } catch (_: Exception) {
        ScreenshotReportResult.Failed
    }

    private suspend inline fun sendComment(send: () -> ScreenshotCommentDto): ScreenshotCommentResult = try {
        val comment = send()
        ScreenshotCommentResult.Posted(comment.toModel(), comment.moderation == "hidden" || comment.isHidden)
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (error: HttpException) {
        when (error.code()) {
            403 -> ScreenshotCommentResult.NotAllowed
            429 -> ScreenshotCommentResult.RateLimited
            else -> ScreenshotCommentResult.Failed
        }
    } catch (_: Exception) {
        ScreenshotCommentResult.Failed
    }
}

private fun Set<String>.toScreenshotFeatures(): ScreenshotFeatures {
    val enabled = FeatureFlags.SCREENSHOTS in this
    return ScreenshotFeatures(enabled = enabled, comments = enabled && FeatureFlags.SCREENSHOT_COMMENTS in this)
}

private val ScreenshotSort.apiValue: String
    get() = when (this) {
        ScreenshotSort.Recent -> "recent"
        ScreenshotSort.Top -> "top"
    }

private val ScreenshotCommentSort.apiValue: String
    get() = when (this) {
        ScreenshotCommentSort.Newest -> "newest"
        ScreenshotCommentSort.Top -> "top"
    }

private val ScreenshotReportReason.apiValue: String
    get() = when (this) {
        ScreenshotReportReason.Hate -> "hate"
        ScreenshotReportReason.NotGameScreenshot -> "not_game_screenshot"
        ScreenshotReportReason.PersonalInformation -> "personal_information"
        ScreenshotReportReason.SexualContent -> "sexual_content"
        ScreenshotReportReason.Spam -> "spam"
        ScreenshotReportReason.Violence -> "violence"
        ScreenshotReportReason.Other -> "other"
    }

private fun voteOf(value: String?): Vote? = when (value) {
    "UPVOTE" -> Vote.Up
    "DOWNVOTE" -> Vote.Down
    else -> null
}

internal suspend fun visibleScreenshotPage(
    cursor: String?,
    viewerId: String?,
    fetch: suspend (String?) -> ScreenshotPageDto,
): ScreenshotPage {
    val first = fetch(cursor)
    var page = first.toModel(viewerId)
    var fetched = 1
    while (page.screenshots.size < first.items.size && page.nextCursor != null && fetched < MAX_PAGES_PER_LOAD) {
        val next = fetch(page.nextCursor).toModel(viewerId)
        page = next.copy(screenshots = (page.screenshots + next.screenshots).distinctBy { it.id })
        fetched++
    }
    return page
}

private fun ScreenshotPageDto.toModel(myId: String?) = ScreenshotPage(
    screenshots = items.map { it.toModel(myId) }.filterNot { it.isWithheld },
    total = total,
    hidden = when (hiddenReason) {
        "FRIENDS_ONLY" -> ScreenshotsHidden.FriendsOnly
        "PRIVATE" -> ScreenshotsHidden.Private
        else -> null
    },
    nextCursor = nextCursor,
)

internal fun ScreenshotDto.toModel(myId: String?) = Screenshot(
    id = id,
    owner = UserSummary(owner.id, owner.displayName, owner.profileImageUrl, isCloudSubscriber = false),
    imageUrl = imageUrl,
    thumbnailUrl = thumbnailUrl ?: imageUrl,
    width = width,
    height = height,
    capturedAt = capturedAt,
    createdAt = createdAt,
    game = ScreenshotGame(
        shop = shop,
        objectId = objectId,
        title = gameTitle,
        iconUrl = gameIconUrl,
        isCustom = isCustomGame || objectId == null,
    ),
    description = description?.takeIf { it.isNotBlank() },
    isSpoiler = isSpoiler,
    isSensitive = isSensitive,
    likes = likeCount,
    comments = commentCount,
    likedByMe = likedByMe,
    commentsEnabled = commentsEnabled,
    canComment = canComment,
    visibility = visibility?.let(::visibilityOf),
    moderation = when (moderationStatus) {
        "PENDING" -> ScreenshotModeration.Pending
        "BLOCKED" -> ScreenshotModeration.Blocked
        else -> ScreenshotModeration.Approved
    },
    descriptionHiddenFromOthers = descriptionModerationStatus == "BLOCKED",
    isMine = myId != null && owner.id == myId,
)

private fun ScreenshotCommentDto.toModel() = ScreenshotComment(
    id = id,
    bodyHtml = bodyHtml,
    createdAt = createdAt,
    editedAt = editedAt,
    author = UserSummary(author.id, author.displayName, author.profileImageUrl, isCloudSubscriber = author.backgroundImageUrl != null),
    authorBannerUrl = author.backgroundImageUrl,
    votes = VoteTally(upvotes, downvotes, voteOf(myVote)),
    isHidden = isHidden,
    isOwn = isOwn,
    canDelete = canDelete,
)

private const val CHANGE_BUFFER = 64
private const val CACHE_SIZE = 300
private const val MAX_PAGES_PER_LOAD = 5
private const val CACHE_LOAD_FACTOR = 0.75f

private fun cacheKey(ownerId: String, screenshotId: String) = "$ownerId/$screenshotId"

private data class Viewer(val id: String?, val showsAdultGames: Boolean?)

private class CachedScreenshot(val viewer: Viewer, val screenshot: Screenshot)
private const val HIDDEN = "hidden"
private const val GAME_DELETION_RATE_LIMITED = "screenshots/game-deletion-rate-limited"
