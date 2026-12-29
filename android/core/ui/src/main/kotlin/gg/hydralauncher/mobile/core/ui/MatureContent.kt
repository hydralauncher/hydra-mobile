package gg.hydralauncher.mobile.core.ui

import android.os.Build
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp

fun Modifier.matureCover(active: Boolean, radius: Dp, dim: Float): Modifier {
    if (!active) return this
    val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    val scrim = Color.Black.copy(alpha = if (blurs) dim else MATURE_COVER_WITHOUT_BLUR)
    return (if (blurs) blur(radius) else this).drawWithContent {
        drawContent()
        drawRect(scrim)
    }
}

private const val MATURE_COVER_WITHOUT_BLUR = 0.92f
