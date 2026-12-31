package app.rememberthis.android

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/** Shared with the Mac app; see packages/design/README.md before changing a value. */
class NotebookPalette(
    val paper: Color, val rule: Color, val margin: Color, val ink: Color,
    val softInk: Color, val marker: Color, val pen: Color, val redPen: Color
)

val LightNotebook = NotebookPalette(
    paper = Color(0xFFFBF7EC), rule = Color(0xFFC9DCEB), margin = Color(0xFFE58B8B), ink = Color(0xFF2B3A55),
    softInk = Color(0xFF55617A), marker = Color(0xFFFFE27A), pen = Color(0xFF2F5FA8), redPen = Color(0xFFB3362B)
)
val DarkNotebook = NotebookPalette(
    paper = Color(0xFF24262B), rule = Color(0xFF3A3F47), margin = Color(0xFF8A4B4B), ink = Color(0xFFF1EDE0),
    softInk = Color(0xFFB4B2A8), marker = Color(0xFF4F431A), pen = Color(0xFF9CC3FF), redPen = Color(0xFFFF9A8C)
)

val LocalNotebook = staticCompositionLocalOf { LightNotebook }

private val Hand = FontFamily(Font(R.font.patrick_hand))
private val Title = FontFamily(Font(R.font.caveat_bold, FontWeight.Bold))

// Handwritten letters are small for their size, so these run larger than Material's defaults.
private fun hand(size: Int, line: Int) = TextStyle(fontFamily = Hand, fontSize = size.sp, lineHeight = line.sp)
private fun title(size: Int, line: Int) = TextStyle(fontFamily = Title, fontWeight = FontWeight.Bold, fontSize = size.sp, lineHeight = line.sp)

private val NotebookTypography = Typography(
    headlineSmall = title(28, 34), titleLarge = title(34, 40), titleMedium = title(26, 32),
    bodyLarge = hand(19, 25), bodyMedium = hand(18, 24), bodySmall = hand(16, 21), labelLarge = hand(18, 23)
)

private fun NotebookPalette.colorScheme(dark: Boolean) = (if (dark) darkColorScheme() else lightColorScheme()).copy(
    primary = pen, onPrimary = paper, primaryContainer = marker, onPrimaryContainer = ink,
    secondaryContainer = marker, onSecondaryContainer = ink, error = redPen, onError = paper,
    background = paper, onBackground = ink, surface = paper, onSurface = ink,
    surfaceVariant = paper, onSurfaceVariant = softInk, surfaceTint = paper,
    surfaceContainerLowest = paper, surfaceContainerLow = paper, surfaceContainer = paper,
    surfaceContainerHigh = paper, surfaceContainerHighest = paper,
    outline = ink, outlineVariant = rule
)

@Composable fun RememberThisTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val palette = if (dark) DarkNotebook else LightNotebook
    CompositionLocalProvider(LocalNotebook provides palette) {
        MaterialTheme(colorScheme = palette.colorScheme(dark), typography = NotebookTypography, content = content)
    }
}
