package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

/*
 * Wire models for the public Hydra API (same endpoints the desktop launcher calls
 * without a session). Only fields the app uses are declared; unknown keys are ignored.
 */

@Serializable
data class ShopAssetsDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val coverImageUrl: String? = null,
    val genres: List<String> = emptyList(),
    val description: String? = null,
    val shortUrl: String? = null,
)

@Serializable
data class CatalogueSearchRequestDto(
    val title: String,
    val sortBy: String = "popularity",
    val sortOrder: String = "desc",
    val tags: List<Int> = emptyList(),
    val publishers: List<String> = emptyList(),
    val genres: List<String> = emptyList(),
    val developers: List<String> = emptyList(),
    val protondbSupportBadges: List<String> = emptyList(),
    val deckCompatibility: List<String> = emptyList(),
    /** `["launchbox"]` searches classics, like the desktop catalogue's Classics mode; null searches PC games. */
    val shops: List<String>? = null,
    /** Classics only: platform keys from [CatalogueFiltersDto.platforms], e.g. `n64`. */
    val platforms: List<String>? = null,
    /** 5 or more. */
    val take: Int,
    val skip: Int,
    val releaseYear: ReleaseYearRangeDto? = null,
    val recompilation: String? = null,
)

@Serializable
data class ReleaseYearRangeDto(val gte: Int? = null, val lte: Int? = null)

@Serializable
data class ProtonDbDto(
    val tier: String? = null,
    val score: Double? = null,
    val total: Int? = null,
    val deckCompatibility: String? = null,
)

/**
 * `GET catalogue/filters?shop=launchbox`: the classics' filter lists. Platforms are
 * `{"key","name"}` objects; older servers sent plain names, which the desktop also accepts.
 */
@Serializable
data class CatalogueFiltersDto(
    val platforms: List<JsonElement> = emptyList(),
    val genres: List<String> = emptyList(),
    val developers: List<String> = emptyList(),
    val publishers: List<String> = emptyList(),
)

@Serializable
data class CatalogueSearchResponseDto(
    val edges: List<CatalogueSearchResultDto> = emptyList(),
    val count: Int = 0,
)

@Serializable
data class CatalogueSearchResultDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val genres: List<String> = emptyList(),
    val releaseYear: Int? = null,
    val libraryImageUrl: String? = null,
    val developers: List<String> = emptyList(),
    val publishers: List<String> = emptyList(),
    /** LaunchBox console for classics, e.g. `Sony Playstation 2`. */
    val platform: String? = null,
    val recompilations: List<SearchRecompilationDto> = emptyList(),
)

@Serializable
data class ShopDetailsBatchRequestDto(val shop: String, val objectIds: List<String>, val language: String)

@Serializable
data class ShopDetailsBatchItemDto(val objectId: String, val skus: List<String> = emptyList())

@Serializable
data class SearchRecompilationDto(val slug: String, val name: String = "")

/**
 * `games/launchbox/{objectId}/shop-details`: LaunchBox store text and screenshots for a classic,
 * what the desktop's game page reads in place of Steam's app details.
 */
@Serializable
data class ShopDetailsDto(
    val title: String? = null,
    val platform: String? = null,
    /** Plain text, in the requested language when translated, else English. */
    val description: String? = null,
    /** `2005-10-18`. */
    val releaseDate: String? = null,
    val developers: List<String> = emptyList(),
    val publishers: List<String> = emptyList(),
    val genres: List<String> = emptyList(),
    val screenshots: List<String> = emptyList(),
)

/**
 * `games/epic/{objectId}/shop-details`: the Epic store page Hydra keeps for an Epic game, what
 * the desktop's game page falls back to when Epic's own store can't be reached.
 */
@Serializable
data class EpicShopDetailsDto(
    val title: String? = null,
    /** Sanitized HTML, in the requested language when translated, else English. */
    val description: String? = null,
    /** Plain text. */
    val shortDescription: String? = null,
    val developer: String? = null,
    val publisher: String? = null,
    val genres: List<String> = emptyList(),
    /** ISO date-time, e.g. `2023-10-27T00:00:00.000Z`. */
    val releaseDate: String? = null,
    val releaseYear: Int? = null,
    val screenshots: List<String> = emptyList(),
    val videos: List<EpicVideoDto>? = null,
)

@Serializable
data class EpicVideoDto(
    val url: String,
    val title: String? = null,
    val thumbnailUrl: String? = null,
    /** `application/x-mpegURL` for HLS, `video/mp4` or `video/webm` otherwise. */
    val contentType: String? = null,
)

@Serializable
data class SearchSuggestionDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
)

@Serializable
data class GameStatsDto(
    val playerCount: Long = 0,
    val averageScore: Double? = null,
    val reviewCount: Int = 0,
    /** Reviews per star score, keyed 1..5; absent from stats the API cached before it sent them. */
    val scoreDistribution: Map<Int, Int> = emptyMap(),
)

@Serializable
data class HowLongToBeatDto(
    val title: String,
    val duration: String,
    val accuracy: String? = null,
)

@Serializable
data class AchievementDto(
    val name: String,
    val displayName: String,
    val description: String? = null,
    val icon: String? = null,
    val icongray: String? = null,
    val hidden: Boolean = false,
    val points: Int? = null,
    val globalUnlockPercentage: Double? = null,
    val set: AchievementSetDto? = null,
)

@Serializable
data class ComparedAchievementsDto(
    val achievementsPointsTotal: Int = 0,
    val owner: ComparedOwnerDto = ComparedOwnerDto(),
    val target: ComparedTargetDto = ComparedTargetDto(),
    val achievements: List<ComparedAchievementDto> = emptyList(),
)

@Serializable
data class ComparedOwnerDto(
    val totalAchievementCount: Int = 0,
    val unlockedAchievementCount: Int = 0,
    val achievementsPointsEarnedSum: Int? = null,
)

@Serializable
data class ComparedTargetDto(
    val displayName: String = "",
    val profileImageUrl: String? = null,
    val totalAchievementCount: Int = 0,
    val unlockedAchievementCount: Int = 0,
    val achievementsPointsEarnedSum: Int? = null,
)

@Serializable
data class ComparedAchievementDto(
    val hidden: Boolean = false,
    val icon: String? = null,
    val displayName: String = "",
    val description: String? = null,
    val points: Int? = null,
    val globalUnlockPercentage: Double? = null,
    val set: AchievementSetDto? = null,
    val ownerStat: ComparedStatDto? = null,
    val targetStat: ComparedStatDto = ComparedStatDto(),
)

@Serializable
data class ComparedStatDto(val unlocked: Boolean = false, val unlockTime: Long? = null, val hardcoreUnlockTime: Long? = null)

@Serializable
data class AchievementSetDto(val id: Long, val name: String? = null, val order: Int = 0)

@Serializable
data class CombinedAchievementsDto(
    val canonicalId: String? = null,
    val achievements: List<CombinedAchievementDto> = emptyList(),
)

@Serializable
data class CombinedAchievementDto(val variants: List<CombinedAchievementVariantDto> = emptyList())

@Serializable
data class CombinedAchievementVariantDto(
    val shop: String,
    val objectId: String,
    val name: String,
    val unlockTime: Long? = null,
    val imageUrl: String? = null,
)

@Serializable
data class ReviewsResponseDto(
    val reviews: List<GameReviewDto> = emptyList(),
    val totalCount: Int = 0,
)

@Serializable
data class ReviewUserDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
)

@Serializable
data class ReviewGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
)

@Serializable
data class GameReviewDto(
    val id: String,
    val reviewHtml: String = "",
    val score: Int,
    val playTimeInSeconds: Long? = null,
    val upvotes: Int = 0,
    val downvotes: Int = 0,
    val answerCount: Int = 0,
    val createdAt: String,
    val user: ReviewUserDto,
    val game: ReviewGameDto? = null,
    val translations: Map<String, String> = emptyMap(),
    val detectedLanguage: String? = null,
    val isBlocked: Boolean = false,
    val hasUpvoted: Boolean = false,
    val hasDownvoted: Boolean = false,
    val recompilation: ReviewRecompilationDto? = null,
)

@Serializable
data class ReviewRecompilationDto(val slug: String, val name: String, val iconUrl: String? = null, val isPublished: Boolean = true)

/** A reply to a review; the API calls them answers. */
@Serializable
data class ReviewAnswerDto(
    val id: String,
    val answerHtml: String = "",
    val upvotes: Int = 0,
    val downvotes: Int = 0,
    val createdAt: String,
    val user: ReviewUserDto,
    val translations: Map<String, String> = emptyMap(),
    /** Blank when undetected. */
    val detectedLanguage: String? = null,
    val isBlocked: Boolean = false,
    val hasUpvoted: Boolean = false,
    val hasDownvoted: Boolean = false,
)

@Serializable
data class ReviewAnswersResponseDto(
    val answers: List<ReviewAnswerDto> = emptyList(),
    val totalCount: Int = 0,
)

@Serializable
data class CreateReviewAnswerRequestDto(val answerHtml: String)

/** Counts after a vote on a review or reply. */
@Serializable
data class VoteCountsDto(
    val upvotes: Int = 0,
    val downvotes: Int = 0,
)

@Serializable
data class UserReviewsResponseDto(
    val reviews: List<GameReviewDto> = emptyList(),
    val totalCount: Int = 0,
)

@Serializable
data class CurrentGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val coverImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val sessionDurationInSeconds: Long = 0,
)

@Serializable
data class UserFriendDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    /** Only sent for Hydra Cloud subscribers. */
    val backgroundImageUrl: String? = null,
    val currentGame: CurrentGameDto? = null,
    val isOnline: Boolean? = null,
)

@Serializable
data class UserGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val coverImageUrl: String? = null,
    val headerImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val customLibraryImageUrl: String? = null,
    val playTimeInSeconds: Long = 0,
    val lastTimePlayed: String? = null,
    val unlockedAchievementCount: Int = 0,
    val achievementCount: Int = 0,
    val isFavorite: Boolean = false,
    val isPinned: Boolean = false,
    val hasManuallyUpdatedPlaytime: Boolean = false,
    /** Imported from the Steam library linked to the profile. */
    val hasActiveSteamImport: Boolean = false,
    /** Imported from the Epic library linked to the profile. */
    val hasActiveEpicImport: Boolean = false,
)

@Serializable
data class UserRelationDto(
    val AId: String,
    val BId: String,
    val status: String,
)

@Serializable
data class UserProfileDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
    val bio: String = "",
    val profileVisibility: String = "PUBLIC",
    val souvenirsVisibility: String = "PUBLIC",
    val recentGames: List<UserGameDto> = emptyList(),
    val friends: List<UserFriendDto> = emptyList(),
    val totalFriends: Int? = null,
    val relation: UserRelationDto? = null,
    val currentGame: CurrentGameDto? = null,
    val hasActiveSubscription: Boolean = false,
    val karma: Int? = null,
    /** Badge names, unordered; titles and art come from the `GET /badges` catalogue. */
    val badges: List<String> = emptyList(),
    val badgesDetails: List<UserBadgeDto> = emptyList(),
)

@Serializable
data class UserBadgeDto(
    val badge: String,
    val unlockedAt: String? = null,
)

/** One entry of the localized badge catalogue (`GET /badges`). */
@Serializable
data class BadgeDto(
    val name: String,
    val title: String? = null,
    val description: String? = null,
    val badge: BadgeImageDto? = null,
)

@Serializable
data class BadgeImageDto(
    val url: String,
)

@Serializable
data class StatValueDto(
    val value: Long = 0,
    val topPercentile: Double? = null,
)

@Serializable
data class UserStatsDto(
    val libraryCount: Int = 0,
    val friendsCount: Int = 0,
    val totalPlayTimeInSeconds: StatValueDto = StatValueDto(),
    /** Only sent when the owner subscribes to Hydra Cloud. */
    val unlockedAchievementSum: Int? = null,
    val achievementsPointsEarnedSum: StatValueDto? = null,
)

@Serializable
data class UserLibraryDto(
    val library: List<UserGameDto> = emptyList(),
    val pinnedGames: List<UserGameDto> = emptyList(),
    val totalCount: Int? = null,
)

@Serializable
data class UserFriendsDto(
    val totalFriends: Int = 0,
    val friends: List<UserFriendDto> = emptyList(),
)

@Serializable
data class SouvenirsResponseDto(
    val items: List<SouvenirDto> = emptyList(),
    val total: Int = 0,
    val hiddenReason: String? = null,
    val hasReachedLimit: Boolean = false,
)

@Serializable
data class SouvenirAchievementDto(
    val name: String,
    val displayName: String,
    val description: String? = null,
    val achievementIcon: String? = null,
    val unlockTime: Long? = null,
    val isRare: Boolean? = null,
    val isPlatinum: Boolean? = null,
)

@Serializable
data class SouvenirDto(
    val id: String? = null,
    val imageUrl: String? = null,
    val capturedAt: Long = 0,
    val primaryAchievementName: String? = null,
    val achievements: List<SouvenirAchievementDto> = emptyList(),
    val objectId: String? = null,
    val shop: String? = null,
    val gameTitle: String? = null,
    val gameIconUrl: String? = null,
    val likeCount: Int = 0,
    val likedByMe: Boolean = false,
    val visibility: String? = null,
)

@Serializable
data class SouvenirVisibilityRequestDto(val visibility: String)

@Serializable
data class ImageUploadRequestDto(val imageExt: String, val imageLength: Long)

@Serializable
data class ProfileImageUploadDto(val presignedUrl: String, val profileImageUrl: String)

@Serializable
data class BackgroundImageUploadDto(val presignedUrl: String, val backgroundImageUrl: String)

/** Body of a profile or souvenir report; [reason] is hate, sexual_content, violence, spam or other. */
@Serializable
data class ReportRequestDto(
    val reason: String,
    val description: String? = null,
)
