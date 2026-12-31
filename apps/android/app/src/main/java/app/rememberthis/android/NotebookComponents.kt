package app.rememberthis.android

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

private val PageMargin = 32.dp
val PagePadding = PaddingValues(start = PageMargin + 14.dp, top = 16.dp, end = 16.dp, bottom = 96.dp)

/** A rectangle outlined by hand. */
data class SketchShape(val seed: Int, val cornerRadius: Dp = 12.dp, val wobble: Dp = 1.3.dp) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density) = with(density) {
        val points = SketchGeometry.rectangle(size, seed, cornerRadius.toPx(), wobble.toPx(), spacing = 48.dp.toPx())
        Outline.Generic(Path().apply {
            if (points.isEmpty()) return@apply
            val start = (points.last() + points.first()) / 2f
            moveTo(start.x, start.y)
            points.forEachIndexed { index, point ->
                val end = (point + points[(index + 1) % points.size]) / 2f
                quadraticTo(point.x, point.y, end.x, end.y)
            }
            close()
        })
    }
}

/** Paper with a red margin line and punched holes. */
fun Modifier.notebookPage(palette: NotebookPalette) = drawBehind {
    drawRect(palette.paper)
    val margin = PageMargin.toPx()
    var y = 64.dp.toPx()
    while (y < size.height) {
        val center = Offset(margin / 2, y)
        drawCircle(palette.rule, radius = 6.dp.toPx(), center = center, alpha = 0.55f)
        drawCircle(palette.softInk, radius = 6.dp.toPx(), center = center, alpha = 0.45f, style = Stroke(1.dp.toPx()))
        y += 150.dp.toPx()
    }
    drawLine(palette.margin, Offset(margin, 0f), Offset(margin, size.height), strokeWidth = 1.2.dp.toPx())
}

/** A handwritten heading with a wavy underline as wide as the text. */
@Composable fun NotebookHeading(text: String, style: TextStyle = MaterialTheme.typography.titleMedium) {
    val pen = LocalNotebook.current.pen
    Text(text, style = style, modifier = Modifier.semantics { heading() }.drawBehind {
        val height = 5.dp.toPx()
        val points = SketchGeometry.squiggle(Size(size.width, height), seed = text.length, spacing = 12.dp.toPx())
        if (points.isEmpty()) return@drawBehind
        val path = Path().apply {
            moveTo(points.first().x, points.first().y)
            points.zipWithNext().drop(1).forEach { (point, next) ->
                quadraticTo(point.x, point.y, (point.x + next.x) / 2, (point.y + next.y) / 2)
            }
            lineTo(points.last().x, points.last().y)
        }
        translate(top = size.height - 2.dp.toPx()) { drawPath(path, pen, style = Stroke(1.8.dp.toPx(), cap = StrokeCap.Round)) }
    })
}

/** The top of a page. It has no color of its own, so the margin line runs through it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun NotebookTopBar(title: String) {
    TopAppBar(
        title = { Box(Modifier.padding(start = PagePadding.calculateLeftPadding(LayoutDirection.Ltr) - 16.dp)) { NotebookHeading(title, MaterialTheme.typography.titleLarge) } },
        colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, scrolledContainerColor = Color.Transparent)
    )
}

/** [seed] keeps the outline of a card the same between redraws; derive it from what the card shows. */
@Composable fun SketchCard(seed: Int, content: @Composable ColumnScope.() -> Unit) {
    val palette = LocalNotebook.current
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = SketchShape(seed),
        colors = CardDefaults.cardColors(containerColor = palette.paper, contentColor = palette.ink),
        border = BorderStroke(1.5.dp, palette.ink),
        content = content
    )
}

/** A button filled in with the highlighter. */
@Composable fun SketchButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, icon: Painter? = null, onClick: () -> Unit) {
    val palette = LocalNotebook.current
    Button(
        onClick = onClick, modifier = modifier, enabled = enabled,
        shape = SketchShape(text.length, cornerRadius = 10.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = palette.marker, contentColor = palette.ink,
            disabledContainerColor = palette.paper, disabledContentColor = palette.softInk
        ),
        border = BorderStroke(1.5.dp, if (enabled) palette.ink else palette.softInk)
    ) {
        icon?.let { Icon(it, null, Modifier.padding(end = 10.dp).size(24.dp)) }
        Text(text)
    }
}

/** Shown in place of a list that has nothing in it. */
@Composable fun NotebookEmptyState(text: String) {
    val palette = LocalNotebook.current
    Column(Modifier.fillMaxWidth().padding(vertical = 20.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(painterResource(R.drawable.doodle_clipboard), null, Modifier.size(72.dp), tint = palette.pen)
        Text(text, style = MaterialTheme.typography.bodyMedium, color = palette.softInk, textAlign = TextAlign.Center)
    }
}

/** A note on its own piece of paper. Without a [button] it cannot be closed. */
@Composable fun NotebookDialog(text: String, title: String? = null, button: String? = null, onDismiss: () -> Unit = {}) {
    val shape = SketchShape(seed = 4)
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.border(1.5.dp, LocalNotebook.current.ink, shape),
        shape = shape,
        title = title?.let { { Text(it) } },
        text = { Text(text) },
        confirmButton = { button?.let { TextButton(onDismiss) { Text(it) } } }
    )
}
