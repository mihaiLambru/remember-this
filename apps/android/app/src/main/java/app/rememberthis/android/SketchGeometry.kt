package app.rememberthis.android

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import kotlin.math.min
import kotlin.random.Random

/** Points for outlines that look drawn by hand; the same seed always gives the same points. */
object SketchGeometry {
    /**
     * A closed outline just inside [size]. Join the points with a smooth curve that uses them
     * as control points; it then stays inside [size] too. All lengths are in pixels.
     */
    fun rectangle(size: Size, seed: Int, cornerRadius: Float, wobble: Float, spacing: Float): List<Offset> {
        if (size.width <= 0f || size.height <= 0f) return emptyList()
        val shortSide = min(size.width, size.height)
        val radius = min(cornerRadius, shortSide / 3)
        val depth = min(wobble * 2, shortSide / 4)
        val random = Random(seed)

        // Distances along an edge: its corner, then points up to the next corner.
        fun stops(length: Float): List<Float> {
            val segments = (length / spacing).toInt().coerceAtLeast(1)
            return listOf(0f) + (0..segments).map { radius + (length - 2 * radius) * it / segments }
        }
        fun inset() = random.nextFloat() * depth

        return stops(size.width).map { Offset(it, inset()) } +
            stops(size.height).map { Offset(size.width - inset(), it) } +
            stops(size.width).map { Offset(size.width - it, size.height - inset()) } +
            stops(size.height).map { Offset(inset(), size.height - it) }
    }

    /** An open wavy line across [size], for underlining a title. */
    fun squiggle(size: Size, seed: Int, spacing: Float): List<Offset> {
        if (size.width <= 0f || size.height <= 0f) return emptyList()
        val random = Random(seed)
        val segments = (size.width / spacing).toInt().coerceAtLeast(2)
        return (0..segments).map { index ->
            val height = (0.6f + 0.4f * random.nextFloat()) * size.height / 2
            Offset(size.width * index / segments, size.height / 2 + if (index % 2 == 0) height else -height)
        }
    }
}
