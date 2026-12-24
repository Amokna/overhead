package com.overhead.tracker

import org.json.JSONObject
import java.nio.ByteBuffer

data class Stop(val code: String, val city: String, val position: Coordinate)

data class Leg(val origin: Stop, val destination: Stop, val airline: String? = null) {
    /** Routes are looked up by flight number, so an old one can turn up. Reject what doesn't fit the aircraft. */
    fun isPlausible(at: Coordinate, phase: Phase = Phase.UNKNOWN, track: Double? = null): Boolean {
        val from = Geo.distanceKm(origin.position, at); val to = Geo.distanceKm(at, destination.position)
        if (phase in setOf(Phase.APPROACHING, Phase.LANDING) && to > 80) return false
        if (phase == Phase.TAKEOFF && from > 80) return false
        if (track != null && phase == Phase.CRUISING && from > 150 && to > 150 && Geo.turn(Geo.bearing(at, destination.position), track) > 100) return false
        return from + to <= Geo.distanceKm(origin.position, destination.position) * 1.3 + 150
    }

    private fun misfit(at: Coordinate, track: Double?): Double {
        val detour = Geo.distanceKm(origin.position, at) + Geo.distanceKm(at, destination.position) - Geo.distanceKm(origin.position, destination.position)
        return detour + (track?.let { Geo.turn(Geo.bearing(at, destination.position), it) } ?: 0.0)
    }

    companion object {
        /** Sources come best first. Returns the leg being flown by the first source that makes sense. */
        fun best(sources: List<List<Leg>>, at: Coordinate, phase: Phase, track: Double?): Leg? =
            sources.firstNotNullOfOrNull { legs -> legs.filter { it.isPlausible(at, phase, track) }.minByOrNull { it.misfit(at, track) } }

        fun through(stops: List<Stop?>, airline: String? = null) =
            stops.zipWithNext().mapNotNull { (a, b) -> if (a == null || b == null || a.code == b.code) null else Leg(a, b, airline) }
    }
}

/** The route list built into the app: one line per flight number, in alphabetical order, searched in place. */
class BundledRoutes(private val data: ByteBuffer) {
    fun airports(callsign: String): List<String>? {
        val wanted = callsign.toByteArray(); var low = 0; var high = data.limit()
        while (low < high) {
            var start = (low + high) ushr 1
            while (start > low && data.get(start - 1) != NEWLINE) start--
            var comma = start
            while (comma < high && data.get(comma) != COMMA) comma++
            var end = comma
            while (end < data.limit() && data.get(end) != NEWLINE) end++
            val order = compare(start, comma, wanted)
            if (order == 0) return String(ByteArray((end - comma - 1).coerceAtLeast(0)) { data.get(comma + 1 + it) }).split("-")
            if (order < 0) low = end + 1 else high = start
        }
        return null
    }

    private fun compare(start: Int, end: Int, wanted: ByteArray): Int {
        for (i in 0 until minOf(end - start, wanted.size)) { val d = data.get(start + i).compareTo(wanted[i]); if (d != 0) return d }
        return (end - start) - wanted.size
    }

    private companion object { const val NEWLINE = '\n'.code.toByte(); const val COMMA = ','.code.toByte() }
}

/** What is known about a flight's route: legs from each source, or an empty list when no source has it. */
typealias RouteSources = List<List<Leg>>

/** Checks routes online for the aircraft on show, and remembers the answers in memory. */
class RouteService(private val http: Http) {
    private class Entry(val answer: RouteSources?, val expires: Long)
    private val cache = HashMap<String, Entry>()
    var status = "NOT USED YET"; private set

    /** Null means "couldn't find out", for example because the network is down. */
    suspend fun ask(callsign: String, now: Long): RouteSources? {
        synchronized(cache) { cache[callsign]?.let { if (it.expires > now) return it.answer } }
        val replies = listOf(
            "https://vrs-standing-data.adsb.lol/routes/${callsign.take(2)}/$callsign.json" to ::readStandingData,
            "https://api.adsbdb.com/v0/callsign/$callsign" to ::readAdsbdb
        ).map { (url, read) ->
            runCatching {
                val reply = http.get(url)
                when (reply.status) {
                    200 -> read(reply.text)
                    404 -> emptyList()
                    else -> throw FetchError.from(reply, now)
                }
            }
        }
        val found = replies.mapNotNull { it.getOrNull() }
        status = if (found.isNotEmpty()) "OK" else FetchError.explain(replies[0].exceptionOrNull())
        val legs = found.filter { it.isNotEmpty() }
        val answer = if (found.isEmpty()) null else legs
        val life = when { legs.isNotEmpty() -> 12 * 3_600_000L; answer != null -> 3 * 3_600_000L; else -> 120_000L }
        synchronized(cache) { if (cache.size > 400) cache.clear(); cache[callsign] = Entry(answer, now + life) }
        return answer
    }

    companion object {
        private val PATTERN = Regex("^[A-Z]{3}[0-9][0-9A-Z]{0,4}$")
        /** Airline callsigns look like ACA103. Registrations have no published route, so don't ask. */
        fun hasRoute(callsign: String) = PATTERN.matches(callsign)

        private fun stop(o: JSONObject, codes: List<String>, names: List<String>, lat: String, lon: String): Stop? {
            fun first(keys: List<String>) = keys.firstNotNullOfOrNull { k -> (o.opt(k) as? String)?.takeIf { it.isNotEmpty() } }
            val code = first(codes) ?: return null
            return Stop(code.uppercase(), (first(names) ?: code).uppercase(), Coordinate(o.getDouble(lat), o.getDouble(lon)))
        }

        fun readStandingData(text: String): List<Leg> {
            val list = JSONObject(text).getJSONArray("_airports")
            return Leg.through((0 until list.length()).map { stop(list.getJSONObject(it), listOf("iata", "icao"), listOf("location", "name"), "lat", "lon") })
        }

        fun readAdsbdb(text: String): List<Leg> {
            val flight = JSONObject(text).getJSONObject("response").getJSONObject("flightroute")
            val stops = listOf("origin", "destination").map { stop(flight.getJSONObject(it), listOf("iata_code", "icao_code"), listOf("municipality", "name"), "latitude", "longitude") }
            return Leg.through(stops, flight.optJSONObject("airline")?.optString("name")?.uppercase())
        }
    }
}
