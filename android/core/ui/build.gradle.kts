plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "gg.hydralauncher.mobile.core.ui"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
        val staging = providers.gradleProperty("hydra.env").orNull == "staging"
        val apiUrl = if (staging) "https://api-staging.hydralauncher.gg/" else "https://hydra-api-us-east-1.losbroxas.org/"
        // Not a constant, so the environment stays out of the modules that depend on this one: see core/network.
        buildConfigField("String", "HYDRA_API_URL", "String.valueOf(\"$apiUrl\")")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }
}

dependencies {
    api(projects.core.designsystem)
    api(projects.core.model)
    implementation(libs.androidx.navigation.compose)
    debugImplementation(libs.androidx.compose.ui.tooling)
}
