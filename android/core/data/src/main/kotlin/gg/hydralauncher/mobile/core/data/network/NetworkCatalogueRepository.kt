package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.AdultContentHiddenException
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.util.ADULT_CONTENT_HIDDEN
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilterOption
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.CatalogueSearchPage
import gg.hydralauncher.mobile.core.model.ComparisonResult
import gg.hydralauncher.mobile.core.model.ControllerSupport
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.GameLanguage
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.GameRegion
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.GameSummary
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.model.LibraryArtwork
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ProtonDbRating
import gg.hydralauncher.mobile.core.model.ReplyPage
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewPage
import gg.hydralauncher.mobile.core.model.ReviewReply
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.model.SystemRequirements
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.Steam250Api
import gg.hydralauncher.mobile.core.network.SteamStoreApi
import gg.hydralauncher.mobile.core.network.SteamWebApi
import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.CatalogueFiltersDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchRequestDto
import gg.hydralauncher.mobile.core.network.model.ComparedAchievementsDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewAnswerRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewRequestDto
import gg.hydralauncher.mobile.core.network.model.EpicShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.HowLongToBeatDto
import gg.hydralauncher.mobile.core.network.model.ProtonDbDto
import gg.hydralauncher.mobile.core.network.model.ReleaseYearRangeDto
import gg.hydralauncher.mobile.core.network.model.ReportRequestDto
import gg.hydralauncher.mobile.core.network.model.ReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsBatchItemDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsBatchRequestDto
import gg.hydralauncher.mobile.core.network.model.ShopDetailsDto
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsDto
import gg.hydralauncher.mobile.core.network.model.UnlockedAchievementDto
import gg.hydralauncher.mobile.core.network.steam250AppIds
import java.text.Collator
import java.time.Year
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.nullable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import retrofit2.HttpException

/**
 * Catalogue backed by the public Hydra API, with Steam store details (Hydra's Epic store pages for
 * Epic games, LaunchBox shop details for classics) for text and media, like the desktop's game
 * page. Ownership, friends and your
 * achievement unlocks come from your account when signed in.
 */
@Singleton
internal class NetworkCatalogueRepository @Inject constructor(
    private val api: HydraApi,
    private val steam: SteamStoreApi,
    private val steamWeb: SteamWebApi,
    private val steam250: Steam250Api,
    private val library: LibraryRepository,
    private val friends: FriendsRepository,
    private val account: AccountRepository,
    private val offline: OfflineStore,
    @ApplicationScope private val scope: CoroutineScope,
) : CatalogueRepository {

    /** Remote part of a game page; small in-memory cache so back navigation is instant. */
    private data class RemoteDetails(
        val game: Game,
        val media: List<GameMedia>,
        val stats: GameStats?,
        val howLongToBeat: List<HowLongToBeatEntry>,
        val achievements: List<Achievement>,
        val reviews: List<Review>,
        val reviewCount: Int,
        val similar: List<Game>,
        val controllerSupport: ControllerSupport?,
        val languages: List<GameLanguage>,
        val protonDb: ProtonDbRating?,
        val requirements: SystemRequirements? = null,
        val regions: List<GameRegion> = emptyList(),
        val showsAdultGames: Boolean?,
        val fetchedAt: Long = System.currentTimeMillis(),
    )

    private val detailsCache = ConcurrentHashMap<String, RemoteDetails>()
    private val unlockCache = ConcurrentHashMap<String, Map<String, Unlock>>()

    private val surpriseLock = Mutex()
    private var surprisePool: List<String> = emptyList()
    private var surpriseIndex = 0
    private var surpriseListsLoaded = 0

    override suspend fun surpriseGameId(): String? = surpriseLock.withLock {
        if (surprisePool.isEmpty() || surpriseListsLoaded < SURPRISE_LISTS) {
            val lists = listOf("hidden_gems", Year.now().value.toString(), "top250", "most_played")
            val loaded = coroutineScope {
                lists.map { list -> async { attempt { steam250AppIds(steam250.list(list).string()) } } }
                    .awaitAll()
            }.filterNotNull()
            if (loaded.size > surpriseListsLoaded || surprisePool.isEmpty()) {
                surprisePool = loaded.flatten().distinct().shuffled()
                surpriseListsLoaded = loaded.size
                surpriseIndex = 0
            }
        }
        if (surprisePool.isEmpty()) return@withLock null
        repeat(SURPRISE_ATTEMPTS) {
            if (surpriseIndex >= surprisePool.size) {
                surprisePool = surprisePool.shuffled()
                surpriseIndex = 0
            }
            val objectId = surprisePool[surpriseIndex++]
            if (account.showsAdultGames.value == true || !isHiddenOnSteam(objectId)) return@withLock "steam:$objectId"
        }
        null
    }

    private suspend fun isHiddenOnSteam(objectId: String): Boolean {
        val listed = attemptResult { api.assets("steam", objectId) }
        if (listed.exceptionOrNull()?.isAdultContentHidden == true) return true
        if (listed.getOrNull() != null) return false
        return attempt { steam.appDetails(objectId, steamLanguage())[objectId]?.data }?.isAdult == true
    }

    /** Every review loaded this session, so a thread opens without another request. */
    private val knownReviews = ConcurrentHashMap<String, Review>()
    private val updatedReviews = MutableStateFlow<Map<String, Review>>(emptyMap())
    override val reviewUpdates: StateFlow<Map<String, Review>> = updatedReviews.asStateFlow()

    private val removedReviews = MutableStateFlow<Set<String>>(emptySet())
    override val deletedReviews: StateFlow<Set<String>> = removedReviews.asStateFlow()

    init {
        scope.launch { account.signedIn.drop(1).collect { forgetAccount() } }
        scope.launch {
            account.showsAdultGames.drop(1).collect {
                forgetAccount()
                synchronized(cardStatsCache) { cardStatsCache.clear() }
                filterOptionsCache.clear()
                genreLabels.clear()
                classicsFilters = null
            }
        }
        scope.launch { account.me.mapNotNull { it?.id }.distinctUntilChanged().drop(1).collect { forgetAccount() } }
    }

    private fun forgetAccount() {
        detailsCache.clear()
        unlockCache.clear()
        knownReviews.clear()
        updatedReviews.value = emptyMap()
    }

    private val language: String get() = Locale.getDefault().language

    private class CardStatsEntry(val expiresAt: Long, val stats: Deferred<Result<GameStats>>, val backedOff: Boolean = false)

    private val cardStatsCache = object : LinkedHashMap<String, CardStatsEntry>(CARD_STATS_CACHE_SIZE, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CardStatsEntry>) = size > CARD_STATS_CACHE_SIZE
    }

    override suspend fun cardStats(gameId: String): GameStats? {
        val (shop, objectId) = gameId.substringBefore(':') to gameId.substringAfter(':')
        if (shop == "custom") return null
        val entry = synchronized(cardStatsCache) {
            val now = System.currentTimeMillis()
            cardStatsCache[gameId]?.takeIf { now < it.expiresAt }
                ?: CardStatsEntry(now + CARD_STATS_TTL_MS, scope.async { attemptResult { api.stats(shop, objectId).toModel() } })
                    .also { cardStatsCache[gameId] = it }
        }
        val result = entry.stats.await()
        val failure = result.exceptionOrNull()
        if (failure != null && !entry.backedOff) {
            val throttled = (failure as? HttpException)?.takeIf { it.code() in TRANSIENT_HTTP_CODES }
            synchronized(cardStatsCache) {
                if (cardStatsCache[gameId] !== entry) return@synchronized
                when {
                    throttled != null -> cardStatsCache[gameId] =
                        CardStatsEntry(System.currentTimeMillis() + throttled.retryAfterMillis(), entry.stats, backedOff = true)
                    failure !is HttpException || failure.code() >= 500 -> cardStatsCache.remove(gameId)
                }
            }
        }
        return result.getOrNull()
    }

    private fun HttpException.retryAfterMillis(): Long =
        response()?.headers()?.get("Retry-After")?.trim()?.toLongOrNull()
            ?.times(1_000L)
            ?.coerceIn(1_000L, CARD_STATS_TTL_MS)
            ?: CARD_STATS_BACKOFF_MS

    override fun featured(): Flow<Game?> = flow {
        val locale = language
        startGenreLabels()
        val featured = offline.fetch(Shelf.Browse, "featured-$locale", GAMES) { api.featured(locale) }
        emit(featured.firstOrNull()?.toGame()?.withGenreLabels(localGenreLabels()))
    }

    override fun catalogue(category: CatalogueCategory, take: Int): Flow<List<CatalogueEntry>> =
        flow {
            // The API rejects pages smaller than five.
            val size = take.coerceAtLeast(5)
            startGenreLabels()
            val games = offline.fetch(Shelf.Browse, "catalogue-${category.apiPath}-$size", GAMES) {
                api.catalogue(category.apiPath, take = size, skip = 0)
            }
            val labels = localGenreLabels()
            emit(games.map { it.toGame().withGenreLabels(labels) })
        }.withOwnership()

    override suspend fun searchPage(
        query: String,
        mode: CatalogueMode,
        filters: CatalogueFilters,
        skip: Int,
        take: Int,
    ): CatalogueSearchPage {
        val classics = mode == CatalogueMode.Classics
        fun picked(filter: CatalogueFilter) = filters[filter].sorted()
        val request = CatalogueSearchRequestDto(
            title = query.trim(),
            genres = picked(CatalogueFilter.Genres),
            // Tags are Steam's; the desktop sends none in Classics mode.
            tags = if (classics) emptyList() else picked(CatalogueFilter.Tags).mapNotNull { it.toIntOrNull() },
            developers = picked(CatalogueFilter.Developers),
            publishers = picked(CatalogueFilter.Publishers),
            // Without shops the API searches PC games only; classics are asked for apart, as on desktop.
            shops = if (classics) listOf(LibraryGame.CLASSICS_SHOP) else null,
            platforms = if (classics) picked(CatalogueFilter.Platforms) else null,
            take = take.coerceAtLeast(MIN_PAGE_SIZE),
            skip = skip,
            sortBy = filters.sort.apiValue,
            sortOrder = if (filters.sort.ascending) "asc" else "desc",
            releaseYear = filters.releaseYears?.let { ReleaseYearRangeDto(gte = it.first, lte = it.last) },
            recompilation = RECOMPILATION_FILTER.takeIf { classics && filters.onlyRecompilations },
        )
        startGenreLabels()
        val response = api.search(request)
        val labels = localGenreLabels()
        return CatalogueSearchPage(response.edges.map { it.toGame().withGenreLabels(labels) }, response.count)
    }

    /** The API names genres in English; [labels] holds their names in the device language. */
    private fun Game.withGenreLabels(labels: Map<String, String>): Game =
        if (labels.isEmpty()) this else copy(genres = genres.map { labels[it] ?: it })

    /** Genre names by language, loaded once for every page that shows them. Null when the request failed. */
    private val genreLabels = ConcurrentHashMap<String, Deferred<Map<String, String>?>>()

    /** Starts loading the genre names, so they can be there by the time a page's content is. */
    private fun startGenreLabels(): Deferred<Map<String, String>?>? {
        val language = steamMetadataLanguage
        if (language == "en") return null
        return genreLabels.computeIfAbsent(language) {
            scope.async {
                attempt {
                    filterOptions(CatalogueMode.Modern, CatalogueFilter.Genres).associate { it.value to it.label }
                        .also { offline.write(Shelf.Browse, genreLabelsKey(language), GENRE_LABELS, it) }
                }
            }
        }
    }

    /**
     * English genre name to its name in the device language. Steam's list covers the classics'
     * genres too. Pages don't hold their content back for these: while the list loads they use the
     * saved copy, and without one they wait [GENRE_LABELS_WAIT_MS] and then keep the English names.
     */
    private suspend fun localGenreLabels(): Map<String, String> {
        val loading = startGenreLabels() ?: return emptyMap()
        val language = steamMetadataLanguage
        if (loading.isCompleted) {
            loading.await()?.let { return it }
            // Failed, so the next page asks again.
            genreLabels.remove(language, loading)
        }
        return offline.read(Shelf.Browse, genreLabelsKey(language), GENRE_LABELS)
            ?: withTimeoutOrNull(GENRE_LABELS_WAIT_MS) { loading.await() }.orEmpty()
    }

    private fun genreLabelsKey(language: String) = "genre-labels-$language"

    private val filterOptionsCache = ConcurrentHashMap<String, List<CatalogueFilterOption>>()

    @Volatile private var classicsFilters: CatalogueFiltersDto? = null

    override suspend fun filterOptions(mode: CatalogueMode, filter: CatalogueFilter): List<CatalogueFilterOption> {
        val language = steamMetadataLanguage
        val key = "$mode-$filter-$language"
        filterOptionsCache[key]?.let { return it }
        val options = when (mode) {
            CatalogueMode.Classics -> {
                val lists = classicsFilters
                    ?: (api.catalogueFilters(LibraryGame.CLASSICS_SHOP) ?: CatalogueFiltersDto()).also { classicsFilters = it }
                when (filter) {
                    CatalogueFilter.Platforms -> lists.platforms.mapNotNull { it.toPlatformOption() }
                    CatalogueFilter.Genres -> {
                        // The picker keeps what it gets, so it waits for the names.
                        val labels = if (language == "en") emptyMap() else {
                            filterOptions(CatalogueMode.Modern, filter).associate { it.value to it.label }
                        }
                        lists.genres.asOptions()
                            .map { it.copy(label = labels[it.value] ?: it.label) }
                            .sortedWith(compareBy(Collator.getInstance()) { it.label })
                    }
                    CatalogueFilter.Developers -> lists.developers.asOptions()
                    CatalogueFilter.Publishers -> lists.publishers.asOptions()
                    CatalogueFilter.Tags -> emptyList()
                }
            }
            CatalogueMode.Modern -> when (filter) {
                CatalogueFilter.Genres -> steamGenres(language)
                CatalogueFilter.Tags -> api.steamTags(language)
                    .map { (name, id) -> CatalogueFilterOption(id.toString(), name) }
                    .sortedWith(compareBy(Collator.getInstance()) { it.label })
                CatalogueFilter.Developers -> api.steamDevelopers().asOptions()
                CatalogueFilter.Publishers -> api.steamPublishers().asOptions()
                CatalogueFilter.Platforms -> emptyList()
            }
        }
        // Lists can repeat a name; one row each keeps the picker's keys unique.
        return options.distinctBy { it.value }.also { filterOptionsCache[key] = it }
    }

    /**
     * Steam genre names in the device language, filtering on the English ones: every language
     * lists them in the same order, so the desktop pairs them by position too.
     */
    private suspend fun steamGenres(language: String): List<CatalogueFilterOption> = coroutineScope {
        val english = async { api.steamGenres("en") }
        val local = if (language == "en") english else async { api.steamGenres(language) }
        val values = english.await()
        val labels = local.await()
        values.mapIndexed { index, value -> CatalogueFilterOption(value, labels.getOrNull(index) ?: value) }
            .sortedWith(compareBy(Collator.getInstance()) { it.label })
    }

    /** The desktop asks for Steam metadata in these languages and falls back to English. */
    private val steamMetadataLanguage: String
        get() = language.takeIf { it in STEAM_METADATA_LANGUAGES } ?: "en"

    override fun gameDetails(gameId: String): Flow<GameDetails> =
        combine(
            flow { emit(remoteDetails(gameId)) },
            library.games,
            friends.friends,
            unlocks(gameId),
            combine(updatedReviews, removedReviews, ::Pair),
        ) { remote, owned, friends, unlocked, (updated, removed) ->
            val entry = owned.firstOrNull { it.includes(gameId) }
            GameDetails(
                game = entry?.let { withCustomArtwork(remote.game, it.customArtwork) } ?: remote.game,
                inLibrary = entry != null,
                isFavorite = entry?.isFavorite == true,
                playtimeMinutes = entry?.playtimeMinutes ?: 0,
                lastPlayedAt = entry?.lastPlayedAt,
                manualPlaytime = entry?.hasManuallyUpdatedPlaytime == true,
                media = remote.media,
                stats = remote.stats,
                howLongToBeat = remote.howLongToBeat,
                achievements = remote.achievements.map { achievement ->
                    unlocked[achievement.id]?.let { achievement.copy(unlockedAt = it.at, unlockedWithoutDate = it.at == null, souvenirUrl = it.souvenirUrl) } ?: achievement
                },
                achievementsTotal = remote.achievements.size,
                reviewSummary = ReviewSummary(
                    average = remote.stats?.rating,
                    count = ((remote.stats?.reviewCount ?: remote.reviewCount) - remote.reviews.count { it.id in removed })
                        .coerceAtLeast(0),
                    distribution = remote.stats?.scoreCounts.orEmpty(),
                ),
                reviews = remote.reviews.filterNot { it.id in removed }.map { updated[it.id] ?: it },
                controllerSupport = remote.controllerSupport,
                languages = remote.languages,
                protonDb = remote.protonDb,
                similar = remote.similar,
                requirements = remote.requirements,
                regions = remote.regions,
            )
        }

    private fun withCustomArtwork(game: Game, custom: LibraryArtwork): Game {
        if (game.shop != LibraryGame.CLASSICS_SHOP) {
            return game.copy(heroUrl = custom.hero ?: game.heroUrl, logoUrl = custom.logo ?: game.logoUrl)
        }
        val heroIsCover = game.heroUrl == game.coverUrl
        val cover = custom.cover ?: game.coverUrl
        return game.copy(
            coverUrl = cover,
            heroUrl = custom.hero ?: game.heroUrl.takeUnless { heroIsCover } ?: cover.takeIf { it.isNotBlank() },
            logoUrl = custom.logo ?: game.logoUrl,
        )
    }

    override suspend fun reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?): ReviewPage {
        val (shop, objectId) = split(gameId)
        val summary = detailsCache[gameId]?.game?.let { GameSummary(it.id, it.title, it.coverUrl) }
        // The API rejects pages smaller than five.
        val size = take.coerceAtLeast(MIN_PAGE_SIZE)
        val me = account.current()?.id
        val page = api.reviews(shop, objectId, sort.apiValue, take = size, skip = skip, recompilationSlug = recompilationSlug)
        val next = skip + page.reviews.size
        return ReviewPage(
            reviews = page.reviews.map { it.toModel(summary, me) }.also(::remember),
            totalCount = page.totalCount,
            nextSkip = next.takeIf { page.reviews.size >= size && it < page.totalCount },
        )
    }

    override suspend fun review(gameId: String, reviewId: String, recompilationSlug: String?): Review {
        latest(reviewId)?.let { return it }
        // Not loaded this session, e.g. the app was restored on the thread: look among the most voted.
        val (shop, objectId) = split(gameId)
        val summary = detailsCache[gameId]?.game?.let { GameSummary(it.id, it.title, it.coverUrl) }
        val me = account.current()?.id
        var skip = 0
        repeat(MAX_REVIEW_LOOKUP_PAGES) {
            val page = api.reviews(shop, objectId, ReviewSort.Newest.apiValue, take = MAX_PAGE_SIZE, skip = skip, recompilationSlug = recompilationSlug)
            page.reviews.firstOrNull { it.id == reviewId }?.let { found ->
                return found.toModel(summary, me).also { remember(listOf(it)) }
            }
            skip += page.reviews.size
            if (page.reviews.isEmpty() || skip >= page.totalCount) throw NotFoundException("Unknown review $reviewId")
        }
        throw NotFoundException("Unknown review $reviewId")
    }

    override fun rememberReviews(reviews: List<Review>) = remember(reviews)

    override suspend fun replyPage(gameId: String, reviewId: String, skip: Int, take: Int): ReplyPage {
        val (shop, objectId) = split(gameId)
        val size = take.coerceIn(MIN_PAGE_SIZE, MAX_PAGE_SIZE)
        val me = account.current()?.id
        val page = try {
            api.reviewAnswers(shop, objectId, reviewId, take = size, skip = skip)
        } catch (error: HttpException) {
            if (error.code() == 404 && !error.isAdultContentHidden) throw NotFoundException("Unknown review $reviewId") else throw error
        }
        val next = skip + page.answers.size
        return ReplyPage(
            replies = page.answers.map { it.toModel(me) },
            totalCount = page.totalCount,
            nextSkip = next.takeIf { page.answers.size >= size && it < page.totalCount },
        )
    }

    override suspend fun voteReview(gameId: String, reviewId: String, vote: Vote): Boolean {
        val (shop, objectId) = split(gameId)
        val before = latest(reviewId) ?: return false
        val cast = before.withTally(before.tally.toggle(vote))
        publish(cast)
        val counts = attempt { api.voteReview(shop, objectId, reviewId, vote.apiValue) }
        if (counts == null) {
            publish(before)
            return false
        }
        publish(cast.copy(upvotes = counts.upvotes, downvotes = counts.downvotes))
        return true
    }

    override suspend fun voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote): ReviewReply? {
        val (shop, objectId) = split(gameId)
        val cast = reply.withTally(reply.tally.toggle(vote))
        val counts = attempt { api.voteReviewAnswer(shop, objectId, reviewId, reply.id, vote.apiValue) } ?: return null
        return cast.copy(upvotes = counts.upvotes, downvotes = counts.downvotes)
    }

    override suspend fun postReply(gameId: String, reviewId: String, text: String): ReviewReply? {
        val (shop, objectId) = split(gameId)
        val body = text.trim().takeIf { it.isNotEmpty() } ?: return null
        val posted = attempt {
            api.postReviewAnswer(shop, objectId, reviewId, CreateReviewAnswerRequestDto(reviewHtml(body)))
        } ?: return null
        changeReplyCount(reviewId, by = 1)
        // Yours by definition, so it reads as you wrote it.
        return posted.toModel(meId = posted.user.id)
    }

    override suspend fun deleteReply(gameId: String, reviewId: String, replyId: String): Boolean {
        val (shop, objectId) = split(gameId)
        attempt { api.deleteReviewAnswer(shop, objectId, reviewId, replyId) } ?: return false
        changeReplyCount(reviewId, by = -1)
        return true
    }

    override suspend fun deleteReview(gameId: String, reviewId: String): Boolean {
        val (shop, objectId) = split(gameId)
        attempt { api.deleteReview(shop, objectId, reviewId) } ?: return false
        detailsCache.remove(gameId)
        knownReviews.remove(reviewId)
        updatedReviews.update { it - reviewId }
        removedReviews.update { it + reviewId }
        return true
    }

    override suspend fun reportReview(
        gameId: String,
        reviewId: String,
        reason: ReviewReportReason,
        description: String,
    ): ReviewReportResult {
        val (shop, objectId) = split(gameId)
        return sendReport { api.reportReview(shop, objectId, reviewId, reportRequest(reason, description)) }
    }

    override suspend fun reportReply(
        gameId: String,
        reviewId: String,
        replyId: String,
        reason: ReviewReportReason,
        description: String,
    ): ReviewReportResult {
        val (shop, objectId) = split(gameId)
        return sendReport { api.reportReviewAnswer(shop, objectId, reviewId, replyId, reportRequest(reason, description)) }
    }

    private fun reportRequest(reason: ReviewReportReason, description: String) =
        ReportRequestDto(reason.apiValue, description.trim().ifBlank { null })

    private suspend inline fun sendReport(send: () -> Unit): ReviewReportResult {
        val failure = attemptResult { send() }.exceptionOrNull() ?: return ReviewReportResult.Sent
        return when ((failure as? HttpException)?.code()) {
            HTTP_CONFLICT -> ReviewReportResult.AlreadyReported
            HTTP_TOO_MANY_REQUESTS -> ReviewReportResult.RateLimited
            HTTP_NOT_FOUND -> ReviewReportResult.Gone
            else -> ReviewReportResult.Failed
        }
    }

    private fun latest(reviewId: String): Review? = updatedReviews.value[reviewId] ?: knownReviews[reviewId]

    private fun publish(review: Review) {
        updatedReviews.update { it + (review.id to review) }
    }

    private fun changeReplyCount(reviewId: String, by: Int) {
        val review = latest(reviewId) ?: return
        publish(review.copy(replyCount = (review.replyCount + by).coerceAtLeast(0)))
    }

    /** Keeps fetched reviews for threads; a fresh copy also replaces any older changed one. */
    private fun remember(reviews: List<Review>) {
        reviews.forEach { knownReviews[it.id] = it }
        updatedReviews.update { current ->
            val fresher = reviews.filter { it.id in current }
            if (fresher.isEmpty()) current else current + fresher.associateBy { it.id }
        }
    }

    override suspend fun hasReviewed(gameId: String, recompilationSlug: String?): Boolean? {
        if (account.current() == null) return null
        val (shop, objectId) = split(gameId)
        return attempt { api.reviewCheck(shop, objectId, recompilationSlug) }?.hasReviewed
    }

    override suspend fun compareAchievements(gameId: String, userId: String): ComparisonResult {
        val (shop, objectId) = split(gameId)
        val body = try {
            api.comparedAchievements(userId, shop, objectId, language)
        } catch (failure: HttpException) {
            val error = runCatching { failure.response()?.errorBody()?.string() }.getOrNull().orEmpty()
            return when {
                SUBSCRIPTION_REQUIRED in error -> ComparisonResult.NeedsCloud
                PROFILE_NOT_VISIBLE in error -> ComparisonResult.ProfileHidden
                ADULT_CONTENT_HIDDEN in error -> throw AdultContentHiddenException()
                else -> throw failure
            }
        }
        val dto = (body as? JsonObject)?.let { HydraJson.decodeFromJsonElement(ComparedAchievementsDto.serializer(), it) }
            ?: return ComparisonResult.GameHidden
        val definitions = detailsCache[gameId]?.achievements
            ?: attempt { api.achievements(shop, objectId, language).withSteamHiddenDescriptions(shop, objectId).map { it.toModel() } }.orEmpty()
        val me = account.current()
        return ComparisonResult.Ready(dto.toModel(definitions, me?.displayName, me?.profileImageUrl))
    }

    override suspend fun submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?): Boolean {
        val (shop, objectId) = split(gameId)
        attempt { api.postReview(shop, objectId, CreateReviewRequestDto(reviewHtml(text), score, recompilationSlug)) } ?: return false
        // The page's review list is cached; drop it so the new review shows.
        detailsCache.remove(gameId)
        return true
    }

    private suspend fun remoteDetails(gameId: String): RemoteDetails {
        val showsAdultGames = account.showsAdultGames.value
        detailsCache[gameId]
            ?.takeIf { it.showsAdultGames == showsAdultGames && System.currentTimeMillis() - it.fetchedAt < DETAILS_TTL_MS }
            ?.let { return it }
        val (shop, objectId) = split(gameId)
        val stale = AtomicBoolean(false)

        /** One request of the page; offline, the copy saved on the last visit stands in. */
        suspend fun <T> part(name: String, serializer: KSerializer<T>, request: suspend () -> T): T =
            offline.fetch(Shelf.Browse, "game/$shop/$objectId/$name", serializer, onFallback = { stale.set(true) }, request)

        return coroutineScope {
            val assets = async { attemptResult { part("assets", ShopAssetsDto.serializer().nullable) { api.assets(shop, objectId) } } }
            val store = async {
                val listed = assets.await()
                if (shop != "steam" || listed.exceptionOrNull()?.isAdultContentHidden == true) return@async Result.success(null)
                val followsSteamMarks = showsAdultGames != true && listed.getOrNull() == null
                val steamLocale = steamLanguage()
                fun visible(details: SteamAppDetailsDto?): SteamAppDetailsDto? {
                    if (followsSteamMarks && details?.isAdult == true) throw AdultContentHiddenException()
                    return details
                }
                attemptResult {
                    visible(
                        part("steam-$steamLocale", SteamAppDetailsDto.serializer().nullable) {
                            visible(steam.appDetails(objectId, steamLocale)[objectId]?.data)
                        },
                    )
                }
            }
            // Classics have no Steam page: LaunchBox's shop details carry their text and screenshots.
            val classic = async {
                if (shop != LibraryGame.CLASSICS_SHOP) return@async Result.success(null)
                val locale = Locale.getDefault().toLanguageTag()
                attemptResult {
                    part("shop-details-$locale", ShopDetailsDto.serializer().nullable) {
                        api.shopDetails(shop, objectId, locale)
                    }
                }
            }
            // Epic games read the Epic store page Hydra keeps, as the desktop does when Epic can't be reached.
            val epic = async {
                if (shop != LibraryGame.EPIC_SHOP) return@async Result.success(null)
                val locale = Locale.getDefault().toLanguageTag()
                attemptResult {
                    part("epic-details-$locale", EpicShopDetailsDto.serializer().nullable) {
                        api.epicShopDetails(objectId, locale)
                    }
                }
            }
            val stats = async { attempt { part("stats", GameStatsDto.serializer()) { api.stats(shop, objectId) }.toModel() } }
            val hltb = async {
                attempt {
                    part("hltb", ListSerializer(HowLongToBeatDto.serializer()).nullable) { api.howLongToBeat(shop, objectId) }
                        .orEmpty()
                        .map { it.toModel() }
                }.orEmpty()
            }
            val achievements = async {
                attempt {
                    part("achievements-$language", ListSerializer(AchievementDto.serializer())) {
                        api.achievements(shop, objectId, language).withSteamHiddenDescriptions(shop, objectId)
                    }
                }.orEmpty()
            }
            val reviews = async {
                attempt {
                    part("reviews", ReviewsResponseDto.serializer()) { api.reviews(shop, objectId, ReviewSort.MostVoted.apiValue) }
                }
            }
            val protonDb = async {
                if (shop != "steam") return@async null
                attempt { part("protondb", ProtonDbDto.serializer().nullable) { api.protonDb(shop, objectId) } }?.toModel()
            }
            val regions = async {
                if (shop != LibraryGame.CLASSICS_SHOP) return@async emptyList()
                val locale = Locale.getDefault().toLanguageTag()
                attempt {
                    part("skus-$locale", ListSerializer(ShopDetailsBatchItemDto.serializer())) {
                        api.shopDetailsBatch(ShopDetailsBatchRequestDto(shop, listOf(objectId), locale))
                    }
                }?.firstOrNull { it.objectId == objectId }?.skus.orEmpty()
            }
            startGenreLabels()
            val me = async { account.current()?.id }
            val similar = async {
                attempt {
                    part("similar", ListSerializer(ShopAssetsDto.serializer())) { api.similar(shop, objectId) }
                        .filter { it.objectId != objectId }
                        .map { it.toGame() }
                }.orEmpty()
            }

            val assetsResult = assets.await().alsoThrowIfAdultContentHidden()
            val storeResult = store.await().alsoThrowIfAdultContentHidden()
            val classicResult = classic.await()
            val epicResult = epic.await()
            val assetsDto = assetsResult.getOrNull()
            val storeDto = storeResult.getOrNull()
            val classicDto = classicResult.getOrNull()
            val epicDto = epicResult.getOrNull()
            if (assetsDto == null && storeDto == null && classicDto == null && epicDto == null) {
                // Offline, or the API failing, isn't "no such game": the page offers a retry instead.
                listOfNotNull(
                    assetsResult.exceptionOrNull(),
                    storeResult.exceptionOrNull(),
                    classicResult.exceptionOrNull(),
                    epicResult.exceptionOrNull(),
                )
                    .firstOrNull { !it.isNotFound() }
                    ?.let { throw it }
                throw NotFoundException("Unknown game $gameId")
            }
            val game = detailedGame(shop, objectId, assetsDto, storeDto, classicDto, epicDto).withGenreLabels(localGenreLabels())
            val summary = GameSummary(game.id, game.title, game.coverUrl)
            val reviewPage = reviews.await()
            RemoteDetails(
                game = game,
                media = (storeDto?.toMedia() ?: classicDto?.toMedia() ?: epicDto?.toMedia()).orEmpty().ifEmpty {
                    listOfNotNull(game.heroUrl).map { GameMedia(GameMedia.Type.Screenshot, it, it, game.title) }
                },
                stats = stats.await(),
                howLongToBeat = hltb.await(),
                achievements = achievements.await().map { it.toModel() },
                reviews = reviewPage?.reviews.orEmpty()
                    .map { it.toModel(summary, me.await()) }
                    .also(::remember),
                reviewCount = reviewPage?.totalCount ?: 0,
                similar = similar.await(),
                controllerSupport = storeDto?.controllerSupportLevel(),
                languages = storeDto?.languages().orEmpty(),
                protonDb = protonDb.await(),
                requirements = storeDto?.requirements(),
                regions = regionsOf(regions.await(), game.platform),
                showsAdultGames = showsAdultGames,
            ).also {
                // A page pieced together from saved copies is fetched again on the next visit.
                if (!stale.get()) detailsCache[gameId] = it
            }
        }
    }

    /** Your unlock times by achievement id; empty until loaded, when signed out, or if you don't own it. */
    private fun unlocks(gameId: String): Flow<Map<String, Unlock>> = flow {
        emit(unlockCache[gameId].orEmpty())
        val me = account.current() ?: return@flow
        val (shop, objectId) = split(gameId)
        val unlocked = attempt {
            offline.fetch(Shelf.Browse, "game/$shop/$objectId/unlocks-${me.id}-$language", UNLOCKS) {
                api.unlockedAchievements(me.id, shop, objectId, language)
            }
        }
        val own = unlocked.orEmpty().associate { it.name to Unlock(it.unlockTime, it.imageUrl) }
        if (unlocked != null) emit(own)
        if (shop !in COMBINED_SHOPS || library.games.first().none { it.includes(gameId) }) return@flow
        val combined = withTimeoutOrNull(COMBINED_TIMEOUT_MS) { attempt { api.combinedAchievements(shop, objectId, language) } }
            ?: return@flow
        val merged = own.toMutableMap()
        combined.achievements.forEach { group ->
            val mine = group.variants.firstOrNull { it.shop == shop && it.objectId == objectId } ?: return@forEach
            val source = group.variants.filter { it.unlockTime != null }.minByOrNull { if (it.shop == "steam") 0 else 1 } ?: return@forEach
            merged[mine.name] = Unlock(source.unlockTime, source.imageUrl ?: mine.imageUrl ?: own[mine.name]?.souvenirUrl)
        }
        if (merged != own) emit(merged)
    }.onEach { unlockCache[gameId] = it }

    private data class Unlock(val at: Long?, val souvenirUrl: String?)

    private suspend fun List<AchievementDto>.withSteamHiddenDescriptions(shop: String, objectId: String): List<AchievementDto> {
        if (shop != "steam" || none { it.isHiddenWithoutDescription }) return this
        val descriptions = withTimeoutOrNull(STEAM_DESCRIPTIONS_TIMEOUT_MS) { attempt { steamWeb.gameAchievements(objectId, steamLanguage()) } }
            ?.response?.achievements.orEmpty()
            .mapNotNull { steam -> steam.localizedDescription?.takeIf { it.isNotBlank() }?.let { steam.internalName.lowercase() to it } }
            .toMap()
        if (descriptions.isEmpty()) return this
        return map { achievement ->
            val description = descriptions[achievement.name.lowercase()]
            if (achievement.isHiddenWithoutDescription && description != null) achievement.copy(description = description) else achievement
        }
    }

    private val AchievementDto.isHiddenWithoutDescription: Boolean get() = hidden && description.isNullOrBlank()

    private fun Flow<List<Game>>.withOwnership(): Flow<List<CatalogueEntry>> =
        combine(library.games.map { owned -> owned.flatMapTo(HashSet()) { it.memberIds } }) { games, owned ->
            games.map { CatalogueEntry(it, it.id in owned) }
        }

    private fun split(gameId: String): Pair<String, String> {
        val shop = gameId.substringBefore(':', missingDelimiterValue = "")
        val objectId = gameId.substringAfter(':', missingDelimiterValue = "")
        if (shop.isEmpty() || objectId.isEmpty()) throw NotFoundException("Malformed game id $gameId")
        return shop to objectId
    }
}

/** The API's page size limits for search, reviews and replies. */
private const val MIN_PAGE_SIZE = 5
private const val MAX_PAGE_SIZE = 100
private const val MAX_REVIEW_LOOKUP_PAGES = 5
private const val SURPRISE_LISTS = 4
private const val SURPRISE_ATTEMPTS = 5
private const val COMBINED_TIMEOUT_MS = 5_000L
private const val STEAM_DESCRIPTIONS_TIMEOUT_MS = 4_000L
private const val GENRE_LABELS_WAIT_MS = 500L
private const val SUBSCRIPTION_REQUIRED = "subscription/active-subscription-required"
private const val PROFILE_NOT_VISIBLE = "profile/profile-not-visibile"
private const val RECOMPILATION_FILTER = "has"
private const val CARD_STATS_TTL_MS = 30 * 60 * 1000L
private const val DETAILS_TTL_MS = 15 * 60 * 1000L
private const val CARD_STATS_CACHE_SIZE = 200
private const val CARD_STATS_BACKOFF_MS = 60 * 1000L
private const val HTTP_NOT_FOUND = 404
private const val HTTP_CONFLICT = 409
private const val HTTP_TOO_MANY_REQUESTS = 429
private val TRANSIENT_HTTP_CODES = setOf(408, HTTP_TOO_MANY_REQUESTS)
private val COMBINED_SHOPS = setOf("steam", "epic")

private val GAMES = ListSerializer(ShopAssetsDto.serializer())
private val GENRE_LABELS = MapSerializer(String.serializer(), String.serializer())
private val UNLOCKS = ListSerializer(UnlockedAchievementDto.serializer())

private val CatalogueCategory.apiPath: String
    get() = when (this) {
        CatalogueCategory.HotNow -> "hot"
        CatalogueCategory.TopOfTheWeek -> "weekly"
        CatalogueCategory.GamesToBeat -> "achievements"
    }

private val ReviewReportReason.apiValue: String
    get() = when (this) {
        ReviewReportReason.Hate -> "hate"
        ReviewReportReason.SexualContent -> "sexual_content"
        ReviewReportReason.Violence -> "violence"
        ReviewReportReason.Spam -> "spam"
        ReviewReportReason.PersonalInformation -> "personal_information"
        ReviewReportReason.Other -> "other"
    }

private val STEAM_METADATA_LANGUAGES = setOf("en", "es", "pt", "ru", "fr")

/** Names as filter options. A few Steam names come HTML-escaped ("Alice &amp; Smith"); the desktop unescapes them for display. */
private fun List<String>.asOptions(): List<CatalogueFilterOption> =
    map { CatalogueFilterOption(it, it.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">")) }

private fun JsonElement.toPlatformOption(): CatalogueFilterOption? = when (this) {
    is JsonObject -> {
        val key = this["key"]?.jsonPrimitive?.contentOrNull
        key?.let { CatalogueFilterOption(it, this["name"]?.jsonPrimitive?.contentOrNull ?: it) }
    }
    is JsonPrimitive -> contentOrNull?.let { CatalogueFilterOption(it, it) }
    else -> null
}

private val STEAM_ADULT_CONTENT = setOf(3, 4)

private val SteamAppDetailsDto.isAdult: Boolean get() = contentDescriptors?.ids.orEmpty().any { it in STEAM_ADULT_CONTENT }

private fun <T> Result<T>.alsoThrowIfAdultContentHidden(): Result<T> =
    onFailure { if (it.isAdultContentHidden) throw it }

internal fun Throwable.isNotFound(): Boolean =
    this is NotFoundException || (this is HttpException && code() in setOf(400, 404))
