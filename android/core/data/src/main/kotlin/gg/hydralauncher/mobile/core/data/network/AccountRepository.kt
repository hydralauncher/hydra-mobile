package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import java.io.IOException
import java.util.Locale
import java.util.concurrent.atomic.AtomicLong
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.updateAndGet
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.builtins.serializer
import retrofit2.HttpException

/**
 * The signed-in user as `GET /profile/me` reports them, shared by the profile and settings.
 * The last copy is kept on the device, so it shows at once and offline.
 */
@Singleton
internal class AccountRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val offline: OfflineStore,
    network: NetworkMonitor,
    @ApplicationScope private val scope: CoroutineScope,
) {
    private val state = MutableStateFlow<MeDto?>(null)

    private val confirmedMembershipState = MutableStateFlow<Boolean?>(null)

    private val showsAdultGamesState = MutableStateFlow<Boolean?>(null)

    private val applying = Mutex()

    private val asked = AtomicLong()

    private var applied = 0L

    @Volatile private var languageSynced = false

    /** Null when signed out, or signed in but never loaded on this device. */
    val me: StateFlow<MeDto?> = state.asStateFlow()

    val confirmedMembership: StateFlow<Boolean?> = confirmedMembershipState.asStateFlow()

    val showsAdultGames: StateFlow<Boolean?> = showsAdultGamesState.asStateFlow()

    val signedIn: StateFlow<Boolean> get() = session.signedIn

    init {
        scope.launch {
            session.restored.first { it }
            session.signedIn.collectLatest { signedIn ->
                applying.withLock { restore(signedIn) }
                if (!signedIn) return@collectLatest
                refresh()
                network.whenBackOnline { refresh() }
            }
        }
    }

    private suspend fun restore(signedIn: Boolean) {
        state.value = null
        confirmedMembershipState.value = null
        languageSynced = false
        val saved = if (signedIn) offline.read(Shelf.Account, KEY, MeDto.serializer()) else null
        if (saved != null && saved.showAdultGames == null) offline.forgetGames()
        state.value = saved
        showsAdultGamesState.value = saved?.showAdultGames == true
    }

    /** The account, loading it first if it hasn't been yet; null when that fails or signed out. */
    suspend fun current(): MeDto? = state.value ?: if (session.signedIn.value) refresh() else null

    /** The account from the API, or the saved copy when offline. */
    suspend fun refresh(): MeDto? {
        if (!session.signedIn.value) return null
        val number = asked.incrementAndGet()
        val since = offline.generation(Shelf.Account, KEY)
        val answer = attemptResult { api.me() }.getOrElse { failure ->
            if (failure !is IOException) return null
            return state.value ?: offline.read(Shelf.Account, KEY, MeDto.serializer())
        }
        return applying.withLock {
            val outdated = number < applied || since != offline.generation(Shelf.Account, KEY) || !session.signedIn.value
            if (outdated) return@withLock state.value
            applied = number
            val shows = answer.showAdultGames == true
            if (shows != showsAdultGamesState.value) offline.forgetGames()
            val me = answer.copy(showAdultGames = shows)
            state.value = me
            showsAdultGamesState.value = shows
            confirmedMembershipState.value = me.cloudSubscription()?.active == true
            offline.write(Shelf.Account, KEY, MeDto.serializer(), me, since)
            syncLanguage(me)
            me
        }
    }

    private fun syncLanguage(me: MeDto) {
        if (languageSynced) return
        languageSynced = true
        scope.launch {
            val language = profileLanguage(Locale.getDefault())
            val lastSent = offline.read(Shelf.Account, LANGUAGE_KEY, String.serializer())
            val keepServerChoice = lastSent == null && !me.language.isNullOrBlank()
            if (me.language == language || lastSent == language || keepServerChoice) {
                offline.write(Shelf.Account, LANGUAGE_KEY, String.serializer(), language)
                return@launch
            }
            val result = attemptResult { api.updateProfile(UpdateProfileRequestDto(language = language)) }
            when {
                result.isSuccess -> {
                    update { it.copy(language = language) }
                    offline.write(Shelf.Account, LANGUAGE_KEY, String.serializer(), language)
                }
                result.exceptionOrNull().isRejection() -> offline.write(Shelf.Account, LANGUAGE_KEY, String.serializer(), language)
                else -> languageSynced = false
            }
        }
    }

    fun update(transform: (MeDto) -> MeDto) {
        val updated = state.updateAndGet { it?.let(transform) } ?: return
        scope.launch { offline.write(Shelf.Account, KEY, MeDto.serializer(), updated) }
    }

    private companion object {
        const val KEY = "me"
        const val LANGUAGE_KEY = "profile-language"
        const val HTTP_TIMEOUT = 408
        const val HTTP_TOO_MANY_REQUESTS = 429
        val CLIENT_ERRORS = 400..499

        fun Throwable?.isRejection(): Boolean {
            val code = (this as? HttpException)?.code() ?: return false
            return code in CLIENT_ERRORS && code != HTTP_TIMEOUT && code != HTTP_TOO_MANY_REQUESTS
        }

        fun profileLanguage(locale: Locale): String = when (locale.language) {
            "pt" -> if (locale.country == "PT") "pt-PT" else "pt-BR"
            "" -> "en"
            else -> locale.language
        }
    }
}
