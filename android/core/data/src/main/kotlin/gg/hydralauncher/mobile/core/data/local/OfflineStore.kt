package gg.hydralauncher.mobile.core.data.local

import android.content.Context
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.network.HydraJson
import java.io.File
import java.io.IOException
import java.net.URLEncoder
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer

/**
 * The last copy of what the API sent, kept on disk so screens have something to show offline.
 * Copies are the wire models, so they go through the same mappers as fresh responses.
 *
 * [Shelf.Account] holds your own data (profile, library, friends) in `filesDir`. [Shelf.Browse]
 * holds pages you've visited in `cacheDir`, trimmed to [maxBrowseBytes]. Both go on sign-out.
 */
@Singleton
internal class OfflineStore(
    private val accountDir: File,
    private val browseDir: File,
    private val maxBrowseBytes: Long = MAX_BROWSE_BYTES,
) {
    @Inject
    constructor(@ApplicationContext context: Context) :
        this(File(context.filesDir, DIRECTORY), File(context.cacheDir, DIRECTORY))

    enum class Shelf { Account, Browse }

    /** Guards writes against [clear]. */
    private val lock = Any()

    /** Bumped by [clear], so a response that arrives after sign-out isn't saved. */
    private val generation = AtomicLong()

    private val gamesGeneration = AtomicLong()

    private val trimmed = AtomicBoolean(false)

    /** The saved copy, or null if there's none or it no longer decodes. */
    suspend fun <T> read(shelf: Shelf, key: String, serializer: KSerializer<T>): T? = withContext(Dispatchers.IO) {
        val file = file(shelf, key)
        if (!file.isFile) return@withContext null
        try {
            HydraJson.decodeFromString(serializer, file.readText()).also {
                // Reads count as use, so trimming drops what you haven't opened in longest.
                file.setLastModified(System.currentTimeMillis())
            }
        } catch (_: IOException) {
            null
        } catch (_: IllegalArgumentException) {
            // Saved by an older app whose models no longer decode.
            file.delete()
            null
        }
    }

    suspend fun <T> write(shelf: Shelf, key: String, serializer: KSerializer<T>, value: T) =
        write(shelf, key, serializer, value, since = generation(shelf, key))

    fun generation(shelf: Shelf, key: String): Long = if (holdsGames(shelf, key)) gamesGeneration.get() else generation.get()

    /**
     * Runs [request] and saves the result. When the network fails, returns the saved copy
     * instead and calls [onFallback]; with no copy, the failure is rethrown. HTTP errors are always
     * rethrown: a 404 means gone, not offline.
     */
    suspend fun <T> fetch(
        shelf: Shelf,
        key: String,
        serializer: KSerializer<T>,
        onFallback: () -> Unit = {},
        request: suspend () -> T,
    ): T {
        val since = generation(shelf, key)
        val fresh = try {
            request()
        } catch (offline: IOException) {
            val saved = read(shelf, key, serializer) ?: throw offline
            onFallback()
            return saved
        }
        write(shelf, key, serializer, fresh, since)
        return fresh
    }

    /** Forgets everything. Blocks on disk, so call it off the main thread. */
    fun clear() {
        synchronized(lock) {
            generation.incrementAndGet()
            gamesGeneration.incrementAndGet()
            accountDir.deleteRecursively()
            browseDir.deleteRecursively()
        }
    }

    suspend fun forgetGames() = withContext(Dispatchers.IO) {
        synchronized(lock) {
            gamesGeneration.incrementAndGet()
            ACCOUNT_KEYS_WITH_GAMES.forEach { file(Shelf.Account, it).delete() }
            browseDir.deleteRecursively()
        }
    }

    private fun holdsGames(shelf: Shelf, key: String): Boolean = shelf == Shelf.Browse || key in ACCOUNT_KEYS_WITH_GAMES

    suspend fun <T> write(shelf: Shelf, key: String, serializer: KSerializer<T>, value: T, since: Long) {
        withContext(Dispatchers.IO) {
            val text = HydraJson.encodeToString(serializer, value)
            synchronized(lock) {
                if (generation(shelf, key) != since) return@synchronized
                val dir = dir(shelf).apply { mkdirs() }
                // Written aside and moved into place, so a reader never sees half a file.
                val temp = runCatching { File.createTempFile("snapshot", ".tmp", dir) }.getOrNull() ?: return@synchronized
                try {
                    temp.writeText(text)
                    Files.move(
                        temp.toPath(),
                        file(shelf, key).toPath(),
                        StandardCopyOption.REPLACE_EXISTING,
                        StandardCopyOption.ATOMIC_MOVE,
                    )
                } catch (_: IOException) {
                    // A full disk only costs the offline copy.
                    temp.delete()
                }
            }
            if (shelf == Shelf.Browse && trimmed.compareAndSet(false, true)) trim()
        }
    }

    /** Drops the least recently used browse copies until they fit. */
    private fun trim() = synchronized(lock) {
        val files = browseDir.listFiles()?.filter { it.isFile } ?: return@synchronized
        var total = files.sumOf { it.length() }
        for (file in files.sortedBy { it.lastModified() }) {
            if (total <= maxBrowseBytes) break
            total -= file.length()
            file.delete()
        }
    }

    private fun dir(shelf: Shelf): File = when (shelf) {
        Shelf.Account -> accountDir
        Shelf.Browse -> browseDir
    }

    private fun file(shelf: Shelf, key: String): File =
        File(dir(shelf), URLEncoder.encode(key, "UTF-8").replace("*", "%2A") + ".json")

    companion object {
        const val LIBRARY_GAMES_KEY = "library/games"
        const val LIBRARY_COLLECTIONS_KEY = "library/collections"
        const val LIBRARY_HIDDEN_ADULT_GAMES_KEY = "library/hidden-adult-games"
        const val FRIENDS_KEY = "friends"

        private val ACCOUNT_KEYS_WITH_GAMES =
            setOf(LIBRARY_GAMES_KEY, LIBRARY_COLLECTIONS_KEY, LIBRARY_HIDDEN_ADULT_GAMES_KEY, FRIENDS_KEY)

        private const val DIRECTORY = "offline"
        private const val MAX_BROWSE_BYTES = 30L * 1024 * 1024
    }
}
