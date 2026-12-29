package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.AchievementComparison
import gg.hydralauncher.mobile.core.model.AchievementSet
import gg.hydralauncher.mobile.core.model.ComparedAchievement
import gg.hydralauncher.mobile.core.model.ComparisonResult
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.feature.game.navigation.CompareAchievementsRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update

enum class CompareFilter { All, Both, Neither, Mine, Theirs }

enum class CompareSort { MostCommon, MostRare, Recent }

sealed interface CompareEntry {
    val key: String

    data class SetHeader(val set: AchievementSet?, val unlocked: Int, val total: Int, val mine: Int? = null) : CompareEntry {
        override val key: String get() = "set-${set?.id}"
    }

    data class Row(val achievement: ComparedAchievement, val concealed: Boolean) : CompareEntry {
        override val key: String get() = achievement.key
    }
}

sealed interface CompareUiState {
    data object Loading : CompareUiState
    data object Error : CompareUiState
    data object NeedsCloud : CompareUiState
    data object ProfileHidden : CompareUiState
    data object GameHidden : CompareUiState
    data object AdultContentHidden : CompareUiState

    data class Ready(
        val game: Game?,
        val comparison: AchievementComparison,
        val filter: CompareFilter,
        val sort: CompareSort,
        val query: String,
        val filters: List<Pair<CompareFilter, Int>>,
        val entries: List<CompareEntry>,
    ) : CompareUiState {
        val comparing: Boolean get() = comparison.owner != null
    }
}

private sealed interface CompareLoad {
    data object Loading : CompareLoad
    data object Failed : CompareLoad
    data object AdultContentHidden : CompareLoad
    data class Done(val result: ComparisonResult) : CompareLoad
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class CompareAchievementsViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    displayPreferences: DisplayPreferencesRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<CompareAchievementsRoute>()
    val gameId: String = route.gameId
    private val retry = MutableStateFlow(0)

    private val load = retry.flatMapLatest {
        flow {
            emit(CompareLoad.Loading)
            val result = try {
                CompareLoad.Done(catalogueRepository.compareAchievements(gameId, route.userId))
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (failure: Exception) {
                if (failure.isAdultContentHidden) CompareLoad.AdultContentHidden else CompareLoad.Failed
            }
            emit(result)
        }
    }

    private val game = catalogueRepository.gameDetails(gameId).asLoadState().map { (it as? LoadState.Success)?.data?.game }

    private val choices = combine(
        savedStateHandle.getStateFlow(KEY_FILTER, CompareFilter.All.name),
        savedStateHandle.getStateFlow(KEY_SORT, CompareSort.MostCommon.name),
        savedStateHandle.getStateFlow(KEY_QUERY, ""),
    ) { filter, sort, query ->
        Choices(
            filter = CompareFilter.entries.firstOrNull { it.name == filter } ?: CompareFilter.All,
            sort = CompareSort.entries.firstOrNull { it.name == sort } ?: CompareSort.MostCommon,
            query = query,
        )
    }

    private val revealed = combine(
        savedStateHandle.getStateFlow(KEY_REVEALED, arrayListOf<String>()).map { it.toSet() },
        displayPreferences.preferences.map { it.showHiddenAchievementDescriptions },
        ::Pair,
    )

    val uiState: StateFlow<CompareUiState> = combine(load, game, choices, revealed) { load, game, choices, (revealed, showHidden) ->
        when (load) {
            CompareLoad.Loading -> CompareUiState.Loading
            CompareLoad.Failed -> CompareUiState.Error
            CompareLoad.AdultContentHidden -> CompareUiState.AdultContentHidden
            is CompareLoad.Done -> when (val result = load.result) {
                ComparisonResult.GameHidden -> CompareUiState.GameHidden
                ComparisonResult.NeedsCloud -> CompareUiState.NeedsCloud
                ComparisonResult.ProfileHidden -> CompareUiState.ProfileHidden
                is ComparisonResult.Ready -> readyState(game, result.comparison, choices, revealed, showHidden)
            }
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, CompareUiState.Loading)

    fun retry() = retry.update { it + 1 }

    fun setFilter(filter: CompareFilter) {
        savedStateHandle[KEY_FILTER] = filter.name
    }

    fun setSort(sort: CompareSort) {
        savedStateHandle[KEY_SORT] = sort.name
    }

    fun setQuery(query: String) {
        savedStateHandle[KEY_QUERY] = query
    }

    fun reveal(key: String) {
        val current = savedStateHandle.get<ArrayList<String>>(KEY_REVEALED) ?: arrayListOf()
        if (key !in current) savedStateHandle[KEY_REVEALED] = ArrayList(current + key)
    }

    private data class Choices(val filter: CompareFilter, val sort: CompareSort, val query: String)

    private fun readyState(
        game: Game?,
        comparison: AchievementComparison,
        choices: Choices,
        revealed: Set<String>,
        showHidden: Boolean,
    ): CompareUiState.Ready {
        val comparing = comparison.owner != null
        val available = if (comparing) CompareFilter.entries else listOf(CompareFilter.All, CompareFilter.Theirs, CompareFilter.Neither)
        val filter = choices.filter.takeIf { it in available } ?: CompareFilter.All
        fun concealed(item: ComparedAchievement) =
            item.hidden && item.mine?.unlocked != true && !showHidden && item.key !in revealed
        val all = comparison.achievements
        val shown = all
            .filter { it.passes(filter, comparing) }
            .filter { it.matches(choices.query, concealed(it)) }
            .sortedWith(choices.sort.comparator(comparing))
        return CompareUiState.Ready(
            game = game,
            comparison = comparison,
            filter = filter,
            sort = choices.sort,
            query = choices.query,
            filters = available.map { option -> option to all.count { it.passes(option, comparing) } },
            entries = entriesOf(all, shown, comparing, ::concealed),
        )
    }

    private companion object {
        const val KEY_FILTER = "filter"
        const val KEY_SORT = "sort"
        const val KEY_QUERY = "query"
        const val KEY_REVEALED = "revealed"
    }
}

internal fun ComparedAchievement.passes(filter: CompareFilter, comparing: Boolean): Boolean {
    val mineUnlocked = comparing && mine?.unlocked == true
    return when (filter) {
        CompareFilter.All -> true
        CompareFilter.Both -> mineUnlocked && theirs.unlocked
        CompareFilter.Neither -> !mineUnlocked && !theirs.unlocked
        CompareFilter.Mine -> mineUnlocked
        CompareFilter.Theirs -> theirs.unlocked
    }
}

internal fun ComparedAchievement.matches(query: String, concealed: Boolean): Boolean = matchesSearch(query, name, description, concealed)

private fun CompareSort.comparator(comparing: Boolean): Comparator<ComparedAchievement> {
    fun latest(item: ComparedAchievement): Long? =
        listOfNotNull(item.theirs.at, item.mine?.at?.takeIf { comparing }).maxOrNull()
    return when (this) {
        CompareSort.MostCommon -> compareBy<ComparedAchievement> { it.rarityPercent == null }
            .thenByDescending { it.rarityPercent }
            .thenBy { it.points ?: Int.MAX_VALUE }
        CompareSort.MostRare -> compareBy<ComparedAchievement> { it.rarityPercent == null }
            .thenBy { it.rarityPercent }
            .thenByDescending { it.points ?: Int.MIN_VALUE }
        CompareSort.Recent -> compareBy<ComparedAchievement> { latest(it) == null }.thenByDescending { latest(it) }
    }
}

private fun entriesOf(
    all: List<ComparedAchievement>,
    shown: List<ComparedAchievement>,
    comparing: Boolean,
    concealed: (ComparedAchievement) -> Boolean,
): List<CompareEntry> {
    val groups = all.groupBy { it.set?.id }
    val grouped = groups.keys.count { it != null } >= 2
    if (!grouped) return shown.map { CompareEntry.Row(it, concealed(it)) }
    val order = groups.values
        .map { it.first().set }
        .sortedWith(compareBy<AchievementSet?> { it == null }.thenBy { it?.order ?: 0 }.thenBy { it?.id ?: 0L })
    return order.flatMap { set ->
        val rows = shown.filter { it.set?.id == set?.id }
        if (rows.isEmpty()) {
            emptyList()
        } else {
            val members = groups[set?.id].orEmpty()
            val unlocked = members.count { it.theirs.unlocked }
            val mine = members.count { it.mine?.unlocked == true }.takeIf { comparing }
            listOf(CompareEntry.SetHeader(set, unlocked, members.size, mine)) + rows.map { CompareEntry.Row(it, concealed(it)) }
        }
    }
}
