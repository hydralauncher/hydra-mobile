package gg.hydralauncher.mobile.core.network

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import retrofit2.Retrofit
import retrofit2.converter.kotlinx.serialization.asConverterFactory

/** Shared Retrofit construction. */
fun hydraRetrofit(client: OkHttpClient, baseUrl: String): Retrofit = Retrofit.Builder()
    .baseUrl(baseUrl)
    .client(client)
    .addConverterFactory(HydraJson.asConverterFactory("application/json".toMediaType()))
    .build()

fun createHydraApi(client: OkHttpClient, baseUrl: String = BuildConfig.HYDRA_API_URL): HydraApi =
    hydraRetrofit(client, baseUrl).create(HydraApi::class.java)

fun createSteamStoreApi(client: OkHttpClient, baseUrl: String = BuildConfig.STEAM_STORE_URL): SteamStoreApi =
    hydraRetrofit(client, baseUrl).create(SteamStoreApi::class.java)

fun createSteamWebApi(client: OkHttpClient, baseUrl: String = BuildConfig.STEAM_WEB_API_URL): SteamWebApi =
    hydraRetrofit(client, baseUrl).create(SteamWebApi::class.java)

/** Uses a client without [gg.hydralauncher.mobile.core.network.auth.HydraAuthInterceptor], so refreshing can't recurse. */
fun createHydraAuthApi(client: OkHttpClient, baseUrl: String = BuildConfig.HYDRA_API_URL): HydraAuthApi =
    hydraRetrofit(client, baseUrl).create(HydraAuthApi::class.java)

/**
 * `POST /profile/games` for a game not played yet. [HydraJson] drops nulls from classes, but
 * the API requires both keys, so the body is built by hand.
 */
fun addGameBody(shop: String, objectId: String): JsonObject = buildJsonObject {
    put("objectId", objectId)
    put("shop", shop)
    put("playTimeInMilliseconds", 0)
    put("lastTimePlayed", JsonNull)
}
