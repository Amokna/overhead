package com.overhead.tracker

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Looper
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.*
import java.util.Locale
import kotlin.coroutines.resume

@Composable
fun SettingsPage(model: OverheadModel) = PageFrame("SETTINGS", { model.page = null }) {
    val s = model.settings; val p = LocalPalette.current; val show = listOf("SHOW" to true, "HIDE" to false)
    fun times(vararg v: Int) = v.map { (if (it < 60) "${it}S" else "${it / 60}M") to it }
    fun distances(vararg v: Int) = v.map { "${it}KM" to it }
    Heading("LOCATION")
    Paragraph(String.format(Locale.US, "NOW: %.3f, %.3f", model.observer.latitude, model.observer.longitude))
    BoxButton("CHANGE LOCATION") { model.page = Page.Location }
    Heading("TIMING")
    Choices("SWITCH AIRCRAFT EVERY", times(10, 15, 25, 45, 60, 120), s.switchSeconds) { v -> model.change { it.copy(switchSeconds = v) } }
    Choices("TAKE TURNS WHEN SEVERAL ARE OVERHEAD", listOf("YES" to true, "NO" to false), s.cycles) { v -> model.change { it.copy(cycles = v) } }
    Choices("GET NEW POSITIONS EVERY", times(10, 15, 30, 60), s.refreshSeconds) { v -> model.change { it.copy(refreshSeconds = v) } }
    Heading("DISTANCE")
    Choices("COUNTS AS OVERHEAD WITHIN", distances(3, 5, 10, 15, 25), s.overheadKm) { v -> model.change { it.copy(overheadKm = v) } }
    Choices("RADAR SHOWS UP TO", distances(*Settings.RADAR_CHOICES.toIntArray()), s.radarKm) { v -> model.change { it.copy(radarKm = v) } }
    Heading("LOOK")
    Choices("TOP BAR", listOf("FULL" to HeaderSize.FULL, "SMALL" to HeaderSize.SMALL, "OFF" to HeaderSize.OFF), s.headerSize) { v -> model.change { it.copy(headerSize = v) } }
    if (s.headerSize == HeaderSize.OFF) Paragraph("MENU MOVES TO THE BOTTOM RIGHT CORNER.", p.secondary)
    BoxButton("CHANGE COLOURS") { model.page = Page.Colours }
    BoxButton("HOW TO READ THIS") { model.page = Page.Help }
    Heading("ON THE SCREEN")
    Choices("AIRCRAFT PHOTO", show, s.showsPhoto) { v -> model.change { it.copy(showsPhoto = v) } }
    Choices("ROUTE", show, s.showsRoute) { v -> model.change { it.copy(showsRoute = v) } }
    Choices("FLIGHT PHASE", show, s.showsPhase) { v -> model.change { it.copy(showsPhase = v) } }
    Choices("RADAR RINGS", show, s.showsRings) { v -> model.change { it.copy(showsRings = v) } }
    Choices("TRAIL BEHIND THE AIRCRAFT", show, s.showsTrail) { v -> model.change { it.copy(showsTrail = v) } }
    Choices("AIRCRAFT ON THE GROUND", show, s.showsGrounded) { v -> model.change { it.copy(showsGrounded = v) } }
    Choices("UNITS", listOf("FEET, KNOTS" to false, "METRES, KM/H" to true), s.isMetric) { v -> model.change { it.copy(isMetric = v) } }
    Heading("STATUS")
    Paragraph("POSITIONS (${model.provider}): ${model.positionStatus}")
    Paragraph("ONLINE ROUTES: ${model.routeStatus}")
    Paragraph("BUILT-IN ROUTES: ${if (model.metadata?.hasRoutes == true) "READY" else "MISSING"}")
    BoxButton("RESET SETTINGS") { model.change { Settings() } }
    Paragraph("DATA: ADSB.FI, ADSB.LOL, ADSBDB.COM, VIRTUAL RADAR SERVER STANDING DATA, OURAIRPORTS, FAA. MAP: (C) OPENSTREETMAP CONTRIBUTORS. PHOTOS: WIKIPEDIA.", p.secondary)
}

@Composable
fun HelpPage(close: () -> Unit) = PageFrame("HOW TO READ THIS", close) {
    val p = LocalPalette.current
    @Composable fun item(sample: String, colour: Int, meaning: String) = Column { Paragraph(sample, colour); Paragraph(meaning) }
    Paragraph("THE APP PICKS THE AIRCRAFT NEAREST TO YOU AND TAKES TURNS WHEN THERE ARE SEVERAL. TAP ANY AIRCRAFT ON THE MAP TO SEE THAT ONE FOR A MINUTE.")
    Heading("THE DETAILS")
    item("ACA103", p.primary, "THE CALLSIGN, USED ON THE RADIO. ACA IS THE AIRLINE (AIR CANADA), 103 THE FLIGHT.")
    item("B789", p.aircraftType, "THE AIRCRAFT TYPE. TAP IT, OR THE PHOTO, TO READ ABOUT THAT MODEL.")
    item("C-FVND", p.registration, "THE REGISTRATION, LIKE A LICENCE PLATE. C- IS CANADA, N IS THE UNITED STATES.")
    item("YYZ → YVR", p.route, "FROM AND TO, AS AIRPORT CODES. ROUTE UNKNOWN MEANS NONE IS PUBLISHED, AS WITH MOST PRIVATE, CARGO AND MILITARY FLIGHTS.")
    item("12,500 FT", p.primary, "HEIGHT ABOVE SEA LEVEL. BELOW IT: ↑ CLIMBING OR ↓ DESCENDING, IN FEET PER MINUTE.")
    item("240 KT", p.primary, "SPEED OVER THE GROUND. 1 KNOT IS 1.85 KM/H. BELOW IT: HOW FAR AWAY, AND WHICH WAY TO LOOK.")
    Heading("FLIGHT PHASE")
    Paragraph("AN ESTIMATE FROM HEIGHT, SPEED AND CLIMB.")
    item("TAKEOFF, CLIMBING", p.green, "GOING UP"); item("CRUISING", p.aircraftType, "LEVEL")
    item("DESCENDING, APPROACHING", p.amber, "COMING DOWN"); item("LANDING", p.orange, "ABOUT TO TOUCH DOWN")
    Heading("THE RADAR")
    item("+ AND -", p.primary, "ZOOM IN AND OUT, FROM 5 TO 100 KM. PINCHING THE MAP DOES THE SAME.")
    item("CROSS", p.registration, "YOU, ALWAYS IN THE MIDDLE. NORTH IS UP.")
    item("BRIGHT RING", p.primary, "INSIDE IT COUNTS AS OVERHEAD. OTHER RINGS SHOW DISTANCE IN KM.")
    item("RINGED AIRCRAFT", p.primary, "THE ONE IN THE DETAILS. ITS NOSE SHOWS WHERE IT IS GOING.")
    item("OUTLINED AIRCRAFT", p.aircraftType, "ITS POSITION IS OLD.")
    Heading("TOP AND BOTTOM")
    item("LIVE", p.live, "DATA IS ARRIVING. LATE OR NO LINK MEANS IT ISN'T, AND THE APP KEEPS TRYING.")
    item("AC 2/9", p.secondary, "THIS IS THE 2ND NEAREST OF 9 AIRCRAFT ON THE RADAR.")
    item("NEXT 12S", p.secondary, "TIME UNTIL THE NEXT UPDATE. UPD IS THE LAST ONE.")
    item("SCANNING AIRSPACE", p.live, "NOTHING IS OVERHEAD, SO YOU GET A CLOCK. TO SEE MORE, RAISE \"COUNTS AS OVERHEAD\" IN THE MENU.")
    Paragraph("NOT FOR NAVIGATION.", p.secondary)
}

@Composable
fun TypePage(model: OverheadModel, code: String, name: String) {
    val info = model.metadata?.types?.get(code); val p = LocalPalette.current
    LaunchedEffect(info) { model.photos.load(info?.page) }
    PageFrame(info?.name ?: name, { model.page = null }) {
        info?.page?.let { model.photos.pictures[it] }?.let {
            Image(it.image.asImageBitmap(), "Photo of a ${info.name}", Modifier.heightIn(max = 200.dp).aspectRatio(it.image.width.toFloat() / it.image.height, true), contentScale = ContentScale.Fit)
            Paragraph("PHOTO OF THIS FAMILY: ${it.credit}, VIA WIKIPEDIA", p.secondary, Pixel.TINY)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { Line(code, Pixel.LARGE, p.aircraftType, 40f); Line(info?.kind ?: "AIRCRAFT", Pixel.SMALL, p.airline, 40f) }
        for ((label, value) in info?.facts ?: emptyList()) { Rule(); Line(label, Pixel.TINY, p.secondary, 14f); Line(value, Pixel.MEDIUM, p.primary, 26f) }
        Paragraph(if (info?.facts.isNullOrEmpty()) "SIZES FOR THIS TYPE ARE NOT LISTED." else "SIZES: US FEDERAL AVIATION ADMINISTRATION. SOME VERSIONS DIFFER.", p.secondary)
    }
}

// Location

/** The text box sits at the top, clear of the keyboard, which covers most of a small screen. */
@Composable
fun LocationPage(model: OverheadModel) = PageFrame("YOUR LOCATION", { model.page = null }) {
    val p = LocalPalette.current; val context = LocalContext.current; val scope = rememberCoroutineScope(); val focus = LocalFocusManager.current
    var text by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<Pair<String, Int>?>(null) }
    fun search() {
        focus.clearFocus()
        val query = text.trim()
        if (query.isEmpty()) { message = "TYPE A PLACE FIRST" to p.warning; return }
        Observer.coordinates(query)?.let { model.move(it, null); message = "LOCATION SAVED" to p.live; return }
        message = "LOOKING..." to p.amber
        scope.launch {
            message = runCatching { findPlace(context, query) }.fold(
                { found -> if (found == null) "PLACE NOT FOUND. TRY ADDING THE CITY" to p.warning else { model.move(found.first, null); "SAVED: ${found.second}" to p.live } },
                { "THIS PHONE CAN'T LOOK UP PLACES. TYPE COORDINATES" to p.warning })
        }
    }
    fun usePhone() {
        message = "LOOKING..." to p.amber
        scope.launch {
            val found = runCatching { currentLocation(context) }.getOrNull()
            message = if (found == null) "COULDN'T FIND THE PHONE. TURN LOCATION ON, OR TYPE THE PLACE" to p.warning
            else { model.move(Coordinate(found.latitude, found.longitude), if (found.hasAltitude()) found.altitude else null); "LOCATION SAVED" to p.live }
        }
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { if (it.values.any { ok -> ok }) usePhone() else message = "ALLOW LOCATION IN THE PHONE'S SETTINGS, OR TYPE IT" to p.warning }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(2.dp)) {
        val family = remember { FontFamily(Pixel.face(context.assets)) }
        BasicTextField(text, { text = it }, Modifier.weight(1f).height(44.dp).background(p.strip.colour()).padding(horizontal = 10.dp), singleLine = true,
            textStyle = TextStyle(p.primary.colour(), Pixel.SMALL.sp, fontFamily = family), cursorBrush = SolidColor(p.primary.colour()),
            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions { search() },
            decorationBox = { Box(Modifier.fillMaxHeight(), Alignment.CenterStart) { it() } })
        BoxButton("SET", true) { search() }
    }
    message?.let { Paragraph(it.first, it.second) }
    Paragraph("TYPE A CITY, AN ADDRESS, OR COORDINATES LIKE 43.65, -79.38", p.secondary)
    BoxButton("USE THIS PHONE'S LOCATION") {
        val allowed = PERMISSIONS.any { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        if (allowed) usePhone() else ask.launch(PERMISSIONS)
    }
    Paragraph(String.format(Locale.US, "NOW: %.4f, %.4f", model.observer.latitude, model.observer.longitude))
    Paragraph("SAVED ON THIS PHONE ONLY. THE FLIGHT DATA SERVICE SEES IT ROUNDED TO ABOUT 1 KM. THE PHONE'S OWN MAP SERVICE LOOKS UP PLACES YOU TYPE, AND OPENSTREETMAP SENDS THE MAP AROUND YOU.", p.secondary)
}

private val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

@Suppress("DEPRECATION")
private suspend fun findPlace(context: Context, query: String): Pair<Coordinate, String>? = withContext(Dispatchers.IO) {
    check(Geocoder.isPresent())
    Geocoder(context, Locale.getDefault()).getFromLocationName(query, 1)?.firstOrNull()?.let {
        Coordinate(it.latitude, it.longitude) to listOfNotNull(it.locality ?: it.featureName, it.adminArea).joinToString(", ").uppercase()
    }
}

/** One fresh fix, or the last known one if none comes within 20 seconds. */
@SuppressLint("MissingPermission")
@Suppress("DEPRECATION")
private suspend fun currentLocation(context: Context): Location? {
    val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    val providers = listOf(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER).filter { runCatching { manager.isProviderEnabled(it) }.getOrDefault(false) }
    val fresh = withTimeoutOrNull(20_000) {
        suspendCancellableCoroutine { waiting ->
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) { manager.removeUpdates(this); if (waiting.isActive) waiting.resume(location) }
                @Deprecated("Still called on older phones") override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            waiting.invokeOnCancellation { manager.removeUpdates(listener) }
            providers.forEach { runCatching { manager.requestLocationUpdates(it, 0, 0f, listener, Looper.getMainLooper()) } }
        }
    }
    return fresh ?: providers.mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }.maxByOrNull { it.time }
}

// Colours

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ColoursPage(model: OverheadModel) = PageFrame("COLOURS", { model.page = null }) {
    val p = LocalPalette.current; val s = model.settings
    Sample()
    Paragraph("READY-MADE", p.secondary)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        for (theme in Theme.entries) BoxButton(theme.name, s.theme == theme && s.colours.isEmpty()) { model.change { it.copy(theme = theme, colours = emptyMap()) } }
    }
    if (s.theme == Theme.CHRISTMAS) {
        Choices("MUSIC", listOf("PLAY" to true, "OFF" to false), s.playsMusic) { v -> model.change { it.copy(playsMusic = v) } }
        Choices("SNOW AND LIGHTS", listOf("SHOW" to true, "HIDE" to false), s.showsSnow) { v -> model.change { it.copy(showsSnow = v) } }
    }
    Paragraph("YOUR OWN: TAP A COLOUR TO CHANGE IT", p.secondary)
    for (part in Part.entries) {
        Row(Modifier.fillMaxWidth().height(44.dp).press { model.page = Page.PickColour(part) }, Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { Line(part.title, Pixel.SMALL, p.registration, 30f) }
            Box(Modifier.size(60.dp, 30.dp).background(p.registration.colour()).padding(2.dp).background(part.get(s.chosenPalette).colour()))
        }
        Rule()
    }
    Paragraph("TEXT TOO CLOSE TO THE BACKGROUND IS MADE LIGHTER OR DARKER SO IT STAYS READABLE.", p.secondary)
    BoxButton("BACK TO CLASSIC") { model.change { it.copy(theme = Theme.CLASSIC, colours = emptyMap()) } }
    BoxButton("ALL SETTINGS") { model.page = Page.Settings }
}

/** A small piece of the display in the current colours. */
@Composable
private fun Sample() {
    val p = LocalPalette.current
    Column(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().background(p.header.colour()).padding(horizontal = 8.dp)) { Line("OVERHEAD TRACKER", Pixel.SMALL, p.headerText, 24f) }
        Row(Modifier.padding(horizontal = 8.dp), Arrangement.spacedBy(14.dp)) { Line("ACA103", Pixel.SMALL, p.primary, 26f); Line("B789", Pixel.SMALL, p.aircraftType, 26f); Line("YYZ → YVR", Pixel.SMALL, p.route, 26f) }
        Row(Modifier.padding(horizontal = 8.dp), Arrangement.spacedBy(14.dp)) { Line("AIR CANADA", Pixel.SMALL, p.airline, 22f); Line("C-FVND", Pixel.SMALL, p.registration, 22f) }
        Rule()
        Box(Modifier.fillMaxWidth().background(p.strip.colour()).padding(horizontal = 8.dp)) { Line("NEXT 12S", Pixel.TINY, p.secondary, 18f) }
    }
}

/** Three sliders: colour, strength and brightness. */
@Composable
fun PickColourPage(model: OverheadModel, part: Part) = PageFrame(part.title, { model.page = Page.Colours }) {
    val hsv = remember { FloatArray(3).also { android.graphics.Color.colorToHSV(0xFF000000.toInt() or part.get(model.settings.chosenPalette), it) } }
    var h by remember { mutableFloatStateOf(hsv[0] / 360) }; var s by remember { mutableFloatStateOf(hsv[1]) }; var v by remember { mutableFloatStateOf(hsv[2]) }
    fun rgb(h: Float, s: Float, v: Float) = android.graphics.Color.HSVToColor(floatArrayOf(h * 360, s, v)) and 0xFFFFFF
    fun save() = model.change { it.copy(colours = it.colours + (part to rgb(h, s, v))) }
    Sample()
    Slider("COLOUR", h, (0..6).map { rgb(it / 6f, 1f, 1f) }) { h = it; save() }
    Slider("STRENGTH", s, listOf(rgb(h, 0f, v), rgb(h, 1f, v))) { s = it; save() }
    Slider("BRIGHTNESS", v, listOf(0, rgb(h, s, 1f))) { v = it; save() }
    BoxButton("DONE", true) { model.page = Page.Colours }
}

@Composable
private fun Slider(title: String, value: Float, colours: List<Int>, set: (Float) -> Unit) {
    val p = LocalPalette.current; val latest by rememberUpdatedState(set)
    Paragraph(title, p.secondary)
    Canvas(Modifier.fillMaxWidth().height(40.dp).pointerInput(Unit) {
        awaitEachGesture {
            fun at(x: Float) = latest((x / size.width).coerceIn(0f, 1f))
            val down = awaitFirstDown(); down.consume(); at(down.position.x)
            drag(down.id) { it.consume(); at(it.position.x) }
        }
    }) {
        drawRect(Brush.horizontalGradient(colours.map { it.colour() }))
        val x = value * (size.width - 8 * density)
        drawRect(0.colour(), Offset(x, 0f), Size(8 * density, size.height)); drawRect(0xFFFFFF.colour(), Offset(x + 2 * density, 2 * density), Size(4 * density, size.height - 4 * density))
    }
}
