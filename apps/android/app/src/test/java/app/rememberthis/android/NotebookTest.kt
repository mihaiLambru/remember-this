package app.rememberthis.android

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.luminance
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

class NotebookTest {
    @Test fun textIsReadableOnPaperAndUnderTheMarker() {
        for ((name, palette) in mapOf("light" to LightNotebook, "dark" to DarkNotebook)) {
            for (text in listOf(palette.ink, palette.softInk, palette.pen, palette.redPen)) {
                for (background in listOf(palette.paper, palette.marker)) {
                    val (dark, light) = listOf(text.luminance(), background.luminance()).sorted()
                    val contrast = (light + 0.05f) / (dark + 0.05f)
                    assertTrue(contrast >= 4.5f, "$name: $text on $background has contrast $contrast")
                }
            }
        }
    }

    @Test fun outlinesAreStableAndStayInsideTheirBounds() {
        fun outline(size: Size, seed: Int) = SketchGeometry.rectangle(size, seed, cornerRadius = 12f, wobble = 1.3f, spacing = 48f)
        val card = Size(300f, 72f)
        assertEquals(outline(card, 7), outline(card, 7))
        assertNotEquals(outline(card, 7), outline(card, 8))
        for (seed in 0 until 50) for (size in listOf(card, Size(14f, 14f), Size(2f, 1f))) {
            for (point in outline(size, seed) + SketchGeometry.squiggle(size, seed, spacing = 12f)) {
                assertTrue(point.x in 0f..size.width && point.y in 0f..size.height, "$point is outside $size (seed $seed)")
            }
        }
        assertTrue(outline(Size.Zero, 1).isEmpty())
        assertTrue(SketchGeometry.squiggle(Size.Zero, 1, spacing = 12f).isEmpty())
    }
}
