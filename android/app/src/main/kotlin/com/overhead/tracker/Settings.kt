package com.overhead.tracker

import org.json.JSONObject
import java.util.Calendar
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

data class Observer(val latitude: Double = 43.6777, val longitude: Double = -79.6248, val elevationMetres: Double = 173.0) {
    val position get() = Coordinate(latitude, longitude)
    companion object {
        /** Reads "43.65, -79.38", with a comma or a space between. Null means it is a place name. */
        fun coordinates(text: String): Coordinate? {
            val words = text.split(',', ' ', ';').filter { it.isNotBlank() }; val n = words.mapNotNull { it.toDoubleOrNull() }
            return if (words.size == 2 && n.size == 2 && abs(n[0]) <= 85 && abs(n[1]) <= 180) Coordinate(n[0], n[1]) else null
        }
    }
}

/** Colours as 0xRRGGBB. */
data class Palette(
    val background: Int = 0x081C2C, val strip: Int = 0x102D40, val map: Int = 0x203E46, val header: Int = 0xE6C94C, val lines: Int = 0x365363,
    val primary: Int = 0xF2DC62, val secondary: Int = 0x8AAFC0, val aircraftType: Int = 0x62D9EB, val airline: Int = 0xF2A0AA, val route: Int = 0xD8E99A,
    val registration: Int = 0xFFFFFF, val live: Int = 0x73D8A5, val warning: Int = 0xFF795C, val green: Int = 0x73D8A5, val amber: Int = 0xFFB84D,
    val orange: Int = 0xFF8A4C, val grey: Int = 0xA3B1B8, val headerText: Int = 0x081C2C, val primaryText: Int = 0x081C2C, val warningText: Int = 0x081C2C, val liveOnHeader: Int = 0x0C6B43
) {
    /** Nobody can pick a combination that hides the text, and so the way back. */
    fun readable(): Palette {
        fun r(c: Int) = Colours.readable(c, background)
        val p = copy(primary = r(primary), secondary = r(secondary), aircraftType = r(aircraftType), airline = r(airline), route = r(route), registration = r(registration),
            live = r(live), warning = r(warning), green = r(green), amber = r(amber), orange = r(orange), grey = r(grey))
        val headText = Colours.textOn(p.header, background)
        return p.copy(
            strip = if (min(Colours.contrast(p.secondary, strip), Colours.contrast(p.primary, strip)) < 2.5) background else strip,
            headerText = headText, liveOnHeader = if (Colours.contrast(liveOnHeader, header) >= 2.5) liveOnHeader else headText,
            primaryText = Colours.textOn(p.primary, background), warningText = Colours.textOn(p.warning, background))
    }
}

object Colours {
    fun luminance(c: Int): Double {
        fun ch(s: Int): Double { val v = ((c shr s) and 0xFF) / 255.0; return if (v <= 0.03928) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4) }
        return 0.2126 * ch(16) + 0.7152 * ch(8) + 0.0722 * ch(0)
    }
    /** 1 (the same) to 21 (black on white). */
    fun contrast(a: Int, b: Int): Double { val x = luminance(a); val y = luminance(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    fun isLight(c: Int) = luminance(c) > 0.3

    /** The colour itself when it can be read there, otherwise the same hue made lighter or darker. */
    fun readable(colour: Int, on: Int, minimum: Double = 3.0): Int {
        val target = if (contrast(0xFFFFFF, on) > contrast(0, on)) 255 else 0
        var result = colour; var step = 0
        while (contrast(result, on) < minimum && step < 10) {
            step++
            result = listOf(16, 8, 0).fold(0) { sum, s -> val v = (colour shr s) and 0xFF; sum or ((v + (target - v) * step / 10.0).roundToInt() shl s) }
        }
        return result
    }
    fun textOn(box: Int, preferring: Int) = if (contrast(preferring, box) >= 4.5) preferring else if (contrast(0xFFFFFF, box) > contrast(0, box)) 0xFFFFFF else 0
}

enum class Theme(private val c: IntArray?) {
    CLASSIC(null),
    GREEN(intArrayOf(0x04140A, 0x0B2615, 0x10331E, 0x3FCF6B, 0x1F5A34, 0x7CFF9B, 0x5FA874, 0xB6FFC4, 0x8FE3A6, 0xD2FFD9, 0xE9FFEE)),
    AMBER(intArrayOf(0x160D02, 0x2A1A06, 0x3A270C, 0xFFB000, 0x5C3F14, 0xFFC247, 0xB98A45, 0xFFD98A, 0xFF9E5E, 0xFFE3A6, 0xFFF3DC)),
    ICE(intArrayOf(0x07121C, 0x10263A, 0x1B3A52, 0x7CC7F2, 0x2F5672, 0xD6EFFF, 0x86A9C0, 0x7FD8FF, 0xC3B8FF, 0xA8F0E4, 0xFFFFFF)),
    RED(intArrayOf(0x120303, 0x240808, 0x2E0E0C, 0xB3261E, 0x5A1C18, 0xFF6B5E, 0xB5564E, 0xFF9A8A, 0xFF8370, 0xFFB3A6, 0xFFD2CA)),
    DAYLIGHT(intArrayOf(0xF4F1E6, 0xE4DFCD, 0xD9D4C0, 0x1F4E6B, 0xB9B29C, 0x14303F, 0x55656D, 0x00627A, 0x9C2F47, 0x4C6B00, 0x101010)),
    CHRISTMAS(intArrayOf(0x0A1F14, 0x133222, 0x1D4A30, 0xC62828, 0x35704C, 0xFFD56B, 0xA3CDB0, 0xFFFFFF, 0xFF8F85, 0xB9F6CA, 0xFFFFFF));

    val palette: Palette get() = c?.let { Palette(it[0], it[1], it[2], it[3], it[4], it[5], it[6], it[7], it[8], it[9], it[10]) } ?: Palette()
}

/** The parts of the display whose colour can be picked one by one. */
enum class Part(val title: String, val get: (Palette) -> Int, val set: (Palette, Int) -> Palette) {
    HEADER("TOP BAR", { it.header }, { p, c -> p.copy(header = c) }),
    BACKGROUND("BACKGROUND", { it.background }, { p, c -> p.copy(background = c) }),
    STRIP("BOTTOM BAR AND BUTTONS", { it.strip }, { p, c -> p.copy(strip = c) }),
    MAP("MAP TINT", { it.map }, { p, c -> p.copy(map = c) }),
    LINES("LINES", { it.lines }, { p, c -> p.copy(lines = c) }),
    PRIMARY("CALLSIGN, ALTITUDE, SPEED", { it.primary }, { p, c -> p.copy(primary = c) }),
    TYPE("AIRCRAFT TYPE, OTHER AIRCRAFT", { it.aircraftType }, { p, c -> p.copy(aircraftType = c) }),
    AIRLINE("AIRLINE", { it.airline }, { p, c -> p.copy(airline = c) }),
    REGISTRATION("REGISTRATION", { it.registration }, { p, c -> p.copy(registration = c) }),
    ROUTE("ROUTE", { it.route }, { p, c -> p.copy(route = c) }),
    SECONDARY("SMALL PRINT", { it.secondary }, { p, c -> p.copy(secondary = c) })
}

enum class HeaderSize { FULL, SMALL, OFF }

data class Settings(
    val switchSeconds: Int = 25, val cycles: Boolean = true, val refreshSeconds: Int = 15, val overheadKm: Int = 5, val radarKm: Int = 25,
    val showsPhoto: Boolean = true, val showsRoute: Boolean = true, val showsPhase: Boolean = true, val showsRings: Boolean = true, val showsTrail: Boolean = true,
    val showsGrounded: Boolean = false, val isMetric: Boolean = false, val headerSize: HeaderSize = HeaderSize.FULL, val theme: Theme = Theme.CLASSIC,
    val showsSnow: Boolean = true, val colours: Map<Part, Int> = emptyMap(),
    /** Bells in the background, only with the Christmas look. */
    val playsMusic: Boolean = true
) {
    val wantsMusic get() = theme == Theme.CHRISTMAS && playsMusic
    val radarRadius get() = radarKm.toDouble()
    /** Zoomed in close, the overhead area can be larger than the map. Its aircraft are still needed. */
    val fetchRadius get() = max(radarKm, overheadKm) * 1.2
    /** The next distance the map can show, or null at either end. */
    fun zoomed(closer: Boolean) = if (closer) RADAR_CHOICES.lastOrNull { it < radarKm } else RADAR_CHOICES.firstOrNull { it > radarKm }
    val chosenPalette get() = colours.entries.fold(theme.palette) { p, (part, colour) -> part.set(p, colour and 0xFFFFFF) }
    val palette get() = chosenPalette.readable()

    fun toJson(): String = JSONObject().apply {
        put("switch", switchSeconds); put("cycles", cycles); put("refresh", refreshSeconds); put("overhead", overheadKm); put("radar", radarKm)
        put("photo", showsPhoto); put("route", showsRoute); put("phase", showsPhase); put("rings", showsRings); put("trail", showsTrail); put("ground", showsGrounded)
        put("metric", isMetric); put("header", headerSize.name); put("theme", theme.name); put("snow", showsSnow); put("music", playsMusic)
        put("colours", JSONObject(colours.mapKeys { it.key.name } as Map<*, *>))
    }.toString()

    companion object {
        val RADAR_CHOICES = listOf(5, 10, 25, 50, 100)

        /** Anything missing or unreadable keeps its default. */
        fun fromJson(text: String?): Settings {
            val o = runCatching { JSONObject(text!!) }.getOrNull() ?: return Settings(); val d = Settings()
            val own = o.optJSONObject("colours")
            return Settings(
                o.optInt("switch", d.switchSeconds).coerceIn(5, 600), o.optBoolean("cycles", d.cycles), o.optInt("refresh", d.refreshSeconds).coerceIn(10, 600),
                o.optInt("overhead", d.overheadKm).coerceIn(1, 100), o.optInt("radar", d.radarKm).coerceIn(5, 200), o.optBoolean("photo", true), o.optBoolean("route", true),
                o.optBoolean("phase", true), o.optBoolean("rings", true), o.optBoolean("trail", true), o.optBoolean("ground", false), o.optBoolean("metric", false),
                HeaderSize.entries.firstOrNull { it.name == o.optString("header") } ?: d.headerSize, Theme.entries.firstOrNull { it.name == o.optString("theme") } ?: d.theme,
                o.optBoolean("snow", true), Part.entries.mapNotNull { p -> own?.takeIf { it.has(p.name) }?.let { p to it.optInt(p.name) } }.toMap(), o.optBoolean("music", true))
        }
    }
}

/** A line for the clock screen in the weeks before Christmas. */
fun christmasCountdown(today: Calendar): String? {
    fun noon(c: Calendar) = (c.clone() as Calendar).apply { set(Calendar.HOUR_OF_DAY, 12); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }
    val christmas = noon(today).apply { set(Calendar.MONTH, Calendar.DECEMBER); set(Calendar.DAY_OF_MONTH, 25) }
    return when (val days = ((christmas.timeInMillis - noon(today).timeInMillis) / 86_400_000.0).roundToInt()) {
        0 -> "MERRY CHRISTMAS"; 1 -> "1 SLEEP LEFT"; in 2..30 -> "$days SLEEPS LEFT"; else -> null
    }
}
