package gg.hydralauncher.mobile.feature.onboarding

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.Game
import java.util.Locale
import javax.inject.Inject
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

data class OnboardingUiState(
    val games: List<Game> = emptyList(),
    val classics: List<Game> = emptyList(),
    val signInOpen: Boolean = false,
    /** The auth page redirected back; tokens are being stored. */
    val returning: Boolean = false,
    val signInFailed: Boolean = false,
)

@HiltViewModel
class OnboardingViewModel @Inject constructor(
    private val catalogueRepository: CatalogueRepository,
    private val sessionRepository: SessionRepository,
    private val onboardingRepository: OnboardingRepository,
) : ViewModel() {

    private val _state = MutableStateFlow(OnboardingUiState())
    val state: StateFlow<OnboardingUiState> = _state.asStateFlow()

    val signInUrl: String = sessionRepository.signInUrl(Locale.getDefault().language)

    init {
        viewModelScope.launch {
            val classics = async { loadClassics() }
            val games = runCatching { catalogueRepository.catalogue(CatalogueCategory.HotNow, take = 24).first() }
                .getOrDefault(emptyList())
                .map { it.game }
                // The hot list also ranks tools such as Lossless Scaling; keep it to games.
                .filter { game -> game.genres.none { it.equals("Utilities", ignoreCase = true) } }
                .withCovers(GAME_COUNT)
            val retro = withTimeoutOrNull(CLASSICS_GRACE_MS) { classics.await() }.orEmpty()
            classics.cancel()
            _state.update { it.copy(games = games, classics = retro) }
        }
    }

    private suspend fun loadClassics(): List<Game> =
        runCatching { catalogueRepository.searchPage("", CatalogueMode.Classics, CatalogueFilters(), skip = 0).games }
            .getOrDefault(emptyList())
            .withCovers(CLASSIC_COUNT)

    private fun List<Game>.withCovers(count: Int): List<Game> =
        filter { it.coverUrl.isNotBlank() }.distinctBy { it.id }.take(count)

    fun isAuthCallback(url: String): Boolean = sessionRepository.isAuthCallback(url)

    fun isSignInHost(host: String): Boolean = sessionRepository.isSignInHost(host)

    fun openSignIn() = _state.update { it.copy(signInOpen = true, signInFailed = false) }

    fun closeSignIn() = _state.update { it.copy(signInOpen = false, returning = false) }

    fun onAuthCallback(url: String) {
        if (_state.value.returning) return
        _state.update { it.copy(returning = true) }
        viewModelScope.launch {
            if (sessionRepository.completeSignIn(url)) {
                // The app leaves onboarding as soon as this flag flips.
                onboardingRepository.complete()
                _state.update { it.copy(signInOpen = false, returning = false) }
            } else {
                _state.update { it.copy(returning = false, signInOpen = false, signInFailed = true) }
            }
        }
    }

    private companion object {
        const val GAME_COUNT = 19
        const val CLASSIC_COUNT = 10
        const val CLASSICS_GRACE_MS = 1_000L
    }
}
