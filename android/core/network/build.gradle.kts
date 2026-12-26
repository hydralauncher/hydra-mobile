plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
}

android {
    namespace = "gg.hydralauncher.mobile.core.network"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
        // Hydra API and hosted sign-in page (desktop MAIN_VITE_API_URL / MAIN_VITE_AUTH_URL).
        val staging = providers.gradleProperty("hydra.env").orNull == "staging"
        val apiUrl = if (staging) "https://api-staging.hydralauncher.gg/" else "https://hydra-api-us-east-1.losbroxas.org/"
        val authUrl = if (staging) "https://auth-staging.hydralauncher.gg" else "https://auth.hydralauncher.gg"
        // Modules that use these keep a copy of a plain constant, so a change of environment would
        // compile all of them again. String.valueOf() makes them read the field instead.
        buildConfigField("String", "HYDRA_API_URL", "String.valueOf(\"$apiUrl\")")
        buildConfigField("String", "STEAM_STORE_URL", "\"https://store.steampowered.com/\"")
        buildConfigField("String", "STEAM_WEB_API_URL", "\"https://api.steampowered.com/\"")
        buildConfigField("String", "HYDRA_AUTH_URL", "String.valueOf(\"$authUrl\")")
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    api(libs.kotlinx.serialization.json)
    api(libs.okhttp)
    implementation(libs.retrofit)
    implementation(libs.retrofit.kotlinx.serialization)
    implementation(libs.okhttp.logging)
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
}
