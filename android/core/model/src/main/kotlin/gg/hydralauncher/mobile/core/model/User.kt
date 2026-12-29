package gg.hydralauncher.mobile.core.model

data class UserSummary(
    val id: String,
    val displayName: String,
    /** Remote avatar; null falls back to a monogram tile. */
    val avatarUrl: String?,
    val isCloudSubscriber: Boolean,
)

/** [Unknown] when we can't see it (anonymous access to someone else's profile). */
enum class Presence { InGame, Online, Offline, Unknown }

data class CurrentGame(
    val game: GameSummary,
    val sessionMinutes: Int,
    val iconUrl: String? = null,
)

data class Friend(
    val user: UserSummary,
    val presence: Presence,
    val currentGame: CurrentGame?,
    /** Profile banner shown behind the friend row; Hydra Cloud only. */
    val bannerUrl: String? = null,
)

data class FriendRequest(
    val id: String,
    val user: UserSummary,
    val direction: Direction,
    val createdAt: Long,
) {
    enum class Direction { Received, Sent }
}

/**
 * Relationship between the signed-in user and the profile being viewed.
 * [Unknown] for real Hydra users the mocked account can't befriend yet.
 */
enum class Relation { Self, Friends, None, RequestSent, RequestReceived, Unknown }

data class ProfileStats(
    val games: Int,
    val playtimeHours: Int,
    val friends: Int,
    /** "Top 3%" rank for playtime; null when the API didn't rank it. */
    val playtimeTopPercent: Double? = null,
    /** Achievements and Hydra points are only shared by Hydra Cloud subscribers; null otherwise. */
    val achievementsUnlocked: Int? = null,
    val points: Long? = null,
    val pointsTopPercent: Double? = null,
    val karma: Int? = null,
)

data class RecentGame(
    val game: GameSummary,
    val playtimeMinutes: Int,
    val lastPlayedAt: Long,
    val achievementsUnlocked: Int,
    val achievementsTotal: Int,
    val isPlayingNow: Boolean,
    val hasCustomCover: Boolean = false,
)

data class Souvenir(
    val id: String,
    val game: GameSummary,
    val achievementName: String,
    val achievementDescription: String?,
    val achievementIconUrl: String,
    val screenshotUrl: String,
    val likes: Int,
    val capturedAt: Long,
    val unlockedAt: Long,
    val likedByMe: Boolean = false,
    val isRare: Boolean = false,
    /** The achievement that completed the game. */
    val isPlatinum: Boolean = false,
    /** Achievements unlocked in the same moment, besides the main one. */
    val otherAchievements: Int = 0,
    val visibility: ProfileVisibility? = null,
    val gameIconUrl: String? = null,
)

/** Server-side souvenir orders, as on desktop. */
enum class SouvenirSort { Recent, Oldest, Rarest }

data class SouvenirPage(
    val souvenirs: List<Souvenir>,
    val total: Int,
    /** Where the next page starts; null at the end. */
    val nextSkip: Int?,
    val hidden: SouvenirsHidden? = null,
    val limitReached: Boolean = false,
)

enum class SouvenirsHidden { FriendsOnly, Private }

data class Badge(
    val name: String,
    val title: String,
    val description: String,
    /** PNG, WebP or animated GIF on the Hydra CDN. */
    val imageUrl: String,
    /** 0 when the API didn't say. */
    val unlockedAt: Long,
)

data class UserProfile(
    val user: UserSummary,
    val backgroundUrl: String?,
    /** Only known for your own profile. */
    val friendCode: String?,
    val presence: Presence,
    val currentGame: CurrentGame?,
    val stats: ProfileStats,
    val relation: Relation,
    val recentGames: List<RecentGame>,
    val reviews: List<Review>,
    val souvenirs: List<Souvenir>,
    val bio: String = "",
    /** The owner hides library, reviews and souvenirs from this viewer. */
    val isPrivate: Boolean = false,
    /** Newest first. Shown even on private profiles. */
    val badges: List<Badge> = emptyList(),
    /** A few of their friends, as the profile shares them; [ProfileStats.friends] counts them all. */
    val friends: List<Friend> = emptyList(),
    /** All souvenirs, of which [souvenirs] is the first page. */
    val souvenirsTotal: Int = souvenirs.size,
    val souvenirsHidden: SouvenirsHidden? = null,
    val souvenirsLimitReached: Boolean = false,
)

/** Profile library orders, as on desktop. Achievements needs the owner's Hydra Cloud. */
enum class ProfileLibrarySort { PlayedRecently, Playtime, Achievements }

/** The desktop's platform filter: everything, PC games (Steam and Epic) or classics. */
enum class ProfileLibraryPlatform { All, Pc, Classics }

data class ProfileLibraryPage(
    val games: List<LibraryGame>,
    /** Pinned games, in pin order; the same with every page. */
    val pinned: List<LibraryGame>,
    /** All games matching the filter, when the API says. */
    val total: Int?,
    val nextSkip: Int?,
)

data class FriendPage(
    val friends: List<Friend>,
    val total: Int,
    val nextSkip: Int?,
)

/** Why a profile or souvenir is reported, as on desktop. */
enum class ReportReason { Hate, SexualContent, Violence, Spam, Other }

data class CloudSubscription(
    val expiresAt: Long,
    val active: Boolean,
    val renewing: Boolean,
)

enum class ProfileVisibility { Public, FriendsOnly, Private }

enum class CommentsPolicy { Everyone, Friends, Nobody }

data class UserSettings(
    val profileVisibility: ProfileVisibility,
    val appVersion: String,
    val appBuild: Int,
    val cloud: CloudSubscription?,
    val souvenirsVisibility: ProfileVisibility? = null,
    val screenshotsVisibility: ProfileVisibility? = null,
    val screenshotCommentsPolicy: CommentsPolicy? = null,
    val allowCloudGifts: Boolean = true,
    val username: String? = null,
    val email: String? = null,
)

data class BlockedUser(val user: UserSummary, val blockedAt: Long)

enum class ProfileEditResult { Saved, Failed, NeedsCloud, TooLarge, Unsupported, Unreadable }

object ProfileTextLimits {
    const val BIO_LENGTH = 255
}

object ProfileImageLimits {
    const val AVATAR_BYTES = 10 * 1024 * 1024
    const val BANNER_BYTES = 20 * 1024 * 1024
}
