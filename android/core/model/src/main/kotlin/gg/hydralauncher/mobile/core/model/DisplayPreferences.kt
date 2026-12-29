package gg.hydralauncher.mobile.core.model

data class DisplayPreferences(
    val librarySort: String? = null,
    val libraryView: String? = null,
    val showHiddenAchievementDescriptions: Boolean = false,
    val hideCommunityScreenshots: Boolean = false,
    val reviewPromptDismissedAt: Long = 0L,
    val libraryFavoritesFirst: Boolean = true,
    val hideClassicsBookmark: Boolean = false,
    val classicsUseHeroLayout: Boolean = false,
    val autoplayTrailers: TrailerAutoplay = TrailerAutoplay.WifiOnly,
    val leaderboardScope: LeaderboardScope = LeaderboardScope.Global,
    val usageAnalytics: Boolean = true,
    val appIcon: AppIcon = AppIcon.Default,
)

enum class TrailerAutoplay { Off, WifiOnly, Always }

enum class AppIcon(val requirement: AppIconRequirement = AppIconRequirement.None) {
    Default,
    Hydra,
    Graphite,
    Bone,
    Christmas,
    Cloud(AppIconRequirement.CloudMembership),
    CloudTeal(AppIconRequirement.CloudMembership),
    CloudDesktop(AppIconRequirement.CloudMembership),
    Neo(AppIconRequirement.Badge("TESTER_NEO")),
    Recap2026(AppIconRequirement.Badge("HYDRA_2026_RECAP")),
    ;

    fun isAvailable(cloudMember: Boolean, badges: Set<String>): Boolean = when (requirement) {
        AppIconRequirement.None -> true
        AppIconRequirement.CloudMembership -> cloudMember
        is AppIconRequirement.Badge -> requirement.name in badges
    }

    fun keptFor(signedIn: Boolean, cloudMember: Boolean?, badges: Set<String>?): AppIcon {
        val unknown = signedIn && when (requirement) {
            AppIconRequirement.None -> false
            AppIconRequirement.CloudMembership -> cloudMember == null
            is AppIconRequirement.Badge -> badges == null
        }
        val available = isAvailable(signedIn && cloudMember == true, if (signedIn) badges.orEmpty() else emptySet())
        return if (unknown || available) this else Default
    }
}

sealed interface AppIconRequirement {
    data object None : AppIconRequirement
    data object CloudMembership : AppIconRequirement
    data class Badge(val name: String) : AppIconRequirement
}
