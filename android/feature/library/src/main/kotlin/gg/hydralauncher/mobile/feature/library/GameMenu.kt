package gg.hydralauncher.mobile.feature.library

import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import kotlinx.coroutines.launch

internal sealed interface GameMenuSheet {
    val gameId: String

    data class Actions(override val gameId: String) : GameMenuSheet
    data class Collection(override val gameId: String) : GameMenuSheet
}

internal sealed interface GameMenuDialog {
    /** [addGameId] goes into the new collection when set. */
    data class CreateCollection(val addGameId: String?) : GameMenuDialog
    data class Remove(val gameId: String) : GameMenuDialog
    data class ResetAchievements(val gameId: String) : GameMenuDialog
    data class UpdatePlaytime(val gameId: String) : GameMenuDialog
    data class ResetPlaytime(val gameId: String) : GameMenuDialog
}

@Stable
internal class GameMenuState {
    var sheet by mutableStateOf<GameMenuSheet?>(null)
    var dialog by mutableStateOf<GameMenuDialog?>(null)
    var propertiesId by mutableStateOf<String?>(null)
}

@Composable
fun LibraryGameMenu(gameId: String, open: Boolean, onOpened: () -> Unit) {
    val viewModel: LibraryViewModel = hiltViewModel()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val menu = remember { GameMenuState() }
    LaunchedEffect(open, uiState.isLoading) {
        if (open && !uiState.isLoading) {
            menu.sheet = GameMenuSheet.Actions(gameId)
            onOpened()
        }
    }
    GameMenuHost(menu, uiState, viewModel, onOpenGame = null)
}

@Composable
internal fun GameMenuHost(
    menu: GameMenuState,
    uiState: LibraryUiState,
    viewModel: LibraryViewModel,
    onOpenGame: ((gameId: String) -> Unit)?,
) {
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val scope = rememberCoroutineScope()

    LaunchedEffect(viewModel) {
        viewModel.messages.collect { message ->
            snackbar.showSnackbar(
                if (message.arg != null) resources.getString(message.text, message.arg) else resources.getString(message.text),
            )
        }
    }

    fun removeWithUndo(gameId: String) {
        menu.propertiesId = null
        val removal = viewModel.requestRemove(gameId) ?: return
        scope.launch {
            var undone = false
            try {
                val result = snackbar.showSnackbar(
                    message = resources.getString(R.string.library_removed),
                    actionLabel = resources.getString(R.string.library_undo),
                    duration = SnackbarDuration.Short,
                )
                undone = result == SnackbarResult.ActionPerformed
            } finally {
                // Commit even if the screen leaves before the snackbar times out.
                if (undone) removal.undo() else viewModel.commitRemove(removal)
            }
        }
    }

    fun gameFor(id: String) = uiState.allGames.firstOrNull { it.includes(id) }

    menu.propertiesId?.let { id ->
        val game = gameFor(id)
        if (game == null) {
            LaunchedEffect(id) { menu.propertiesId = null }
        } else {
            GamePropertiesPage(
                game = game,
                onBack = { menu.propertiesId = null },
                onRemove = { menu.dialog = GameMenuDialog.Remove(game.game.id) },
                onResetAchievements = { menu.dialog = GameMenuDialog.ResetAchievements(game.game.id) },
                onUpdatePlaytime = { menu.dialog = GameMenuDialog.UpdatePlaytime(game.game.id) },
                onResetPlaytime = { menu.dialog = GameMenuDialog.ResetPlaytime(game.game.id) },
            )
        }
    }

    menu.sheet?.let { current ->
        val game = gameFor(current.gameId)
        when {
            game == null -> LaunchedEffect(current) { menu.sheet = null }
            current is GameMenuSheet.Actions -> GameActionsSheet(
                game = game,
                collections = uiState.collections,
                onDismiss = { menu.sheet = null },
                onOpenGame = onOpenGame?.let { open -> { open(game.game.id) } },
                onCollection = { menu.sheet = GameMenuSheet.Collection(game.game.id) },
                onTogglePin = { viewModel.togglePin(game.game.id) },
                onToggleHiddenFromOthers = { viewModel.toggleHiddenFromOthers(game.game.id) },
                onMoveToHidden = { viewModel.moveToHiddenGames(game.game.id) },
                onProperties = { menu.propertiesId = game.game.id },
                onRemove = { menu.dialog = GameMenuDialog.Remove(game.game.id) },
            )
            current is GameMenuSheet.Collection -> GameCollectionSheet(
                game = game,
                collections = uiState.collections,
                onDismiss = { menu.sheet = null },
                onToggleFavorite = { viewModel.toggleFavorite(game.game.id) },
                onToggleCollection = { viewModel.toggleCollection(game.game.id, it) },
                onCreate = { menu.dialog = GameMenuDialog.CreateCollection(addGameId = game.game.id) },
            )
        }
    }

    val dismissDialog = { menu.dialog = null }
    when (val current = menu.dialog) {
        is GameMenuDialog.CreateCollection -> CollectionNameDialog(
            title = stringResource(R.string.library_create_collection),
            description = stringResource(R.string.library_create_collection_description),
            confirmLabel = stringResource(R.string.library_create),
            busyLabel = stringResource(R.string.library_creating),
            takenNames = uiState.collections.map { it.name },
            onSubmit = { name, onResult -> viewModel.createCollection(name, current.addGameId, onResult) },
            onDismiss = dismissDialog,
        )
        is GameMenuDialog.Remove -> gameFor(current.gameId)?.let { game ->
            ConfirmDialog(
                title = stringResource(R.string.library_are_you_sure),
                message = stringResource(R.string.library_remove_message, game.game.title),
                confirmLabel = stringResource(R.string.library_remove_confirm),
                icon = HydraIcons.Trash,
                onConfirm = {
                    menu.dialog = null
                    removeWithUndo(game.game.id)
                },
                onDismiss = dismissDialog,
            )
        }
        is GameMenuDialog.ResetAchievements -> gameFor(current.gameId)?.let { game ->
            ResetAchievementsDialog(
                game = game,
                onConfirm = {
                    menu.dialog = null
                    viewModel.resetAchievements(game.game.id)
                },
                onDismiss = dismissDialog,
            )
        }
        is GameMenuDialog.UpdatePlaytime -> gameFor(current.gameId)?.let { game ->
            UpdatePlaytimeDialog(
                game = game,
                onSubmit = { minutes ->
                    menu.dialog = null
                    viewModel.updatePlaytime(game.game.id, minutes)
                },
                onDismiss = dismissDialog,
            )
        }
        is GameMenuDialog.ResetPlaytime -> gameFor(current.gameId)?.let { game ->
            ResetPlaytimeDialog(
                game = game,
                onConfirm = {
                    menu.dialog = null
                    viewModel.resetPlaytime(game.game.id)
                },
                onDismiss = dismissDialog,
            )
        }
        null -> Unit
    }
}
