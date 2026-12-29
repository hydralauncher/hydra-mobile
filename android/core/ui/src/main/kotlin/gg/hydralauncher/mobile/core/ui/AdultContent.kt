package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

@Composable
fun AdultContentHiddenState(backLabel: String, onBack: () -> Unit, modifier: Modifier = Modifier) {
    EmptyState(
        icon = HydraIcons.EyeOff,
        title = stringResource(R.string.core_ui_adult_hidden_title),
        message = stringResource(R.string.core_ui_adult_hidden_message),
        modifier = modifier,
        action = { HydraButton(backLabel, onBack, style = HydraButtonStyle.Outline) },
    )
}

@Composable
fun HiddenAdultGamesNote(count: Int, modifier: Modifier = Modifier) {
    Text(
        text = pluralStringResource(R.plurals.core_ui_adult_hidden_games, count, count),
        style = MaterialTheme.typography.bodySmall,
        color = HydraColors.Secondary,
        textAlign = TextAlign.Center,
        modifier = modifier.fillMaxWidth().padding(vertical = 12.dp),
    )
}
