package com.overhead.tracker

import android.content.res.AssetManager
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.min
import kotlin.math.roundToInt

val LocalPalette = staticCompositionLocalOf { Palette() }
fun Int.colour() = Color(0xFF000000L or toLong())

/** The pixel font. Sizes are multiples of 5.5, which keeps its squares even. */
object Pixel {
    const val TINY = 11f; const val SMALL = 16.5f; const val MEDIUM = 22f; const val LARGE = 33f; const val HUGE = 44f; const val CLOCK = 88f
    private var face: Typeface? = null
    fun face(assets: AssetManager): Typeface = face ?: runCatching { Typeface.createFromAsset(assets, "Fonts/DepartureMono-Regular.otf") }.getOrDefault(Typeface.MONOSPACE).also { face = it }
}

/** Draws text with its middle at y. Align: 0 starts at x, 0.5 is centred on x, 1 ends at x. */
fun DrawScope.pixelText(text: String, x: Float, y: Float, sizePx: Float, colour: Int, face: Typeface, align: Float = 0f) = drawIntoCanvas {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = face; textSize = sizePx; color = 0xFF000000.toInt() or colour }
    // The capitals sit between the baseline and 7/11 of the size above it.
    it.nativeCanvas.drawText(text, x - align * paint.measureText(text), y + sizePx * 3.5f / 11, paint)
}

/** One line of text in a box of a fixed height. It shrinks only when it is too wide. */
@Composable
fun Line(content: String, size: Float, colour: Int, height: Float, modifier: Modifier = Modifier) {
    val face = Pixel.face(LocalContext.current.assets)
    Layout({}, modifier.semantics { text = AnnotatedString(content) }.drawBehind {
        val natural = ScreenLayout.textWidth(content, size).dp.toPx()
        pixelText(content, 0f, this.size.height / 2, size.dp.toPx() * min(1f, this.size.width / natural.coerceAtLeast(1f)), colour, face)
    }) { _, limits ->
        val natural = kotlin.math.ceil(ScreenLayout.textWidth(content, size).dp.toPx()).toInt()
        layout(natural.coerceIn(limits.minWidth, limits.maxWidth), height.dp.toPx().roundToInt().coerceIn(limits.minHeight, limits.maxHeight)) {}
    }
}

@Composable
fun Paragraph(text: String, colour: Int = LocalPalette.current.registration, size: Float = Pixel.SMALL, modifier: Modifier = Modifier) {
    val assets = LocalContext.current.assets
    val family = remember { FontFamily(Pixel.face(assets)) }
    BasicText(text, modifier, TextStyle(color = colour.colour(), fontSize = size.sp, lineHeight = (size * 1.27f).sp, fontFamily = family))
}

@Composable
fun Rule() { Box(Modifier.fillMaxWidth().height(1.dp).background(LocalPalette.current.lines.colour())) }

@Composable
fun Modifier.press(action: () -> Unit) = clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = action)

/** A sharp-cornered button, at least 44 units tall. */
@Composable
fun BoxButton(title: String, isOn: Boolean = false, modifier: Modifier = Modifier, action: () -> Unit) {
    val p = LocalPalette.current
    Box(modifier.background((if (isOn) p.primary else p.strip).colour()).press(action).widthIn(min = 44.dp).padding(horizontal = 10.dp), Alignment.Center) {
        Line(title, Pixel.SMALL, if (isOn) p.primaryText else p.primary, 44f)
    }
}

/** One setting: a name, and a row of choices. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun <T> Choices(title: String, choices: List<Pair<String, T>>, current: T, pick: (T) -> Unit) {
    Column(Modifier.padding(vertical = 6.dp), Arrangement.spacedBy(4.dp)) {
        Paragraph(title, LocalPalette.current.secondary)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            for ((label, value) in choices) BoxButton(label, value == current) { pick(value) }
        }
    }
}

@Composable
fun Heading(text: String) {
    Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(4.dp)) { Line(text, Pixel.MEDIUM, LocalPalette.current.primary, 30f); Rule() }
}

/** The frame every page shares: a title strip with a close button, and scrolling content. */
@Composable
fun PageFrame(title: String, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = LocalPalette.current
    Column(Modifier.fillMaxSize().background(p.background.colour()).press {}) {
        Row(Modifier.fillMaxWidth().height(44.dp).background(p.header.colour()), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).padding(horizontal = 12.dp)) { Line(title, Pixel.SMALL, p.headerText, 44f) }
            Box(Modifier.background(p.headerText.colour()).press(close).padding(horizontal = 16.dp)) { Line("CLOSE", Pixel.SMALL, p.header, 44f) }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), Arrangement.spacedBy(6.dp), content = content)
    }
}
