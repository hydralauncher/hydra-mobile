package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ReviewSummary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class AchievementsResetTest {

    private val game = Game(id = GAME_ID, title = "Game", coverUrl = "")
    private val entry = libraryGame(game)
    private val otherEntry = libraryGame(game.copy(id = "steam:2"))
    private val library = Library(listOf(entry, otherEntry))
    private val catalogue = OneGameCatalogue(
        GameDetails(
            game = game,
            inLibrary = true,
            isFavorite = false,
            media = emptyList(),
            stats = null,
            howLongToBeat = emptyList(),
            achievements = emptyList(),
            achievementsTotal = 0,
            reviewSummary = ReviewSummary(0.0, 0),
            reviews = emptyList(),
        ),
    )

    @Before
    fun setUp() = Dispatchers.setMain(StandardTestDispatcher())

    @After
    fun tearDown() = Dispatchers.resetMain()

    @Test
    fun resettingAchievementsReloadsThePageOnce() = runTest {
        val model = openPage()

        library.games.value = listOf(entry.copy(achievementsUnlocked = 0), otherEntry)
        advanceUntilIdle()
        assertEquals(LOADS_AFTER_A_RESET, catalogue.loads)
        assertTrue(model.uiState.value is GameUiState.Success)

        library.games.value = listOf(entry.copy(achievementsUnlocked = 0, isPinned = true), otherEntry)
        advanceUntilIdle()
        assertEquals(LOADS_AFTER_A_RESET, catalogue.loads)
    }

    @Test
    fun otherLibraryChangesDoNotReloadThePage() = runTest {
        openPage()

        val changes = listOf(
            listOf(entry.copy(isPinned = true), otherEntry),
            listOf(entry.copy(achievementsUnlocked = UNLOCKED + 1), otherEntry),
            listOf(entry.copy(achievementsUnlocked = UNLOCKED + 1), otherEntry.copy(achievementsUnlocked = 0)),
            listOf(otherEntry),
            listOf(entry.copy(achievementsUnlocked = 0), otherEntry),
        )
        changes.forEach { games ->
            library.games.value = games
            advanceUntilIdle()
        }

        assertEquals(1, catalogue.loads)
    }

    private fun TestScope.openPage(): GameViewModel {
        val model = GameViewModel(
            SavedStateHandle(mapOf("gameId" to GAME_ID, "fromSurprise" to false)),
            catalogue,
            library,
            Online(),
            NoScreenshots(),
            DefaultPreferences(),
            Membership(MutableStateFlow(true)),
        )
        advanceUntilIdle()
        assertEquals(1, catalogue.loads)
        return model
    }

    private fun libraryGame(game: Game) = LibraryGame(
        game = game,
        playtimeMinutes = 0,
        lastPlayedAt = null,
        achievementsUnlocked = UNLOCKED,
        achievementsTotal = UNLOCKED,
        isFavorite = false,
        collectionIds = emptySet(),
    )

    private companion object {
        const val GAME_ID = "steam:1"
        const val UNLOCKED = 5
        const val LOADS_AFTER_A_RESET = 2
    }
}
