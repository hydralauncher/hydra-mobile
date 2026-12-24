package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.AchievementComparison
import gg.hydralauncher.mobile.core.model.AchievementSet
import gg.hydralauncher.mobile.core.model.Badge
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ComparedAchievement
import gg.hydralauncher.mobile.core.model.ComparedPlayer
import gg.hydralauncher.mobile.core.model.ComparedUnlock
import gg.hydralauncher.mobile.core.model.ControllerSupport
import gg.hydralauncher.mobile.core.model.CurrentGame
import gg.hydralauncher.mobile.core.model.DeckCompatibility
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameLanguage
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.GameSummary
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.model.LibraryArtwork
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.PegiRating
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.ProtonDbRating
import gg.hydralauncher.mobile.core.model.ProtonTier
import gg.hydralauncher.mobile.core.model.RecentGame
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReply
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.BadgeDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchResultDto
import gg.hydralauncher.mobile.core.network.model.ComparedAchievementDto
import gg.hydralauncher.mobile.core.network.model.ComparedAchievementsDto
import gg.hydralauncher.mobile.core.network.model.ComparedStatDto
import gg.hydralauncher.mobile.core.network.model.CurrentGameDto
import gg.hydralauncher.mobile.core.network.model.EpicShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.FriendRequestDto
import gg.hydralauncher.mobile.core.network.model.GameReviewDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.HowLongToBeatDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.ProtonDbDto
import gg.hydralauncher.mobile.core.network.model.ReviewAnswerDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.SouvenirDto
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsDto
import gg.hydralauncher.mobile.core.network.model.UserFriendDto
import gg.hydralauncher.mobile.core.network.model.UserGameDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

private const val STEAM_ASSETS = "https://shared.steamstatic.com/store_item_assets/steam/apps"

/** Same fallback the desktop uses when an entry has no cover (can 404 for older games). */
internal fun fallbackCover(shop: String, objectId: String, vararg alternatives: String?): String =
    if (shop == "steam") {
        "$STEAM_ASSETS/$objectId/library_600x900_2x.jpg"
    } else {
        alternatives.firstOrNull { !it.isNullOrBlank() }.orEmpty()
    }

internal fun steamHero(objectId: String) = "$STEAM_ASSETS/$objectId/library_hero.jpg"

internal fun ShopAssetsDto.toGame(): Game = Game(
    id = Game.id(shop, objectId),
    title = title,
    coverUrl = coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
    heroUrl = libraryHeroImageUrl,
    logoUrl = logoImageUrl,
    iconUrl = iconUrl,
    genres = genres,
    description = description?.let(::plainText),
)

internal fun CatalogueSearchResultDto.toGame(): Game = Game(
    id = Game.id(shop, objectId),
    title = title,
    coverUrl = fallbackCover(shop, objectId, libraryImageUrl),
    heroUrl = libraryImageUrl,
    genres = genres,
    developer = developers.firstOrNull(),
    publisher = publishers.firstOrNull(),
    releaseYear = releaseYear,
    platform = platform,
    hasRecompilation = recompilations.isNotEmpty(),
)

/**
 * Merges Hydra assets (artwork) with the store's text and media: Steam's app details for Steam
 * games, Hydra's Epic store page ([epic]) for Epic games, LaunchBox shop details ([classic]) for
 * classics.
 */
internal fun detailedGame(
    shop: String,
    objectId: String,
    assets: ShopAssetsDto?,
    steam: SteamAppDetailsDto?,
    classic: ShopDetailsDto? = null,
    epic: EpicShopDetailsDto? = null,
): Game {
    val rawReleaseDate = steam?.releaseDate?.date?.takeIf { it.isNotBlank() }
        ?: classic?.releaseDate?.takeIf { it.isNotBlank() }
        // Epic sends a date-time; its day is enough.
        ?: epic?.releaseDate?.substringBefore('T')?.takeIf { it.isNotBlank() }
    val coverUrl = assets?.coverImageUrl ?: fallbackCover(shop, objectId, assets?.libraryImageUrl, assets?.iconUrl)
    return Game(
        id = Game.id(shop, objectId),
        title = assets?.title ?: steam?.name ?: classic?.title ?: epic?.title ?: objectId,
        coverUrl = coverUrl,
        heroUrl = assets?.libraryHeroImageUrl ?: when (shop) {
            "steam" -> steamHero(objectId)
            LibraryGame.CLASSICS_SHOP -> coverUrl.takeIf { it.isNotBlank() }
            else -> null
        },
        logoUrl = assets?.logoImageUrl,
        iconUrl = assets?.iconUrl,
        genres = steam?.genres?.map { it.description }?.takeIf { it.isNotEmpty() }
            ?: classic?.genres?.takeIf { it.isNotEmpty() }
            ?: epic?.genres?.takeIf { it.isNotEmpty() }
            ?: assets?.genres.orEmpty(),
        developer = steam?.developers?.firstOrNull() ?: classic?.developers?.firstOrNull() ?: epic?.developer?.takeIf { it.isNotBlank() },
        publisher = steam?.publishers?.firstOrNull() ?: classic?.publishers?.firstOrNull() ?: epic?.publisher?.takeIf { it.isNotBlank() },
        // Steam sends display text ("Oct 18, 2005"); LaunchBox and Epic an ISO date, formatted here.
        releaseDate = rawReleaseDate?.let(::displayDate),
        releaseYear = epic?.releaseYear ?: rawReleaseDate?.let { Regex("(\\d{4})").find(it)?.value?.toIntOrNull() },
        description = (
            steam?.shortDescription ?: classic?.description
                ?: epic?.shortDescription?.takeIf { it.isNotBlank() } ?: epic?.description
                ?: assets?.description
            )?.let(::plainText),
        pegi = steam?.pegiRating(),
        platform = classic?.platform?.takeIf { it.isNotBlank() },
        isAdultOnly = steam?.contentDescriptors?.ids?.contains(STEAM_ADULT_ONLY_SEXUAL_CONTENT) == true,
    )
}

/**
 * Epic's trailers, then its screenshots, which have no thumbnails. Only streams the player can
 * open (HLS, MP4, WebM) are kept, so no dead play button shows.
 */
internal fun EpicShopDetailsDto.toMedia(): List<GameMedia> {
    val shots = screenshots.filter { it.isNotBlank() }
    val playable = videos.orEmpty().filter { video ->
        val type = video.contentType.orEmpty().lowercase()
        val path = video.url.substringBefore('?').lowercase()
        "mpegurl" in type || type == "video/mp4" || type == "video/webm" ||
            path.endsWith(".m3u8") || path.endsWith(".mp4") || path.endsWith(".webm")
    }
    val trailers = playable.take(2).mapNotNull { video ->
        val thumbnail = video.thumbnailUrl ?: shots.firstOrNull() ?: return@mapNotNull null
        GameMedia(GameMedia.Type.Video, thumbnail, video.url, video.title)
    }
    return trailers + shots.take(8).map { url -> GameMedia(GameMedia.Type.Screenshot, url, url) }
}

/** `2005-10-18` as the device locale writes it ("Oct 18, 2005"); anything else is kept as sent. */
internal fun displayDate(value: String, locale: Locale = Locale.getDefault()): String =
    runCatching { LocalDate.parse(value).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)) }
        .getOrDefault(value)

/** LaunchBox screenshots have no thumbnails, so the full image stands in for both. */
internal fun ShopDetailsDto.toMedia(): List<GameMedia> =
    screenshots.filter { it.isNotBlank() }.take(8).map { url -> GameMedia(GameMedia.Type.Screenshot, url, url) }

private val PegiAges = setOf(3, 7, 12, 16, 18)

private const val FULL_CONTROLLER_CATEGORY = 28
private const val PARTIAL_CONTROLLER_CATEGORY = 18

internal fun SteamAppDetailsDto.controllerSupportLevel(): ControllerSupport? = when {
    controllerSupport == "full" -> ControllerSupport.Full
    controllerSupport == "partial" -> ControllerSupport.Partial
    categories.any { it.id == FULL_CONTROLLER_CATEGORY } -> ControllerSupport.Full
    categories.any { it.id == PARTIAL_CONTROLLER_CATEGORY } -> ControllerSupport.Partial
    else -> null
}

internal fun SteamAppDetailsDto.languages(): List<GameLanguage> =
    supportedLanguages.orEmpty()
        .split("<br>", ignoreCase = true)
        .first()
        .split(",")
        .mapNotNull { raw ->
            val name = raw.replace(HtmlTag, "").replace("*", "").trim()
            name.takeIf { it.isNotEmpty() }?.let { GameLanguage(it, fullAudio = "*" in raw) }
        }
        .distinctBy { it.name }

internal fun ProtonDbDto.toModel(): ProtonDbRating = ProtonDbRating(
    tier = ProtonTier.entries.firstOrNull { it.name.equals(tier?.trim(), ignoreCase = true) },
    scorePercent = score?.let { (it * 100).roundToInt() },
    reports = total,
    deck = DeckCompatibility.entries.firstOrNull { it.name.equals(deckCompatibility, ignoreCase = true) }
        ?: DeckCompatibility.Unknown,
)

/** `ratings.pegi` as Steam lists it: `{"rating": "16", "descriptors": "Violence\r\nIn-Game Purchases"}`. */
internal fun SteamAppDetailsDto.pegiRating(): PegiRating? {
    val pegi = (ratings as? JsonObject)?.get("pegi") as? JsonObject ?: return null
    val age = (pegi["rating"] as? JsonPrimitive)?.contentOrNull?.trim()?.toIntOrNull()?.takeIf { it in PegiAges }
        ?: return null
    val descriptors = (pegi["descriptors"] as? JsonPrimitive)?.contentOrNull.orEmpty()
        .lines()
        .map(::plainText)
        .filter { it.isNotEmpty() }
    return PegiRating(age, descriptors)
}

internal fun SteamAppDetailsDto.toMedia(): List<GameMedia> {
    // Movies without a playable stream are dropped rather than shown as a dead play button.
    val videos = movies.mapNotNull { movie ->
        val stream = movie.hlsH264 ?: movie.mp4?.max ?: movie.mp4?.low ?: return@mapNotNull null
        GameMedia(
            type = GameMedia.Type.Video,
            thumbnailUrl = movie.thumbnail,
            fullUrl = stream,
            title = movie.name,
        )
    }.take(2)
    val shots = screenshots.take(8).map { shot -> GameMedia(GameMedia.Type.Screenshot, shot.pathThumbnail, shot.pathFull) }
    return videos + shots
}

internal fun GameStatsDto.toModel() = GameStats(
    activePlayers = playerCount,
    rating = averageScore?.takeIf { reviewCount > 0 },
    reviewCount = reviewCount,
    scoreCounts = scoreDistribution.filterKeys { it in 1..5 },
)

/** "47½ Hours" → 47.5; "35 Mins" → 0.58. */
internal fun HowLongToBeatDto.toModel(): HowLongToBeatEntry {
    val normalized = duration.replace("½", ".5").trim()
    val amount = Regex("[\\d.]+").find(normalized)?.value?.toDoubleOrNull()
    val hours = when {
        amount == null -> null
        normalized.contains("min", ignoreCase = true) -> amount / 60.0
        else -> amount
    }
    return HowLongToBeatEntry(
        category = title,
        // "28 Hours" → "28 hours"
        durationLabel = duration.replace("Hours", "hours").replace("Hour", "hour").replace("Mins", "mins"),
        hours = hours,
        accuracyPercent = accuracy?.toIntOrNull(),
    )
}

internal fun AchievementDto.toModel() = Achievement(
    id = name,
    name = displayName,
    description = description,
    iconUrl = icon.orEmpty(),
    lockedIconUrl = icongray,
    points = points,
    hidden = hidden,
    rarityPercent = globalUnlockPercentage,
    set = set?.let { AchievementSet(it.id, it.name?.takeIf { name -> name.isNotBlank() }, it.order) },
)

internal fun UserFriendDto.toSummary() = UserSummary(
    id = id,
    displayName = displayName,
    avatarUrl = profileImageUrl,
    // The API only returns a banner for active subscribers.
    isCloudSubscriber = backgroundImageUrl != null,
)

internal fun CurrentGameDto.toModel() = CurrentGame(
    game = GameSummary(Game.id(shop, objectId), title, fallbackCover(shop, objectId, coverImageUrl, libraryImageUrl, iconUrl)),
    sessionMinutes = (sessionDurationInSeconds / 60).toInt(),
    iconUrl = iconUrl,
)

internal fun UserGameDto.toRecentGame(playingNowId: String?) = RecentGame(
    game = GameSummary(
        id = Game.id(shop, objectId),
        title = title,
        coverUrl = customLibraryImageUrl ?: coverImageUrl ?: headerImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
    ),
    playtimeMinutes = (playTimeInSeconds / 60).toInt(),
    lastPlayedAt = lastTimePlayed?.let(::parseInstant) ?: 0L,
    achievementsUnlocked = unlockedAchievementCount,
    achievementsTotal = achievementCount,
    isPlayingNow = playingNowId == Game.id(shop, objectId),
    hasCustomCover = customLibraryImageUrl != null,
)

/** A game in someone's profile library, shaped like your own so it shares the library card. */
internal fun UserGameDto.toLibraryGame() = LibraryGame(
    game = Game(
        id = Game.id(shop, objectId),
        title = title,
        coverUrl = customLibraryImageUrl ?: coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
        heroUrl = libraryHeroImageUrl,
        logoUrl = logoImageUrl,
        iconUrl = iconUrl,
    ),
    playtimeMinutes = (playTimeInSeconds / 60).toInt(),
    lastPlayedAt = lastTimePlayed?.let(::parseInstant),
    achievementsUnlocked = unlockedAchievementCount,
    achievementsTotal = achievementCount,
    isFavorite = isFavorite,
    collectionIds = emptySet(),
    isPinned = isPinned,
    hasSteamImport = hasActiveSteamImport,
    hasEpicImport = hasActiveEpicImport,
    hasManuallyUpdatedPlaytime = hasManuallyUpdatedPlaytime,
    customArtwork = LibraryArtwork(cover = customLibraryImageUrl),
)

/**
 * The device's base language ("pt" on pt-BR). The language tag, not `Locale.language`, so
 * Indonesian and Hebrew read `id` and `he` rather than their legacy codes.
 */
internal fun deviceLanguage(): String = Locale.getDefault().toLanguageTag().substringBefore('-').lowercase()

/**
 * The machine translation of a review or reply into [language], as desktop picks it: only when
 * the author wrote in another base language (pt-BR and pt count as the same) and the API has
 * that translation. Null means show the original.
 */
internal fun translationFor(translations: Map<String, String>, detectedLanguage: String?, language: String): String? {
    val source = detectedLanguage?.substringBefore('-')?.lowercase()?.takeIf { it.isNotBlank() } ?: return null
    val target = language.substringBefore('-').lowercase()
    if (source == target) return null
    return translations[target]?.takeIf { it.isNotBlank() }
}

/**
 * Picks the machine translation for the device language when the review was written in another
 * one (desktop shows translations by default too), keeping the original for "Show original".
 * Your own reviews ([meId]) always read as you wrote them.
 */
internal fun GameReviewDto.toModel(
    fallbackGame: GameSummary?,
    meId: String? = null,
    language: String = deviceLanguage(),
): Review {
    val isOwn = meId != null && user.id == meId
    val translated = if (isOwn) null else translationFor(translations, detectedLanguage, language)
    val gameSummary = game?.let {
        GameSummary(Game.id(it.shop, it.objectId), it.title, fallbackCover(it.shop, it.objectId, it.iconUrl))
    } ?: fallbackGame ?: GameSummary("", "", "")
    return Review(
        id = id,
        author = UserSummary(user.id, user.displayName, user.profileImageUrl, isCloudSubscriber = user.backgroundImageUrl != null),
        game = gameSummary,
        score = score.coerceIn(1, 5),
        playtimeMinutes = ((playTimeInSeconds ?: 0) / 60).toInt(),
        createdAt = parseInstant(createdAt),
        content = translated ?: reviewHtml,
        upvotes = upvotes,
        downvotes = downvotes,
        replyCount = answerCount,
        originalContent = reviewHtml,
        originalLanguage = detectedLanguage.takeIf { translated != null },
        myVote = voteOf(hasUpvoted, hasDownvoted),
        isOwn = isOwn,
        isBlocked = isBlocked,
        recompilationName = recompilation?.name?.takeIf { it.isNotBlank() },
    )
}

/** A reply, translated like reviews; your own replies ([meId]) stay as written. */
internal fun ReviewAnswerDto.toModel(meId: String? = null, language: String = deviceLanguage()): ReviewReply {
    val isOwn = meId != null && user.id == meId
    val translated = if (isOwn) null else translationFor(translations, detectedLanguage, language)
    return ReviewReply(
        id = id,
        author = UserSummary(user.id, user.displayName, user.profileImageUrl, isCloudSubscriber = user.backgroundImageUrl != null),
        createdAt = parseInstant(createdAt),
        content = translated ?: answerHtml,
        upvotes = upvotes,
        downvotes = downvotes,
        originalContent = answerHtml,
        originalLanguage = detectedLanguage.takeIf { translated != null },
        myVote = voteOf(hasUpvoted, hasDownvoted),
        isOwn = isOwn,
        isBlocked = isBlocked,
    )
}

private fun voteOf(hasUpvoted: Boolean, hasDownvoted: Boolean): Vote? = when {
    hasUpvoted -> Vote.Up
    hasDownvoted -> Vote.Down
    else -> null
}

internal val Vote.apiValue: String
    get() = when (this) {
        Vote.Up -> "upvote"
        Vote.Down -> "downvote"
    }

internal fun SouvenirDto.toModel(): Souvenir? {
    val shot = imageUrl ?: return null
    val primary = achievements.firstOrNull { it.name == primaryAchievementName } ?: achievements.firstOrNull()
    val shop = shop ?: "steam"
    val objectId = objectId ?: return null
    return Souvenir(
        id = id ?: "$objectId-$capturedAt",
        game = GameSummary(Game.id(shop, objectId), gameTitle.orEmpty(), fallbackCover(shop, objectId, gameIconUrl)),
        achievementName = primary?.displayName ?: primaryAchievementName.orEmpty(),
        achievementDescription = primary?.description?.takeIf { it.isNotBlank() },
        achievementIconUrl = primary?.achievementIcon ?: gameIconUrl.orEmpty(),
        screenshotUrl = shot,
        likes = likeCount,
        capturedAt = capturedAt,
        unlockedAt = primary?.unlockTime ?: capturedAt,
        likedByMe = likedByMe,
        isRare = achievements.any { it.isRare == true },
        isPlatinum = achievements.any { it.isPlatinum == true },
        otherAchievements = (achievements.size - 1).coerceAtLeast(0),
        visibility = visibility?.let(::visibilityOf),
        isAdultOnly = gameContentDescriptorIds?.contains(STEAM_ADULT_ONLY_SEXUAL_CONTENT) == true,
        gameIconUrl = gameIconUrl?.takeIf { it.isNotBlank() },
    )
}

private const val STEAM_ADULT_ONLY_SEXUAL_CONTENT = 3

internal fun LibraryGameDto.toLibraryGame(): LibraryGame {
    val defaults = LibraryArtwork(
        cover = coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
        hero = libraryHeroImageUrl ?: libraryImageUrl,
        logo = logoImageUrl,
        icon = iconUrl,
    )
    val custom = LibraryArtwork(
        cover = customLibraryImageUrl,
        hero = customLibraryHeroImageUrl,
        logo = customLogoImageUrl,
        icon = customIconUrl,
    )
    // Like the desktop: the per-platform split wins when sent, otherwise it's all Hydra time.
    val split = runtimeByPlatform?.takeIf { it.hydra != null || it.steam != null || it.epic != null }
    val hydraSeconds = (if (split == null) playTimeInSeconds else split.hydra ?: 0L).coerceAtLeast(0)
    val steamSeconds = (split?.steam ?: 0L).coerceAtLeast(0)
    val epicSeconds = (split?.epic ?: 0L).coerceAtLeast(0)
    return LibraryGame(
        game = Game(id = Game.id(shop, objectId), title = title, coverUrl = "").withArtwork(defaults, custom),
        playtimeMinutes = ((hydraSeconds + steamSeconds + epicSeconds) / 60).toInt(),
        lastPlayedAt = lastTimePlayed?.let(::parseInstant)?.takeIf { it > 0 },
        achievementsUnlocked = unlockedAchievementCount,
        achievementsTotal = achievementCount,
        isFavorite = isFavorite,
        collectionIds = collectionIds.toSet(),
        collectionPositions = collectionPositions,
        copyCollections = mapOf(Game.id(shop, objectId) to collectionIds.toSet()),
        isPinned = isPinned,
        isHiddenFromOthers = isHiddenFromOthers,
        platform = platform?.takeIf { it.isNotBlank() },
        hasSteamImport = hasActiveSteamImport,
        hasEpicImport = hasActiveEpicImport,
        steamPlaytimeMinutes = (steamSeconds / 60).toInt(),
        epicPlaytimeMinutes = (epicSeconds / 60).toInt(),
        hasManuallyUpdatedPlaytime = hasManuallyUpdatedPlaytime,
        remoteId = id,
        defaultArtwork = defaults,
        customArtwork = custom,
    )
}

/**
 * The library as the desktop shows it (shared/library-catalogue.ts): the Steam and Epic copies
 * of one game, which share a `canonicalId`, become one card. Everything else maps one to one.
 */
internal fun List<LibraryGameDto>.toLibraryGames(): List<LibraryGame> {
    // A copy sent without a canonicalId still joins when it is another copy's store page.
    val canonicalIdsByPage = mutableMapOf<String, MutableSet<String>>()
    for (dto in this) {
        if (!dto.isStoreCopy) continue
        val canonicalId = dto.canonicalId ?: continue
        canonicalIdsByPage.getOrPut(dto.storePage) { mutableSetOf() } += canonicalId
    }
    val groups = linkedMapOf<String, MutableList<LibraryGameDto>>()
    val seen = mutableSetOf<String>()
    for (dto in this) {
        val id = Game.id(dto.shop, dto.objectId)
        if (!seen.add(id)) continue
        val canonicalId = dto.canonicalId ?: canonicalIdsByPage[id]?.singleOrNull()
        val key = if (dto.isStoreCopy && canonicalId != null) "catalogue:$canonicalId" else id
        groups.getOrPut(key) { mutableListOf() } += dto
    }
    return groups.values.map { copies -> if (copies.size == 1) copies.single().toLibraryGame() else copies.toMergedGame() }
}

private val LibraryGameDto.isStoreCopy: Boolean get() = shop == "steam" || shop == LibraryGame.EPIC_SHOP

/** The store page this copy stands for; the copy itself when the API doesn't say. */
private val LibraryGameDto.storePage: String
    get() = catalogueGame?.let { Game.id(it.shop, it.objectId) } ?: Game.id(shop, objectId)

/**
 * One card for several copies, as the desktop's projectGroup builds it: the Steam copy runs it
 * (its id, achievements and Hydra playtime edits), the copy matching the store page lends title
 * and artwork, playtime adds up, and favorite, pin and collections come from any copy.
 */
private fun List<LibraryGameDto>.toMergedGame(): LibraryGame {
    val copies = map { it to it.toLibraryGame() }
    val (_, main) = copies.minWith(compareBy({ it.first.shop != "steam" }, { it.second.game.id }))
    val pages = map { it.storePage }
    val page = pages.firstOrNull { it.startsWith("steam:") } ?: pages.first()
    val presentation = copies.firstOrNull { it.second.game.id == page }?.second
        ?: copies.firstOrNull { it.first.storePage == page }?.second
        ?: main
    val candidates = listOf(main, presentation) + copies.map { it.second }
    val custom = LibraryArtwork(
        cover = candidates.firstNotNullOfOrNull { it.customArtwork.cover },
        hero = candidates.firstNotNullOfOrNull { it.customArtwork.hero },
        logo = candidates.firstNotNullOfOrNull { it.customArtwork.logo },
        icon = candidates.firstNotNullOfOrNull { it.customArtwork.icon },
    )
    val all = copies.map { it.second }
    return main.copy(
        game = Game(id = main.game.id, title = presentation.game.title, coverUrl = "").withArtwork(presentation.defaultArtwork, custom),
        playtimeMinutes = all.sumOf { it.playtimeMinutes },
        steamPlaytimeMinutes = all.sumOf { it.steamPlaytimeMinutes },
        epicPlaytimeMinutes = all.sumOf { it.epicPlaytimeMinutes },
        lastPlayedAt = all.mapNotNull { it.lastPlayedAt }.maxOrNull(),
        isFavorite = all.any { it.isFavorite },
        isPinned = all.any { it.isPinned },
        isHiddenFromOthers = all.any { it.isHiddenFromOthers },
        collectionIds = all.flatMapTo(mutableSetOf()) { it.collectionIds },
        collectionPositions = all.flatMap { it.collectionPositions.entries }
            .groupBy({ it.key }, { it.value })
            .mapValues { (_, positions) -> positions.min() },
        copyCollections = all.fold(emptyMap()) { merged, copy -> merged + copy.copyCollections },
        hasSteamImport = all.any { it.hasSteamImport },
        hasEpicImport = all.any { it.hasEpicImport },
        defaultArtwork = presentation.defaultArtwork,
        customArtwork = custom,
        memberIds = listOf(main.game.id) + all.map { it.game.id }.filter { it != main.game.id },
    )
}

/** The game with each artwork url taken from [custom] where set, else [defaults]. */
internal fun Game.withArtwork(defaults: LibraryArtwork, custom: LibraryArtwork) = copy(
    coverUrl = custom.cover ?: defaults.cover.orEmpty(),
    heroUrl = custom.hero ?: defaults.hero,
    logoUrl = custom.logo ?: defaults.logo,
    iconUrl = custom.icon ?: defaults.icon,
)

internal fun UserFriendDto.toFriend() = Friend(
    user = toSummary(),
    presence = when {
        currentGame != null -> Presence.InGame
        isOnline == true -> Presence.Online
        else -> Presence.Offline
    },
    currentGame = currentGame?.toModel(),
    bannerUrl = backgroundImageUrl,
)

internal fun FriendRequestDto.toModel() = FriendRequest(
    id = id,
    user = UserSummary(id, displayName, profileImageUrl, isCloudSubscriber = false),
    direction = if (type == "SENT") FriendRequest.Direction.Sent else FriendRequest.Direction.Received,
    createdAt = createdAt?.let(::parseInstant) ?: 0L,
)

/** When Hydra Cloud runs out, or null without an active plan. */
internal fun MeDto.cloudExpiresAt(now: Long = System.currentTimeMillis()): Long? =
    subscription?.expiresAt?.let(::parseInstant)?.takeIf { it > now }

internal fun MeDto.cloudSubscription(now: Long = System.currentTimeMillis()): CloudSubscription? {
    val plan = subscription ?: return null
    val expiresAt = plan.expiresAt?.let(::parseInstant)?.takeIf { it > 0 } ?: return null
    val active = expiresAt > now
    return CloudSubscription(expiresAt = expiresAt, active = active, renewing = active && plan.status == "active")
}

internal fun MeDto.toSummary() = UserSummary(id, displayName, profileImageUrl, isCloudSubscriber = cloudExpiresAt() != null)

internal fun visibilityOf(value: String?): ProfileVisibility = when (value) {
    "FRIENDS" -> ProfileVisibility.FriendsOnly
    "PRIVATE" -> ProfileVisibility.Private
    else -> ProfileVisibility.Public
}

internal fun commentsPolicyOf(value: String?): CommentsPolicy? = when (value) {
    "EVERYONE" -> CommentsPolicy.Everyone
    "FRIENDS" -> CommentsPolicy.Friends
    "NOBODY" -> CommentsPolicy.Nobody
    else -> null
}

internal val CommentsPolicy.apiValue: String
    get() = when (this) {
        CommentsPolicy.Everyone -> "EVERYONE"
        CommentsPolicy.Friends -> "FRIENDS"
        CommentsPolicy.Nobody -> "NOBODY"
    }

internal val ProfileVisibility.apiValue: String
    get() = when (this) {
        ProfileVisibility.Public -> "PUBLIC"
        ProfileVisibility.FriendsOnly -> "FRIENDS"
        ProfileVisibility.Private -> "PRIVATE"
    }

/**
 * The profile's badges, newest first: the API returns them in no particular order. Names the
 * catalogue doesn't know, or lists without a title or art, are skipped, as desktop does.
 */
internal fun UserProfileDto.toBadges(catalogue: Map<String, BadgeDto>): List<Badge> {
    val unlockedAt = badgesDetails.associate { it.badge to it.unlockedAt }
    return badges.distinct().mapNotNull { name ->
        val entry = catalogue[name] ?: return@mapNotNull null
        Badge(
            name = name,
            title = entry.title?.takeIf { it.isNotBlank() } ?: return@mapNotNull null,
            description = entry.description.orEmpty(),
            imageUrl = entry.badge?.url ?: return@mapNotNull null,
            unlockedAt = unlockedAt[name]?.let(::parseInstant) ?: 0L,
        )
    }.sortedByDescending { it.unlockedAt }
}

internal fun parseInstant(value: String): Long =
    runCatching { Instant.parse(value).toEpochMilli() }.getOrDefault(0L)

private val HtmlTag = Regex("<[^>]+>")
private val NumericEntity = Regex("&#(x?[0-9a-fA-F]+);")
private val NamedEntities = mapOf("&amp;" to "&", "&quot;" to "\"", "&apos;" to "'", "&lt;" to "<", "&gt;" to ">", "&nbsp;" to " ")

/** Plain review text as the HTML the desktop's editor posts: one paragraph per line. */
internal fun reviewHtml(text: String): String = text.trim().lines().joinToString("") { line ->
    val escaped = line.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    "<p>$escaped</p>"
}

/** Steam descriptions are HTML-ish; keep the text, drop tags, decode entities. */
internal fun plainText(html: String): String {
    var text = html.replace(Regex("<br\\s*/?>", RegexOption.IGNORE_CASE), "\n").replace(HtmlTag, "")
    text = NumericEntity.replace(text) { match ->
        val raw = match.groupValues[1]
        val code = if (raw.startsWith("x")) raw.drop(1).toIntOrNull(16) else raw.toIntOrNull()
        code?.let { String(Character.toChars(it)) } ?: match.value
    }
    NamedEntities.forEach { (entity, value) -> text = text.replace(entity, value) }
    return text.trim()
}

/** Steam store language names ("brazilian", "schinese"…) for the device locale. */
internal fun steamLanguage(locale: Locale = Locale.getDefault()): String = when (locale.language) {
    "pt" -> if (locale.country == "BR") "brazilian" else "portuguese"
    "es" -> if (locale.country == "ES") "spanish" else "latam"
    "zh" -> if (locale.country == "TW" || locale.country == "HK") "tchinese" else "schinese"
    "ko" -> "koreana"
    "ja" -> "japanese"
    "fr" -> "french"
    "de" -> "german"
    "it" -> "italian"
    "ru" -> "russian"
    "pl" -> "polish"
    "tr" -> "turkish"
    "uk" -> "ukrainian"
    else -> "english"
}

internal fun ComparedAchievementsDto.toModel(
    definitions: List<Achievement>,
    ownerName: String?,
    ownerAvatarUrl: String?,
): AchievementComparison {
    val byIcon = definitions.groupBy { it.iconUrl }
    fun definitionOf(item: ComparedAchievementDto): Achievement? {
        val candidates = byIcon[item.icon].orEmpty()
        return candidates.singleOrNull()
            ?: candidates.firstOrNull { it.name == item.displayName }
            ?: definitions.firstOrNull { it.name == item.displayName }
    }
    val hasOwner = achievements.any { it.ownerStat != null }
    return AchievementComparison(
        pointsTotal = achievementsPointsTotal,
        owner = ComparedPlayer(
            name = ownerName.orEmpty(),
            avatarUrl = ownerAvatarUrl,
            unlocked = owner.unlockedAchievementCount,
            total = owner.totalAchievementCount,
            points = owner.achievementsPointsEarnedSum,
        ).takeIf { hasOwner },
        target = ComparedPlayer(
            name = target.displayName,
            avatarUrl = target.profileImageUrl,
            unlocked = target.unlockedAchievementCount,
            total = target.totalAchievementCount,
            points = target.achievementsPointsEarnedSum,
        ),
        achievements = achievements.mapIndexed { index, item ->
            val definition = definitionOf(item)
            ComparedAchievement(
                key = "$index-${item.displayName}",
                name = item.displayName,
                description = item.description?.takeIf { it.isNotBlank() } ?: definition?.description?.takeIf { it.isNotBlank() },
                iconUrl = item.icon,
                hidden = item.hidden,
                points = item.points,
                rarityPercent = item.globalUnlockPercentage ?: definition?.rarityPercent,
                set = item.set?.let { AchievementSet(it.id, it.name?.takeIf { name -> name.isNotBlank() }, it.order) } ?: definition?.set,
                mine = item.ownerStat?.toModel(),
                theirs = item.targetStat.toModel(),
            )
        },
    )
}

private fun ComparedStatDto.toModel() = ComparedUnlock(
    unlocked = unlocked,
    at = unlockTime?.takeIf { unlocked && it > 0 },
    hardcoreAt = hardcoreUnlockTime?.takeIf { unlocked && it > 0 },
)
