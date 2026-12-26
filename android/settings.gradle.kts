pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
    // The version catalog can't be used in this file, so AGP's version is read out of it.
    val agp = Regex("""agp = "(.+)"""").find(file("gradle/libs.versions.toml").readText())!!.groupValues[1]
    plugins {
        id("com.android.settings") version agp
    }
}

plugins {
    id("com.android.settings")
}

// R8 takes most of a release build. On CI it runs in a process of its own, with a heap that Gradle
// hasn't filled yet and other JVM options. Elsewhere that would only cost memory.
if (providers.environmentVariable("CI").isPresent) {
    android {
        execution {
            profiles {
                create("ci") {
                    r8.runInSeparateProcess = true
                    r8.jvmOptions += listOf(
                        "-Xmx4g",
                        "-XX:+UseParallelGC",
                        "-XX:ReservedCodeCacheSize=512m",
                        // R8 runs for a minute or two, too short to pay back what the JVM's
                        // optimizing compiler costs. This makes it wait 20 times longer.
                        "-XX:Tier4InvocationThreshold=100000",
                        "-XX:Tier4CompileThreshold=300000",
                        "-XX:Tier4BackEdgeThreshold=800000",
                    )
                }
            }
            defaultProfile = "ci"
        }
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

enableFeaturePreview("TYPESAFE_PROJECT_ACCESSORS")

rootProject.name = "hydra-mobile"

include(":app")
include(":core:model")
include(":core:network")
include(":core:data")
include(":core:designsystem")
include(":core:ui")
include(":feature:onboarding")
include(":feature:home")
include(":feature:search")
include(":feature:library")
include(":feature:friends")
include(":feature:settings")
include(":feature:profile")
include(":feature:game")
include(":feature:notifications")
include(":feature:screenshots")
include(":feature:leaderboards")
include(":feature:cloud")
include(":feature:recompilations")
