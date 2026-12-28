package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.AnswerFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.ArtworkListDto
import gg.hydralauncher.mobile.core.network.model.ArtworkUploadRequestDto
import gg.hydralauncher.mobile.core.network.model.ArtworkUploadUrlDto
import gg.hydralauncher.mobile.core.network.model.BackgroundImageUploadDto
import gg.hydralauncher.mobile.core.network.model.BadgeDto
import gg.hydralauncher.mobile.core.network.model.BlocksPageDto
import gg.hydralauncher.mobile.core.network.model.CatalogueFiltersDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchRequestDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchResponseDto
import gg.hydralauncher.mobile.core.network.model.ChatAttachmentRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatAttachmentReservationDto
import gg.hydralauncher.mobile.core.network.model.ChatConversationsPageDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageDto
import gg.hydralauncher.mobile.core.network.model.ChatMessagesPageDto
import gg.hydralauncher.mobile.core.network.model.ChatReactionRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatReactionsDto
import gg.hydralauncher.mobile.core.network.model.ChatReportRequestDto
import gg.hydralauncher.mobile.core.network.model.ChatUnreadCountDto
import gg.hydralauncher.mobile.core.network.model.ChatUnreadSummaryDto
import gg.hydralauncher.mobile.core.network.model.CloudGiftDto
import gg.hydralauncher.mobile.core.network.model.CloudSavesUsageDto
import gg.hydralauncher.mobile.core.network.model.CloudSnapshotDto
import gg.hydralauncher.mobile.core.network.model.CollectionDto
import gg.hydralauncher.mobile.core.network.model.CollectionOrderRequestDto
import gg.hydralauncher.mobile.core.network.model.CombinedAchievementsDto
import gg.hydralauncher.mobile.core.network.model.CreateCollectionRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewAnswerRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewRequestDto
import gg.hydralauncher.mobile.core.network.model.EmulationSaveDto
import gg.hydralauncher.mobile.core.network.model.EmulationSaveLabelDto
import gg.hydralauncher.mobile.core.network.model.EpicShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.FriendRequestDto
import gg.hydralauncher.mobile.core.network.model.FriendStreaksDto
import gg.hydralauncher.mobile.core.network.model.GameArtifactDto
import gg.hydralauncher.mobile.core.network.model.GameArtifactLabelDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.HowLongToBeatDto
import gg.hydralauncher.mobile.core.network.model.ImageUploadRequestDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardBundleDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardMyGamesDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardReportRequestDto
import gg.hydralauncher.mobile.core.network.model.LibraryChangesDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.MarkChatReadRequestDto
import gg.hydralauncher.mobile.core.network.model.MarkNotificationReadDto
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.NotificationCountDto
import gg.hydralauncher.mobile.core.network.model.NotificationsPageDto
import gg.hydralauncher.mobile.core.network.model.OfficialMarkReadRequestDto
import gg.hydralauncher.mobile.core.network.model.OfficialMessagesDto
import gg.hydralauncher.mobile.core.network.model.OwnedGameDto
import gg.hydralauncher.mobile.core.network.model.PlayActivityDto
import gg.hydralauncher.mobile.core.network.model.ProfileImageUploadDto
import gg.hydralauncher.mobile.core.network.model.ProtonDbDto
import gg.hydralauncher.mobile.core.network.model.RealtimeTokenDto
import gg.hydralauncher.mobile.core.network.model.RecompilationDetailsDto
import gg.hydralauncher.mobile.core.network.model.RecompilationReadmeDto
import gg.hydralauncher.mobile.core.network.model.RecompilationReleasesDto
import gg.hydralauncher.mobile.core.network.model.RecompilationSummaryDto
import gg.hydralauncher.mobile.core.network.model.RegisterPushTokenRequestDto
import gg.hydralauncher.mobile.core.network.model.ReportRequestDto
import gg.hydralauncher.mobile.core.network.model.ReviewAnswerDto
import gg.hydralauncher.mobile.core.network.model.ReviewAnswersResponseDto
import gg.hydralauncher.mobile.core.network.model.ReviewCheckDto
import gg.hydralauncher.mobile.core.network.model.ReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotBulkDeleteDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentRequestDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentVoteDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotCommentsPageDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotGamesDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotLikeDto
import gg.hydralauncher.mobile.core.network.model.ScreenshotPageDto
import gg.hydralauncher.mobile.core.network.model.SearchSuggestionDto
import gg.hydralauncher.mobile.core.network.model.SendChatMessageRequestDto
import gg.hydralauncher.mobile.core.network.model.SendFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.SetArtworkRequestDto
import gg.hydralauncher.mobile.core.network.model.SetCollectionsRequestDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsBatchItemDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsBatchRequestDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.SnapshotManifestDto
import gg.hydralauncher.mobile.core.network.model.SouvenirVisibilityRequestDto
import gg.hydralauncher.mobile.core.network.model.SubscriptionUsageDto
import gg.hydralauncher.mobile.core.network.model.UnlockedAchievementDto
import gg.hydralauncher.mobile.core.network.model.UpdatePlaytimeRequestDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import gg.hydralauncher.mobile.core.network.model.UpdateScreenshotRequestDto
import gg.hydralauncher.mobile.core.network.model.UserFriendsDto
import gg.hydralauncher.mobile.core.network.model.UserLibraryDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import gg.hydralauncher.mobile.core.network.model.UserReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.UserStatsDto
import gg.hydralauncher.mobile.core.network.model.VoteCountsDto
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import okhttp3.ResponseBody
import retrofit2.Response
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.GET
import retrofit2.http.PATCH
import retrofit2.http.POST
import retrofit2.http.PUT
import retrofit2.http.Path
import retrofit2.http.Query
import retrofit2.http.QueryMap

/**
 * The Hydra API. Requests carry the session's Bearer token when signed in (see
 * `HydraAuthInterceptor`); the `profile/…` endpoints need it, the rest work anonymously.
 * Lists enforce `5 <= take <= 100` server-side, and paged ones have no defaults.
 * Library, souvenirs and user queries filter by shop with a repeated `shop` param.
 */
interface HydraApi {
    /** Feature flags switched on for everyone, such as `CHAT_IMAGES`. */
    @GET("features")
    suspend fun features(): List<String>

    @PUT("profile/push-token")
    suspend fun registerPushToken(@Body request: RegisterPushTokenRequestDto)

    @GET("catalogue/featured")
    suspend fun featured(@Query("language") language: String): List<ShopAssetsDto>

    /** [category] is `hot`, `weekly` or `achievements`. */
    @GET("catalogue/{category}")
    suspend fun catalogue(
        @Path("category") category: String,
        @Query("take") take: Int = 12,
        @Query("skip") skip: Int = 0,
    ): List<ShopAssetsDto>

    @POST("catalogue/search")
    suspend fun search(@Body request: CatalogueSearchRequestDto): CatalogueSearchResponseDto

    /** Steam's genres in [language] (en, es, pt, ru or fr). Every language lists them in the same order. */
    @GET("catalogue/steam/genres")
    suspend fun steamGenres(@Query("language") language: String): List<String>

    /** Steam's user tags in [language] (en, es, pt, ru or fr), by name; search filters on the ids. */
    @GET("catalogue/steam/tags")
    suspend fun steamTags(@Query("language") language: String): Map<String, Int>

    /** Every Steam developer the catalogue knows, about 75,000. */
    @GET("catalogue/steam/developers")
    suspend fun steamDevelopers(): List<String>

    /** Every Steam publisher the catalogue knows, about 60,000. */
    @GET("catalogue/steam/publishers")
    suspend fun steamPublishers(): List<String>

    /** Filter lists for [shop]'s catalogue; the desktop asks for `launchbox` (classics). */
    @GET("catalogue/filters")
    suspend fun catalogueFilters(@Query("shop") shop: String): CatalogueFiltersDto?

    @GET("catalogue/search/suggestions")
    suspend fun suggestions(
        @Query("query") query: String,
        @Query("limit") limit: Int = 3,
        @Query("shop") shop: String = "steam",
    ): List<SearchSuggestionDto>

    @GET("catalogue/{shop}/{objectId}/similar")
    suspend fun similar(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("take") take: Int = 9,
    ): List<ShopAssetsDto>

    @GET("games/{shop}/{objectId}/assets")
    suspend fun assets(@Path("shop") shop: String, @Path("objectId") objectId: String): ShopAssetsDto?

    /**
     * Store text and screenshots for a classic (`launchbox`); Steam games read Steam's app details
     * instead. [language] is a locale tag like `pt-BR`; untranslated text falls back to English.
     * The body is `null` for an unknown game.
     */
    @GET("games/{shop}/{objectId}/shop-details")
    suspend fun shopDetails(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("language") language: String,
    ): ShopDetailsDto?

    /** The same route for an Epic game, which answers in Epic's own shape; `null` when Hydra has no page for it. */
    @GET("games/epic/{objectId}/shop-details")
    suspend fun epicShopDetails(
        @Path("objectId") objectId: String,
        @Query("language") language: String,
    ): EpicShopDetailsDto?

    @GET("games/{shop}/{objectId}/stats")
    suspend fun stats(@Path("shop") shop: String, @Path("objectId") objectId: String): GameStatsDto

    @GET("games/{shop}/{objectId}/how-long-to-beat")
    suspend fun howLongToBeat(@Path("shop") shop: String, @Path("objectId") objectId: String): List<HowLongToBeatDto>?

    @GET("games/{shop}/{objectId}/protondb")
    suspend fun protonDb(@Path("shop") shop: String, @Path("objectId") objectId: String): ProtonDbDto?

    @GET("games/{shop}/{objectId}/achievements")
    suspend fun achievements(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("language") language: String,
    ): List<AchievementDto>

    /** [sortBy]: newest, oldest, score_high, score_low, most_voted. */
    @GET("games/{shop}/{objectId}/reviews")
    suspend fun reviews(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("sortBy") sortBy: String,
        @Query("take") take: Int = 20,
        @Query("skip") skip: Int = 0,
        @Query("recompilationSlug") recompilationSlug: String? = null,
    ): ReviewsResponseDto

    @GET("games/{shop}/{objectId}/reviews/check")
    suspend fun reviewCheck(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("recompilationSlug") recompilationSlug: String? = null,
    ): ReviewCheckDto

    /** Replies to a review, oldest first. Your own replies show even while held for moderation. */
    @GET("games/{shop}/{objectId}/reviews/{reviewId}/answers")
    suspend fun reviewAnswers(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Query("take") take: Int = 20,
        @Query("skip") skip: Int = 0,
    ): ReviewAnswersResponseDto

    /** The badge catalogue; [locale] falls back to English server-side. */
    @GET("badges")
    suspend fun badges(@Query("locale") locale: String): List<BadgeDto>

    @GET("users/{userId}")
    suspend fun user(
        @Path("userId") userId: String,
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserProfileDto

    @GET("users/{userId}/stats")
    suspend fun userStats(
        @Path("userId") userId: String,
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserStatsDto

    /**
     * [sortBy]: playedRecently, playtime, achievementCount. Pinned games come back with every
     * page. The API already merges the Steam and Epic copies of one game into a single entry.
     */
    @GET("users/{userId}/library")
    suspend fun userLibrary(
        @Path("userId") userId: String,
        @Query("take") take: Int = 12,
        @Query("skip") skip: Int = 0,
        @Query("sortBy") sortBy: String = "playedRecently",
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserLibraryDto

    @GET("users/{userId}/reviews")
    suspend fun userReviews(@Path("userId") userId: String): UserReviewsResponseDto

    @GET("users/{userId}/friends")
    suspend fun userFriends(
        @Path("userId") userId: String,
        @Query("take") take: Int = 20,
        @Query("skip") skip: Int = 0,
    ): UserFriendsDto

    /** [sortBy]: recent, oldest, rare. Returns an empty body when the caller can't see them; decode with [HydraJson]. */
    @GET("users/{userId}/souvenirs")
    suspend fun userSouvenirs(
        @Path("userId") userId: String,
        @Query("take") take: Int = 24,
        @Query("skip") skip: Int = 0,
        @Query("sortBy") sortBy: String = "recent",
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
        /** Achievement names and descriptions come back in this language; the API defaults to English. */
        @Query("language") language: String? = null,
    ): ResponseBody

    @POST("games/shop-details")
    suspend fun shopDetailsBatch(@Body request: ShopDetailsBatchRequestDto): List<ShopDetailsBatchItemDto>

    @GET("profile/achievements/combined")
    suspend fun combinedAchievements(
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("language") language: String,
    ): CombinedAchievementsDto

    @GET("users/{userId}/games/achievements/compare")
    suspend fun comparedAchievements(
        @Path("userId") userId: String,
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("language") language: String,
    ): JsonElement

    /** Only your unlocked achievements; `[]` when the game isn't in your library. */
    @GET("users/{userId}/games/achievements")
    suspend fun unlockedAchievements(
        @Path("userId") userId: String,
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("language") language: String,
    ): List<UnlockedAchievementDto>

    @POST("games/{shop}/{objectId}/reviews")
    suspend fun postReview(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Body request: CreateReviewRequestDto,
    )

    /** [vote] is `upvote` or `downvote`; casting the same vote again takes it back. */
    @PUT("games/{shop}/{objectId}/reviews/{reviewId}/{vote}")
    suspend fun voteReview(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Path("vote") vote: String,
    ): VoteCountsDto

    @DELETE("games/{shop}/{objectId}/reviews/{reviewId}")
    suspend fun deleteReview(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
    )

    /** Returns the new reply, already upvoted by you as the API does for every author. */
    @POST("games/{shop}/{objectId}/reviews/{reviewId}/answers")
    suspend fun postReviewAnswer(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Body request: CreateReviewAnswerRequestDto,
    ): ReviewAnswerDto

    /** Only your own replies. */
    @DELETE("games/{shop}/{objectId}/reviews/{reviewId}/answers/{answerId}")
    suspend fun deleteReviewAnswer(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Path("answerId") answerId: String,
    )

    @POST("games/{shop}/{objectId}/reviews/{reviewId}/report")
    suspend fun reportReview(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Body request: ReportRequestDto,
    )

    @POST("games/{shop}/{objectId}/reviews/{reviewId}/answers/{answerId}/report")
    suspend fun reportReviewAnswer(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Path("answerId") answerId: String,
        @Body request: ReportRequestDto,
    )

    /** Like [voteReview], for a reply. */
    @PUT("games/{shop}/{objectId}/reviews/{reviewId}/answers/{answerId}/{vote}")
    suspend fun voteReviewAnswer(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("reviewId") reviewId: String,
        @Path("answerId") answerId: String,
        @Path("vote") vote: String,
    ): VoteCountsDto

    @POST("users/{userId}/block")
    suspend fun blockUser(@Path("userId") userId: String)

    @POST("users/{userId}/unblock")
    suspend fun unblockUser(@Path("userId") userId: String)

    @GET("profile/blocks")
    suspend fun blocks(@Query("take") take: Int, @Query("skip") skip: Int): BlocksPageDto

    @POST("users/{userId}/report")
    suspend fun reportUser(@Path("userId") userId: String, @Body request: ReportRequestDto)

    @POST("users/{userId}/report")
    suspend fun reportLeaderboardEntry(@Path("userId") userId: String, @Body request: LeaderboardReportRequestDto)

    @GET("leaderboards")
    suspend fun leaderboards(
        @Query("window") window: String,
        @Query("scope") scope: String,
        @Query("take") take: Int,
        @Query("neighbors") neighbors: Int,
    ): LeaderboardBundleDto

    @GET("games/{shop}/{objectId}/leaderboards")
    suspend fun gameLeaderboards(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("range") range: String,
        @Query("scope") scope: String,
        @Query("take") take: Int,
        @Query("neighbors") neighbors: Int,
    ): LeaderboardBundleDto

    @GET("leaderboards/me/games")
    suspend fun myLeaderboardGames(@Query("window") window: String, @Query("scope") scope: String): LeaderboardMyGamesDto

    @GET("users/me/play-activity")
    suspend fun playActivity(@Query("weeks") weeks: Int): PlayActivityDto

    @GET("users/me/friends/streaks")
    suspend fun friendStreaks(): FriendStreaksDto

    /** Likes [souvenirId], or takes the like back when it's already yours. */
    @POST("users/{userId}/souvenirs/{souvenirId}/like")
    suspend fun likeSouvenir(@Path("userId") userId: String, @Path("souvenirId") souvenirId: String)

    @POST("users/{userId}/souvenirs/{souvenirId}/report")
    suspend fun reportSouvenir(
        @Path("userId") userId: String,
        @Path("souvenirId") souvenirId: String,
        @Body request: ReportRequestDto,
    )

    @GET("users/{userId}/screenshots")
    suspend fun userScreenshots(
        @Path("userId") userId: String,
        @Query("sort") sort: String,
        @Query("cursor") cursor: String? = null,
        @Query("shop") shop: String? = null,
        @Query("objectId") objectId: String? = null,
        @Query("take") take: Int = 24,
    ): ScreenshotPageDto

    @GET("users/{userId}/screenshots/games")
    suspend fun userScreenshotGames(@Path("userId") userId: String): ScreenshotGamesDto

    @GET("users/{userId}/screenshots/{id}")
    suspend fun screenshot(@Path("userId") userId: String, @Path("id") id: String): ScreenshotDto

    @GET("games/{shop}/{objectId}/screenshots")
    suspend fun gameScreenshots(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("sort") sort: String,
        @Query("cursor") cursor: String? = null,
        @Query("take") take: Int = 24,
    ): ScreenshotPageDto

    @PUT("users/{userId}/screenshots/{id}/like")
    suspend fun likeScreenshot(@Path("userId") userId: String, @Path("id") id: String): ScreenshotLikeDto

    @DELETE("users/{userId}/screenshots/{id}/like")
    suspend fun unlikeScreenshot(@Path("userId") userId: String, @Path("id") id: String): ScreenshotLikeDto

    @POST("users/{userId}/screenshots/{id}/report")
    suspend fun reportScreenshot(@Path("userId") userId: String, @Path("id") id: String, @Body request: ReportRequestDto)

    @PATCH("profile/screenshots/{id}")
    suspend fun updateScreenshot(@Path("id") id: String, @Body request: UpdateScreenshotRequestDto): ScreenshotDto

    @DELETE("profile/screenshots/{id}")
    suspend fun deleteScreenshot(@Path("id") id: String)

    @DELETE("profile/screenshots")
    suspend fun deleteGameScreenshots(@Query("shop") shop: String, @Query("objectId") objectId: String): ScreenshotBulkDeleteDto

    @GET("users/{userId}/screenshots/{id}/comments")
    suspend fun screenshotComments(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Query("sort") sort: String,
        @Query("cursor") cursor: String? = null,
        @Query("take") take: Int = 20,
    ): ScreenshotCommentsPageDto

    @POST("users/{userId}/screenshots/{id}/comments")
    suspend fun postScreenshotComment(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Body request: ScreenshotCommentRequestDto,
    ): ScreenshotCommentDto

    @PATCH("users/{userId}/screenshots/{id}/comments/{commentId}")
    suspend fun editScreenshotComment(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Path("commentId") commentId: String,
        @Body request: ScreenshotCommentRequestDto,
    ): ScreenshotCommentDto

    @DELETE("users/{userId}/screenshots/{id}/comments/{commentId}")
    suspend fun deleteScreenshotComment(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Path("commentId") commentId: String,
    )

    @PUT("users/{userId}/screenshots/{id}/comments/{commentId}/{vote}")
    suspend fun voteScreenshotComment(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Path("commentId") commentId: String,
        @Path("vote") vote: String,
    ): ScreenshotCommentVoteDto

    @POST("users/{userId}/screenshots/{id}/comments/{commentId}/report")
    suspend fun reportScreenshotComment(
        @Path("userId") userId: String,
        @Path("id") id: String,
        @Path("commentId") commentId: String,
        @Body request: ReportRequestDto,
    )

    // Signed-in user.

    @GET("profile/me")
    suspend fun me(): MeDto

    @GET("games/launchbox/{objectId}/recompilations")
    suspend fun gameRecompilations(@Path("objectId") objectId: String): List<RecompilationSummaryDto>

    @GET("games/launchbox/{objectId}/recompilations/{slug}")
    suspend fun recompilation(@Path("objectId") objectId: String, @Path("slug") slug: String): RecompilationDetailsDto

    @GET("games/launchbox/{objectId}/recompilations/{slug}/readme")
    suspend fun recompilationReadme(
        @Path("objectId") objectId: String,
        @Path("slug") slug: String,
        @Query("language") language: String,
    ): RecompilationReadmeDto

    @GET("games/launchbox/{objectId}/recompilations/{slug}/releases")
    suspend fun recompilationReleases(@Path("objectId") objectId: String, @Path("slug") slug: String): RecompilationReleasesDto

    @GET("profile/usage/cloud-saves")
    suspend fun cloudSavesUsage(): CloudSavesUsageDto

    @GET("profile/usage")
    suspend fun subscriptionUsage(): SubscriptionUsageDto

    @GET("profile/cloud-saves/snapshots")
    suspend fun cloudSnapshots(
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("recompilationSlug") recompilationSlug: String? = null,
    ): List<CloudSnapshotDto>

    @DELETE("profile/cloud-saves/snapshots")
    suspend fun deleteCloudSnapshots(
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("recompilationSlug") recompilationSlug: String? = null,
    )

    @GET("profile/games/artifacts")
    suspend fun gameArtifacts(@Query("shop") shop: String, @Query("objectId") objectId: String): List<GameArtifactDto>

    @PUT("profile/games/artifacts/{id}")
    suspend fun renameGameArtifact(@Path("id") id: String, @Body request: GameArtifactLabelDto)

    @PUT("profile/games/artifacts/{id}/freeze")
    suspend fun freezeGameArtifact(@Path("id") id: String)

    @PUT("profile/games/artifacts/{id}/unfreeze")
    suspend fun unfreezeGameArtifact(@Path("id") id: String)

    @DELETE("profile/games/artifacts/{id}")
    suspend fun deleteGameArtifact(@Path("id") id: String)

    @GET("profile/cloud-saves/snapshot-restore-manifest")
    suspend fun snapshotManifest(@Query("snapshotId") snapshotId: String): SnapshotManifestDto

    @GET("profile/emulation-saves")
    suspend fun emulationSaves(@Query("shop") shop: String, @Query("objectId") objectId: String): List<EmulationSaveDto>

    @PUT("profile/emulation-saves/{id}")
    suspend fun renameEmulationSave(@Path("id") id: String, @Body request: EmulationSaveLabelDto)

    @DELETE("profile/emulation-saves/{id}")
    suspend fun deleteEmulationSave(@Path("id") id: String)

    @GET("cloud-gifts/{id}")
    suspend fun cloudGift(@Path("id") id: String): CloudGiftDto

    @POST("cloud-gifts/{id}/accept")
    suspend fun acceptCloudGift(@Path("id") id: String)

    @GET("profile/notifications")
    suspend fun notifications(
        @Query("take") take: Int,
        @Query("skip") skip: Int,
        @Query("filter") filter: String? = null,
    ): NotificationsPageDto

    @GET("profile/notifications/count")
    suspend fun notificationCount(): NotificationCountDto

    @PATCH("profile/notifications/{id}/read")
    suspend fun markNotificationRead(@Path("id") id: String, @Body request: MarkNotificationReadDto)

    @PATCH("profile/notifications/all/read")
    suspend fun markAllNotificationsRead()

    @DELETE("profile/notifications/{id}")
    suspend fun deleteNotification(@Path("id") id: String)

    @DELETE("profile/notifications/all")
    suspend fun deleteAllNotifications()

    @PATCH("profile")
    suspend fun updateProfile(@Body request: UpdateProfileRequestDto)

    @PATCH("profile")
    suspend fun updateProfileFields(@Body body: JsonObject)

    @POST("presigned-urls/profile-image")
    suspend fun profileImageUploadUrl(@Body request: ImageUploadRequestDto): ProfileImageUploadDto

    @POST("presigned-urls/background-image")
    suspend fun backgroundImageUploadUrl(@Body request: ImageUploadRequestDto): BackgroundImageUploadDto

    @PATCH("profile/souvenirs/{souvenirId}/visibility")
    suspend fun setSouvenirVisibility(@Path("souvenirId") souvenirId: String, @Body request: SouvenirVisibilityRequestDto)

    @DELETE("profile/souvenirs/{souvenirId}")
    suspend fun deleteSouvenir(@Path("souvenirId") souvenirId: String)

    /**
     * Without [shop] the API lists steam and epic games. The live API rejects several `shop`
     * params in one call, so launchbox (classics) takes a call of its own, as on desktop.
     */
    @GET("profile/games")
    suspend fun myGames(
        @Query("take") take: Int = 100,
        @Query("skip") skip: Int = 0,
        @Query("shop") shop: String? = null,
    ): List<LibraryGameDto>

    @GET("profile/games")
    suspend fun changedGames(
        @Query("updatedSince") updatedSince: String,
        @Query("take") take: Int,
        @Query("cursor") cursor: String? = null,
        @Query("shop") shop: String? = null,
    ): LibraryChangesDto

    /** Body needs `playTimeInMilliseconds` and `lastTimePlayed` present, even as null; see `addGameBody`. */
    @POST("profile/games")
    suspend fun addGame(@Body body: JsonObject)

    @GET("profile/games/{shop}/{objectId}")
    suspend fun ownedGame(@Path("shop") shop: String, @Path("objectId") objectId: String): OwnedGameDto

    @DELETE("profile/games/{shop}/{objectId}")
    suspend fun removeGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/favorite")
    suspend fun favoriteGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/unfavorite")
    suspend fun unfavoriteGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/hide")
    suspend fun hideGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @DELETE("profile/games/{shop}/{objectId}/hide")
    suspend fun unhideGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/conceal")
    suspend fun concealGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @DELETE("profile/games/{shop}/{objectId}/conceal")
    suspend fun unconcealGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @GET("profile/games/hidden")
    suspend fun hiddenGames(
        @Query("take") take: Int = 100,
        @Query("skip") skip: Int = 0,
        @Query("shop") shops: List<String>,
    ): List<LibraryGameDto>

    @GET("profile/games/collections")
    suspend fun collections(): List<CollectionDto>

    @POST("profile/games/collections")
    suspend fun createCollection(@Body request: CreateCollectionRequestDto): CollectionDto

    @PUT("profile/games/{shop}/{objectId}/collection")
    suspend fun setGameCollections(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Body request: SetCollectionsRequestDto,
    )

    @PUT("profile/games/collections/{id}")
    suspend fun renameCollection(@Path("id") id: String, @Body request: CreateCollectionRequestDto)

    /** Games stay in the library; only their membership goes. */
    @DELETE("profile/games/collections/{id}")
    suspend fun deleteCollection(@Path("id") id: String)

    @PUT("profile/games/collections/{id}/order")
    suspend fun setCollectionOrder(@Path("id") id: String, @Body request: CollectionOrderRequestDto)

    @PUT("profile/games/{shop}/{objectId}/pin")
    suspend fun pinGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/unpin")
    suspend fun unpinGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    /** Marks the playtime as manually updated; only [resetPlaytime] clears that. */
    @PUT("profile/games/{shop}/{objectId}/playtime")
    suspend fun updatePlaytime(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Body request: UpdatePlaytimeRequestDto,
    )

    @DELETE("profile/games/{shop}/{objectId}/playtime")
    suspend fun resetPlaytime(@Path("shop") shop: String, @Path("objectId") objectId: String)

    /** [remoteId] is the library entry's `id`. Steam achievements aren't affected. */
    @DELETE("profile/games/achievements/{remoteId}")
    suspend fun resetAchievements(@Path("remoteId") remoteId: String)

    /** SteamGridDB images; [kind] is grids, heroes, logos or icons. 404 when there are none. */
    @GET("games/{shop}/{objectId}/artwork/{kind}")
    suspend fun gameArtwork(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("kind") kind: String,
        @QueryMap filters: Map<String, String>,
    ): ArtworkListDto

    /** Custom artwork syncs for Hydra Cloud subscribers only. */
    @PUT("profile/games/{shop}/{objectId}/artwork/{kind}")
    suspend fun setArtwork(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("kind") kind: String,
        @Body request: SetArtworkRequestDto,
    )

    @DELETE("profile/games/{shop}/{objectId}/artwork/{kind}")
    suspend fun deleteArtwork(@Path("shop") shop: String, @Path("objectId") objectId: String, @Path("kind") kind: String)

    @POST("profile/games/{shop}/{objectId}/artwork/{kind}/upload-url")
    suspend fun artworkUploadUrl(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Path("kind") kind: String,
        @Body request: ArtworkUploadRequestDto,
    ): ArtworkUploadUrlDto

    @GET("profile/friends")
    suspend fun myFriends(@Query("take") take: Int = 100, @Query("skip") skip: Int = 0): UserFriendsDto

    @GET("profile/friend-requests")
    suspend fun friendRequests(): List<FriendRequestDto>

    @POST("profile/friend-requests")
    suspend fun sendFriendRequest(@Body request: SendFriendRequestDto)

    /** [userId] is the other user's id; only for requests you received. */
    @PATCH("profile/friend-requests/{userId}")
    suspend fun answerFriendRequest(@Path("userId") userId: String, @Body request: AnswerFriendRequestDto)

    /** Cancels a request you sent, or ends a friendship, with [userId]. */
    @DELETE("profile/friend-requests/{userId}")
    suspend fun deleteFriendship(@Path("userId") userId: String)

    /** A token for the realtime socket, which pushes messages, reactions and typing. */
    @POST("auth/realtime")
    suspend fun realtimeToken(): RealtimeTokenDto

    @GET("profile/chats/unread")
    suspend fun chatUnread(): ChatUnreadSummaryDto

    @GET("profile/official-messages")
    suspend fun officialMessages(
        @Query("language") language: String,
        @Query("beforeSeq") beforeSeq: Int? = null,
        @Query("limit") limit: Int? = null,
    ): OfficialMessagesDto

    @POST("profile/official-messages/read")
    suspend fun markOfficialMessagesRead(@Body request: OfficialMarkReadRequestDto)

    /** Every conversation, newest first; [take] is 1–50 and [cursor] the previous page's `nextCursor`. */
    @GET("profile/chats")
    suspend fun chatConversations(
        @Query("take") take: Int = 50,
        @Query("cursor") cursor: String? = null,
    ): ChatConversationsPageDto

    /** The latest page without a cursor; [before] and [after] can't be combined. `take` is 1–100. */
    @GET("profile/chats/{friendId}/messages")
    suspend fun chatMessages(
        @Path("friendId") friendId: String,
        @Query("before") before: Int? = null,
        @Query("after") after: Int? = null,
        @Query("take") take: Int = 50,
    ): ChatMessagesPageDto

    /** Idempotent per `clientNonce`. 403 `chat/not-friends`, 429 `chat/rate-limited`. */
    @POST("profile/chats/{friendId}/messages")
    suspend fun sendChatMessage(
        @Path("friendId") friendId: String,
        @Body request: SendChatMessageRequestDto,
    ): ChatMessageDto

    /**
     * A message with images: 201 with the stored message, or 202 with a `ChatPendingMessageDto`
     * while the API checks the images. Errors arrive as an unsuccessful [Response].
     */
    @POST("profile/chats/{friendId}/messages")
    suspend fun sendChatImages(
        @Path("friendId") friendId: String,
        @Body request: SendChatMessageRequestDto,
    ): Response<JsonObject>

    /** Reserves an image upload. 503 `chat/attachments-unavailable` while images can't be checked. */
    @POST("profile/chats/{friendId}/attachments")
    suspend fun reserveChatAttachment(
        @Path("friendId") friendId: String,
        @Body request: ChatAttachmentRequestDto,
    ): ChatAttachmentReservationDto

    /** Drops a blocked or failed message with images. 409 `chat/pending-message-checking` while it's checked. */
    @DELETE("profile/chats/{friendId}/pending/{clientNonce}")
    suspend fun dismissChatPending(@Path("friendId") friendId: String, @Path("clientNonce") clientNonce: String)

    /** Reports a friend's message; reporting it again changes nothing. 429 `chat/rate-limited`. */
    @POST("profile/chats/{friendId}/messages/{seq}/report")
    suspend fun reportChatMessage(
        @Path("friendId") friendId: String,
        @Path("seq") seq: Int,
        @Body request: ChatReportRequestDto,
    )

    /** Sets your one reaction on the message, replacing any other. */
    @PUT("profile/chats/{friendId}/messages/{seq}/reaction")
    suspend fun setChatReaction(
        @Path("friendId") friendId: String,
        @Path("seq") seq: Int,
        @Body request: ChatReactionRequestDto,
    ): ChatReactionsDto

    @DELETE("profile/chats/{friendId}/messages/{seq}/reaction")
    suspend fun removeChatReaction(@Path("friendId") friendId: String, @Path("seq") seq: Int): ChatReactionsDto

    /** Moves your read pointer forward; the friend isn't told. */
    @POST("profile/chats/{friendId}/read")
    suspend fun markChatRead(@Path("friendId") friendId: String, @Body request: MarkChatReadRequestDto): ChatUnreadCountDto

    @POST("profile/chats/{friendId}/typing")
    suspend fun chatTyping(@Path("friendId") friendId: String)

    companion object {
        /** Every shop a library lists, as the desktop's profile asks for "All". */
        val DEFAULT_SHOPS = listOf("steam", "epic", "launchbox")
    }
}
