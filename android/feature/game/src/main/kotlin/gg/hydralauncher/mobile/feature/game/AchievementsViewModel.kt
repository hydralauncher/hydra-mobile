package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.AchievementSet
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.feature.game.navigation.AchievementsRoute
import java.text.Normalizer
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class AchievementFilter { All, Unlocked, Locked }

enum class AchievementSort { Recent, GameOrder, MostPoints, FewestPoints, MostCommon, MostRare }

enum class AchievementSectionKind(val sorts: List<AchievementSort>) {
    Unlocked(
        listOf(
            AchievementSort.Recent,
            AchievementSort.MostRare,
            AchievementSort.MostCommon,
            AchievementSort.MostPoints,
            AchievementSort.FewestPoints,
            AchievementSort.GameOrder,
        ),
    ),

    /** Easiest first: Hydra points grow with rarity. */
    Locked(
        listOf(
            AchievementSort.FewestPoints,
            AchievementSort.MostCommon,
            AchievementSort.MostRare,
            AchievementSort.MostPoints,
            AchievementSort.GameOrder,
        ),
    ),

    /** The only section when the game isn't in the library, so there's no progress to split by. */
    All(
        listOf(
            AchievementSort.GameOrder,
            AchievementSort.MostCommon,
            AchievementSort.MostRare,
            AchievementSort.MostPoints,
            AchievementSort.FewestPoints,
        ),
    ),
}

data class AchievementSetGroup(val set: AchievementSet?, val unlocked: Int, val total: Int)

data class AchievementSection(
    val kind: AchievementSectionKind,
    val sort: AchievementSort,
    val achievements: List<Achievement>,
)

data class AchievementProgress(
    val total: Int,
    val unlocked: Int,
    val hidden: Int,
    val points: Int,
    val maxPoints: Int,
    val latest: Achievement?,
) {
    val fraction: Float get() = if (total == 0) 0f else unlocked.toFloat() / total
}

sealed interface AchievementsUiState {
    data object Loading : AchievementsUiState
    data object NotFound : AchievementsUiState
    data object AdultContentHidden : AchievementsUiState
    data object Error : AchievementsUiState
    data class Success(
        val game: Game,
        val inLibrary: Boolean,
        val progress: AchievementProgress,
        /** Only offered for owned games; unowned ones show a single [AchievementSectionKind.All] list. */
        val filter: AchievementFilter,
        val sections: List<AchievementSection>,
        val revealed: Set<String>,
        val query: String = "",
        val sets: List<AchievementSetGroup> = emptyList(),
        val showCloudNote: Boolean = false,
    ) : AchievementsUiState {
        val grouped: Boolean get() = sets.count { it.set != null } >= 2
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class AchievementsViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    catalogueRepository: CatalogueRepository,
    private val libraryRepository: LibraryRepository,
    displayPreferences: DisplayPreferencesRepository,
    cloudRepository: CloudRepository,
) : ViewModel() {

    private val gameId = savedStateHandle.toRoute<AchievementsRoute>().gameId
    private val retry = MutableStateFlow(0)

    private val filter = savedStateHandle.getStateFlow(KEY_FILTER, AchievementFilter.All.name)
        .map { AchievementFilter.valueOf(it) }
    private val sorts = combine(
        AchievementSectionKind.entries.map { kind ->
            savedStateHandle.getStateFlow(sortKey(kind), kind.sorts.first().name).map { name ->
                kind to (AchievementSort.entries.firstOrNull { it.name == name } ?: kind.sorts.first())
            }
        },
    ) { it.toMap() }
    private val revealed = savedStateHandle.getStateFlow(KEY_REVEALED, arrayListOf<String>()).map { it.toSet() }
    private val query = savedStateHandle.getStateFlow(KEY_QUERY, "")
    private val showHidden = displayPreferences.preferences.map { it.showHiddenAchievementDescriptions }

    private val details = retry.flatMapLatest { catalogueRepository.gameDetails(gameId).asLoadState() }

    val uiState: StateFlow<AchievementsUiState> =
        combine(details, filter, sorts, revealed, combine(query, showHidden, cloudRepository.confirmedMembership, ::Triple)) { details, filter, sorts, revealed, (query, showHidden, cloudMember) ->
            when (details) {
                LoadState.Loading -> AchievementsUiState.Loading
                is LoadState.Error -> when {
                    details.isAdultContentHidden -> AchievementsUiState.AdultContentHidden
                    details.isNotFound -> AchievementsUiState.NotFound
                    else -> AchievementsUiState.Error
                }
                is LoadState.Success -> {
                    val data = details.data
                    val activeFilter = if (data.inLibrary) filter else AchievementFilter.All
                    val matching = data.achievements.filter { it.matches(query, concealed = it.hidden && !it.isUnlocked && !showHidden && it.id !in revealed) }
                    AchievementsUiState.Success(
                        game = data.game,
                        inLibrary = data.inLibrary,
                        progress = progressOf(data.achievements),
                        filter = activeFilter,
                        sections = sectionsOf(matching, data.inLibrary, activeFilter, sorts, data.achievements),
                        revealed = revealed,
                        query = query,
                        sets = setsOf(data.achievements),
                        showCloudNote = showsCloudNote(data.inLibrary, data.achievements.size, cloudMember),
                    )
                }
            }
        }.stateIn(viewModelScope, SharingStarted.Eagerly, AchievementsUiState.Loading)

    fun retry() {
        retry.update { it + 1 }
    }

    fun setQuery(value: String) {
        savedStateHandle[KEY_QUERY] = value
    }

    fun setFilter(value: AchievementFilter) {
        savedStateHandle[KEY_FILTER] = value.name
    }

    fun setSort(kind: AchievementSectionKind, sort: AchievementSort) {
        savedStateHandle[sortKey(kind)] = sort.name
    }

    fun reveal(achievementId: String) {
        val current = savedStateHandle.get<ArrayList<String>>(KEY_REVEALED).orEmpty()
        if (achievementId !in current) savedStateHandle[KEY_REVEALED] = ArrayList(current + achievementId)
    }

    fun addToLibrary() {
        val game = (uiState.value as? AchievementsUiState.Success)?.game ?: return
        viewModelScope.launch { addResultChannel.send(libraryRepository.addToLibrary(game)) }
    }

    private val addResultChannel = Channel<AddResult>(Channel.BUFFERED)
    val addResults: Flow<AddResult> = addResultChannel.receiveAsFlow()

    fun removeFromLibrary() {
        viewModelScope.launch { libraryRepository.removeFromLibrary(gameId) }
    }

    private companion object {
        const val KEY_FILTER = "filter"
        const val KEY_REVEALED = "revealed"
        const val KEY_QUERY = "query"

        fun sortKey(kind: AchievementSectionKind) = "sort_${kind.name}"
    }
}

internal fun showsCloudNote(inLibrary: Boolean, achievements: Int, cloudMember: Boolean?): Boolean =
    inLibrary && achievements > 0 && cloudMember == false

internal fun progressOf(achievements: List<Achievement>): AchievementProgress {
    val unlocked = achievements.filter { it.isUnlocked }
    return AchievementProgress(
        total = achievements.size,
        unlocked = unlocked.size,
        hidden = achievements.count { it.hidden },
        points = unlocked.sumOf { it.points ?: 0 },
        maxPoints = achievements.sumOf { it.points ?: 0 },
        latest = unlocked.filter { it.unlockedAt != null }.maxByOrNull { it.unlockedAt ?: 0L },
    )
}

private fun fold(text: String): String =
    Normalizer.normalize(text, Normalizer.Form.NFD).replace(DIACRITICS, "").lowercase()

private val DIACRITICS = Regex("\\p{Mn}+")

internal fun Achievement.matches(query: String, concealed: Boolean): Boolean = matchesSearch(query, name, description, concealed)

internal fun matchesSearch(query: String, name: String, description: String?, concealed: Boolean): Boolean {
    val needle = fold(query.trim())
    if (needle.isEmpty()) return true
    if (concealed) return false
    return needle in fold(name) || description?.let { needle in fold(it) } == true
}

internal fun setsOf(achievements: List<Achievement>): List<AchievementSetGroup> =
    achievements.groupBy { it.set?.id }
        .map { (_, items) -> AchievementSetGroup(items.first().set, items.count { it.isUnlocked }, items.size) }
        .sortedWith(compareBy<AchievementSetGroup> { it.set == null }.thenBy { it.set?.order ?: 0 }.thenBy { it.set?.id ?: 0L })

internal fun sectionsOf(
    achievements: List<Achievement>,
    inLibrary: Boolean,
    filter: AchievementFilter,
    sorts: Map<AchievementSectionKind, AchievementSort>,
    gameOrder: List<Achievement> = achievements,
): List<AchievementSection> {
    fun section(kind: AchievementSectionKind, items: List<Achievement>): AchievementSection {
        val sort = sorts[kind]?.takeIf { it in kind.sorts } ?: kind.sorts.first()
        return AchievementSection(kind, sort, items.sortedWith(sort.comparator(gameOrder)))
    }
    if (!inLibrary) return listOf(section(AchievementSectionKind.All, achievements))
    val (unlocked, locked) = achievements.partition { it.isUnlocked }
    return buildList {
        if (filter != AchievementFilter.Locked) add(section(AchievementSectionKind.Unlocked, unlocked))
        if (filter != AchievementFilter.Unlocked) add(section(AchievementSectionKind.Locked, locked))
    }.filter { it.achievements.isNotEmpty() || filter != AchievementFilter.All }
}

/** Ties keep the game's own order. */
private fun AchievementSort.comparator(gameOrder: List<Achievement>): Comparator<Achievement> {
    val position = gameOrder.withIndex().associate { (index, achievement) -> achievement.id to index }
    val byGameOrder = compareBy<Achievement> { position[it.id] ?: Int.MAX_VALUE }
    return when (this) {
        AchievementSort.GameOrder -> byGameOrder
        AchievementSort.Recent -> compareByDescending<Achievement> { it.unlockedAt ?: Long.MIN_VALUE }.then(byGameOrder)
        AchievementSort.MostPoints -> compareByDescending<Achievement> { it.points ?: Int.MIN_VALUE }.then(byGameOrder)
        AchievementSort.FewestPoints -> compareBy<Achievement> { it.points ?: Int.MAX_VALUE }.then(byGameOrder)
        AchievementSort.MostCommon, AchievementSort.MostRare -> {
            val byRarity = gameOrder.any { it.rarityPercent != null }
            val score: (Achievement) -> Double? = { if (byRarity) it.rarityPercent?.let { pct -> 100.0 - pct } else it.points?.toDouble() }
            val rare = this == AchievementSort.MostRare
            compareBy<Achievement> { score(it) == null }
                .thenComparator { a, b ->
                    val order = compareValues(score(a), score(b)).let { if (rare) -it else it }
                    if (order != 0) order else compareValues(a.points, b.points).let { if (rare) -it else it }
                }
                .then(byGameOrder)
        }
    }
}
