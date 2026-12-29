package gg.hydralauncher.mobile.core.data.repository

import gg.hydralauncher.mobile.core.model.AccountPage
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.AppIcon
import gg.hydralauncher.mobile.core.model.ArtworkKind
import gg.hydralauncher.mobile.core.model.ArtworkOption
import gg.hydralauncher.mobile.core.model.BlockedUser
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilterOption
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.CatalogueSearchPage
import gg.hydralauncher.mobile.core.model.ChatConversation
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImagePick
import gg.hydralauncher.mobile.core.model.ChatReactResult
import gg.hydralauncher.mobile.core.model.ChatReportReason
import gg.hydralauncher.mobile.core.model.ChatReportResult
import gg.hydralauncher.mobile.core.model.ChatSendResult
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.model.CloudBackup
import gg.hydralauncher.mobile.core.model.CloudBackupResult
import gg.hydralauncher.mobile.core.model.CloudGame
import gg.hydralauncher.mobile.core.model.CloudGames
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.CloudSnapshot
import gg.hydralauncher.mobile.core.model.CloudSnapshotFile
import gg.hydralauncher.mobile.core.model.CollectionResult
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ComparisonResult
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.EmulatorSave
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendPage
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.FriendStreak
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.HydraNotification
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.model.NotificationPage
import gg.hydralauncher.mobile.core.model.PlayActivity
import gg.hydralauncher.mobile.core.model.ProfileEditResult
import gg.hydralauncher.mobile.core.model.ProfileLibraryPage
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.RecompilationDetails
import gg.hydralauncher.mobile.core.model.RecompilationReadme
import gg.hydralauncher.mobile.core.model.RecompilationRelease
import gg.hydralauncher.mobile.core.model.RecompilationSummary
import gg.hydralauncher.mobile.core.model.ReplyPage
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewPage
import gg.hydralauncher.mobile.core.model.ReviewReply
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotBulkDeleteResult
import gg.hydralauncher.mobile.core.model.ScreenshotChange
import gg.hydralauncher.mobile.core.model.ScreenshotCommentPage
import gg.hydralauncher.mobile.core.model.ScreenshotCommentResult
import gg.hydralauncher.mobile.core.model.ScreenshotCommentSort
import gg.hydralauncher.mobile.core.model.ScreenshotEdit
import gg.hydralauncher.mobile.core.model.ScreenshotEditResult
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotLike
import gg.hydralauncher.mobile.core.model.ScreenshotPage
import gg.hydralauncher.mobile.core.model.ScreenshotReportReason
import gg.hydralauncher.mobile.core.model.ScreenshotReportResult
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.SouvenirPage
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.model.VoteTally
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Public catalogue data (Hydra API, no account needed). Flows throw on network
 * failures and [NotFoundException] for unknown games; collect them with `asLoadState()`.
 */
interface CatalogueRepository {
    fun featured(): Flow<Game?>
    fun catalogue(category: CatalogueCategory, take: Int = 12): Flow<List<CatalogueEntry>>
    /**
     * One page of the catalogue, most popular first, as the desktop catalogue lists it. [mode] picks
     * PC games or classics; a blank [query] matches any title, so [filters] alone browse.
     */
    suspend fun searchPage(
        query: String,
        mode: CatalogueMode,
        filters: CatalogueFilters,
        skip: Int,
        take: Int = SEARCH_PAGE_SIZE,
    ): CatalogueSearchPage

    /**
     * The choices [filter] offers in [mode], as the desktop sidebar lists them: Steam genres and
     * tags in the device language, the rest as the API names them. Kept for the session.
     */
    suspend fun filterOptions(mode: CatalogueMode, filter: CatalogueFilter): List<CatalogueFilterOption>
    fun gameDetails(gameId: String): Flow<GameDetails>

    suspend fun surpriseGameId(): String?
    suspend fun cardStats(gameId: String): GameStats?

    /** One page of reviews, [skip] reviews in. Throws like the flows above. */
    suspend fun reviewPage(
        gameId: String,
        sort: ReviewSort,
        skip: Int,
        take: Int = REVIEW_PAGE_SIZE,
        recompilationSlug: String? = null,
    ): ReviewPage

    suspend fun hasReviewed(gameId: String, recompilationSlug: String? = null): Boolean?

    suspend fun compareAchievements(gameId: String, userId: String): ComparisonResult

    /** Posts your review ([score] is 1–5 stars); false when it couldn't be posted, e.g. signed out. */
    suspend fun submitReview(gameId: String, score: Int, text: String, recompilationSlug: String? = null): Boolean

    /**
     * The latest copy of each review changed this session (your votes, reply counts), by id.
     * Screens holding reviews overlay it on theirs so every list agrees with the thread.
     */
    val reviewUpdates: StateFlow<Map<String, Review>>

    /** A review from a game page or review list already loaded; throws [NotFoundException] otherwise. */
    suspend fun review(gameId: String, reviewId: String, recompilationSlug: String? = null): Review

    /** Reviews loaded elsewhere, e.g. on a profile, so their threads open without another request. */
    fun rememberReviews(reviews: List<Review>)

    /** One page of a review's replies, oldest first, [skip] in. Throws like [reviewPage]. */
    suspend fun replyPage(gameId: String, reviewId: String, skip: Int, take: Int = REPLY_PAGE_SIZE): ReplyPage

    /**
     * Casts [vote] on a review, or takes it back when it's already yours. [reviewUpdates] moves at
     * once; false when the vote failed and the review is back as it was.
     */
    suspend fun voteReview(gameId: String, reviewId: String, vote: Vote): Boolean

    /**
     * Like [voteReview] for [reply], as it was before the tap. The reply with your vote and the
     * server's counts, or null when the vote failed.
     */
    suspend fun voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote): ReviewReply?

    /** Posts your reply; the new reply, or null when it couldn't be posted, e.g. signed out. */
    suspend fun postReply(gameId: String, reviewId: String, text: String): ReviewReply?

    /** Deletes one of your replies; false when it couldn't be deleted. */
    suspend fun deleteReply(gameId: String, reviewId: String, replyId: String): Boolean

    val deletedReviews: StateFlow<Set<String>>

    suspend fun deleteReview(gameId: String, reviewId: String): Boolean

    suspend fun reportReview(gameId: String, reviewId: String, reason: ReviewReportReason, description: String): ReviewReportResult

    suspend fun reportReply(
        gameId: String,
        reviewId: String,
        replyId: String,
        reason: ReviewReportReason,
        description: String,
    ): ReviewReportResult

    companion object {
        const val REVIEW_PAGE_SIZE = 20
        const val REPLY_PAGE_SIZE = 20
        const val SEARCH_PAGE_SIZE = 20
    }
}

interface PendingRemoval {
    fun undo(): Boolean
    fun commit(): Deferred<Boolean>
}

/**
 * The signed-in user's library; empty when signed out. Edits that return a Boolean say whether
 * the API saved them; refused ones are rolled back.
 */
interface LibraryRepository {
    val games: Flow<List<LibraryGame>>
    val collections: Flow<List<GameCollection>>
    val hiddenAdultGames: Flow<Int>
    fun isInLibrary(gameId: String): Flow<Boolean>
    suspend fun addToLibrary(game: Game): AddResult
    suspend fun removeFromLibrary(gameId: String): Boolean

    fun beginRemove(gameId: String): PendingRemoval?
    suspend fun toggleFavorite(gameId: String): Boolean
    /** [CollectionResult.Failed] when signed out or the API refused for another reason. */
    suspend fun createCollection(name: String): CollectionResult
    suspend fun renameCollection(collectionId: String, name: String): CollectionResult
    /** Games stay in the library; they just leave the collection. */
    suspend fun deleteCollection(collectionId: String): Boolean
    suspend fun setCollections(gameId: String, collectionIds: Set<String>): Boolean

    suspend fun setCollectionOrder(collectionId: String, gameIds: List<String>): Boolean
    suspend fun setPinned(gameId: String, pinned: Boolean): Boolean
    suspend fun setHiddenFromOthers(gameId: String, hidden: Boolean): Boolean
    suspend fun moveToHiddenGames(gameId: String): Boolean
    suspend fun hiddenGames(): List<LibraryGame>
    suspend fun restoreFromHiddenGames(game: LibraryGame): Boolean
    /** Sets Hydra's share of the playtime and marks it as manually updated; Steam's share stays. */
    suspend fun updatePlaytime(gameId: String, hydraMinutes: Int): Boolean
    /** Zeroes Hydra's share of the playtime and clears the manually updated mark. */
    suspend fun resetPlaytime(gameId: String): Boolean
    suspend fun resetAchievements(gameId: String): Boolean
    /** SteamGridDB images for [kind]; empty when there are none, null when they couldn't load. */
    suspend fun artworkOptions(gameId: String, kind: ArtworkKind): List<ArtworkOption>?
    /** Uses a SteamGridDB image. Custom artwork syncs for Hydra Cloud subscribers only. */
    suspend fun setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption): Boolean
    /** Uploads your own image; [mimeType] is image/png, image/jpeg, image/webp or image/gif. */
    suspend fun uploadArtwork(gameId: String, kind: ArtworkKind, bytes: ByteArray, mimeType: String): Boolean
    /** Goes back to the store artwork. */
    suspend fun resetArtwork(gameId: String, kind: ArtworkKind): Boolean
    /** Reloads from the API; false when it couldn't be reached. */
    suspend fun sync(): Boolean
}

/** Recent Library searches on this device, newest first; kept apart from catalogue searches. */
interface LibrarySearchHistoryRepository {
    val recentSearches: Flow<List<String>>
    suspend fun add(query: String)
    suspend fun remove(query: String)
    suspend fun clear()
}

/** The signed-in user's friends and requests; empty when signed out. */
interface FriendsRepository {
    val friends: Flow<List<Friend>>
    val requests: Flow<List<FriendRequest>>
    suspend fun refreshRequests()
    suspend fun refresh()
    suspend fun acceptRequest(requestId: String): Boolean
    suspend fun refuseRequest(requestId: String): Boolean
    suspend fun cancelRequest(requestId: String): Boolean
    /** Looks a user up by friend code; null when the code matches nobody. */
    suspend fun findByFriendCode(code: String): UserSummary?
    suspend fun sendRequest(userId: String): Boolean
    suspend fun undoFriendship(userId: String): Boolean
    suspend fun blockUser(userId: String): Boolean
}

/**
 * Direct messages with friends (`/profile/chats`), kept live by the realtime socket while Hydra is
 * in the foreground. Empty, and actions do nothing, when signed out.
 */
interface ChatRepository {
    /** Every conversation, newest first. */
    val conversations: Flow<List<ChatConversation>>

    val incomingMessages: Flow<String>

    /** Where fetching [conversations] stands, for the list's loading and retry states. */
    val conversationPaging: StateFlow<ConversationPaging>

    /** Fetches the next page of [conversations] from the API, or the first one when it never arrived. */
    fun loadMoreConversations()

    /** The API takes images right now (the `CHAT_IMAGES` feature). */
    val imagesEnabled: StateFlow<Boolean>

    /** Unread messages across every conversation. */
    val totalUnread: StateFlow<Int>

    /** Friends typing to you right now. */
    val typing: StateFlow<Set<String>>

    fun thread(friendId: String): StateFlow<ChatThread>

    /** Loads the latest messages, or catches up when some are loaded already. */
    suspend fun open(friend: UserSummary)

    suspend fun loadOlder(friendId: String)

    /**
     * Sends [text] and [images]; either may be empty. A message with images is held by the API while
     * it checks them, and only reaches the friend once they pass.
     */
    suspend fun send(friend: UserSummary, text: String, replyToSeq: Int?, images: List<ChatDraftImage> = emptyList()): ChatSendResult

    /** Sends a "Not sent" message again, as the same message. */
    suspend fun retry(friendId: String, messageId: String): ChatSendResult

    /** Drops one of your messages with images that wasn't sent. False when the API still holds it. */
    suspend fun dismiss(friendId: String, messageId: String): Boolean

    /** Prepares picked images (content URIs) for a composer already holding [held]. */
    suspend fun prepareImages(uris: List<String>, held: List<ChatDraftImage>): ChatImagePick

    /** Deletes the prepared copies of images taken out of the composer. */
    fun discardImages(images: List<ChatDraftImage>)

    /** Reports the friend's message [seq] to moderators, with up to 500 characters of [details]. */
    suspend fun report(friendId: String, seq: Int, reason: ChatReportReason, details: String): ChatReportResult

    /** Sets your one reaction on message [seq], or takes it back when [emoji] is null. */
    suspend fun react(friendId: String, seq: Int, emoji: String?): ChatReactResult

    /** Marks the loaded messages read, a moment after the last call. */
    fun markRead(friendId: String)

    suspend fun markRead(friendId: String, seq: Int): Boolean

    /** Tells the friend you're typing, at most every 3 seconds. */
    fun notifyTyping(friendId: String)

    /** The conversation on screen, whose arriving messages count as read; null when none is. */
    fun setVisibleConversation(friendId: String?)

    /** Hydra is on screen; the realtime socket is only open while it is. */
    fun setForeground(foreground: Boolean)

    /** Sites whose links from friends open without the "You're leaving Hydra" check. */
    val trustedLinkHosts: StateFlow<Set<String>>

    fun trustLinkHost(host: String)
}

interface OfficialChatRepository {
    val thread: StateFlow<ChatThread>
    val unreadCount: StateFlow<Int>
    suspend fun open()
    suspend fun loadOlder()
    fun markRead()
    fun setForeground(foreground: Boolean)

    companion object {
        const val SENDER_ID = "HYDRAOFC"
    }
}

/**
 * Profiles. [me] is the signed-in user (a guest placeholder when signed out); [profile] reads
 * Hydra users, with [SELF] for your own. Throws [NotFoundException] for unknown ids.
 */
interface ProfileRepository {
    val me: Flow<UserProfile>
    fun profile(userId: String): Flow<UserProfile>

    suspend fun badgeNames(): Set<String>?

    /**
     * One page of [userId]'s library (a real id, not [SELF]), [skip] games in. The first page is
     * kept for offline visits. Throws like [profile].
     */
    suspend fun libraryPage(
        userId: String,
        sort: ProfileLibrarySort,
        platform: ProfileLibraryPlatform,
        skip: Int,
        take: Int = LIBRARY_PAGE_SIZE,
    ): ProfileLibraryPage

    /** One page of [userId]'s souvenirs; an empty page when the viewer can't see them. Throws like [profile]. */
    suspend fun souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int = SOUVENIR_PAGE_SIZE): SouvenirPage

    /** One page of [userId]'s friends. Throws like [profile]. */
    suspend fun friendPage(userId: String, skip: Int, take: Int = FRIEND_PAGE_SIZE): FriendPage

    /** Likes a souvenir of [ownerId]'s, or takes the like back; false when the API refused. */
    suspend fun toggleSouvenirLike(ownerId: String, souvenirId: String): Boolean

    /** False when the report couldn't be sent. */
    suspend fun reportUser(userId: String, reason: ReportReason, description: String): Boolean

    suspend fun reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String): Boolean

    suspend fun setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility): Boolean

    suspend fun deleteSouvenir(souvenirId: String): Boolean

    suspend fun updateProfileDetails(displayName: String?, bio: String?): ProfileEditResult

    suspend fun uploadProfileImage(bytes: ByteArray, mimeType: String): ProfileEditResult

    suspend fun uploadBanner(bytes: ByteArray, mimeType: String): ProfileEditResult

    suspend fun removeBanner(): ProfileEditResult

    companion object {
        const val SELF = "me"
        const val GUEST = "guest"
        val PLACEHOLDER_IDS = setOf(SELF, GUEST)
        const val LIBRARY_PAGE_SIZE = 12
        const val SOUVENIR_PAGE_SIZE = 24
        const val FRIEND_PAGE_SIZE = 20
    }
}

interface RecompilationsRepository {
    val enabled: StateFlow<Boolean>

    suspend fun forGame(gameId: String): List<RecompilationSummary>

    suspend fun details(objectId: String, slug: String): RecompilationDetails

    suspend fun readme(objectId: String, slug: String, language: String): RecompilationReadme

    suspend fun releases(objectId: String, slug: String): List<RecompilationRelease>
}

interface CloudRepository {
    val cloudActive: StateFlow<Boolean>

    val confirmedMembership: StateFlow<Boolean?>

    val changes: SharedFlow<Unit>

    suspend fun cloudGames(): CloudGames

    suspend fun snapshot(gameId: String, recompilationSlug: String?): CloudSnapshot?

    suspend fun deleteSnapshot(gameId: String, recompilationSlug: String?): Boolean

    suspend fun backups(gameId: String): List<CloudBackup>

    suspend fun snapshotFiles(snapshotId: String): List<CloudSnapshotFile>

    suspend fun emulatorSaves(gameId: String): List<EmulatorSave>

    suspend fun renameEmulatorSave(saveId: String, label: String): Boolean

    suspend fun deleteEmulatorSave(saveId: String): Boolean

    suspend fun renameBackup(backupId: String, label: String): Boolean

    suspend fun setBackupPinned(backupId: String, pinned: Boolean): CloudBackupResult

    suspend fun deleteBackup(backupId: String): CloudBackupResult

    suspend fun gift(giftId: String): CloudGift

    suspend fun acceptGift(giftId: String): Boolean

    companion object {
        val BACKUP_SHOPS = setOf("steam", "launchbox")
        const val BACKUPS_PER_GAME = 4
        const val BACKUP_LABEL_MAX = 255
    }
}

interface LeaderboardsRepository {
    val features: StateFlow<LeaderboardFeatures>

    suspend fun viewer(): LeaderboardUser?

    suspend fun globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle

    suspend fun gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int): LeaderboardBundle

    suspend fun myGames(period: LeaderboardPeriod, scope: LeaderboardScope): List<MyGameRanking>

    suspend fun playActivity(): PlayActivity

    suspend fun friendStreaks(): List<FriendStreak>

    suspend fun report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String): LeaderboardReportResult

    companion object {
        val BOARD_SHOPS = setOf("steam", "epic", "launchbox")
        const val FULL_BOARD_SIZE = 100
        const val CARD_BOARD_SIZE = 10
        const val NEIGHBORS = 3

        fun hasBoard(gameId: String): Boolean =
            gameId.substringBefore(':') in BOARD_SHOPS && gameId.substringAfter(':', "").isNotBlank()
    }
}

interface ScreenshotsRepository {
    val features: StateFlow<ScreenshotFeatures>

    val changes: SharedFlow<ScreenshotChange>

    fun publish(screenshot: Screenshot)

    fun cached(ownerId: String, screenshotId: String): Screenshot?

    suspend fun userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?): ScreenshotPage

    suspend fun userScreenshotGames(userId: String): List<ScreenshotGameFilter>

    suspend fun screenshot(ownerId: String, screenshotId: String): Screenshot

    suspend fun gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?): ScreenshotPage

    suspend fun myGameScreenshots(gameId: String, cursor: String?): ScreenshotPage?

    suspend fun setLiked(ownerId: String, screenshotId: String, liked: Boolean): ScreenshotLike?

    suspend fun report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String): ScreenshotReportResult

    suspend fun update(screenshot: Screenshot, edit: ScreenshotEdit): ScreenshotEditResult

    suspend fun delete(screenshotId: String): Boolean

    suspend fun deleteMyGameScreenshots(gameId: String): ScreenshotBulkDeleteResult

    suspend fun comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?): ScreenshotCommentPage

    suspend fun postComment(ownerId: String, screenshotId: String, bodyHtml: String): ScreenshotCommentResult

    suspend fun editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String): ScreenshotCommentResult

    suspend fun deleteComment(ownerId: String, screenshotId: String, commentId: String): Boolean

    suspend fun voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote): VoteTally?

    suspend fun reportComment(ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String): ScreenshotReportResult
}

interface NotificationsRepository {
    val unreadCount: StateFlow<Int>
    val changes: Flow<Unit>
    suspend fun refreshCount()
    suspend fun page(skip: Int, take: Int = NOTIFICATION_PAGE_SIZE, unreadOnly: Boolean = false): NotificationPage
    suspend fun markRead(id: String): Boolean
    suspend fun markAllRead(): Boolean
    suspend fun delete(id: String, wasUnread: Boolean): Boolean
    suspend fun clearAll(): Boolean
    suspend fun fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?): HydraNotification

    companion object {
        const val NOTIFICATION_PAGE_SIZE = 20
    }
}

interface PushRepository {
    val availability: StateFlow<Boolean?>
    suspend fun register(installationId: String): Boolean
    suspend fun signedInUserId(): String?
    fun isCurrentUser(userId: String): Boolean
}

interface DisplayPreferencesRepository {
    val preferences: StateFlow<DisplayPreferences>
    fun setLibrarySort(sort: String)
    fun setLibraryView(view: String)
    fun setShowHiddenAchievementDescriptions(show: Boolean)
    fun setHideCommunityScreenshots(hide: Boolean)
    fun dismissReviewPrompt(at: Long)
    fun setLibraryFavoritesFirst(enabled: Boolean)
    fun setHideClassicsBookmark(hide: Boolean)
    fun setClassicsUseHeroLayout(enabled: Boolean)
    fun setAutoplayTrailers(mode: TrailerAutoplay)
    fun setLeaderboardScope(scope: LeaderboardScope)
    fun setUsageAnalytics(enabled: Boolean)
    fun setAppIcon(icon: AppIcon)
    fun acknowledgedSouvenirNotice(userId: String): String?
    fun acknowledgeSouvenirNotice(userId: String, visibility: String)
}

interface SearchHistoryRepository {
    val recentSearches: Flow<List<String>>
    suspend fun add(query: String)
    suspend fun remove(query: String)
    suspend fun clear()
}

interface SettingsRepository {
    val settings: Flow<UserSettings>

    val showsAdultGames: StateFlow<Boolean?>
    suspend fun refreshAccount()
    suspend fun setProfileVisibility(visibility: ProfileVisibility): Boolean
    suspend fun setSouvenirsVisibility(visibility: ProfileVisibility): Boolean
    suspend fun setScreenshotsVisibility(visibility: ProfileVisibility): Boolean
    suspend fun setScreenshotCommentsPolicy(policy: CommentsPolicy): Boolean
    suspend fun setAllowCloudGifts(allow: Boolean): Boolean
    suspend fun blockedUsers(): List<BlockedUser>
    suspend fun unblock(userId: String): Boolean
}

/**
 * The Hydra account session. Sign-in and sign-up both happen on Hydra's hosted page in a
 * web view, which finishes by navigating to `hydralauncher://auth?payload=…` (as on desktop).
 * Tokens never leave the data layer; Hydra API calls are signed and refreshed underneath.
 */
interface SessionRepository {
    val signedIn: StateFlow<Boolean>

    val restored: StateFlow<Boolean>

    /** Hosted sign-in page to load in the web view. */
    fun signInUrl(language: String): String

    suspend fun accountUpdateUrl(page: AccountPage, language: String): String?

    fun isAccountUpdatedCallback(url: String): Boolean

    /** Hosts the sign-in web view may browse; links anywhere else open in the browser. */
    fun isSignInHost(host: String): Boolean

    /** True for the auth page's final redirect, which carries the tokens. */
    fun isAuthCallback(url: String): Boolean

    /** Stores the tokens from [callbackUrl]; false when its payload can't be read. */
    suspend fun completeSignIn(callbackUrl: String): Boolean

    /** Ends the session here and on the server, then shows onboarding again. */
    suspend fun signOut()
}

/** Whether this install has been through the first-entrance splash and intro pages. */
interface OnboardingRepository {
    val completed: Flow<Boolean>
    suspend fun complete()

    /** Back to onboarding and its sign-in, e.g. after signing out. */
    suspend fun reset()
}

/**
 * Whether the device can reach the internet, as Android sees it. Advisory only: requests still
 * go out either way, and offline they fall back to the last saved copy.
 */
interface NetworkMonitor {
    val isOnline: StateFlow<Boolean>

    /** True on Wi-Fi and other networks that don't bill by the byte. */
    fun isUnmetered(): Boolean
    val unmetered: StateFlow<Boolean>
}

class NotFoundException(message: String) : Exception(message)

class AdultContentHiddenException : Exception("game/adult-content-hidden")

class ContentWithheldException(message: String) : Exception(message)
