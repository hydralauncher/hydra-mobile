package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import java.text.NumberFormat

/**
 * Hydra filter chip: white when selected, dark bordered otherwise.
 * Also used for dropdown triggers via [trailingIcon] (e.g. "Newest ▾").
 */
@Composable
fun HydraChip(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    selected: Boolean = false,
    leadingIcon: ImageVector? = null,
    trailingIcon: ImageVector? = null,
    count: Int? = null,
) {
    val haptics = rememberHydraHaptics()
    Surface(
        onClick = {
            haptics.toggle(on = !selected)
            onClick()
        },
        modifier = modifier
            .height(36.dp)
            .semantics {
                this.selected = selected
                role = Role.Tab
            },
        shape = RoundedCornerShape(8.dp),
        color = if (selected) HydraColors.Muted else HydraColors.SurfaceLow,
        contentColor = if (selected) HydraColors.Background else HydraColors.Muted,
        border = if (selected) null else BorderStroke(1.dp, HydraColors.Border),
    ) {
        Row(
            modifier = Modifier.padding(start = if (leadingIcon != null) 12.dp else 14.dp, end = if (trailingIcon != null) 10.dp else 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (leadingIcon != null) Icon(leadingIcon, contentDescription = null, modifier = Modifier.size(16.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.bodySmall,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            )
            if (count != null) {
                val content = if (selected) HydraColors.Background else HydraColors.Muted
                CountBadge(count = count, container = content.copy(alpha = 0.12f), content = content)
            }
            if (trailingIcon != null) {
                Icon(
                    trailingIcon,
                    contentDescription = null,
                    modifier = Modifier.size(14.dp),
                    tint = if (selected) HydraColors.Background else HydraColors.Secondary,
                )
            }
        }
    }
}

/** Small bordered label ("Action", "Metroidvania"). */
@Composable
fun HydraTag(text: String, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .height(20.dp)
            .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(4.dp))
            .padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = HydraColors.Body)
    }
}

/** Translucent pill drawn over imagery (playtime, counters, likes). */
@Composable
fun OverlayPill(
    text: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
) {
    Row(
        modifier = modifier
            .height(22.dp)
            .background(HydraColors.OverlayPill, RoundedCornerShape(6.dp))
            .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(6.dp))
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (icon != null) Icon(icon, contentDescription = null, modifier = Modifier.size(12.dp), tint = HydraColors.Muted)
        Text(text, style = MaterialTheme.typography.labelSmall, color = HydraColors.Muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Rounded status badge; [tone] tints background at 16% and text at full. */
@Composable
fun StatusBadge(
    text: String,
    tone: Color,
    modifier: Modifier = Modifier,
    textColor: Color = tone,
    icon: ImageVector? = null,
) {
    Row(
        modifier = modifier
            .height(18.dp)
            .background(tone.copy(alpha = 0.18f), RoundedCornerShape(9.dp))
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        if (icon != null) Icon(icon, contentDescription = null, modifier = Modifier.size(10.dp), tint = textColor)
        Text(text, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textColor, style = MaterialTheme.typography.labelSmall)
    }
}

const val CountBadgeMax = 99

/** Numeric count badge (friend requests, tab counts). */
@Composable
fun CountBadge(
    count: Int,
    modifier: Modifier = Modifier,
    container: Color = HydraColors.Error,
    content: Color = Color.White,
) {
    val locale = LocalConfiguration.current.locales[0]
    val numbers = remember(locale) { NumberFormat.getIntegerInstance(locale) }
    CountBadge(numbers.format(count), modifier, container, content)
}

@Composable
fun CountBadge(
    count: String,
    modifier: Modifier = Modifier,
    container: Color = HydraColors.Error,
    content: Color = Color.White,
) {
    val density = LocalDensity.current
    Box(
        modifier = modifier
            .defaultMinSize(minWidth = 18.dp, minHeight = 18.dp)
            .background(container, RoundedCornerShape(percent = 50))
            .padding(horizontal = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceAtMost(LARGE_TEXT_SCALE))) {
            Text(count, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = content, style = MaterialTheme.typography.labelSmall)
        }
    }
}
