package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.PendingRemoval
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.ArtworkKind
import gg.hydralauncher.mobile.core.model.ArtworkOption
import gg.hydralauncher.mobile.core.model.CollectionResult
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryArtwork
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.addGameBody
import gg.hydralauncher.mobile.core.network.model.ArtworkUploadRequestDto
import gg.hydralauncher.mobile.core.network.model.CollectionDto
import gg.hydralauncher.mobile.core.network.model.CollectionOrderGameDto
import gg.hydralauncher.mobile.core.network.model.CollectionOrderRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateCollectionRequestDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.SetArtworkRequestDto
import gg.hydralauncher.mobile.core.network.model.SetCollectionsRequestDto
import gg.hydralauncher.mobile.core.network.model.UpdatePlaytimeRequestDto
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import okhttp3.OkHttpClient
import retrofit2.HttpException

private const val NEVER_SYNCED = "1970-01-01T00:00:00.000Z"

private enum class ChangesResult { Saved, Failed, Mismatch }

private class LibrarySlice(
    val games: List<LibraryGameDto> = emptyList(),
    val syncedAt: String = NEVER_SYNCED,
    val hiddenAdultGames: Int = 0,
)

private class SyncedLibrary(val pc: LibrarySlice = LibrarySlice(), val classics: LibrarySlice = LibrarySlice()) {
    val games: List<LibraryGameDto> get() = pc.games + classics.games
    val hiddenAdultGames: Int get() = pc.hiddenAdultGames + classics.hiddenAdultGames
}

/**
 * Your Hydra library and collections, as the desktop syncs them (`/profile/games`). Empty when
 * signed out. Edits show at once and are rolled back if the API refuses them. The last copy is
 * kept on the device, so the library shows at once and offline.
 *
 * [uploadClient] carries no Hydra credentials: artwork uploads go straight to a presigned url.
 */
@Singleton
internal class NetworkLibraryRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val account: AccountRepository,
    @ApplicationScope private val scope: CoroutineScope,
    private val uploadClient: OkHttpClient,
    private val offline: OfflineStore,
    network: NetworkMonitor,
) : LibraryRepository {

    private val gameState = MutableStateFlow<List<LibraryGame>>(emptyList())
    private val collectionState = MutableStateFlow<List<GameCollection>>(emptyList())

    private val hiddenAdultGamesState = MutableStateFlow(0)

    override val games: StateFlow<List<LibraryGame>> = gameState.asStateFlow()
    override val hiddenAdultGames: StateFlow<Int> = hiddenAdultGamesState.asStateFlow()
    override val collections: Flow<List<GameCollection>> = collectionState.asStateFlow()

    /** The pending reload that brings the offline copy up to date after edits. */
    private val resync = AtomicReference<Job?>(null)

    private val fullSyncsAsked = AtomicInteger()
    private val fullSyncsDone = AtomicInteger()

    private val loading = Mutex()

    @Volatile
    private var synced = SyncedLibrary()

    internal var resyncDelayMillis = RESYNC_DELAY_MILLIS

    private val accountGeneration = AtomicInteger()

    private val pendingRemovals = ConcurrentHashMap<String, Removal>()

    private val hiding = ConcurrentHashMap.newKeySet<LibraryGame>()

    private val departures = Mutex()

    init {
        scope.launch {
            combine(session.signedIn, account.showsAdultGames.filterNotNull(), ::Pair).collectLatest { (signedIn, _) ->
                accountGeneration.incrementAndGet()
                resync.getAndSet(null)?.cancel()
                synced = SyncedLibrary()
                pendingRemovals.clear()
                gameState.value = emptyList()
                collectionState.value = emptyList()
                hiddenAdultGamesState.value = 0
                if (!signedIn) return@collectLatest
                restore()
                load()
                network.whenBackOnline { load() }
            }
        }
    }

    override fun isInLibrary(gameId: String): Flow<Boolean> =
        gameState.map { games -> games.any { it.includes(gameId) } }.distinctUntilChanged()

    override suspend fun addToLibrary(game: Game): AddResult {
        if (!session.signedIn.value) return AddResult.Failed
        val generation = accountGeneration.get()
        while (true) {
            val removal = pendingRemovals.values.firstOrNull { it.entry.includes(game.id) }
            if (removal?.undo() == true) return AddResult.Restored
            if (removal == null && hiding.none { it.includes(game.id) }) break
            departures.withLock {}
        }
        if (generation != accountGeneration.get()) return AddResult.Failed
        if (gameState.value.any { it.includes(game.id) }) return AddResult.Restored
        val entry = LibraryGame(
            game = game,
            playtimeMinutes = 0,
            lastPlayedAt = null,
            achievementsUnlocked = 0,
            achievementsTotal = 0,
            isFavorite = false,
            collectionIds = emptySet(),
            // Known for classics added from search or their page, so the console badge and filter show at once.
            platform = game.platform,
            defaultArtwork = LibraryArtwork(cover = game.coverUrl, hero = game.heroUrl, logo = game.logoUrl, icon = game.iconUrl),
        )
        gameState.update { it + entry }
        return scope.async {
            val result = attempt { addOrRestore(game, generation) } ?: AddResult.Failed
            if (generation != accountGeneration.get()) return@async result
            when (result) {
                AddResult.Added -> resyncSoon()
                AddResult.Restored -> Unit
                AddResult.Failed -> gameState.update { games -> games.filterNot { it.includes(game.id) } }
            }
            result
        }.await()
    }

    private suspend fun addOrRestore(game: Game, generation: Int): AddResult {
        val owned = try {
            api.ownedGame(game.shop, game.objectId)
        } catch (error: HttpException) {
            if (error.code() == 404) null else throw error
        }
        if (generation != accountGeneration.get()) return AddResult.Failed
        if (owned == null) {
            api.addGame(addGameBody(game.shop, game.objectId))
            return AddResult.Added
        }
        if (!owned.isConcealed) {
            load()
            return AddResult.Restored
        }
        val hidden = hiddenGames(if (game.isClassic) CLASSICS_SHOPS else PC_SHOPS).toLibraryGames().firstOrNull { it.includes(game.id) }
        if (hidden == null || generation != accountGeneration.get()) return AddResult.Failed
        edit(game.id) { hidden }
        return if (restoreFromHiddenGames(hidden)) AddResult.Restored else AddResult.Failed
    }

    override suspend fun removeFromLibrary(gameId: String): Boolean = beginRemove(gameId)?.commit()?.await() ?: false

    override fun beginRemove(gameId: String): PendingRemoval? {
        val entry = find(gameId) ?: return null
        val removal = Removal(entry)
        pendingRemovals[entry.game.id] = removal
        gameState.update { games -> games.filterNot { it.game.id == entry.game.id } }
        return removal
    }

    private inner class Removal(val entry: LibraryGame) : PendingRemoval {
        private val settled = AtomicBoolean()

        override fun undo(): Boolean {
            if (!settled.compareAndSet(false, true) || !pendingRemovals.remove(entry.game.id, this)) return false
            putBack(entry)
            return true
        }

        override fun commit(): Deferred<Boolean> {
            if (pendingRemovals[entry.game.id] !== this || !settled.compareAndSet(false, true)) return CompletableDeferred(true)
            val generation = accountGeneration.get()
            return scope.async(start = CoroutineStart.UNDISPATCHED) {
                departures.withLock {
                    if (generation != accountGeneration.get()) return@withLock true
                    val saved = forEachCopy(entry) { shop, objectId -> api.removeGame(shop, objectId) }
                    pendingRemovals.remove(entry.game.id, this@Removal)
                    if (generation != accountGeneration.get()) return@withLock saved
                    if (saved) {
                        resyncSoon()
                    } else {
                        putBack(entry)
                        if (entry.memberIds.size > 1) scope.launch { load() }
                    }
                    saved
                }
            }
        }
    }

    private fun putBack(entry: LibraryGame) {
        gameState.update { games -> if (games.any { it.game.id == entry.game.id }) games else games + entry }
    }

    override suspend fun toggleFavorite(gameId: String): Boolean {
        val entry = find(gameId) ?: return false
        val favorite = !entry.isFavorite
        return saveForEveryCopy(entry, { it.copy(isFavorite = favorite) }) { shop, objectId ->
            if (favorite) api.favoriteGame(shop, objectId) else api.unfavoriteGame(shop, objectId)
        }
    }

    override suspend fun createCollection(name: String): CollectionResult {
        if (!session.signedIn.value) return CollectionResult.Failed
        return saveCollection {
            val created = api.createCollection(CreateCollectionRequestDto(name.trim()))
            GameCollection(created.id, created.name).also { collection -> collectionState.update { it + collection } }
        }
    }

    override suspend fun renameCollection(collectionId: String, name: String): CollectionResult {
        if (!session.signedIn.value) return CollectionResult.Failed
        val trimmed = name.trim()
        return saveCollection {
            api.renameCollection(collectionId, CreateCollectionRequestDto(trimmed))
            GameCollection(collectionId, trimmed).also { renamed ->
                collectionState.update { list -> list.map { if (it.id == collectionId) renamed else it } }
            }
        }
    }

    override suspend fun deleteCollection(collectionId: String): Boolean {
        if (!session.signedIn.value) return false
        val collections = collectionState.value
        val games = gameState.value
        collectionState.update { list -> list.filterNot { it.id == collectionId } }
        gameState.update { list ->
            list.map { if (collectionId in it.collectionIds) it.copy(collectionIds = it.collectionIds - collectionId) else it }
        }
        val saved = attempt { api.deleteCollection(collectionId) } != null
        if (saved) {
            resyncSoon(everything = true)
        } else {
            collectionState.value = collections
            gameState.value = games
        }
        return saved
    }

    override suspend fun setCollections(gameId: String, collectionIds: Set<String>): Boolean {
        val entry = find(gameId) ?: return false
        val edited = { game: LibraryGame ->
            game.copy(collectionIds = collectionIds, copyCollections = game.memberIds.associateWith { collectionIds })
        }
        return saveForEveryCopy(entry, edited, resyncEverything = true) { shop, objectId ->
            api.setGameCollections(shop, objectId, SetCollectionsRequestDto(collectionIds.toList()))
        }
    }

    override suspend fun setCollectionOrder(collectionId: String, gameIds: List<String>): Boolean {
        if (!session.signedIn.value) return false
        val games = gameState.value
        val ordered = gameIds.mapNotNull { id -> games.firstOrNull { it.game.id == id } }
        val copies = ordered.flatMap { entry ->
            entry.memberIds.filter { copy -> collectionId in (entry.copyCollections[copy] ?: entry.collectionIds) }
        }
        val positions = ordered.withIndex().associate { (index, entry) -> entry.game.id to index }
        val previous = games.filter { collectionId in it.collectionIds }.associate { it.game.id to it.collectionPositions[collectionId] }
        gameState.update { list ->
            list.map { game ->
                if (collectionId !in game.collectionIds) return@map game
                val position = positions[game.game.id]
                game.copy(
                    collectionPositions = if (position == null) game.collectionPositions - collectionId else game.collectionPositions + (collectionId to position),
                )
            }
        }
        val request = CollectionOrderRequestDto(copies.map { CollectionOrderGameDto(it.substringBefore(':'), it.substringAfter(':')) })
        val saved = attempt { api.setCollectionOrder(collectionId, request) } != null
        if (saved) {
            resyncSoon(everything = true)
        } else {
            gameState.update { list ->
                list.map { game ->
                    if (game.game.id !in previous) return@map game
                    val position = previous[game.game.id]
                    game.copy(
                        collectionPositions = if (position == null) game.collectionPositions - collectionId else game.collectionPositions + (collectionId to position),
                    )
                }
            }
        }
        return saved
    }

    override suspend fun setPinned(gameId: String, pinned: Boolean): Boolean {
        val entry = find(gameId) ?: return false
        return saveForEveryCopy(entry, { it.copy(isPinned = pinned) }) { shop, objectId ->
            if (pinned) api.pinGame(shop, objectId) else api.unpinGame(shop, objectId)
        }
    }

    override suspend fun setHiddenFromOthers(gameId: String, hidden: Boolean): Boolean {
        val entry = find(gameId) ?: return false
        return saveForEveryCopy(entry, { it.copy(isHiddenFromOthers = hidden) }) { shop, objectId ->
            if (hidden) api.hideGame(shop, objectId) else api.unhideGame(shop, objectId)
        }
    }

    override suspend fun moveToHiddenGames(gameId: String): Boolean {
        val entry = find(gameId) ?: return false
        val generation = accountGeneration.get()
        gameState.update { games -> games.filterNot { it.game.id == entry.game.id } }
        hiding += entry
        return try {
            departures.withLock {
                if (generation != accountGeneration.get()) return@withLock false
                val saved = forEachCopy(entry) { shop, objectId -> api.concealGame(shop, objectId) }
                if (generation != accountGeneration.get()) return@withLock saved
                if (saved) {
                    resyncSoon()
                } else {
                    putBack(entry)
                    if (entry.memberIds.size > 1) scope.launch { load() }
                }
                saved
            }
        } finally {
            hiding -= entry
        }
    }

    override suspend fun hiddenGames(): List<LibraryGame> {
        val pc = hiddenGames(PC_SHOPS)
        val classics = attempt { hiddenGames(CLASSICS_SHOPS) }.orEmpty()
        return (pc + classics).toLibraryGames()
    }

    private suspend fun hiddenGames(shops: List<String>): List<LibraryGameDto> {
        val games = mutableListOf<LibraryGameDto>()
        while (true) {
            val page = api.hiddenGames(take = PAGE_SIZE, skip = games.size, shops = shops)
            games += page
            if (page.size < PAGE_SIZE) return games
        }
    }

    override suspend fun restoreFromHiddenGames(game: LibraryGame): Boolean {
        val saved = forEachCopy(game) { shop, objectId -> api.unconcealGame(shop, objectId) }
        if (saved) load()
        return saved
    }

    /** Hydra's time on the card's main copy; store time and other copies' Hydra time stay. */
    override suspend fun updatePlaytime(gameId: String, hydraMinutes: Int): Boolean {
        val entry = find(gameId) ?: return false
        val minutes = hydraMinutes.coerceAtLeast(0)
        return saveEdit(
            entry,
            { it.copy(playtimeMinutes = it.playtimeMinutes - it.hydraPlaytimeMinutes + minutes, hasManuallyUpdatedPlaytime = true) },
        ) {
            api.updatePlaytime(entry.game.shop, entry.game.objectId, UpdatePlaytimeRequestDto(minutes * 60L))
        }
    }

    override suspend fun resetPlaytime(gameId: String): Boolean {
        val entry = find(gameId) ?: return false
        return saveEdit(
            entry,
            { it.copy(playtimeMinutes = it.importedPlaytimeMinutes, lastPlayedAt = null, hasManuallyUpdatedPlaytime = false) },
        ) {
            api.resetPlaytime(entry.game.shop, entry.game.objectId)
        }
    }

    override suspend fun resetAchievements(gameId: String): Boolean {
        val entry = find(gameId) ?: return false
        val remoteId = entry.remoteId ?: return false
        if (attempt { api.resetAchievements(remoteId) } == null) return false
        // Steam's and Epic's own achievements survive the reset, so only a reload knows what's left.
        if (entry.hasSteamImport || entry.hasEpicImport) {
            scope.launch { load() }
        } else {
            edit(entry.game.id) { it.copy(achievementsUnlocked = 0) }
        }
        return true
    }

    override suspend fun artworkOptions(gameId: String, kind: ArtworkKind): List<ArtworkOption>? {
        val (shop, objectId) = gameId.substringBefore(':') to gameId.substringAfter(':')
        return try {
            api.gameArtwork(shop, objectId, kind.path, kind.filters + mapOf("limit" to "$ARTWORK_PAGE_SIZE", "page" to "0"))
                .data
                .map { ArtworkOption(id = it.id, url = it.url, thumbnailUrl = it.thumb?.takeUnless(::isVideoUrl) ?: it.url) }
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: HttpException) {
            if (error.code() == 404) emptyList() else null
        } catch (_: Exception) {
            null
        }
    }

    override suspend fun setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption): Boolean {
        val entry = find(gameId) ?: return false
        return saveEdit(entry, { it.withCustomArtwork(kind, option.url) }) {
            api.setArtwork(entry.game.shop, entry.game.objectId, kind.path, SetArtworkRequestDto(source = "steamgriddb", url = option.url))
        }
    }

    override suspend fun uploadArtwork(gameId: String, kind: ArtworkKind, bytes: ByteArray, mimeType: String): Boolean {
        val entry = find(gameId) ?: return false
        val extension = IMAGE_EXTENSIONS[mimeType] ?: return false
        if (bytes.isEmpty() || bytes.size > MAX_ARTWORK_BYTES) return false
        val imageUrl = attempt {
            val target = api.artworkUploadUrl(
                entry.game.shop,
                entry.game.objectId,
                kind.path,
                ArtworkUploadRequestDto(imageExt = extension, imageLength = bytes.size.toLong()),
            )
            uploadClient.putPresigned(target.presignedUrl, bytes, mimeType)
            api.setArtwork(entry.game.shop, entry.game.objectId, kind.path, SetArtworkRequestDto(source = "upload", url = target.imageUrl))
            target.imageUrl
        } ?: return false
        edit(entry.game.id) { it.withCustomArtwork(kind, imageUrl) }
        resyncSoon()
        return true
    }

    override suspend fun resetArtwork(gameId: String, kind: ArtworkKind): Boolean {
        val entry = find(gameId) ?: return false
        return saveEdit(entry, { it.withCustomArtwork(kind, null) }) {
            api.deleteArtwork(entry.game.shop, entry.game.objectId, kind.path)
        }
    }

    override suspend fun sync(): Boolean = session.signedIn.value && load()

    /** Shows the saved copy, if any, while the API answers. */
    private suspend fun restore() {
        offline.read(Shelf.Account, GAMES_KEY, GAMES)?.let(::showGames)
        offline.read(Shelf.Account, COLLECTIONS_KEY, COLLECTIONS)?.let { list -> collectionState.value = list.map(CollectionDto::toModel) }
        offline.read(Shelf.Account, OfflineStore.LIBRARY_HIDDEN_ADULT_GAMES_KEY, Int.serializer())?.let { hiddenAdultGamesState.value = it }
    }

    private suspend fun showHiddenAdultGames(count: Int) {
        hiddenAdultGamesState.value = count
        offline.write(Shelf.Account, OfflineStore.LIBRARY_HIDDEN_ADULT_GAMES_KEY, Int.serializer(), count)
    }

    /** False when the API couldn't be reached, even if the saved copy stood in. */
    private suspend fun load(): Boolean = loading.withLock {
        val generation = accountGeneration.get()
        var fresh = true
        var loaded = SyncedLibrary()
        val games = attempt {
            offline.fetch(Shelf.Account, GAMES_KEY, GAMES, onFallback = { fresh = false }) {
                loaded = SyncedLibrary(
                    pc = allGames(shop = null),
                    classics = attempt { allGames(shop = LibraryGame.CLASSICS_SHOP) } ?: LibrarySlice(),
                )
                loaded.games
            }
        } ?: return@withLock false
        if (generation != accountGeneration.get()) return@withLock false
        showGames(games)
        if (fresh) {
            synced = loaded
            showHiddenAdultGames(loaded.hiddenAdultGames)
        }
        attempt { offline.fetch(Shelf.Account, COLLECTIONS_KEY, COLLECTIONS) { api.collections() } }
            ?.let { list -> collectionState.value = list.map(CollectionDto::toModel) }
        fresh
    }

    private suspend fun loadChanges(): ChangesResult = loading.withLock {
        val generation = accountGeneration.get()
        val known = synced
        val pc = changesSince(known.pc, shop = null) ?: return@withLock ChangesResult.Mismatch
        val classics = attempt {
            changesSince(known.classics, shop = LibraryGame.CLASSICS_SHOP) ?: return@withLock ChangesResult.Mismatch
        }
        if (generation != accountGeneration.get()) return@withLock ChangesResult.Saved
        val changed = SyncedLibrary(pc, classics ?: known.classics)
        synced = changed
        if (classics == null) showPcGames(pc.games) else showGames(changed.games)
        offline.write(Shelf.Account, GAMES_KEY, GAMES, changed.games)
        showHiddenAdultGames(changed.hiddenAdultGames)
        if (classics == null) ChangesResult.Failed else ChangesResult.Saved
    }

    private fun showGames(games: List<LibraryGameDto>) {
        val cards = games.toLibraryGames()
        gameState.update { cards.filterNot { pendingRemovals.containsKey(it.game.id) } }
    }

    private fun showPcGames(games: List<LibraryGameDto>) {
        val cards = games.toLibraryGames()
        gameState.update { shown -> cards.filterNot { pendingRemovals.containsKey(it.game.id) } + shown.filter { it.game.isClassic } }
    }

    /** Reloads shortly after the last saved edit, so the offline copy has it too. */
    private fun resyncSoon(everything: Boolean = false) {
        if (everything) fullSyncsAsked.incrementAndGet()
        val next = scope.launch {
            for (attemptNumber in 1..RESYNC_ATTEMPTS) {
                delay(resyncDelayMillis * attemptNumber)
                if (syncEdits()) break
            }
        }
        resync.getAndSet(next)?.cancel()
    }

    private suspend fun syncEdits(): Boolean {
        val asked = fullSyncsAsked.get()
        if (asked == fullSyncsDone.get()) {
            val result = attempt { loadChanges() } ?: ChangesResult.Failed
            if (result != ChangesResult.Mismatch) return result == ChangesResult.Saved
        }
        val loaded = load()
        if (loaded) fullSyncsDone.updateAndGet { maxOf(it, asked) }
        return loaded
    }

    private suspend fun allGames(shop: String?): LibrarySlice =
        changesSince(LibrarySlice(), shop) ?: LibrarySlice(pagedGames(shop))

    private suspend fun changesSince(known: LibrarySlice, shop: String?): LibrarySlice? {
        val games = known.games.associateByTo(linkedMapOf()) { Game.id(it.shop, it.objectId) }
        var cursor: String? = null
        while (true) {
            val page = api.changedGames(updatedSince = known.syncedAt, take = CHANGES_PAGE_SIZE, cursor = cursor, shop = shop)
            page.removed.forEach { games.remove(Game.id(it.shop, it.objectId)) }
            page.games.forEach { games[Game.id(it.shop, it.objectId)] = it }
            cursor = page.nextCursor
                ?: return LibrarySlice(games.values.toList(), page.syncedAt, page.hiddenAdultGames ?: 0).takeIf { games.size == page.total }
        }
    }

    private suspend fun pagedGames(shop: String?): List<LibraryGameDto> {
        val games = mutableListOf<LibraryGameDto>()
        while (true) {
            val page = api.myGames(take = PAGE_SIZE, skip = games.size, shop = shop)
            games += page
            if (page.size < PAGE_SIZE) return games
        }
    }


    /** The card standing for [gameId], which may be one of the store copies merged into it. */
    private fun find(gameId: String): LibraryGame? = gameState.value.firstOrNull { it.includes(gameId) }

    /** Sends [request] for every store copy [entry] stands for; true only when all of them saved. */
    private suspend fun forEachCopy(entry: LibraryGame, request: suspend (shop: String, objectId: String) -> Unit): Boolean =
        coroutineScope {
            entry.memberIds
                .map { id -> async { attempt { request(id.substringBefore(':'), id.substringAfter(':')) } != null } }
                .awaitAll()
                .all { it }
        }

    /**
     * [saveEdit] for edits that belong to the whole game, sent to each store copy as the desktop
     * does. If any copy refuses, the card goes back and a reload shows what the others kept.
     */
    private suspend fun saveForEveryCopy(
        entry: LibraryGame,
        transform: (LibraryGame) -> LibraryGame,
        resyncEverything: Boolean = false,
        request: suspend (shop: String, objectId: String) -> Unit,
    ): Boolean {
        edit(entry.game.id, transform)
        val saved = forEachCopy(entry, request)
        if (saved) {
            resyncSoon(everything = resyncEverything)
        } else {
            edit(entry.game.id) { entry }
            if (entry.memberIds.size > 1) scope.launch { load() }
        }
        return saved
    }

    /** Applies [transform] at once, then keeps it only if [request] succeeds. */
    private suspend inline fun saveEdit(
        entry: LibraryGame,
        noinline transform: (LibraryGame) -> LibraryGame,
        request: () -> Unit,
    ): Boolean {
        edit(entry.game.id, transform)
        val saved = attempt { request() } != null
        if (saved) resyncSoon() else edit(entry.game.id) { entry }
        return saved
    }

    /** Maps the API's collection error codes, which arrive in the error body. */
    private suspend inline fun saveCollection(save: () -> GameCollection): CollectionResult = try {
        CollectionResult.Saved(save()).also { resyncSoon(everything = true) }
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (error: HttpException) {
        val body = runCatching { error.response()?.errorBody()?.string() }.getOrNull().orEmpty()
        when {
            "collection-name-already-in-use" in body -> CollectionResult.NameInUse
            "collection-limit-reached" in body -> CollectionResult.LimitReached
            else -> CollectionResult.Failed
        }
    } catch (_: Exception) {
        CollectionResult.Failed
    }

    private fun edit(gameId: String, transform: (LibraryGame) -> LibraryGame) = gameState.update { games ->
        games.map { if (it.game.id == gameId) transform(it) else it }
    }

    private companion object {
        /** The API's largest page. */
        const val PAGE_SIZE = 100
        const val CHANGES_PAGE_SIZE = 1_000
        const val ARTWORK_PAGE_SIZE = 50
        const val RESYNC_DELAY_MILLIS = 5_000L
        const val RESYNC_ATTEMPTS = 3

        val PC_SHOPS = listOf("steam", LibraryGame.EPIC_SHOP)
        val CLASSICS_SHOPS = listOf(LibraryGame.CLASSICS_SHOP)

        const val GAMES_KEY = OfflineStore.LIBRARY_GAMES_KEY
        const val COLLECTIONS_KEY = OfflineStore.LIBRARY_COLLECTIONS_KEY
        val GAMES = ListSerializer(LibraryGameDto.serializer())
        val COLLECTIONS = ListSerializer(CollectionDto.serializer())

        /** The desktop's upload limit. */
        const val MAX_ARTWORK_BYTES = 20 * 1024 * 1024

        val IMAGE_EXTENSIONS = mapOf(
            "image/png" to "png",
            "image/jpeg" to "jpg",
            "image/webp" to "webp",
            "image/gif" to "gif",
        )
    }
}

private fun LibraryGame.withCustomArtwork(kind: ArtworkKind, url: String?): LibraryGame {
    val custom = customArtwork.with(kind, url)
    return copy(customArtwork = custom, game = game.withArtwork(defaultArtwork, custom))
}

private fun isVideoUrl(url: String): Boolean =
    url.substringBefore('?').lowercase().let { it.endsWith(".webm") || it.endsWith(".mp4") }

/** SteamGridDB's name for each kind, in the API's paths. */
private val ArtworkKind.path: String
    get() = when (this) {
        ArtworkKind.Cover -> "grids"
        ArtworkKind.Hero -> "heroes"
        ArtworkKind.Logo -> "logos"
        ArtworkKind.Icon -> "icons"
    }

/** The desktop's SteamGridDB filters: no NSFW, portrait covers only. */
private val ArtworkKind.filters: Map<String, String>
    get() = when (this) {
        ArtworkKind.Cover -> mapOf(
            "nsfw" to "false",
            "dimensions" to "600x900,342x482,660x930",
            "mimes" to "image/png,image/jpeg,image/webp",
        )
        ArtworkKind.Hero -> mapOf("nsfw" to "false", "mimes" to "image/png,image/jpeg,image/webp")
        ArtworkKind.Logo -> mapOf("nsfw" to "false", "mimes" to "image/png,image/webp")
        ArtworkKind.Icon -> mapOf("nsfw" to "false", "mimes" to "image/png,image/vnd.microsoft.icon")
    }

private fun CollectionDto.toModel() = GameCollection(id, name)
