package com.overhead.tracker

import android.graphics.*
import androidx.compose.runtime.mutableStateMapOf
import kotlinx.coroutines.*
import org.json.JSONObject
import java.io.File
import java.net.URLEncoder
import kotlin.math.*

/** One freely licensed photo for each kind of aircraft, from Wikipedia. Downloaded once, then kept. */
class PhotoService(private val folder: File, private val http: Http, private val scope: CoroutineScope) {
    class Picture(val image: Bitmap, val credit: String)
    val pictures = mutableStateMapOf<String, Picture>()
    private val busy = HashSet<String>()
    private val retryAfter = HashMap<String, Long>()

    /** Safe to call often: it does nothing when the photo is here, on its way, or recently failed. */
    fun load(page: String?) {
        if (page == null || page in pictures || page in busy || (retryAfter[page] ?: 0) > System.currentTimeMillis()) return
        busy += page
        scope.launch {
            val result = runCatching { withContext(Dispatchers.IO) { fromDisk(page) ?: fromWikipedia(page) } }
            busy -= page
            val picture = result.getOrNull()
            if (picture != null) { if (pictures.size >= 16) pictures.clear(); pictures[page] = picture }
            else retryAfter[page] = System.currentTimeMillis() + if (result.isSuccess) 86_400_000 else 600_000
        }
    }

    private fun files(page: String) = page.map { if (it.isLetterOrDigit()) it else '-' }.joinToString("").let { File(folder, "$it.jpg") to File(folder, "$it.txt") }

    private fun fromDisk(page: String): Picture? {
        val (image, note) = files(page)
        if (!image.exists() || !note.exists()) return null
        return BitmapFactory.decodeFile(image.path)?.let { Picture(it, note.readText()) }
    }

    private suspend fun fromWikipedia(page: String): Picture? {
        val file = fileName(ask("prop=pageimages&piprop=name&pilicense=free&redirects=1&titles=", page)) ?: return null
        // Without a licence and a name to credit, the photo isn't used.
        val (url, credit) = photo(ask("prop=imageinfo&iiprop=url%7Cextmetadata&iiurlwidth=500&iiextmetadatafilter=Artist%7CLicenseShortName&titles=", "File:$file")) ?: return null
        val reply = http.get(url)
        if (reply.status != 200) throw FetchError.from(reply, 0)
        val image = BitmapFactory.decodeByteArray(reply.body, 0, reply.body.size) ?: return null
        folder.mkdirs(); val (imageFile, note) = files(page)
        imageFile.writeBytes(reply.body); note.writeText(credit)
        return Picture(image, credit)
    }

    private suspend fun ask(query: String, title: String): String {
        val reply = http.get("https://en.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&$query${URLEncoder.encode(title, "UTF-8")}")
        if (reply.status != 200) throw FetchError.from(reply, 0)
        return reply.text
    }

    companion object {
        private fun firstPage(text: String) = JSONObject(text).optJSONObject("query")?.optJSONArray("pages")?.optJSONObject(0)
        fun fileName(text: String): String? = firstPage(text)?.optString("pageimage")?.ifEmpty { null }

        fun photo(text: String): Pair<String, String>? {
            val info = firstPage(text)?.optJSONArray("imageinfo")?.optJSONObject(0) ?: return null
            fun detail(key: String) = info.optJSONObject("extmetadata")?.optJSONObject(key)?.optString("value")?.let(::plain)?.ifEmpty { null }
            val url = info.optString("thumburl").takeIf { it.startsWith("https://") } ?: return null
            return url to "${detail("Artist")?.take(80) ?: "UNKNOWN AUTHOR"}, ${detail("LicenseShortName") ?: return null}"
        }

        /** Credits arrive as HTML; keep only the words. */
        fun plain(html: String): String {
            var t = html.replace(Regex("<[^>]+>"), " ")
            for ((code, c) in listOf("&quot;" to "\"", "&#039;" to "'", "&#39;" to "'", "&nbsp;" to " ", "&lt;" to "<", "&gt;" to ">", "&amp;" to "&")) t = t.replace(code, c)
            return t.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        }
    }
}

/** Turns places into pixels on a map that is fixed on the observer, north up. */
class Projection(private val centre: Coordinate, pixelsPerKm: Double, val width: Int, val height: Int) {
    /** The width of the whole world at this scale. */
    val world = pixelsPerKm * 40075.017 * cos(Math.toRadians(centre.latitude))
    val left = x(centre.longitude) * world - width / 2.0
    val top = y(centre.latitude) * world - height / 2.0
    fun place(c: Coordinate): Pair<Float, Float> {
        var dx = x(c.longitude) - x(centre.longitude)
        if (dx > 0.5) dx -= 1 else if (dx < -0.5) dx += 1
        return (dx * world + width / 2.0).toFloat() to (y(c.latitude) * world - top).toFloat()
    }
    private fun x(lon: Double) = (lon + 180) / 360
    private fun y(lat: Double) = (1 - asinh(tan(Math.toRadians(lat))) / PI) / 2
}

/** OpenStreetMap background. The map never moves, so a handful of tiles is fetched once and kept for a month. */
class TileSource(private val folder: File, private val http: Http) {
    /** Calls back with a better picture each time a tile arrives. False when some are still missing. */
    suspend fun draw(p: Projection, unit: Float, update: (Bitmap) -> Unit): Boolean = withContext(Dispatchers.IO) {
        // Tiles are enlarged on sharp screens, so that place names come out large enough to read.
        val zoom = log2(p.world / 256 / max(1.2, unit * 0.65)).roundToInt().coerceIn(1, 16); val count = 1 shl zoom; val size = p.world / count
        val picture = Bitmap.createBitmap(max(1, p.width), max(1, p.height), Bitmap.Config.ARGB_8888); val canvas = Canvas(picture)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG); var complete = true
        for (ty in floor(p.top / size).toInt()..floor((p.top + p.height) / size).toInt()) for (tx in floor(p.left / size).toInt()..floor((p.left + p.width) / size).toInt()) {
            ensureActive()
            if (ty !in 0 until count) continue
            val tile = runCatching { tile(zoom, tx.mod(count), ty) }.getOrNull()
            if (tile == null) { complete = false; continue }
            val x = (tx * size - p.left).toFloat(); val y = (ty * size - p.top).toFloat()
            canvas.drawBitmap(tile, null, RectF(x, y, x + size.toFloat() + 0.5f, y + size.toFloat() + 0.5f), paint)
            val copy = picture.copy(Bitmap.Config.ARGB_8888, false)
            withContext(Dispatchers.Main) { update(copy) }
        }
        complete
    }

    private suspend fun tile(z: Int, x: Int, y: Int): Bitmap? {
        val file = File(folder, "$z-$x-$y.png"); val fresh = file.exists() && System.currentTimeMillis() - file.lastModified() < 30L * 86_400_000
        if (!fresh) {
            val reply = runCatching { http.get("https://tile.openstreetmap.org/$z/$x/$y.png") }.getOrNull()
            if (reply?.status == 200) { folder.mkdirs(); file.writeBytes(reply.body) }
        }
        return if (file.exists()) BitmapFactory.decodeFile(file.path) else null
    }
}

/** Aircraft outlines facing north, centred on zero. Only the right half is listed; the left is a mirror. */
object Silhouettes {
    private fun mirrored(vararg half: Float): Path {
        val points = half.toList().chunked(2)
        return Path().apply {
            points.forEachIndexed { i, (x, y) -> if (i == 0) moveTo(x, y) else lineTo(x, y) }
            points.asReversed().forEach { (x, y) -> lineTo(-x, y) }
            close()
        }
    }

    private val all = mapOf(
        Shape.AIRLINER to mirrored(0f, -10f, 1.3f, -8.5f, 1.5f, -7f, 1.5f, -2.5f, 10f, 3f, 10f, 5f, 1.5f, 2.5f, 1.5f, 6.5f, 4f, 8.5f, 4f, 10f, 0f, 9f),
        Shape.CARGO to mirrored(0f, -10f, 1.9f, -8.7f, 2.2f, -7f, 2.2f, -3f, 10f, 2f, 10f, 5f, 2.2f, 3f, 2.2f, 6f, 5f, 8.5f, 5f, 10.5f, 0f, 9.5f),
        Shape.REGIONAL to mirrored(0f, -9f, 1f, -8f, 1.2f, -6.5f, 1.2f, -1.5f, 8f, 2f, 8f, 3.8f, 1.2f, 2f, 1.2f, 6.5f, 4f, 6.5f, 4f, 8.5f, 0f, 8.5f),
        Shape.LIGHT to mirrored(0f, -7f, 1.3f, -5f, 1.3f, -3.5f, 9f, -3.5f, 9f, -0.8f, 1.3f, 0f, 0.8f, 5f, 3.5f, 5f, 3.5f, 7f, 0f, 7f),
        Shape.GENERIC to mirrored(0f, -9f, 7f, 8f, 0f, 4f),
        Shape.HELICOPTER to mirrored(0f, -5f, 2.2f, -3f, 2.2f, 1f, 0.9f, 3f, 0.9f, 8f, 3f, 8f, 3f, 9.5f, 0f, 9.5f).apply {
            for (angle in listOf(45f, 135f)) addPath(Path().apply { addRect(-10f, -0.6f, 10f, 0.6f, Path.Direction.CW); transform(Matrix().apply { setRotate(angle); postTranslate(0f, -1f) }) })
        })

    fun of(shape: Shape) = all.getValue(shape)
}
