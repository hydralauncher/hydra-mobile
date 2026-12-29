package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

/*
 * Wire models for the signed-in user's endpoints (`/profile/…`), the same ones the desktop
 * launcher syncs with. Ids are Hydra's 8-character encoded ids; a user's id is also their
 * friend code.
 */

@Serializable
data class MeDto(
    val id: String,
    val username: String = "",
    val email: String? = null,
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
    val bio: String = "",
    val profileVisibility: String = "PUBLIC",
    val language: String? = null,
    val subscription: SubscriptionDto? = null,
    val souvenirsVisibility: String? = null,
    val screenshotsVisibility: String? = null,
    val screenshotCommentsPolicy: String? = null,
    val allowCloudGifts: Boolean? = null,
    val showAdultGames: Boolean? = null,
)

@Serializable
data class SubscriptionDto(
    val status: String? = null,
    /** ISO instant; the plan is active while it's in the future. */
    val expiresAt: String? = null,
    val plan: PlanDto? = null,
)

@Serializable
data class PlanDto(val type: String? = null)

/** Only the given fields change; nulls are left out of the request. */
@Serializable
data class UpdateProfileRequestDto(
    val profileVisibility: String? = null,
    val souvenirsVisibility: String? = null,
    val screenshotsVisibility: String? = null,
    val screenshotCommentsPolicy: String? = null,
    val allowCloudGifts: Boolean? = null,
    val displayName: String? = null,
    val bio: String? = null,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
    val language: String? = null,
)

@Serializable
data class BlocksPageDto(
    val totalBlocks: Int = 0,
    val blocks: List<BlockedUserDto> = emptyList(),
)

@Serializable
data class BlockedUserDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val createdAt: String? = null,
)

/** An entry of `GET /profile/games`, which answers with a bare array. */
@Serializable
data class LibraryGameDto(
    /** The library entry's own id; `DELETE profile/games/achievements/{id}` takes it. */
    val id: String? = null,
    val objectId: String,
    val shop: String,
    val title: String = "",
    /** `hydra` for games played through the launcher, `steam` or `epic` for imported ones. */
    val source: String? = null,
    val iconUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val coverImageUrl: String? = null,
    val customLibraryImageUrl: String? = null,
    val customLibraryHeroImageUrl: String? = null,
    val customLogoImageUrl: String? = null,
    val customIconUrl: String? = null,
    val playTimeInSeconds: Long = 0,
    /** Seconds split by where they were played; when present it replaces [playTimeInSeconds]. */
    val runtimeByPlatform: RuntimeByPlatformDto? = null,
    val hasManuallyUpdatedPlaytime: Boolean = false,
    val lastTimePlayed: String? = null,
    val achievementCount: Int = 0,
    val unlockedAchievementCount: Int = 0,
    val isFavorite: Boolean = false,
    val isPinned: Boolean = false,
    val isHiddenFromOthers: Boolean = false,
    val collectionIds: List<String> = emptyList(),
    val collectionPositions: Map<String, Int> = emptyMap(),
    /** LaunchBox console name for classics, e.g. `Sony Playstation 2`. */
    val platform: String? = null,
    val hasActiveSteamImport: Boolean = false,
    /** In the Epic library linked to the profile, played or not. */
    val hasActiveEpicImport: Boolean = false,
    /** Shared by the Steam and Epic copies of one game, which the desktop shows as one card. */
    val canonicalId: String? = null,
    /** The store page this copy stands for: Steam's when an Epic copy has a confirmed Steam equivalent. */
    val catalogueGame: CatalogueGameDto? = null,
)

@Serializable
data class LibraryChangesDto(
    val games: List<LibraryGameDto>,
    val removed: List<RemovedLibraryGameDto>,
    val total: Int,
    val syncedAt: String,
    val nextCursor: String? = null,
    val hiddenAdultGames: Int? = null,
)

@Serializable
data class RemovedLibraryGameDto(val shop: String, val objectId: String)

@Serializable
data class OwnedGameDto(val isConcealed: Boolean = false)

@Serializable
data class CatalogueGameDto(
    val shop: String,
    val objectId: String,
)

@Serializable
data class RuntimeByPlatformDto(
    val hydra: Long? = null,
    val steam: Long? = null,
    val epic: Long? = null,
)

@Serializable
data class CollectionDto(
    val id: String,
    val name: String,
    val gamesCount: Int = 0,
)

/** Creates a collection (POST) or renames one (PUT). */
@Serializable
data class CreateCollectionRequestDto(val name: String)

/** Replaces the game's whole set of collections; empty clears it. */
@Serializable
data class SetCollectionsRequestDto(val collectionIds: List<String>)

@Serializable
data class CollectionOrderRequestDto(val games: List<CollectionOrderGameDto>)

@Serializable
data class CollectionOrderGameDto(val shop: String, val objectId: String)

/** Hydra playtime only; Steam's share stays as Steam reports it. */
@Serializable
data class UpdatePlaytimeRequestDto(val playTimeInSeconds: Long)

/** `GET games/{shop}/{objectId}/artwork/{kind}`: SteamGridDB images for one kind. */
@Serializable
data class ArtworkListDto(
    val success: Boolean = true,
    val data: List<ArtworkItemDto> = emptyList(),
)

@Serializable
data class ArtworkItemDto(
    val id: Long,
    val url: String,
    val thumb: String? = null,
)

/** [source] is `steamgriddb` for a picked image, `upload` for your own. */
@Serializable
data class SetArtworkRequestDto(
    val source: String,
    val url: String,
)

/** [imageExt] is png, jpg, webp or gif. */
@Serializable
data class ArtworkUploadRequestDto(
    val imageExt: String,
    val imageLength: Long,
)

/** PUT the image bytes to [presignedUrl], then save [imageUrl] as the artwork. */
@Serializable
data class ArtworkUploadUrlDto(
    val presignedUrl: String,
    val imageUrl: String,
)

/** `id` is the other user's id, not the request's. */
@Serializable
data class FriendRequestDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val createdAt: String? = null,
    /** `SENT` or `RECEIVED`. */
    val type: String,
)

@Serializable
data class SendFriendRequestDto(val friendCode: String)

/** `ACCEPTED` or `REFUSED`; only valid for requests you received. */
@Serializable
data class AnswerFriendRequestDto(val requestState: String)

/** [score] is 1–5 stars, like the desktop's review form. */
@Serializable
data class CreateReviewRequestDto(
    val reviewHtml: String,
    val score: Int,
    val recompilationSlug: String? = null,
)

@Serializable
data class ReviewCheckDto(val hasReviewed: Boolean = false)

/** One of your unlocked achievements (`GET /users/{id}/games/achievements`). */
@Serializable
data class UnlockedAchievementDto(
    val name: String,
    /** Epoch millis. */
    val unlockTime: Long? = null,
    val imageUrl: String? = null,
)
