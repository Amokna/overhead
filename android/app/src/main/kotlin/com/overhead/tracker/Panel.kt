package com.overhead.tracker

import kotlin.math.abs

data class AircraftPanel(
    val callsign: String, val airline: String, val typeCode: String, val model: String, val page: String?, val registration: String,
    val route: String?, val cities: String, val isRoutePending: Boolean, val phase: Phase, val altitude: String, val altitudeUnit: String,
    val verticalRate: String, val speed: String, val speedUnit: String, val distance: String
)

sealed interface Panel {
    data object Connecting : Panel
    data object NoData : Panel
    data class Idle(val inRange: Int, val closest: String?) : Panel
    data class Plane(val content: AircraftPanel) : Panel
}

object PanelWriter {
    fun write(plane: Aircraft, details: Details, routes: RouteSources?, pending: Boolean, at: Coordinate, observer: Coordinate, metric: Boolean): AircraftPanel {
        val r = plane.report
        val leg = routes?.let { Leg.best(it, r.position, plane.phase, r.track) }
        val isAirline = r.callsign?.let { RouteService.hasRoute(it) } ?: false
        val airline = details.airline ?: routes?.flatten()?.firstNotNullOfOrNull { it.airline } ?: if (r.isMilitary) "MILITARY" else if (isAirline) "AIRLINE UNKNOWN" else "PRIVATE / OTHER"
        return AircraftPanel(
            plane.name, airline, r.typeCode ?: "UNKNOWN", details.model ?: "MODEL UNKNOWN", details.page, r.registration ?: "UNKNOWN",
            leg?.let { "${it.origin.code} → ${it.destination.code}" }, leg?.let { "${it.origin.city} → ${it.destination.city}" } ?: "", pending && leg == null, plane.phase,
            if (r.onGround) "GROUND" else r.altitudeFeet?.let { Units.grouped(if (metric) it * Units.METRES_PER_FOOT else it) } ?: "---",
            if (r.onGround || r.altitudeFeet == null) "" else if (metric) "M" else "FT", rate(r),
            r.speedKnots?.let { Units.grouped(if (metric) it * Units.KM_PER_NM else it) } ?: "---", if (r.speedKnots == null) "" else if (metric) "KM/H" else "KT",
            "${Units.tenths(Geo.distanceKm(observer, at))} KM ${Geo.compassPoint(Geo.bearing(observer, at))}")
    }

    private fun rate(r: Report): String {
        if (r.onGround) return ""
        val v = r.verticalRate ?: return "RATE UNKNOWN"
        return if (abs(v) < 100) "→ LEVEL" else (if (v > 0) "↑ +" else "↓ -") + Units.grouped(abs(v)) + " FPM"
    }

    fun age(ms: Long): String { val s = (ms / 1000).coerceAtLeast(0); return if (s < 3600) String.format(java.util.Locale.US, "%02d:%02d", s / 60, s % 60) else "${s / 3600}H ${s % 3600 / 60}M" }
}

/** The proportions of the screen, in units of the smallest supported phone (568 by 320). */
data class ScreenLayout(val landscape: Boolean, val header: Float, val mapWidth: Float, val mapHeight: Float, val infoWidth: Float, val infoHeight: Float, val footer: Float) {
    companion object {
        /** 1 on a 4 inch phone, 1.2 or so on current phones, about 2 on a tablet. */
        fun scale(w: Float, h: Float) = (if (w > h) minOf(w / 568, h / 320) else minOf(w / 320, h / 568)).coerceIn(0.6f, 4f)

        fun of(w: Float, h: Float, size: HeaderSize): ScreenLayout = if (w > h) {
            val header = when (size) { HeaderSize.FULL -> 26f; HeaderSize.SMALL -> 16f; HeaderSize.OFF -> 0f }
            val middle = h - header - 22; val map = w * 0.45f
            ScreenLayout(true, header, map, middle, w - map, middle, 22f)
        } else {
            val header = when (size) { HeaderSize.FULL -> 40f; HeaderSize.SMALL -> 22f; HeaderSize.OFF -> 0f }
            val map = h * 0.48f
            ScreenLayout(false, header, w, map, w, h - header - 28 - map, 28f)
        }

        /** Heights of the rows: name, type, route, phase, numbers. A hidden row's space is shared out. */
        fun rows(height: Float, route: Boolean, phase: Boolean): List<Float> {
            val shares = listOf(70f, 47f, if (route) 55f else 0f, if (phase) 32f else 0f, 68f); val total = shares.sum()
            return shares.map { it / total * height }
        }
        /** The font is 7 units wide on an 11 unit grid, so text width is simple arithmetic. */
        fun textWidth(text: String, size: Float) = text.length * size * 7 / 11
    }
}
