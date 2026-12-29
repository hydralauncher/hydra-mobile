package gg.hydralauncher.mobile.core.network.di

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import gg.hydralauncher.mobile.core.network.BuildConfig
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraAuthApi
import gg.hydralauncher.mobile.core.network.Steam250Api
import gg.hydralauncher.mobile.core.network.SteamStoreApi
import gg.hydralauncher.mobile.core.network.SteamWebApi
import gg.hydralauncher.mobile.core.network.auth.AuthTokenSource
import gg.hydralauncher.mobile.core.network.auth.HydraAuthInterceptor
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.createHydraAuthApi
import gg.hydralauncher.mobile.core.network.createSteam250Api
import gg.hydralauncher.mobile.core.network.createSteamStoreApi
import gg.hydralauncher.mobile.core.network.createSteamWebApi
import java.util.concurrent.TimeUnit
import javax.inject.Qualifier
import javax.inject.Singleton
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor

/** The client that signs Hydra API requests with the session's token. */
@Qualifier
@Retention(AnnotationRetention.BINARY)
internal annotation class AuthenticatedClient

@Module
@InstallIn(SingletonComponent::class)
internal object NetworkModule {

    private const val UNKNOWN_APP_VERSION = "0.0.0"
    private const val ADULT_FILTER_HEADER = "Hydra-Adult-Filter"

    @Provides
    @Singleton
    fun okHttpClient(@ApplicationContext context: Context): OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .addInterceptor(userAgentInterceptor(context))
        .addInterceptor(adultFilterInterceptor(BuildConfig.HYDRA_API_URL.toHttpUrl().host))
        .apply {
            if (BuildConfig.DEBUG) {
                addInterceptor(
                    HttpLoggingInterceptor().apply {
                        level = HttpLoggingInterceptor.Level.BASIC
                        redactHeader("Authorization")
                    },
                )
            }
        }
        .build()

    private fun userAgentInterceptor(context: Context): Interceptor {
        val packageInfo = runCatching { context.packageManager.getPackageInfo(context.packageName, 0) }.getOrNull()
        val userAgent = "Hydra Mobile/${packageInfo?.versionName ?: UNKNOWN_APP_VERSION} (Android)"
        return Interceptor { chain ->
            chain.proceed(chain.request().newBuilder().header("User-Agent", userAgent).build())
        }
    }

    private fun adultFilterInterceptor(apiHost: String) = Interceptor { chain ->
        val request = chain.request()
        chain.proceed(if (request.url.host == apiHost) request.newBuilder().header(ADULT_FILTER_HEADER, "1").build() else request)
    }

    /** Shares the base client's pool; the auth interceptor goes first so the logger sees the signed request. */
    @Provides
    @Singleton
    @AuthenticatedClient
    fun authenticatedClient(client: OkHttpClient, tokens: AuthTokenSource): OkHttpClient {
        val auth = HydraAuthInterceptor(tokens, BuildConfig.HYDRA_API_URL.toHttpUrl().host)
        return client.newBuilder()
            .apply { interceptors().add(0, auth) }
            .authenticator(auth)
            .build()
    }

    @Provides
    @Singleton
    fun hydraApi(@AuthenticatedClient client: OkHttpClient): HydraApi = createHydraApi(client)

    @Provides
    @Singleton
    fun hydraAuthApi(client: OkHttpClient): HydraAuthApi = createHydraAuthApi(client)

    @Provides
    @Singleton
    fun steamStoreApi(client: OkHttpClient): SteamStoreApi = createSteamStoreApi(client)

    @Provides
    @Singleton
    fun steamWebApi(client: OkHttpClient): SteamWebApi = createSteamWebApi(client)

    @Provides
    @Singleton
    fun steam250Api(client: OkHttpClient): Steam250Api = createSteam250Api(client)
}
