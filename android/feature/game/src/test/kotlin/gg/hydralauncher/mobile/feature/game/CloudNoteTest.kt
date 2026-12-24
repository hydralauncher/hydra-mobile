package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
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
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class CloudNoteTest {

    private val membership = MutableStateFlow<Boolean?>(null)

    @Before
    fun setUp() = Dispatchers.setMain(StandardTestDispatcher())

    @After
    fun tearDown() = Dispatchers.resetMain()

    @Test
    fun anAccountWithoutCloudSeesTheNote() = runTest {
        membership.value = false
        assertNote(true, screens())
    }

    @Test
    fun theUnlockedCountDoesNotMatter() = runTest {
        membership.value = false
        assertNote(true, screens(unlocked = 0))
        assertNote(true, screens(unlocked = 2))
    }

    @Test
    fun anAccountWithCloudNeverSeesTheNote() = runTest {
        membership.value = true
        assertNote(false, screens())
    }

    @Test
    fun nothingShowsUntilTheAccountIsKnown() = runTest {
        val screens = screens()
        assertNote(false, screens)

        membership.value = false
        assertNote(true, screens)
    }

    @Test
    fun signingOutRemovesTheNote() = runTest {
        membership.value = false
        val screens = screens()
        assertNote(true, screens)

        membership.value = null
        assertNote(false, screens)
    }

    @Test
    fun gamesOutsideTheLibraryHaveNoNote() = runTest {
        membership.value = false
        assertNote(false, screens(inLibrary = false))
    }

    @Test
    fun gamesWithoutAchievementsHaveNoNote() = runTest {
        membership.value = false
        assertNote(false, screens(total = 0))
    }

    @Test
    fun cloudBecomingActiveRemovesTheNote() = runTest {
        membership.value = false
        val screens = screens()
        assertNote(true, screens)

        membership.value = true
        assertNote(false, screens)
    }

    private class Screens(val achievements: AchievementsViewModel, val game: GameViewModel)

    private fun TestScope.assertNote(expected: Boolean, screens: Screens) {
        advanceUntilIdle()
        assertEquals(expected, (screens.achievements.uiState.value as AchievementsUiState.Success).showCloudNote)
        assertEquals(expected, (screens.game.uiState.value as GameUiState.Success).showCloudNote)
    }

    private fun screens(inLibrary: Boolean = true, total: Int = 2, unlocked: Int = 1): Screens {
        val catalogue = OneGameCatalogue(details(inLibrary, total, unlocked))
        val library = Library()
        val cloud = Membership(membership)
        return Screens(
            AchievementsViewModel(savedState(), catalogue, library, DefaultPreferences(), cloud),
            GameViewModel(savedState(), catalogue, library, Online(), NoScreenshots(), DefaultPreferences(), cloud),
        )
    }

    private fun savedState() = SavedStateHandle(mapOf("gameId" to GAME_ID, "fromSurprise" to false))

    private fun details(inLibrary: Boolean, total: Int, unlocked: Int) = GameDetails(
        game = Game(id = GAME_ID, title = "Game", coverUrl = ""),
        inLibrary = inLibrary,
        isFavorite = false,
        media = emptyList(),
        stats = null,
        howLongToBeat = emptyList(),
        achievements = List(total) { Achievement("$it", "$it", null, "", null, 10, unlockedAt = if (it < unlocked) 100L else null) },
        achievementsTotal = total,
        reviewSummary = ReviewSummary(0.0, 0),
        reviews = emptyList(),
    )

    private companion object {
        const val GAME_ID = "steam:1"
    }
}
