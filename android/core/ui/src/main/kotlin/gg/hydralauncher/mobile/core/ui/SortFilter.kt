package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/** Opens the Sort & filter sheet; a dot says a collection or console narrows the grid. */
@Composable
fun SortFilterAction(active: Boolean, onClick: () -> Unit) {
    val filtersOn = stringResource(R.string.core_ui_filters_on)
    Box {
        HydraTopBarButton(
            icon = HydraIcons.Sliders,
            contentDescription = stringResource(R.string.core_ui_sort_and_filter),
            onClick = onClick,
            modifier = if (active) Modifier.semantics { stateDescription = filtersOn } else Modifier,
            tint = HydraColors.Body,
        )
        if (active) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 10.dp, end = 9.dp)
                    .size(10.dp)
                    .background(HydraColors.Muted, CircleShape)
                    .border(2.dp, HydraColors.Background, CircleShape),
            )
        }
    }
}

@Composable
fun SheetTitle(title: String, subtitle: String? = null, trailing: (@Composable () -> Unit)? = null) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 16.dp, bottom = 12.dp).heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp))
            if (subtitle != null) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        trailing?.invoke()
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SheetSection(
    title: String,
    action: (@Composable () -> Unit)? = null,
    footer: (@Composable () -> Unit)? = null,
    chips: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            Overline(title, Modifier.weight(1f))
            action?.invoke()
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { chips() }
        footer?.invoke()
    }
}

/**
 * The sheet's option chip: white when selected, outlined otherwise, the same size either way.
 * [onLongClick] opens a collection's options.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun SheetChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    spokenLabel: String? = null,
    icon: ImageVector? = null,
    role: Role = Role.RadioButton,
    onLongClick: (() -> Unit)? = null,
    onLongClickLabel: String? = null,
) {
    val shape = RoundedCornerShape(8.dp)
    val content = if (selected) HydraColors.Background else HydraColors.Body
    val haptics = rememberHydraHaptics()
    Row(
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .height(36.dp)
            .clip(shape)
            .background(if (selected) HydraColors.Muted else Color.Transparent)
            .border(1.dp, if (selected) HydraColors.Muted else HydraColors.BorderStrong, shape)
            .combinedClickable(
                role = role,
                onClick = {
                    haptics.toggle(on = !selected)
                    onClick()
                },
                onLongClick = onLongClick,
                onLongClickLabel = onLongClickLabel,
            )
            .semantics {
                this.selected = selected
                if (spokenLabel != null) contentDescription = spokenLabel
            }
            .padding(start = if (icon != null) 10.dp else 14.dp, end = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = if (selected) content else HydraColors.Secondary, modifier = Modifier.size(16.dp))
        }
        Text(
            label,
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.Medium,
            color = content,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
