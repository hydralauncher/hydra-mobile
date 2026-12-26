package gg.hydralauncher.mobile.feature.library

import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import java.text.Collator
import java.text.Normalizer

/*
 * The desktop library's filters and sorts (pages/library), kept free of Android:
 * category, collection, consoles and search all narrow the list together.
 */

enum class LibraryCategory {
    All,
    Pc,
    Classics,
    ;

    val showsSources: Boolean get() = this != Classics
    val showsConsoles: Boolean get() = this != Pc
}

enum class LibrarySource { Steam, Epic }

/** Compact is the desktop's default; compact and grid share a card and differ in columns. */
enum class LibraryViewMode { Compact, Grid, Large }

/** Which collection the grid shows; Favorites is a built-in one that can't be renamed. */
sealed interface CollectionFilter {
    data object All : CollectionFilter
    data object Favorites : CollectionFilter
    data class Custom(val id: String, val name: String) : CollectionFilter
}

internal data class LibraryFilters(
    val query: String = "",
    val category: LibraryCategory = LibraryCategory.All,
    val consoles: Set<String> = emptySet(),
    val sources: Set<LibrarySource> = emptySet(),
    val collection: CollectionFilter = CollectionFilter.All,
    val sort: LibrarySort = LibrarySort.TitleAsc,
    val favoritesFirst: Boolean = false,
)

internal fun List<LibraryGame>.filterAndSort(filters: LibraryFilters): List<LibraryGame> {
    val query = filters.query.takeIf { it.isNotBlank() }
    return asSequence()
        .filter { filters.category.includes(it) }
        .filter { inConsoles(it, filters.consoles) }
        .filter { inSources(it, if (filters.category.showsSources) filters.sources else emptySet()) }
        .filter { inCollection(it, filters.collection) }
        .filter { query == null || fuzzyMatches(it.game.title, query) }
        .sortedWith(comparatorFor(filters.sort, filters.collection))
        .toList()
        .let { sorted -> if (filters.favoritesFirst) sorted.partition { it.isFavorite }.let { (favorites, rest) -> favorites + rest } else sorted }
}

internal fun LibraryCategory.includes(game: LibraryGame): Boolean = when (this) {
    LibraryCategory.All -> true
    LibraryCategory.Pc -> !game.isClassic
    LibraryCategory.Classics -> game.isClassic
}

private fun inSources(game: LibraryGame, sources: Set<LibrarySource>): Boolean =
    sources.isEmpty() || game.isClassic ||
        (LibrarySource.Steam in sources && game.hasSteamImport) ||
        (LibrarySource.Epic in sources && game.hasEpicImport)

/** Only classics have a console, so in "All" the picked consoles narrow classics and PC games stay. */
private fun inConsoles(game: LibraryGame, consoles: Set<String>): Boolean =
    consoles.isEmpty() || !game.isClassic || game.platform in consoles

private fun inCollection(game: LibraryGame, collection: CollectionFilter): Boolean = when (collection) {
    CollectionFilter.All -> true
    CollectionFilter.Favorites -> game.isFavorite
    is CollectionFilter.Custom -> collection.id in game.collectionIds
}

/** The classics' consoles, A–Z; the consoles filter offers these. */
internal fun List<LibraryGame>.consoles(): List<String> =
    mapNotNull { game -> game.platform.takeIf { game.isClassic } }.distinct().sortedWith(titleCollator)

/**
 * The desktop's library search: accents and case don't matter, and the query's characters only
 * need to appear in the title in order ("hk" finds "Hollow Knight").
 */
internal fun fuzzyMatches(title: String, query: String): Boolean {
    val t = fold(title)
    val q = fold(query)
    var matched = 0
    for (c in t) {
        if (matched == q.length) break
        if (c == q[matched]) matched++
    }
    return matched == q.length
}

internal data class LibrarySuggestions(val recents: List<String>, val games: List<LibraryGame>) {
    val isEmpty: Boolean get() = recents.isEmpty() && games.isEmpty()
}

internal fun LibraryUiState.searchSuggestions(): LibrarySuggestions {
    val query = query.trim()
    return LibrarySuggestions(
        recents = recentSearches.filter { query.isEmpty() || it.contains(query, ignoreCase = true) }.take(MaxSuggestionRows),
        games = if (query.length >= MinSuggestionQueryLength) {
            allGames.filter { fuzzyMatches(it.game.title, query) }.sortedWith(comparatorFor(sort)).take(MaxSuggestionRows)
        } else {
            emptyList()
        },
    )
}

private const val MaxSuggestionRows = 3
private const val MinSuggestionQueryLength = 2

private fun fold(text: String): String =
    Normalizer.normalize(text, Normalizer.Form.NFD).replace(DIACRITICS, "").lowercase()

private val DIACRITICS = Regex("\\p{Mn}+")

/** Locale order that ignores case, like the desktop's `localeCompare`. */
private val titleCollator: Collator = Collator.getInstance().apply { strength = Collator.SECONDARY }

private val byTitle: Comparator<LibraryGame> = compareBy(titleCollator) { it.game.title }

/** The desktop's sorts; every one but the title sorts falls back to A–Z on ties. */
internal fun comparatorFor(sort: LibrarySort, collection: CollectionFilter = CollectionFilter.All): Comparator<LibraryGame> = when (sort) {
    LibrarySort.TitleAsc -> byTitle
    LibrarySort.TitleDesc -> byTitle.reversed()
    LibrarySort.RecentlyPlayed -> compareBy<LibraryGame> { it.lastPlayedAt == null }
        .thenByDescending { it.lastPlayedAt ?: 0L }
        .then(byTitle)
    LibrarySort.MostPlayed -> compareByDescending<LibraryGame> { it.playtimeMinutes }.then(byTitle)
    LibrarySort.Custom -> if (collection is CollectionFilter.Custom) {
        compareBy<LibraryGame> { it.collectionPositions[collection.id] ?: Int.MAX_VALUE }.then(byTitle)
    } else {
        byTitle
    }
    LibrarySort.Achievements -> compareBy<LibraryGame> { it.achievementsTotal == 0 }
        .thenByDescending { it.achievementProgress }
        .thenByDescending { it.achievementsUnlocked }
        .then(byTitle)
}

/** The desktop's column counts by the list's width; phones get 3 compact, 2 grid or 1 large. */
internal fun libraryColumns(mode: LibraryViewMode, width: Dp): Int {
    val tier = ColumnBreakpoints.indexOfFirst { width >= it }.let { if (it < 0) ColumnBreakpoints.size else it }
    return when (mode) {
        LibraryViewMode.Grid -> intArrayOf(12, 8, 6, 5, 4, 2)[tier]
        LibraryViewMode.Compact -> intArrayOf(14, 12, 9, 7, 5, 3)[tier]
        LibraryViewMode.Large -> if (width >= 900.dp) 2 else 1
    }
}

private val ColumnBreakpoints = listOf(3000.dp, 2600.dp, 2000.dp, 1300.dp, 900.dp)

/** Collection names cap at the desktop's 60 characters. */
internal const val CollectionNameMaxLength = 60
