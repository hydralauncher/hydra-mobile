package gg.hydralauncher.mobile.core.model

/**
 * A game as known by the Hydra catalogue. [id] is `"<shop>:<objectId>"`, e.g. `"steam:1030300"`.
 * Catalogue lists only carry title, genres and artwork; details fill the rest.
 */
data class Game(
    val id: String,
    val title: String,
    val coverUrl: String,
    val heroUrl: String? = null,
    val logoUrl: String? = null,
    val iconUrl: String? = null,
    val genres: List<String> = emptyList(),
    val developer: String? = null,
    val publisher: String? = null,
    val releaseDate: String? = null,
    val releaseYear: Int? = null,
    val description: String? = null,
    /** Europe's age rating; null when the store lists none. */
    val pegi: PegiRating? = null,
    /** LaunchBox console for classics, e.g. "Sony Playstation 2"; null for PC games or when unknown. */
    val platform: String? = null,
    val hasRecompilation: Boolean = false,
) {
    val shop: String get() = id.substringBefore(':')
    val objectId: String get() = id.substringAfter(':')
    val isClassic: Boolean get() = shop == LibraryGame.CLASSICS_SHOP

    /** "Team Cherry · 2025", skipping whatever is unknown. */
    val byline: String get() = listOfNotNull(developer, releaseYear?.toString()).joinToString(" · ")

    companion object {
        fun id(shop: String, objectId: String) = "$shop:$objectId"
    }
}

/** A PEGI label, e.g. 16 with "Violence" and "In-Game Purchases". */
data class PegiRating(
    /** 3, 7, 12, 16 or 18. */
    val age: Int,
    /** Content descriptors as the store lists them. */
    val descriptors: List<String> = emptyList(),
)

data class LibraryGame(
    val game: Game,
    /** Hydra, Steam and Epic playtime together, as the desktop shows it. */
    val playtimeMinutes: Int,
    val lastPlayedAt: Long?,
    val achievementsUnlocked: Int,
    val achievementsTotal: Int,
    val isFavorite: Boolean,
    val collectionIds: Set<String>,
    val collectionPositions: Map<String, Int> = emptyMap(),
    val copyCollections: Map<String, Set<String>> = emptyMap(),
    val isPinned: Boolean = false,
    val isHiddenFromOthers: Boolean = false,
    /** LaunchBox console name for classics, e.g. "Sony Playstation 2"; null for PC games. */
    val platform: String? = null,
    /** Imported from the Steam library linked to the profile. */
    val hasSteamImport: Boolean = false,
    /** Imported from the Epic library linked to the profile. */
    val hasEpicImport: Boolean = false,
    /** The part of [playtimeMinutes] Steam reports; Hydra's own edits never touch it. */
    val steamPlaytimeMinutes: Int = 0,
    /** The part of [playtimeMinutes] Epic reports; Hydra's own edits never touch it. */
    val epicPlaytimeMinutes: Int = 0,
    val hasManuallyUpdatedPlaytime: Boolean = false,
    /** The library entry's own id on Hydra's API; resetting achievements needs it. */
    val remoteId: String? = null,
    /** Store artwork, shown when no custom artwork is set. */
    val defaultArtwork: LibraryArtwork = LibraryArtwork(),
    val customArtwork: LibraryArtwork = LibraryArtwork(),
    /**
     * Ids of every store copy this card stands for, [game]'s first. The Steam and Epic copies of
     * one game share a card, as on desktop; edits that belong to the whole game reach them all.
     */
    val memberIds: List<String> = listOf(game.id),
) {
    val achievementProgress: Float
        get() = if (achievementsTotal == 0) 0f else achievementsUnlocked.toFloat() / achievementsTotal

    /** LaunchBox ROMs, the desktop's "Classics". */
    val isClassic: Boolean get() = game.isClassic

    val usesRetroAchievements: Boolean
        get() = isClassic && platform?.lowercase()?.let(TROPHY_PLATFORM::containsMatchIn) != true

    val hydraPlaytimeMinutes: Int get() = (playtimeMinutes - steamPlaytimeMinutes - epicPlaytimeMinutes).coerceAtLeast(0)

    /** Playtime a store reports, which Hydra's own edits never change. */
    val importedPlaytimeMinutes: Int get() = steamPlaytimeMinutes + epicPlaytimeMinutes

    /** True when [gameId] is this card or one of the store copies merged into it. */
    fun includes(gameId: String): Boolean = game.id == gameId || gameId in memberIds

    companion object {
        const val CLASSICS_SHOP = "launchbox"
        const val EPIC_SHOP = "epic"
        private val TROPHY_PLATFORM = Regex("""playstation\s*[34]|\bps[34]\b""")
    }
}

/** Library artwork urls by kind; null where none is set. */
data class LibraryArtwork(
    val cover: String? = null,
    val hero: String? = null,
    val logo: String? = null,
    val icon: String? = null,
) {
    operator fun get(kind: ArtworkKind): String? = when (kind) {
        ArtworkKind.Cover -> cover
        ArtworkKind.Hero -> hero
        ArtworkKind.Logo -> logo
        ArtworkKind.Icon -> icon
    }

    fun with(kind: ArtworkKind, url: String?): LibraryArtwork = when (kind) {
        ArtworkKind.Cover -> copy(cover = url)
        ArtworkKind.Hero -> copy(hero = url)
        ArtworkKind.Logo -> copy(logo = url)
        ArtworkKind.Icon -> copy(icon = url)
    }
}

/** The artwork a library game can customize, in the desktop's order. */
enum class ArtworkKind { Cover, Hero, Logo, Icon }

/** A SteamGridDB image offered for an [ArtworkKind]. */
data class ArtworkOption(
    val id: Long,
    val url: String,
    val thumbnailUrl: String,
)

data class GameCollection(
    val id: String,
    val name: String,
)

enum class AddResult { Added, Restored, Failed }

/** How creating or renaming a collection went. */
sealed interface CollectionResult {
    data class Saved(val collection: GameCollection) : CollectionResult
    data object NameInUse : CollectionResult
    data object LimitReached : CollectionResult
    data object Failed : CollectionResult
}

/** Library sort orders, in the desktop's order. */
enum class LibrarySort {
    TitleAsc,
    RecentlyPlayed,
    MostPlayed,
    Achievements,
    TitleDesc,
    Custom,
}

enum class CatalogueCategory(val label: String) {
    HotNow("Hot now"),
    TopOfTheWeek("Top of the week"),
    GamesToBeat("Games to beat"),
}

/** The desktop catalogue's two modes: PC games, or LaunchBox classics. */
enum class CatalogueMode { Modern, Classics }

/** A catalogue row: a game plus whether the signed-in user already owns it. */
data class CatalogueEntry(
    val game: Game,
    val inLibrary: Boolean,
)

/** The desktop catalogue's filter sections. Tags are Steam's; platforms are the classics' consoles. */
enum class CatalogueFilter {
    Platforms, Genres, Tags, Developers, Publishers;

    companion object {
        /** The sections [mode] offers, in the desktop sidebar's order. */
        fun of(mode: CatalogueMode): List<CatalogueFilter> = when (mode) {
            CatalogueMode.Modern -> listOf(Genres, Tags, Developers, Publishers)
            CatalogueMode.Classics -> listOf(Platforms, Genres, Developers, Publishers)
        }
    }
}

/** One choice in a filter: [value] is what the API filters on, [label] what the user reads. */
data class CatalogueFilterOption(val value: String, val label: String)

/** The values picked in each filter, as [CatalogueFilterOption.value]s. */
data class CatalogueFilters(
    private val picked: Map<CatalogueFilter, Set<String>> = emptyMap(),
    val releaseYears: IntRange? = null,
    val sort: CatalogueSort = CatalogueSort.Popularity,
    val onlyRecompilations: Boolean = false,
) {
    operator fun get(filter: CatalogueFilter): Set<String> = picked[filter].orEmpty()

    val count: Int get() = picked.values.sumOf { it.size } + (if (releaseYears != null) 1 else 0) + (if (onlyRecompilations) 1 else 0)

    val isEmpty: Boolean get() = count == 0 && sort == CatalogueSort.Popularity

    fun with(filter: CatalogueFilter, values: Set<String>): CatalogueFilters =
        copy(picked = if (values.isEmpty()) picked - filter else picked + (filter to values))

    fun toggle(filter: CatalogueFilter, value: String): CatalogueFilters =
        with(filter, if (value in get(filter)) get(filter) - value else get(filter) + value)

    fun withReleaseYears(years: IntRange?): CatalogueFilters = copy(releaseYears = years)

    fun withSort(sort: CatalogueSort): CatalogueFilters = copy(sort = sort)

    fun withOnlyRecompilations(only: Boolean): CatalogueFilters = copy(onlyRecompilations = only)

    companion object {
        const val MIN_RELEASE_YEAR = 1970
    }
}

enum class CatalogueSort(val apiValue: String, val ascending: Boolean) {
    Popularity("popularity", false),
    Newest("releaseDate", false),
    Oldest("releaseDate", true),
    TitleAscending("alphabetical", true),
    TitleDescending("alphabetical", false),
    HighestRated("hydraScore", false),
    LowestRated("hydraScore", true),
}

/** One page of catalogue search results, and how many games match in all. */
data class CatalogueSearchPage(val games: List<Game>, val total: Int)
