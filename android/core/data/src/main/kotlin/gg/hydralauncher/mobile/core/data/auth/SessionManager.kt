package gg.hydralauncher.mobile.core.data.auth

import android.net.Uri
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.AuthCallback
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.AccountPage
import gg.hydralauncher.mobile.core.model.AuthSession
import gg.hydralauncher.mobile.core.network.BuildConfig
import gg.hydralauncher.mobile.core.network.HydraAuthApi
import gg.hydralauncher.mobile.core.network.auth.AuthTokenSource
import gg.hydralauncher.mobile.core.network.model.RefreshTokenRequestDto
import java.io.IOException
import java.net.URI
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The Hydra account session: tokens from the hosted sign-in page, kept sealed in [SessionStore]
 * and refreshed through `POST /auth/refresh`, the same contract as the desktop launcher. Ending
 * the session also forgets the account's offline copies.
 */
@Singleton
internal class SessionManager @Inject constructor(
    private val store: SessionStore,
    private val authApi: HydraAuthApi,
    private val onboardingRepository: OnboardingRepository,
    @ApplicationScope private val scope: CoroutineScope,
    private val offline: OfflineStore,
) : SessionRepository, AuthTokenSource {

    internal var now: () -> Long = System::currentTimeMillis

    /** Guards [current]; held only briefly. */
    private val stateLock = Any()

    /** Held across a refresh call, so a burst of requests with an expired token makes one call. */
    private val refreshLock = Any()

    private val loaded = CountDownLatch(1)

    @Volatile
    private var current: AuthSession? = null

    private val signedInState = MutableStateFlow(false)
    override val signedIn: StateFlow<Boolean> = signedInState.asStateFlow()

    private val restoredState = MutableStateFlow(false)
    override val restored: StateFlow<Boolean> = restoredState.asStateFlow()

    init {
        // Hilt builds this on the main thread; the Keystore read must not run there.
        scope.launch {
            try {
                val stored = runCatching { store.read() }.getOrNull()
                synchronized(stateLock) { publish(stored) }
                if (stored == null) onboardingRepository.reset()
            } finally {
                loaded.countDown()
                restoredState.value = true
            }
        }
    }

    override fun signInUrl(language: String): String = "${BuildConfig.HYDRA_AUTH_URL}/?lng=$language"

    override suspend fun accountUpdateUrl(page: AccountPage, language: String): String? {
        val token = withContext(Dispatchers.IO) { accessToken() }?.takeIf { it.isNotBlank() } ?: return null
        return "${BuildConfig.HYDRA_AUTH_URL}${page.path}?lng=${Uri.encode(language)}&token=${Uri.encode(token)}"
    }

    override fun isAccountUpdatedCallback(url: String): Boolean = url.startsWith(ACCOUNT_UPDATED)

    override fun isSignInHost(host: String): Boolean =
        SIGN_IN_HOSTS.any { host.equals(it, ignoreCase = true) || host.endsWith(".$it", ignoreCase = true) }

    override fun isAuthCallback(url: String): Boolean = AuthCallback.matches(url)

    override suspend fun completeSignIn(callbackUrl: String): Boolean = withContext(Dispatchers.IO) {
        val session = AuthCallback.parse(callbackUrl, now()) ?: return@withContext false
        loaded.await()
        synchronized(stateLock) {
            publish(session)
            // If the Keystore refuses it, the session still lasts until the app is closed.
            runCatching { store.write(session) }
        }
        true
    }

    override suspend fun signOut() {
        val accessToken = withContext(Dispatchers.IO) {
            loaded.await()
            synchronized(stateLock) { current?.accessToken.also { end() } }
        }
        if (accessToken != null) {
            // App scope: the screen that asked is torn down as soon as onboarding shows.
            scope.launch {
                runCatching {
                    authApi.logout(BEARER + accessToken)
                        .apply { timeout().timeout(LOGOUT_TIMEOUT_SECONDS, TimeUnit.SECONDS) }
                        .execute()
                }
            }
        }
        onboardingRepository.reset()
    }

    override fun accessToken(): String? {
        loaded.await()
        val session = current ?: return null
        if (!session.isExpired()) return session.accessToken
        // If refreshing fails for now, send the stale token: optional-auth routes then answer anonymously.
        return refresh(seen = session.accessToken) ?: current?.accessToken
    }

    override fun refreshAfterRejection(rejected: String): String? {
        loaded.await()
        return refresh(seen = rejected)
    }

    private fun refresh(seen: String): String? {
        synchronized(refreshLock) {
            val session = current ?: return null
            // Another request refreshed while this one waited for the lock.
            if (session.accessToken != seen && !session.isExpired()) return session.accessToken
            val outcome = requestRefresh(session.refreshToken)
            return synchronized(stateLock) {
                // Signed out, or into another account, while the call was in flight.
                if (current?.refreshToken != session.refreshToken) return current?.accessToken
                when (outcome) {
                    is RefreshOutcome.Refreshed -> {
                        val next = session.copy(
                            accessToken = outcome.accessToken,
                            expiresAtMillis = AuthCallback.expiresAt(now(), outcome.expiresInSeconds),
                        )
                        publish(next)
                        runCatching { store.write(next) }
                        next.accessToken
                    }
                    RefreshOutcome.SessionEnded -> {
                        end()
                        scope.launch { onboardingRepository.reset() }
                        null
                    }
                    RefreshOutcome.Failed -> null
                }
            }
        }
    }

    private fun requestRefresh(refreshToken: String): RefreshOutcome = try {
        val response = authApi.refresh(RefreshTokenRequestDto(refreshToken)).execute()
        val body = response.body()
        when {
            response.isSuccessful && body != null && body.accessToken.isNotBlank() ->
                RefreshOutcome.Refreshed(body.accessToken, body.expiresIn)
            response.code() == 401 -> RefreshOutcome.SessionEnded
            else -> RefreshOutcome.Failed
        }
    } catch (e: IOException) {
        RefreshOutcome.Failed
    } catch (e: RuntimeException) {
        RefreshOutcome.Failed
    }

    /** Call with [stateLock] held. */
    private fun publish(session: AuthSession?) {
        current = session
        signedInState.value = session != null
    }

    /** Call with [stateLock] held. */
    private fun end() {
        publish(null)
        runCatching { store.clear() }
        offline.clear()
    }

    private fun AuthSession.isExpired(): Boolean = now() >= expiresAtMillis

    private sealed interface RefreshOutcome {
        data class Refreshed(val accessToken: String, val expiresInSeconds: Long) : RefreshOutcome
        data object SessionEnded : RefreshOutcome
        data object Failed : RefreshOutcome
    }

    private companion object {
        const val BEARER = "Bearer "
        const val ACCOUNT_UPDATED = "hydralauncher://update-account"
        const val LOGOUT_TIMEOUT_SECONDS = 5L

        /** Social sign-in goes auth page → API → provider → API → auth page, all in the sheet. */
        val SIGN_IN_HOSTS = listOfNotNull(
            URI(BuildConfig.HYDRA_AUTH_URL).host,
            URI(BuildConfig.HYDRA_API_URL).host,
            "steamcommunity.com",
        )
    }
}
