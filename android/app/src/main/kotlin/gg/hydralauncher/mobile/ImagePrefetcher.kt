package gg.hydralauncher.mobile

import android.content.Context
import coil3.SingletonImageLoader
import coil3.request.CachePolicy
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.ui.avatarImageUrl
import gg.hydralauncher.mobile.push.PushNotifier
import java.util.concurrent.ConcurrentHashMap
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Downloads your library's artwork and your own avatar and banner into Coil's disk cache while
 * on Wi-Fi, so they show offline even for games you haven't scrolled to yet. A big library may
 * not fit: covers go first, and prefetching stops at [PREFETCH_SHARE] of the cache.
 */
@Singleton
class ImagePrefetcher @Inject constructor(
    @ApplicationContext private val context: Context,
    private val library: LibraryRepository,
    private val profile: ProfileRepository,
    private val network: NetworkMonitor,
    private val settings: SettingsRepository,
    private val notifier: PushNotifier,
) {
    /** Urls already on disk, so later library changes only fetch what's new. */
    private val cached = ConcurrentHashMap.newKeySet<String>()

    fun start(scope: CoroutineScope) {
        scope.launch {
            var shown = false
            settings.showsAdultGames.filterNotNull().collectLatest { shows ->
                if (shown && !shows) forgetWhatWasShown()
                shown = shows
                prefetchWhatIsInLibrary()
            }
        }
    }

    private suspend fun forgetWhatWasShown() {
        notifier.clearAll()
        cached.clear()
        val loader = SingletonImageLoader.get(context)
        loader.memoryCache?.clear()
        withContext(Dispatchers.IO) { loader.diskCache?.clear() }
    }

    @OptIn(FlowPreview::class)
    private suspend fun prefetchWhatIsInLibrary() {
        combine(library.games, profile.me, network.isOnline, network.unmetered) { games, me, online, unmetered ->
            if (online && unmetered) urls(games, me) else emptyList()
        }
            // The library arrives in a burst of updates on launch; wait for it to settle.
            .debounce(SETTLE_MILLIS)
            .collectLatest(::prefetch)
    }

    private suspend fun prefetch(urls: List<String>) {
        if (urls.isEmpty() || !network.isUnmetered()) return
        val loader = SingletonImageLoader.get(context)
        val diskCache = loader.diskCache ?: return
        for (url in urls) {
            if (!network.isUnmetered()) return
            if (url in cached) continue
            // Leave room for what you browse; past this, each download would push out an older one.
            if (diskCache.size > diskCache.maxSize * PREFETCH_SHARE) return
            val onDisk = diskCache.openSnapshot(url)?.use { true } == true
            val fetched = onDisk || loader.execute(
                ImageRequest.Builder(context)
                    .data(url)
                    // Only the download matters; decode small and keep it out of memory.
                    .size(DECODE_SIZE_PX)
                    .memoryCachePolicy(CachePolicy.DISABLED)
                    .build(),
            ) is SuccessResult
            if (fetched) cached += url
        }
    }

    /** Your own pictures first, then every cover before the larger heroes and logos. */
    private fun urls(games: List<LibraryGame>, me: UserProfile): List<String> = buildList {
        // Only your own profile carries a friend code; guests and the loading placeholder don't.
        if (me.friendCode != null) {
            add(me.user.avatarImageUrl)
            me.backgroundUrl?.let(::add)
        }
        games.mapTo(this) { it.game.coverUrl }
        games.forEach { entry ->
            entry.game.heroUrl?.let(::add)
            entry.game.logoUrl?.let(::add)
        }
    }.filter { it.isNotBlank() }.distinct()

    private companion object {
        const val SETTLE_MILLIS = 3_000L
        const val DECODE_SIZE_PX = 64

        /** How much of the disk cache prefetching may fill. */
        const val PREFETCH_SHARE = 0.7
    }
}
