package com.overhead.tracker

import android.graphics.Bitmap
import android.graphics.Paint
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

/**
 * Everything is laid out for a 568 by 320 screen, the smallest phone, and then enlarged as a whole:
 * inside this provider one dp is one unit of that small screen, on any phone or tablet.
 */
@Composable
fun OverheadScreen(model: OverheadModel) {
    val palette = remember(model.settings) { model.settings.palette }
    BackHandler(model.page != null) { model.page = if (model.page is Page.PickColour) Page.Colours else null }
    // The colour runs under a camera hole or rounded corners; everything else stays clear of them.
    BoxWithConstraints(Modifier.fillMaxSize().background(palette.background.colour()).windowInsetsPadding(WindowInsets.displayCutout)) {
        // Worked out from pixels: maxWidth can lag behind when the display size changes while the app is open.
        val real = LocalDensity.current; val width = constraints.maxWidth / real.density; val height = constraints.maxHeight / real.density
        val k = ScreenLayout.scale(width, height); val w = width / k; val h = height / k
        CompositionLocalProvider(LocalPalette provides palette, LocalDensity provides Density(real.density * k, 1f)) {
            Dashboard(model, ScreenLayout.of(w, h, model.settings.headerSize))
            when (val page = model.page) {
                Page.Help -> HelpPage { model.page = null }
                Page.Settings -> SettingsPage(model)
                Page.Location -> LocationPage(model)
                Page.Colours -> ColoursPage(model)
                is Page.PickColour -> PickColourPage(model, page.part)
                is Page.Type -> TypePage(model, page.code, page.name)
                null -> {}
            }
        }
    }
}

@Composable
private fun Dashboard(model: OverheadModel, layout: ScreenLayout) {
    val p = LocalPalette.current; val festive = model.settings.theme == Theme.CHRISTMAS && model.settings.showsSnow && model.page == null
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            if (layout.header > 0) Header(model, layout)
            if (layout.landscape) Row(Modifier.height(layout.mapHeight.dp)) {
                RadarMap(model, festive, Modifier.width(layout.mapWidth.dp).fillMaxHeight())
                Box(Modifier.width(1.dp).fillMaxHeight().background(p.lines.colour()))
                Information(model, layout.infoWidth - 1, layout.infoHeight, false)
            } else {
                RadarMap(model, festive, Modifier.fillMaxWidth().height(layout.mapHeight.dp))
                Rule()
                Information(model, layout.infoWidth, layout.infoHeight - 1, true)
            }
            Footer(model, layout)
        }
        if (festive) Lights(model, Modifier.padding(top = layout.header.dp))
    }
}

@Composable
private fun Header(model: OverheadModel, layout: ScreenLayout) {
    val p = LocalPalette.current; val s = model.status; val small = model.settings.headerSize == HeaderSize.SMALL
    val size = if (small) Pixel.TINY else Pixel.SMALL; val height = if (small) 14f else 20f
    Row(Modifier.fillMaxWidth().height(layout.header.dp).background(p.header.colour()).padding(start = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        if (layout.landscape) Line("OVERHEAD TRACKER", size, p.headerText, height)
        Line(s.time, size, p.headerText, height)
        if (layout.landscape) Line("${model.settings.radarRadius.toInt()} KM", size, p.headerText, height)
        Row(Modifier.fillMaxHeight(), verticalAlignment = Alignment.CenterVertically) {
            val (label, square, fill) = when (s.link) {
                Link.LIVE -> Triple("LIVE", p.liveOnHeader, null)
                Link.CONNECTING -> Triple("WAIT", p.headerText, null)
                Link.DELAYED -> Triple("LATE", 0xFFFFFF, 0x9A5200)
                Link.OFFLINE -> Triple("NO LINK", 0xFFFFFF, 0xA3200B)
            }
            Row((if (fill == null) Modifier else Modifier.background(fill.colour())).fillMaxHeight().padding(horizontal = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                Box(Modifier.size(if (small) 7.dp else 9.dp).background(square.colour()))
                Line(label, size, if (fill == null) p.headerText else 0xFFFFFF, height)
            }
            for ((title, page) in listOf("HELP" to Page.Help, "MENU" to Page.Settings)) {
                Box(Modifier.fillMaxHeight().background(p.headerText.colour()).press { model.page = page }.padding(horizontal = 7.dp), Alignment.Center) { Line(title, size, p.header, height) }
                if (title == "HELP") Spacer(Modifier.width(1.dp))
            }
        }
    }
}

@Composable
private fun Footer(model: OverheadModel, layout: ScreenLayout) {
    val p = LocalPalette.current; val s = model.status; val down = s.link == Link.OFFLINE || s.link == Link.DELAYED
    val hasMenu = layout.header == 0f; val compact = !layout.landscape
    Column(Modifier.fillMaxWidth().height(layout.footer.dp).background(p.strip.colour())) {
        Rule()
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).padding(horizontal = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                @Composable fun item(text: String, colour: Int = p.secondary) = Line(text, Pixel.TINY, colour, 14f)
                item("AC ${s.index ?: "-"}/${s.total}")
                item(if (compact) model.provider else "DATA ${model.provider}")
                item("${if (down) "RETRY" else "NEXT"} ${s.countdown.toString().padStart(2, '0')}S")
                if (!(compact && hasMenu)) item(if (compact) s.updated else "UPD ${s.updated}")
                if (!compact || hasMenu) item(when (s.link) { Link.LIVE -> "ONLINE"; Link.CONNECTING -> "CONNECTING"; Link.DELAYED -> "DELAYED"; Link.OFFLINE -> "OFFLINE" }, if (down) p.warning else p.live)
            }
            // With the top bar off there must still be a way into the settings.
            if (hasMenu) Box(Modifier.fillMaxHeight().background(p.primary.colour()).press { model.page = Page.Settings }.padding(horizontal = 14.dp), Alignment.Center) { Line("MENU", Pixel.TINY, p.primaryText, 14f) }
        }
    }
}

@Composable
private fun Information(model: OverheadModel, width: Float, height: Float, compact: Boolean) {
    Box(Modifier.size(width.dp, height.dp)) {
        when (val panel = model.panel) {
            is Panel.Plane -> Box(Modifier.alpha(if (model.dataAge == null) 1f else 0.62f)) { Details(model, panel.content, height, compact) }
            else -> Clock(model, panel, compact)
        }
    }
}

@Composable
private fun Details(model: OverheadModel, c: AircraftPanel, height: Float, compact: Boolean) {
    val p = LocalPalette.current; val s = model.settings; val rows = ScreenLayout.rows(height, s.showsRoute, s.showsPhase)
    val roomy = !compact && height >= 280; val large = if (compact) Pixel.LARGE - 5.5f else Pixel.LARGE; val side = Modifier.padding(horizontal = 10.dp)
    val open = { model.page = Page.Type(c.typeCode, c.model) }
    LaunchedEffect(c.page, s.showsPhoto) { if (s.showsPhoto) model.photos.load(c.page) }
    Column {
        Row(Modifier.height(rows[0].dp).fillMaxWidth()) {
            Column(Modifier.weight(1f).fillMaxHeight().then(side), Arrangement.Center) {
                Line(c.callsign, if (compact) Pixel.LARGE else if (roomy) 49.5f else Pixel.HUGE, p.primary, if (compact) 34f else if (roomy) 50f else 46f)
                Line(c.airline, Pixel.SMALL, p.airline, 18f)
            }
            val picture = c.page?.takeIf { s.showsPhoto }?.let { model.photos.pictures[it] }
            if (picture != null) Image(picture.image.asImageBitmap(), "Photo of a ${c.model}", Modifier.width(if (compact) 80.dp else 96.dp).fillMaxHeight().press(open), contentScale = ContentScale.Crop)
        }
        Rule()
        Column(Modifier.height((rows[1] - 1).dp).fillMaxWidth().press(open).then(side), Arrangement.Center) {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { Line(c.typeCode, Pixel.MEDIUM, p.aircraftType, if (compact) 21f else 25f); Line(c.registration, Pixel.MEDIUM, p.registration, if (compact) 21f else 25f) }
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Box(Modifier.weight(1f)) { Line(c.model, Pixel.SMALL, p.aircraftType, if (compact) 16f else 18f) }; Line("TAP FOR INFO", Pixel.TINY, p.secondary, 14f) }
        }
        if (s.showsRoute) {
            Rule()
            Column(Modifier.height((rows[2] - 1).dp).fillMaxWidth().then(side), Arrangement.Center) {
                if (c.route != null) { Line(c.route, if (roomy) large + 5.5f else large, p.route, if (compact) 30f else if (roomy) 41f else 36f); Line(c.cities, Pixel.TINY, p.route, 14f) }
                else Line(if (c.isRoutePending) "FINDING ROUTE" else "ROUTE UNKNOWN", Pixel.MEDIUM, p.grey, 30f)
            }
        }
        if (s.showsPhase) {
            Rule()
            Row(Modifier.height((rows[3] - 1).dp).fillMaxWidth().then(side), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Line(c.phase.label, if (roomy) 27.5f else Pixel.MEDIUM, c.phase.colour(p), 26f); Line("EST. PHASE", Pixel.TINY, p.secondary, 14f)
            }
        }
        Rule()
        Row(Modifier.fillMaxSize()) {
            Number(c.altitude, c.altitudeUnit, c.verticalRate, large, compact, Modifier.weight(162f))
            Box(Modifier.width(1.dp).fillMaxHeight().background(p.lines.colour()))
            Number(c.speed, c.speedUnit, c.distance, large, compact, Modifier.weight(150f))
        }
    }
}

@Composable
private fun Number(value: String, unit: String, below: String, size: Float, compact: Boolean, modifier: Modifier) {
    val p = LocalPalette.current
    Column(modifier.fillMaxHeight().padding(start = 10.dp, end = 4.dp), Arrangement.Center) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Line(value, size, p.primary, if (compact) 28f else 38f)
            // Sits on the same baseline as the number beside it.
            if (unit.isNotEmpty()) Line(unit, Pixel.SMALL, p.primary, if (compact) 21f else 28f)
        }
        Line(below, Pixel.SMALL, p.secondary, if (compact) 18f else 22f)
    }
}

/** Shown when no aircraft is overhead. An empty sky and a broken connection look different. */
@Composable
private fun Clock(model: OverheadModel, panel: Panel, compact: Boolean) {
    val p = LocalPalette.current; val clock = model.clock
    val (title, colour) = when (panel) { Panel.Connecting -> "CONNECTING" to p.amber; Panel.NoData -> "NO DATA LINK" to p.warning; else -> "SCANNING AIRSPACE" to p.live }
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 10.dp)) { Line(title, Pixel.MEDIUM, colour, if (compact) 32f else 45f) }
        Rule(); Line(clock.time, if (compact) 66f else Pixel.CLOCK, p.primary, if (compact) 76f else 104f)
        Rule(); Box(Modifier.padding(horizontal = 6.dp)) { Line(clock.date, Pixel.SMALL, p.aircraftType, if (compact) 28f else 37f) }
        Rule()
        Row(Modifier.fillMaxSize()) {
            @Composable fun RowScope.figure(label: String, value: String) = Column(Modifier.weight(1f).fillMaxHeight().padding(horizontal = 10.dp), Arrangement.Center) {
                Line(label, Pixel.TINY, p.secondary, 14f); Line(value, if (value.length > 4) Pixel.MEDIUM else Pixel.LARGE, p.registration, 38f)
            }
            when (panel) {
                is Panel.Idle -> { figure("IN RADAR RANGE", "${panel.inRange}"); Box(Modifier.width(1.dp).fillMaxHeight().background(p.lines.colour())); figure("CLOSEST", panel.closest ?: "NONE") }
                Panel.NoData -> figure("LAST DATA", model.dataAge?.let { "$it AGO" } ?: "NONE YET")
                else -> figure("STATUS", "WAITING FOR DATA")
            }
        }
    }
}

// The radar

@Composable
private fun RadarMap(model: OverheadModel, snow: Boolean, modifier: Modifier) {
    val p = LocalPalette.current; val s = model.settings; val face = Pixel.face(LocalContext.current.assets)
    BoxWithConstraints(modifier.clipToBounds().background(p.map.colour())) {
        val w = constraints.maxWidth; val h = constraints.maxHeight; val unit = LocalDensity.current.density
        val projection = remember(w, h, model.observer, s.radarRadius) { Projection(model.observer.position, (min(w, h) - 12 * unit) / (s.radarRadius * 2), w, h) }
        var background by remember(projection) { mutableStateOf<Bitmap?>(null) }
        LaunchedEffect(projection) { // keep trying until the whole map is there
            var wait = 20_000L
            while (!model.tiles.draw(projection, unit) { background = it }) { delay(wait); wait = min(wait * 2, 600_000) }
        }
        val light = Colours.isLight(p.background)
        val filter = remember(light) { ColorFilter.colorMatrix(if (light) FAINT else DARK) }
        Canvas(Modifier.fillMaxSize()) {
            background?.let { drawImage(it.asImageBitmap(), colorFilter = filter) }
            drawRect(p.map.colour().copy(alpha = 0.45f))
        }
        Canvas(Modifier.fillMaxSize()) { stillParts(model, p, projection, unit, face) }
        Canvas(Modifier.fillMaxSize().pointerInput(projection) {
            detectTapGestures { tap ->
                model.radar.map { it to projection.place(it.position).let { (x, y) -> hypot(x - tap.x, y - tap.y) } }.filter { it.second < 30 * unit }.minByOrNull { it.second }?.let { model.show(it.first.hex) }
            }
        }.pointerInput(Unit) {
            // Every clear spread or squeeze of the fingers is one step.
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false); var spread = 1f
                do {
                    val event = awaitPointerEvent(); spread *= event.calculateZoom()
                    if (event.changes.count { it.pressed } > 1) event.changes.forEach { it.consume() }
                    if (spread > 1.4f || spread < 0.7f) { model.zoom(spread > 1); spread = 1f }
                } while (event.changes.any { it.pressed })
            }
        }) { aircraft(model.radar, p, projection, unit, face, s.theme == Theme.CHRISTMAS) }
        if (snow) Snow()
        // In the corner, outside the rings and clear of the map credit.
        Column(Modifier.align(Alignment.BottomEnd).padding(2.dp)) { ZoomButton("+", "Zoom in", true, model); ZoomButton("-", "Zoom out", false, model) }
        model.dataAge?.let { Box(Modifier.fillMaxWidth().background(p.warning.colour()), Alignment.Center) { Line("LAST DATA $it AGO", Pixel.SMALL, p.warningText, 24f) } }
    }
}

@Composable
private fun ZoomButton(sign: String, name: String, closer: Boolean, model: OverheadModel) {
    val p = LocalPalette.current; val usable = model.settings.zoomed(closer) != null
    // The space around the box also counts, so it is easier to hit than it looks.
    Box(Modifier.semantics { contentDescription = name }.press { model.zoom(closer) }.padding(start = 10.dp, top = 2.dp, end = 2.dp, bottom = 2.dp).alpha(if (usable) 1f else 0.35f).size(32.dp).background(p.strip.colour().copy(alpha = 0.85f)), Alignment.Center) {
        Line(sign, Pixel.MEDIUM, p.primary, 32f)
    }
}

/** Dark and quiet: inverted, with most of the colour taken out. */
private val DARK = ColorMatrix(floatArrayOf(
    -0.50f, -0.30f, -0.05f, 0f, 235f,
    -0.20f, -0.60f, -0.05f, 0f, 240f,
    -0.20f, -0.35f, -0.30f, 0f, 250f,
    0f, 0f, 0f, 1f, 0f))
private val FAINT = ColorMatrix().apply { setToSaturation(0.6f) }

/** Rings, airports, the observer and the scale: drawn once, and again only when something about them changes. */
private fun DrawScope.stillParts(model: OverheadModel, p: Palette, projection: Projection, k: Float, face: android.graphics.Typeface) {
    val s = model.settings; val here = model.observer.position; val radius = s.radarRadius; val (cx, cy) = projection.place(here)
    val pixelsPerKm = ((min(size.width, size.height) - 12 * k) / (radius * 2)).toFloat()
    val even = (1..5).map { radius / 5 * it }; val overhead = s.overheadKm.toDouble()
    if (s.showsRings) {
        for (km in (even + overhead).toSet()) {
            val own = km == overhead
            drawCircle((if (own) p.primary else p.secondary).colour().copy(alpha = if (own) 0.8f else 0.55f), (km * pixelsPerKm).toFloat(), Offset(cx, cy),
                style = Stroke(k, pathEffect = PathEffect.dashPathEffect(if (own) floatArrayOf(4 * k, 3 * k) else floatArrayOf(2 * k, 4 * k))))
        }
        fun number(km: Double, x: Float, y: Float) { val t = "${km.toInt()}"; val w = (t.length * 7 + 4) * k; drawRect(p.map.colour().copy(alpha = 0.8f), Offset(x - w / 2, y - 6 * k), Size(w, 12 * k)); pixelText(t, x, y, 11 * k, p.secondary, face, 0.5f) }
        for (km in listOf(even[0], even[2], even[4])) if (km != overhead) number(km, cx, cy - (km * pixelsPerKm).toFloat() + if (km == radius) 6 * k else 0f)
        // The overhead ring is labelled to the east; aircraft names need the space above.
        if (overhead >= radius * 0.1) number(overhead, cx + (overhead * pixelsPerKm).toFloat() - if (overhead == radius) 10 * k else 0f, cy)
    }
    val ink = p.registration
    for (airport in model.airports) {
        if (Geo.distanceKm(airport.position, here) > radius) continue
        val (x, y) = projection.place(airport.position)
        drawRect(ink.colour(), Offset(x - 2.5f * k, y - 2.5f * k), Size(5 * k, 5 * k), style = Stroke(k))
        val right = x < size.width * 0.2f
        pixelText(airport.code, if (right) x + 6 * k else x - 6 * k, y - 2 * k, 11 * k, ink, face, if (right) 0f else 1f)
    }
    drawRect(ink.colour(), Offset(cx - 6.5f * k, cy - k), Size(13 * k, 2 * k)); drawRect(ink.colour(), Offset(cx - k, cy - 6.5f * k), Size(2 * k, 13 * k))
    pixelText("${even[0].toInt()} KM", 6 * k, 11 * k, 11 * k, ink, face); drawRect(ink.colour(), Offset(6 * k, 18 * k), Size((even[0] * pixelsPerKm).toFloat(), k))
    // Required credit for the map.
    val credit = "(C) OPENSTREETMAP"
    drawRect(p.background.colour().copy(alpha = 0.6f), Offset(0f, size.height - 14 * k), Size((credit.length * 7 + 8) * k, 14 * k)); pixelText(credit, 4 * k, size.height - 7 * k, 11 * k, p.secondary, face)
}

private fun DrawScope.aircraft(planes: List<RadarPlane>, p: Palette, projection: Projection, k: Float, face: android.graphics.Typeface, christmas: Boolean) {
    for (plane in planes.sortedBy { it.selected }) {
        val (x, y) = projection.place(plane.position); val colour = 0xFF000000.toInt() or if (plane.selected) p.primary else p.aircraftType
        plane.trail.zipWithNext().forEachIndexed { i, (a, b) ->
            val (ax, ay) = projection.place(a); val (bx, by) = projection.place(b)
            drawLine(p.primary.colour().copy(alpha = 0.9f * (i + 1) / plane.trail.size), Offset(ax, ay), Offset(bx, by), 2 * k)
        }
        if (plane.selected) drawCircle(p.primary.colour(), 14 * k, Offset(x, y), style = Stroke(k))
        drawIntoCanvas {
            val c = it.nativeCanvas; val shape = Silhouettes.of(plane.shape); val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeWidth = 0.9f }
            c.save(); c.translate(x, y); c.rotate(plane.track); c.scale(k, k)
            // Outline only: this position is old and is not being updated.
            if (!plane.stale) { paint.color = colour; c.drawPath(shape, paint) }
            paint.style = Paint.Style.STROKE; paint.color = if (plane.stale) colour else 0xFF000000.toInt() or p.background; c.drawPath(shape, paint)
            // Rudolph leads the way.
            if (christmas && plane.selected) { paint.style = Paint.Style.FILL; paint.color = 0xFFFF2D2D.toInt(); c.drawCircle(0f, -9.6f, 2.4f, paint) }
            c.restore()
        }
        if (plane.selected) {
            val w = (plane.name.length * 7 + 6) * k; val left = if (x + 17 * k + w > size.width) x - 17 * k - w else x + 17 * k
            drawRect(p.background.colour(), Offset(left, y - 7 * k), Size(w, 14 * k)); pixelText(plane.name, left + 3 * k, y, 11 * k, p.primary, face)
        }
    }
}

// Christmas

/** Where a snowflake is at a given moment. No state to keep: the time alone decides. */
fun snowflake(i: Int, seconds: Double, width: Float, height: Float, k: Float): Triple<Float, Float, Float> {
    val a = (i * 73 + 19) % 101 / 101.0; val b = (i * 37 + 53) % 97 / 97.0; val side = (if (i % 3 == 0) 3 else 2) * k; val tall = (height + side).toDouble()
    val y = (a * tall + seconds * (14 + 16 * b) * k) % tall
    return Triple((b * width + sin(seconds * 0.5 + a * 6.28) * 7 * k).toFloat(), y.toFloat() - side, side)
}

/** Square pixel snow, a few steps a second, so it costs an old phone very little. */
@Composable
private fun Snow() {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(120); now = System.currentTimeMillis() } }
    Canvas(Modifier.fillMaxSize()) { for (i in 0 until 30) { val (x, y, side) = snowflake(i, now % 100_000_000 / 1000.0, size.width, size.height, density); drawRect(Color.White.copy(alpha = 0.75f), Offset(x, y), Size(side, side)) } }
}

/** A string of coloured bulbs that swap brightness every second. */
@Composable
private fun Lights(model: OverheadModel, modifier: Modifier) {
    val odd = model.status.second % 2
    Canvas(modifier.fillMaxWidth().height(7.dp)) {
        val k = density; val colours = listOf(0xFF4B3E, 0xFFD56B, 0x5BD16A, 0x5AB8FF)
        drawRect(0x35704C.colour(), size = Size(size.width, k))
        for (i in 0 until (size.width / (15 * k)).toInt()) drawRect(colours[i % 4].colour().copy(alpha = if (i % 2 == odd) 1f else 0.35f), Offset((i * 15 + 6) * k, k), Size(4 * k, 5 * k))
    }
}
