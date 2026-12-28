package gg.hydralauncher.mobile.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics

@Composable
fun rememberVoteHaptic(): (wasOn: Boolean) -> Unit {
    val haptics = rememberHydraHaptics()
    return remember(haptics) { { wasOn -> if (!wasOn) haptics.toggle(on = true) } }
}
