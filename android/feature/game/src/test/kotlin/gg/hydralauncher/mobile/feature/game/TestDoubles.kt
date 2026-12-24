package gg.hydralauncher.mobile.feature.game

import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ScreenshotChange
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import java.lang.reflect.Proxy
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flow

internal inline fun <reified T : Any> unfaked(): T =
    Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ ->
        error("${method.name} isn't faked")
    } as T

internal class Membership(override val confirmedMembership: MutableStateFlow<Boolean?>) : CloudRepository by unfaked()

internal class OneGameCatalogue(var details: GameDetails) : CatalogueRepository by unfaked() {
    var loads = 0
        private set
    var answer: CompletableDeferred<Unit> = CompletableDeferred(Unit)

    override val deletedReviews = MutableStateFlow(emptySet<String>())
    override fun gameDetails(gameId: String): Flow<GameDetails> = flow {
        loads++
        answer.await()
        emit(details)
    }
}

internal class Library(games: List<LibraryGame> = emptyList()) : LibraryRepository by unfaked() {
    override val games = MutableStateFlow(games)
}

internal class DefaultPreferences : DisplayPreferencesRepository by unfaked() {
    override val preferences = MutableStateFlow(DisplayPreferences())
}

internal class NoScreenshots : ScreenshotsRepository by unfaked() {
    override val features = MutableStateFlow(ScreenshotFeatures(enabled = false, comments = false))
    override val changes = MutableSharedFlow<ScreenshotChange>()
}

internal class Online : NetworkMonitor by unfaked() {
    override val isOnline = MutableStateFlow(true)
    override val unmetered = MutableStateFlow(true)
}
