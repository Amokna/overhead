package com.overhead.tracker

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** One observation of one aircraft, exactly as reported. Missing values stay null. Times are in milliseconds. */
data class Report(
    val hex: String, val callsign: String? = null, val registration: String? = null, val typeCode: String? = null,
    val typeDescription: String? = null, val category: String? = null, val isMilitary: Boolean = false,
    val position: Coordinate, val altitudeFeet: Double? = null, val gpsAltitudeFeet: Double? = null,
    val onGround: Boolean = false, val speedKnots: Double? = null, val track: Double? = null,
    val verticalRate: Double? = null, val time: Long
)

data class TrailPoint(val position: Coordinate, val time: Long)

data class Aircraft(val report: Report, val trail: List<TrailPoint> = emptyList(), val phase: Phase = Phase.UNKNOWN) {
    val name: String get() = report.callsign ?: report.registration?.replace("-", "") ?: report.hex.uppercase()
}

/** Reads the format shared by adsb.fi and adsb.lol. */
object ReportReader {
    fun read(text: String, now: Long): List<Report> {
        val root = JSONObject(text)
        val list = root.optJSONArray("ac") ?: root.optJSONArray("aircraft") ?: throw IllegalArgumentException("no aircraft list")
        return (0 until list.length()).mapNotNull { i -> list.optJSONObject(i)?.let { one(it, now) } }
    }

    private fun one(o: JSONObject, now: Long): Report? {
        fun number(key: String) = (o.opt(key) as? Number)?.toDouble()?.takeIf { it.isFinite() }
        fun word(key: String) = (o.opt(key) as? String)?.trim()?.takeIf { it.isNotEmpty() && !it.startsWith("@@") }?.uppercase()
        val hex = (o.opt("hex") as? String)?.takeIf { it.isNotEmpty() } ?: return null
        val lat = number("lat") ?: return null
        val lon = number("lon") ?: return null
        if (abs(lat) > 90 || abs(lon) > 180 || (lat == 0.0 && lon == 0.0)) return null
        val category = word("category"); val type = word("t")
        // Category C is airport vehicles and fixed obstacles.
        if (category?.startsWith("C") == true || type in setOf("GND", "SERV", "TWR", "GRND")) return null
        val gps = number("alt_geom")
        return Report(
            hex.lowercase(), word("flight"), word("r"), type, word("desc"), category, ((number("dbFlags") ?: 0.0).toInt() and 1) == 1,
            Coordinate(lat, lon), number("alt_baro") ?: gps, gps, o.opt("alt_baro") == "ground", number("gs"),
            number("track") ?: number("true_heading"), number("baro_rate") ?: number("geom_rate"),
            now - (max(0.0, number("seen_pos") ?: 0.0) * 1000).toLong()
        )
    }
}

/** Moves an aircraft along its reported track between real observations, for a short time only. */
fun Report.positionAt(now: Long, limitMs: Long): Coordinate {
    val speed = speedKnots; val heading = track
    if (onGround || speed == null || heading == null || speed <= 20) return position
    val seconds = min(max(0L, now - time), limitMs) / 1000.0
    return Geo.destination(position, heading, speed * Units.KM_PER_NM / 3600 * seconds)
}

enum class Phase(val label: String) {
    ON_GROUND("ON GROUND"), TAXIING("TAXIING"), TAKEOFF("TAKEOFF"), CLIMBING("CLIMBING"), CRUISING("CRUISING"),
    DESCENDING("DESCENDING"), APPROACHING("APPROACHING"), LANDING("LANDING"), UNKNOWN("UNKNOWN");

    fun colour(p: Palette) = when (this) {
        ON_GROUND, TAXIING, UNKNOWN -> p.grey
        TAKEOFF, CLIMBING -> p.green
        CRUISING -> p.aircraftType
        DESCENDING, APPROACHING -> p.amber
        LANDING -> p.orange
    }
}

/** Estimates one aircraft's phase. A change needs two matching observations in a row. */
class PhaseEstimator {
    var phase = Phase.UNKNOWN; private set
    private var candidate = Phase.UNKNOWN
    private var count = 0
    private var wasOnGround: Boolean? = null

    fun observe(r: Report, airport: Airport?): Phase {
        val estimate = estimate(r, airport, phase)
        // Leaving or touching the ground is reported directly, so there is nothing to wait for.
        val crossed = wasOnGround != null && wasOnGround != r.onGround
        wasOnGround = r.onGround
        if (estimate == phase) { count = 0; candidate = phase; return phase }
        if (estimate == candidate) count++ else { candidate = estimate; count = 1 }
        if (crossed || phase == Phase.UNKNOWN || count >= 2) { phase = estimate; count = 0 }
        return phase
    }

    companion object {
        fun estimate(r: Report, airport: Airport?, previous: Phase): Phase {
            val speed = r.speedKnots
            if (r.onGround) return when {
                speed == null || speed <= 3 -> Phase.ON_GROUND
                speed <= 45 -> Phase.TAXIING
                previous in setOf(Phase.ON_GROUND, Phase.TAXIING, Phase.TAKEOFF) -> Phase.TAKEOFF
                previous in setOf(Phase.APPROACHING, Phase.LANDING, Phase.DESCENDING) -> Phase.LANDING
                else -> Phase.UNKNOWN
            }
            val altitude = r.altitudeFeet ?: return Phase.UNKNOWN
            val distance = airport?.let { Geo.distanceKm(r.position, it.position) } ?: Double.MAX_VALUE
            val height = airport?.elevationFeet?.let { altitude - it } ?: Double.MAX_VALUE
            fun near(km: Double, below: Double) = distance <= km && height < below
            val rate = r.verticalRate ?: return if (altitude >= 28_000) Phase.CRUISING else Phase.UNKNOWN
            if (rate > 300) return if (near(8.0, 1_500.0)) Phase.TAKEOFF else Phase.CLIMBING
            if (rate < -300) return if (near(8.0, 1_000.0)) Phase.LANDING else if (near(40.0, 6_000.0)) Phase.APPROACHING else Phase.DESCENDING
            if (altitude >= 15_000) return Phase.CRUISING
            // Just airborne: the reported rate often lags behind the climb.
            if (near(8.0, 1_500.0) && previous in setOf(Phase.ON_GROUND, Phase.TAXIING, Phase.TAKEOFF)) return Phase.TAKEOFF
            if (near(8.0, 1_000.0) && previous in setOf(Phase.APPROACHING, Phase.LANDING)) return Phase.LANDING
            if (near(25.0, 4_000.0) && previous in setOf(Phase.DESCENDING, Phase.APPROACHING, Phase.LANDING)) return Phase.APPROACHING
            if (previous in setOf(Phase.CLIMBING, Phase.DESCENDING, Phase.APPROACHING)) return previous
            val staysLow = r.category == "A1" || r.category == "A7" || r.category?.startsWith("B") == true
            return if (staysLow && (speed ?: 0.0) > 40) Phase.CRUISING else Phase.UNKNOWN
        }
    }
}

/** Follows aircraft from one update to the next: trails, phases and expiry. */
class Tracker(var trailMs: Long, var staleMs: Long, var removeMs: Long) {
    val aircraft = HashMap<String, Aircraft>()
    private val phases = HashMap<String, PhaseEstimator>()

    fun update(reports: List<Report>, nearest: (Coordinate) -> Airport?) {
        for (new in reports) {
            val old = aircraft[new.hex]
            // The same position reported twice is not a new observation.
            if (old != null && new.time - old.report.time < 1000) continue
            val report = if (new.verticalRate == null && old != null) new.copy(verticalRate = derivedRate(old.report, new)) else new
            val phase = phases.getOrPut(new.hex) { PhaseEstimator() }.observe(report, nearest(report.position))
            aircraft[new.hex] = Aircraft(report, ((old?.trail ?: emptyList()) + TrailPoint(report.position, report.time)).takeLast(12), phase)
        }
    }

    fun expire(now: Long) {
        for ((hex, plane) in aircraft.toList()) {
            if (now - plane.report.time > removeMs) { aircraft.remove(hex); phases.remove(hex); continue }
            val keep = if (isStale(plane, now)) emptyList() else plane.trail.filter { now - it.time <= trailMs }
            if (keep.size != plane.trail.size) aircraft[hex] = plane.copy(trail = keep)
        }
    }

    fun isStale(plane: Aircraft, now: Long) = now - plane.report.time > staleMs

    private fun derivedRate(old: Report, new: Report): Double? {
        val seconds = (new.time - old.time) / 1000.0
        if (seconds !in 5.0..90.0 || old.altitudeFeet == null || new.altitudeFeet == null) return null
        return (new.altitudeFeet - old.altitudeFeet) / seconds * 60
    }
}

/** Picks the aircraft to feature, holds it for a while, then moves on fairly. */
class Selector(var radiusKm: Double, var durationMs: Long, var cycles: Boolean) {
    data class Candidate(val hex: String, val km: Double, val elevation: Double? = null, val approaching: Boolean = false, val altitudeFeet: Double? = null) {
        /** Lower is more relevant. Mostly distance in km, nudged by the other priorities. */
        val score get() = km - (elevation ?: 0.0) / 90 * 1.5 - (if (approaching) 0.5 else 0.0) + min(altitudeFeet ?: 20_000.0, 40_000.0) / 40_000 * 0.5
    }

    var selected: String? = null; private set
    private var since = Long.MIN_VALUE / 2
    private val lastShown = HashMap<String, Long>()
    private var pin: Pair<String, Long>? = null

    fun pin(hex: String, until: Long) { pin = hex to until }
    fun reset() { selected = null; pin = null; lastShown.clear(); since = Long.MIN_VALUE / 2 }

    fun choose(all: List<Candidate>, now: Long): String? {
        pin?.let { (hex, until) ->
            if (now < until && all.any { it.hex == hex }) return if (hex == selected) hex else show(hex, now)
            pin = null; since = Long.MIN_VALUE / 2
        }
        // The current aircraft gets a little extra room, so it can't flicker at the edge.
        val eligible = all.filter { it.km <= if (it.hex == selected) radiusKm * 1.1 else radiusKm }.sortedWith(compareBy({ it.score }, { it.hex }))
        lastShown.entries.removeAll { now - it.value >= 1_800_000 }
        val best = eligible.firstOrNull() ?: run { selected = null; return null }
        val current = eligible.firstOrNull { it.hex == selected } ?: return show(best.hex, now)
        if (now - since < durationMs) {
            val muchCloser = best.hex != current.hex && best.km < current.km * 0.5 && current.km - best.km > 1.5
            val isNew = lastShown[best.hex]?.let { now - it > durationMs * 2 } ?: true
            return if (muchCloser && isNew) show(best.hex, now) else current.hex
        }
        if (!cycles) return show(best.hex, now)
        // Whoever has waited longest goes next.
        val next = eligible.filter { it.score - best.score <= 3.0 && it.hex != current.hex }.minByOrNull { lastShown[it.hex] ?: Long.MIN_VALUE }
        return show(next?.hex ?: best.hex, now)
    }

    private fun show(hex: String, now: Long): String {
        selected?.let { lastShown[it] = now }
        selected = hex; since = now; lastShown[hex] = now
        return hex
    }

    companion object {
        fun candidate(plane: Aircraft, position: Coordinate, observer: Observer): Candidate {
            val r = plane.report; val km = Geo.distanceKm(observer.position, position)
            val angle = (r.gpsAltitudeFeet ?: r.altitudeFeet)?.let { Geo.elevationAngle(km, max(0.0, it * Units.METRES_PER_FOOT - observer.elevationMetres) / 1000) }
            val approaching = r.track != null && (r.speedKnots ?: 0.0) > 20 && Geo.turn(Geo.bearing(position, observer.position), r.track) < 60
            return Candidate(r.hex, km, angle, approaching, r.altitudeFeet)
        }
    }
}
