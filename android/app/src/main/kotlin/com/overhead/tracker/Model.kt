package com.overhead.tracker

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.*
import java.io.File
import java.io.RandomAccessFile
import java.nio.channels.FileChannel
import java.text.SimpleDateFormat
import java.util.*
import kotlin.math.max
import kotlin.math.min

/** Pages that open on top of the display. */
sealed interface Page {
    data object Help : Page
    data object Settings : Page
    data object Location : Page
    data object Colours : Page
    data class PickColour(val part: Part) : Page
    data class Type(val code: String, val name: String) : Page
}

data class Status(val time: String = "", val second: Int = 0, val link: Link = Link.CONNECTING, val index: Int? = null, val total: Int = 0, val countdown: Int = 0, val updated: String = "--:--:--")
data class RadarPlane(val hex: String, val name: String, val position: Coordinate, val track: Float, val shape: Shape, val selected: Boolean, val stale: Boolean, val trail: List<Coordinate>)
data class ClockText(val time: String = "", val date: String = "")

/** Runs the display. Each part of the screen reads only its own state, so the clock never redraws the map. */
class OverheadModel(private val context: Context, private val http: Http = WebHttp, private val scope: CoroutineScope = MainScope()) {
    private val store = context.getSharedPreferences("overhead", Context.MODE_PRIVATE)
    var settings by mutableStateOf(Settings.fromJson(store.getString("settings", null))); private set
    var observer by mutableStateOf(loadObserver()); private set
    var page by mutableStateOf<Page?>(null)
    var status by mutableStateOf(Status()); private set
    var clock by mutableStateOf(ClockText()); private set
    var panel by mutableStateOf<Panel>(Panel.Connecting); private set
    var radar by mutableStateOf<List<RadarPlane>>(emptyList()); private set
    /** "01:38" while data is late or missing, otherwise null. */
    var dataAge by mutableStateOf<String?>(null); private set
    var positionStatus by mutableStateOf("NOT USED YET"); private set
    var routeStatus by mutableStateOf("NOT USED YET"); private set
    var metadata by mutableStateOf<Metadata?>(null); private set
    var airports by mutableStateOf<List<Airport>>(emptyList()); private set

    val photos = PhotoService(File(context.cacheDir, "photos"), http, scope)
    val tiles = TileSource(File(context.cacheDir, "tiles"), http)
    private val positions = PositionService(http)
    val provider get() = positions.name
    private val routes = RouteService(http)

    private val policy = RefreshPolicy(settings.refreshSeconds * 1000L)
    private var tracker = newTracker()
    private val selector = Selector(settings.overheadKm.toDouble(), settings.switchSeconds * 1000L, settings.cycles)
    private val answers = HashMap<String, RouteSources>()
    /** Routes from the built-in list, shown until the online check is done. */
    private val suggested = HashMap<String, List<Leg>>()
    private val asking = HashSet<String>()
    private val tried = HashSet<String>()

    val music = ChristmasMusic(context)
    private var loop: Job? = null
    private var isFetching = false
    private var generation = 0
    private var networkUp = true
    private var started = 0L
    private var lastSuccess: Long? = null
    private var nextFetch = 0L
    private var lastDelay = 0L

    private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.US)
    private val clockFormat = SimpleDateFormat("HH:mm", Locale.US)
    private val dateFormat = SimpleDateFormat("EEE d MMM yyyy", Locale.US)

    private val networkWatcher = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) { scope.launch { if (!networkUp) nextFetch = min(nextFetch, now() + 2000); networkUp = true } }
        override fun onLost(network: Network) { scope.launch { networkUp = false } }
    }

    private fun now() = System.currentTimeMillis()
    private fun newTracker(): Tracker { val stale = max(45_000L, policy.intervalMs * 2); return Tracker(90_000, stale, max(90_000L, stale * 3 / 2)) }

    // Life cycle

    fun start() {
        if (loop != null) return
        music.update(settings.wantsMusic)
        if (lastSuccess == null) started = now()
        nextFetch = 0
        runCatching { (context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).registerDefaultNetworkCallback(networkWatcher) }
        loop = scope.launch {
            if (metadata == null) { metadata = withContext(Dispatchers.IO) { loadMetadata(context) }; airports = metadata!!.nearby(observer.position) }
            while (isActive) { tick(); delay(1020 - now() % 1000) }
        }
    }

    fun stop() {
        loop?.cancel(); loop = null; music.update(false)
        runCatching { (context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).unregisterNetworkCallback(networkWatcher) }
    }

    fun change(edit: (Settings) -> Settings) {
        val old = settings; val next = edit(old)
        if (next == old) return
        settings = next
        music.update(loop != null && next.wantsMusic)
        store.edit().putString("settings", next.toJson()).apply()
        selector.durationMs = next.switchSeconds * 1000L; selector.cycles = next.cycles; selector.radiusKm = next.overheadKm.toDouble()
        policy.intervalMs = next.refreshSeconds * 1000L
        newTracker().let { tracker.staleMs = it.staleMs; tracker.removeMs = it.removeMs }
        // A wider radar needs more aircraft; a small pause keeps repeated taps from flooding the service.
        if (next.fetchRadius > old.fetchRadius) { generation++; isFetching = false; lastDelay = 3000; nextFetch = now() + 3000 }
        nextFetch = min(nextFetch, now() + policy.intervalMs)
        render(now())
    }

    /** One step closer or farther, from the buttons or a pinch. */
    fun zoom(closer: Boolean) { settings.zoomed(closer)?.let { km -> change { it.copy(radarKm = km) } } }

    /** Someone tapped an aircraft on the map: show it for a minute, wherever it is. */
    fun show(hex: String) { selector.pin(hex, now() + max(60_000L, settings.switchSeconds * 1000L)); render(now()) }

    /** Saves a new position. Without a height, the nearest airport's is close enough. */
    fun move(to: Coordinate, elevation: Double?) {
        airports = metadata?.nearby(to) ?: emptyList()
        observer = Observer(to.latitude, to.longitude, elevation ?: nearest(to)?.elevationFeet?.let { it * Units.METRES_PER_FOOT } ?: 0.0)
        store.edit().putString("observer", "${observer.latitude},${observer.longitude},${observer.elevationMetres}").apply()
        tracker = newTracker(); selector.reset(); generation++; isFetching = false; lastSuccess = null; started = now()
        lastDelay = 2000; nextFetch = now() + 2000
    }

    /** Reads overhead://location?lat=43.65&lon=-79.38&elev=100 */
    fun open(link: Uri?) {
        if (link?.scheme != "overhead" || link.host != "location") return
        val at = Observer.coordinates("${link.getQueryParameter("lat")},${link.getQueryParameter("lon")}") ?: return
        move(at, link.getQueryParameter("elev")?.toDoubleOrNull()?.takeIf { it in -500.0..9000.0 })
    }

    private fun loadObserver(): Observer {
        val n = store.getString("observer", null)?.split(',')?.mapNotNull { it.toDoubleOrNull() }
        return if (n?.size == 3) Observer(n[0], n[1], n[2]) else Observer()
    }

    private fun nearest(to: Coordinate) = airports.minByOrNull { Geo.distanceKm(it.position, to) }

    // Once a second

    private fun tick() {
        val now = now()
        // If the phone's clock is corrected backwards, don't wait for a time far in the future.
        if (nextFetch - now > lastDelay + 5000) nextFetch = now
        if (now >= nextFetch && !isFetching) fetch()
        render(now)
    }

    private fun fetch() {
        isFetching = true
        val current = generation; val centre = observer.position; val km = settings.fetchRadius
        scope.launch {
            val result = runCatching { positions.near(centre, km) }
            result.exceptionOrNull()?.let { if (it is CancellationException) throw it }
            if (current != generation) return@launch
            lastDelay = result.fold({ reports ->
                lastSuccess = now(); networkUp = true; positionStatus = "OK"
                tracker.update(reports, ::nearest)
                val flying = tracker.aircraft.values.mapNotNull { it.report.callsign }.toSet()
                answers.keys.retainAll(flying); tried.retainAll(flying); suggested.keys.retainAll(flying)
                policy.succeeded() * heatFactor()
            }, { positionStatus = FetchError.explain(it); policy.failed(it) })
            nextFetch = now() + lastDelay
            isFetching = false
            render(now())
        }
    }

    /** A hot phone does less work until it cools down. */
    private fun heatFactor(): Int {
        if (Build.VERSION.SDK_INT < 29) return 1
        val heat = (context.getSystemService(Context.POWER_SERVICE) as PowerManager).currentThermalStatus
        return if (heat >= PowerManager.THERMAL_STATUS_CRITICAL) 4 else if (heat >= PowerManager.THERMAL_STATUS_SEVERE) 2 else 1
    }

    private class Placed(val plane: Aircraft, val at: Coordinate, val km: Double, val stale: Boolean)

    private fun render(now: Long) {
        val data = metadata ?: return
        val here = observer.position; val s = settings
        tracker.expire(now)
        val link = Link.evaluate(now, lastSuccess, started, policy.intervalMs * heatFactor(), networkUp, 90_000)
        val placed = tracker.aircraft.values.filter { !it.report.onGround || s.showsGrounded }.map {
            val at = it.report.positionAt(now, 30_000); Placed(it, at, Geo.distanceKm(here, at), tracker.isStale(it, now))
        }.sortedBy { it.km }

        // While data is flowing, choose afresh. When it stops, hold what was there until it expires.
        val late = link == Link.DELAYED || link == Link.OFFLINE
        val selected = if (late) selector.selected else selector.choose(placed.filter { !it.stale }.map { Selector.candidate(it.plane, it.at, observer) }, now)
        val featured = placed.firstOrNull { it.plane.report.hex == selected }
        lookUpRoutes((listOfNotNull(featured) + placed.filter { it.km <= s.overheadKm }.take(3)).mapNotNull { it.plane.report.callsign }.toSet(), data)

        val inRange = placed.filter { it.km <= s.radarRadius && !it.stale }
        panel = when {
            featured != null -> {
                val call = featured.plane.report.callsign; val known = call?.let { answers[it] ?: suggested[it]?.let { legs -> listOf(legs) } }
                val pending = call != null && known == null && call !in tried && RouteService.hasRoute(call)
                Panel.Plane(PanelWriter.write(featured.plane, data.details(featured.plane.report), known, pending, featured.at, here, s.isMetric))
            }
            link == Link.OFFLINE -> Panel.NoData
            link == Link.CONNECTING -> Panel.Connecting
            else -> Panel.Idle(inRange.size, inRange.firstOrNull { !it.plane.report.onGround }?.let { Units.tenths(it.km) + " KM" })
        }
        radar = placed.filter { it.km <= s.fetchRadius }.take(40).map {
            val isSelected = it.plane.report.hex == selected
            RadarPlane(it.plane.report.hex, it.plane.name, it.at, (it.plane.report.track ?: 0.0).toFloat(), data.details(it.plane.report).shape, isSelected, it.stale || link == Link.OFFLINE,
                if (isSelected && s.showsTrail) it.plane.trail.map { p -> p.position } else emptyList())
        }
        val date = Date(now)
        status = Status(timeFormat.format(date), (now / 1000 % 60).toInt(), link, inRange.indexOfFirst { it.plane.report.hex == selected }.takeIf { it >= 0 }?.plus(1), inRange.size,
            max(0, ((nextFetch - now + 999) / 1000).toInt()), lastSuccess?.let { timeFormat.format(Date(it)) } ?: "--:--:--")
        clock = ClockText(clockFormat.format(date), dateLine(date))
        dataAge = if (late) lastSuccess?.let { PanelWriter.age(now - it) } else null
    }

    private fun dateLine(date: Date): String {
        val text = dateFormat.format(date).uppercase()
        val left = if (settings.theme == Theme.CHRISTMAS) christmasCountdown(Calendar.getInstance()) else null
        return if (left == null) text else text.substringBeforeLast(' ') + " · " + left
    }

    private fun lookUpRoutes(callsigns: Set<String>, data: Metadata) {
        for (call in callsigns) {
            if (call in answers || call in asking || !RouteService.hasRoute(call)) continue
            asking += call
            val builtIn = data.builtInRoute(call)
            if (builtIn != null && call !in tried) suggested[call] = builtIn
            scope.launch {
                val online = routes.ask(call, now())
                asking -= call; tried += call; routeStatus = routes.status
                // Online answers first, the built-in list last. Without a connection the list is enough.
                if (online != null) answers[call] = online + listOfNotNull(builtIn)
            }
        }
    }

    companion object {
        fun loadMetadata(context: Context): Metadata {
            fun text(name: String) = context.assets.open(name).use { it.readBytes().decodeToString() }
            return Metadata(text("AircraftTypes.json"), text("Airlines.json"), text("Airports.json"), runCatching { openRoutes(context) }.getOrNull())
        }

        /** The list is unpacked once per app version, then searched on disk so it costs almost no memory. */
        private fun openRoutes(context: Context): BundledRoutes {
            val version = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
            val file = File(context.noBackupFilesDir, "routes-$version.txt")
            if (!file.exists()) {
                context.noBackupFilesDir.listFiles()?.filter { it.name.startsWith("routes-") }?.forEach { it.delete() }
                val part = File(file.path + ".part")
                context.assets.open("Routes.txt").use { from -> part.outputStream().use { from.copyTo(it) } }
                part.renameTo(file)
            }
            return RandomAccessFile(file, "r").use { BundledRoutes(it.channel.map(FileChannel.MapMode.READ_ONLY, 0, it.length())) }
        }
    }
}
