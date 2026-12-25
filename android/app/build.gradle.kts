plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
}

if (file("google-services.json").exists()) {
    apply(plugin = libs.plugins.google.services.get().pluginId)
    apply(plugin = libs.plugins.firebase.crashlytics.get().pluginId)
}

val crashlyticsEnabled = providers.environmentVariable("CRASHLYTICS_ENABLED").orNull.toBoolean()

android {
    namespace = "gg.hydralauncher.mobile"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        applicationId = "gg.hydralauncher.mobile"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        versionCode = 1
        manifestPlaceholders["crashlyticsCollectionEnabled"] = crashlyticsEnabled

        val staging = providers.gradleProperty("hydra.env").orNull == "staging"
        if (staging) applicationIdSuffix = ".staging"
        manifestPlaceholders["appLabel"] = if (staging) "Hydra Staging" else "@string/app_name"
        val posthogToken = providers.environmentVariable("HYDRA_POSTHOG_TOKEN").orNull.orEmpty()
        val analyticsConfigUrl = providers.environmentVariable("HYDRA_ANALYTICS_CONFIG_URL").orNull.orEmpty()
        buildConfigField("String", "POSTHOG_TOKEN", "\"${if (staging) "" else posthogToken}\"")
        buildConfigField("String", "ANALYTICS_CONFIG_URL", "\"${if (staging) "" else analyticsConfigUrl}\"")
    }

    signingConfigs {
        val storePath = providers.environmentVariable("SIGNING_STORE_FILE").orNull
        if (!storePath.isNullOrBlank()) {
            create("release") {
                storeFile = file(storePath)
                storePassword = providers.environmentVariable("SIGNING_STORE_PASSWORD").get()
                keyAlias = providers.environmentVariable("SIGNING_KEY_ALIAS").get()
                // PKCS12 keystores share one password between store and key.
                keyPassword = storePassword
            }
        }
    }

    buildTypes {
        debug {
            manifestPlaceholders["crashlyticsCollectionEnabled"] = false
        }
        release {
            // Without the release keystore (local builds, fork PRs) the APK is still installable, but signed with the debug key.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    androidResources {
        // Lists the app's languages in Android 13's per-app language setting, from the values-* folders.
        generateLocaleConfig = true
        // Without this, libraries' own texts would show in languages the app itself isn't translated to.
        localeFilters += listOf("en", "pt-rBR", "ru", "es")
    }
}

// CI passes its run number and "<branch>-<sha>" so QA builds can be told apart. They're wired in
// lazily: read during configuration, a new run number would throw away the configuration cache.
androidComponents {
    onVariants { variant ->
        val versionCode = providers.environmentVariable("VERSION_CODE").map { it.toInt() }
        val versionName = providers.environmentVariable("VERSION_NAME")
        val localVersionName = providers.fileContents(rootProject.layout.projectDirectory.file("VERSION"))
            .asText.map { "${it.trim()}-local" }
        variant.outputs.forEach { output ->
            output.versionCode.set(versionCode.orElse(1))
            output.versionName.set(versionName.orElse(localVersionName))
        }
    }
}

tasks.matching { it.name.startsWith("uploadCrashlyticsMappingFile") }.configureEach {
    enabled = crashlyticsEnabled
}

dependencies {
    implementation(projects.core.designsystem)
    implementation(projects.core.data)
    implementation(projects.core.ui)
    implementation(projects.feature.onboarding)
    implementation(projects.feature.home)
    implementation(projects.feature.search)
    implementation(projects.feature.library)
    implementation(projects.feature.friends)
    implementation(projects.feature.settings)
    implementation(projects.feature.profile)
    implementation(projects.feature.game)
    implementation(projects.feature.notifications)
    implementation(projects.feature.screenshots)
    implementation(projects.feature.leaderboards)
    implementation(projects.feature.cloud)
    implementation(projects.feature.recompilations)

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.hilt.lifecycle.viewmodel.compose)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.coil.network.okhttp)
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
    implementation(libs.firebase.installations)
    implementation(libs.firebase.crashlytics)
    implementation(libs.firebase.crashlytics.ndk)
    implementation(libs.posthog.android)

    debugImplementation(libs.androidx.compose.ui.tooling)
    testImplementation(libs.junit)
}
