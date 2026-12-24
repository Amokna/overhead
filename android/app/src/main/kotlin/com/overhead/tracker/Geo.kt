package com.overhead.tracker

import kotlin.math.*

data class Coordinate(val latitude: Double, val longitude: Double)

object Geo {
    private const val EARTH_KM = 6371.0
    private fun rad(d: Double) = d * PI / 180

    fun distanceKm(a: Coordinate, b: Coordinate): Double {
        val p = rad(a.latitude); val q = rad(b.latitude)
        val x = sin((q - p) / 2); val y = sin(rad(b.longitude - a.longitude) / 2)
        return 2 * EARTH_KM * asin(min(1.0, sqrt(x * x + cos(p) * cos(q) * y * y)))
    }

    /** Degrees clockwise from north, 0 to 360. */
    fun bearing(from: Coordinate, to: Coordinate): Double {
        val p = rad(from.latitude); val q = rad(to.latitude); val l = rad(to.longitude - from.longitude)
        return (atan2(sin(l) * cos(q), cos(p) * sin(q) - sin(p) * cos(q) * cos(l)) * 180 / PI + 360) % 360
    }

    fun destination(from: Coordinate, bearing: Double, km: Double): Coordinate {
        val d = km / EARTH_KM; val t = rad(bearing); val p = rad(from.latitude)
        val q = asin(sin(p) * cos(d) + cos(p) * sin(d) * cos(t))
        val l = rad(from.longitude) + atan2(sin(t) * sin(d) * cos(p), cos(d) - sin(p) * sin(q))
        return Coordinate(q * 180 / PI, (l * 180 / PI + 540) % 360 - 180)
    }

    /** Angle between two headings, 0 to 180. */
    fun turn(a: Double, b: Double) = abs((a - b + 540).mod(360.0) - 180)
    fun elevationAngle(km: Double, heightKm: Double) = atan2(heightKm, max(km, 0.001)) * 180 / PI
    fun compassPoint(bearing: Double) = listOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")[(bearing / 45).roundToInt() % 8]
}

object Units {
    const val KM_PER_NM = 1.852
    const val METRES_PER_FOOT = 0.3048

    /** 12500 becomes "12,500", the same in every phone language. */
    fun grouped(value: Double): String {
        val n = value.roundToLong()
        return (if (n < 0) "-" else "") + abs(n).toString().reversed().chunked(3).joinToString(",").reversed()
    }
    fun tenths(value: Double): String { val t = (value * 10).roundToLong(); return "${t / 10}.${t % 10}" }
}
