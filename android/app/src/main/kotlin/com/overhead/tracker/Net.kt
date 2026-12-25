package com.overhead.tracker

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import javax.net.ssl.SSLException
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

class Reply(val status: Int, val body: ByteArray, val retryAfter: String? = null) { val text get() = String(body) }

/** The only door to the network, so tests can stand in for it. */
fun interface Http { suspend fun get(url: String): Reply }

object WebHttp : Http {
    override suspend fun get(url: String): Reply = withContext(Dispatchers.IO) {
        val c = URL(url).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 10_000; c.readTimeout = 10_000; c.useCaches = false
            c.setRequestProperty("User-Agent", "OverheadTracker/1.5 Android (https://github.com/Amokna/overhead)")
            val status = c.responseCode
            Reply(status, (if (status < 400) c.inputStream else c.errorStream)?.use { it.readBytes() } ?: ByteArray(0), c.getHeaderField("Retry-After"))
        } finally { c.disconnect() }
    }
}

class FetchError(val explanation: String, val retryAfterMs: Long? = null, val isRateLimit: Boolean = false) : Exception(explanation) {
    companion object {
        fun from(reply: Reply, now: Long) = if (reply.status == 429) FetchError("ASKED TO SLOW DOWN", retryAfter(reply.retryAfter, now), true) else FetchError("SERVER ERROR ${reply.status}")
        fun explain(e: Throwable?) = when (e) { is FetchError -> e.explanation; is SSLException -> "CERTIFICATE REFUSED"; is org.json.JSONException, is IllegalArgumentException -> "UNREADABLE ANSWER"; else -> "NO CONNECTION" }

        /** Retry-After is either a number of seconds or an HTTP date. */
        fun retryAfter(value: String?, now: Long): Long? {
            val text = value?.trim()?.takeIf { it.isNotEmpty() } ?: return null
            text.toLongOrNull()?.let { return it.coerceIn(0, 86_400) * 1000 }
            val format = SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss zzz", Locale.US).apply { timeZone = TimeZone.getTimeZone("GMT") }
            return runCatching { format.parse(text) }.getOrNull()?.let { (it.time - now).coerceIn(0, 86_400_000) }
        }
    }
}

/** adsb.fi: 1 request a second allowed, personal use, credit required. */
class PositionService(private val http: Http) {
    val name = "ADSB.FI"
    // Two decimals is about a kilometre: enough for the search, without sending your address.
    fun url(at: Coordinate, km: Double) = String.format(Locale.US, "https://opendata.adsb.fi/api/v3/lat/%.2f/lon/%.2f/dist/%d", at.latitude, at.longitude, min(250, kotlin.math.ceil((km + 1) / Units.KM_PER_NM).toInt()))

    suspend fun near(at: Coordinate, km: Double): List<Report> {
        val reply = http.get(url(at, km)); val now = System.currentTimeMillis()
        if (reply.status != 200) throw FetchError.from(reply, now)
        return ReportReader.read(reply.text, now)
    }
}

/** Decides when to ask for data next: steady when things work, backing off when they don't. */
class RefreshPolicy(var intervalMs: Long, private val maximumMs: Long = 300_000) {
    private var failures = 0
    fun succeeded(): Long { failures = 0; return intervalMs }
    fun failed(e: Throwable?): Long {
        failures++
        val backoff = min(max(maximumMs, intervalMs), (intervalMs * 2.0.pow(min(failures - 1, 10))).toLong())
        // Being told to slow down always wins, even past our own maximum.
        return if (e is FetchError && e.isRateLimit) max(backoff, e.retryAfterMs ?: (intervalMs * 4)) else backoff
    }
}

enum class Link {
    CONNECTING, LIVE, DELAYED, OFFLINE;
    companion object {
        fun evaluate(now: Long, lastSuccess: Long?, started: Long, intervalMs: Long, networkUp: Boolean, offlineAfterMs: Long): Link {
            if (!networkUp) return OFFLINE
            val age = now - (lastSuccess ?: started)
            return when { age > max(offlineAfterMs, intervalMs * 2) -> OFFLINE; lastSuccess == null -> CONNECTING; age > intervalMs * 1.7 -> DELAYED; else -> LIVE }
        }
    }
}
