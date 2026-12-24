package com.overhead.tracker

import org.json.JSONArray
import org.json.JSONObject

data class Airport(val iata: String, val icao: String, val name: String, val city: String, val position: Coordinate, val elevationFeet: Double?, val isSmall: Boolean) {
    val code get() = iata.ifEmpty { icao }
}

enum class Shape { AIRLINER, REGIONAL, LIGHT, HELICOPTER, CARGO, GENERIC }

/** What is known about a kind of aircraft. Sizes are in feet and pounds, as the FAA lists them. */
class TypeInfo(o: JSONObject) {
    val name: String = o.getString("name")
    val shape = runCatching { Shape.valueOf(o.getString("shape").uppercase()) }.getOrDefault(Shape.GENERIC)
    val page: String? = o.optString("page").ifEmpty { null }
    val kind = when (shape) { Shape.AIRLINER -> "LARGE AIRCRAFT"; Shape.REGIONAL -> "REGIONAL / BUSINESS"; Shape.LIGHT -> "SMALL AIRCRAFT"; Shape.HELICOPTER -> "HELICOPTER"; else -> "AIRCRAFT" }
    /** Label and value pairs, leaving out anything unknown. */
    val facts: List<Pair<String, String>>

    init {
        fun size(key: String) = o.optDouble(key).takeIf { it > 0 }?.let { "${Units.tenths(it * Units.METRES_PER_FOOT)} M / ${Units.grouped(it)} FT" }
        val engine = o.optString("engine").ifEmpty { null }; val engines = o.optInt("engines")
        facts = listOf(
            "WINGSPAN" to size("span"), "ROTOR" to size("rotor"), "LENGTH" to size("length"), "HEIGHT" to size("height"),
            "MAX TAKEOFF WEIGHT" to o.optDouble("mtow").takeIf { it > 0 }?.let { "${Units.grouped(it * 0.45359237)} KG" },
            "ENGINES" to engine?.let { if (engines > 0) "$engines × $it" else it }, "WAKE CATEGORY" to o.optString("wake").ifEmpty { null }
        ).mapNotNull { (label, value) -> value?.let { label to it } }
    }
}

data class Details(val model: String?, val airline: String?, val shape: Shape, val page: String?)

/** Names for aircraft types, airlines and airports, from the files bundled with the app. */
class Metadata(types: String, airlines: String, airports: String, private val routes: BundledRoutes?) {
    val types: Map<String, TypeInfo> = JSONObject(types).let { o -> o.keys().asSequence().associateWith { TypeInfo(o.getJSONObject(it)) } }
    private val airlines: Map<String, String> = JSONObject(airlines).let { o -> o.keys().asSequence().associateWith { o.getString(it) } }
    private val airports: Map<String, Airport>
    val hasRoutes get() = routes != null

    init {
        val list = JSONArray(airports)
        this.airports = (0 until list.length()).associate { i ->
            val a = list.getJSONArray(i)
            a.getString(1) to Airport(a.getString(0), a.getString(1), a.getString(2), a.getString(3), Coordinate(a.getDouble(4), a.getDouble(5)), if (a.isNull(6)) null else a.getDouble(6), a.length() > 7)
        }
    }

    fun nearby(centre: Coordinate, km: Double = 120.0) = airports.values.filter { !it.isSmall && Geo.distanceKm(it.position, centre) <= km }

    fun builtInRoute(callsign: String): List<Leg>? = routes?.airports(callsign)?.let { codes ->
        Leg.through(codes.map { code -> airports[code]?.let { Stop(it.code, it.city.ifEmpty { it.name }.uppercase(), it.position) } })
    }?.ifEmpty { null }

    fun details(r: Report): Details {
        val info = r.typeCode?.let { types[it] }
        val prefix = r.callsign?.takeIf { RouteService.hasRoute(it) }?.take(3)
        val shape = when {
            prefix in CARGO && r.category != "A1" -> Shape.CARGO
            info != null -> info.shape
            else -> when (r.category) { "A7" -> Shape.HELICOPTER; "A1", "B1", "B4" -> Shape.LIGHT; "A2" -> Shape.REGIONAL; "A3", "A4", "A5" -> Shape.AIRLINER; else -> Shape.GENERIC }
        }
        return Details(info?.name ?: r.typeDescription, prefix?.let { airlines[it] }, shape, info?.page)
    }

    private companion object { val CARGO = setOf("FDX", "UPS", "CJT", "GTI", "CLX", "BOX", "GEC", "CKS", "ABX", "ATN", "MPH", "PAC", "DHK", "BCS", "MAL", "TAY", "NCB", "SOO") }
}
