package com.overhead.tracker

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Looper
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.snapshots.Snapshot
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.TimeUnit

/** Runs the real app against a made-up feed and saves what it draws to android/pictures. */
@RunWith(RobolectricTestRunner::class)
class ScreenTest {
    private val home = Coordinate(43.6777, -79.6248)
    private var online = true
    private fun plane(hex: String, call: String, reg: String, type: String, bearing: Double, km: Double, alt: Int, rate: Int, track: Int, speed: Int): String {
        val p = Geo.destination(home, bearing, km)
        return """{"hex":"$hex","flight":"$call","r":"$reg","t":"$type","lat":${p.latitude},"lon":${p.longitude},"alt_baro":$alt,"gs":$speed,"track":$track,"baro_rate":$rate,"seen_pos":0.5}"""
    }
    private val feed = listOf(plane("c1", "ACA100", "C-FVND", "B789", 60.0, 3.0, 2400, -850, 240, 160), plane("c2", "WJA665", "C-GWSV", "B738", 300.0, 12.0, 9200, 1800, 290, 290),
        plane("c3", "CGABC", "C-GABC", "C172", 170.0, 15.0, 2400, 0, 80, 95), plane("c4", "FDX1201", "N620FE", "MD11", 220.0, 19.0, 11000, -1200, 40, 310)).joinToString(",", "{\"ac\":[", "]}")
    /** A stand-in picture in the colours of the real map. */
    private val tile = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888).let { b ->
        val c = Canvas(b); val p = Paint(Paint.ANTI_ALIAS_FLAG); c.drawColor(0xFFF2EFE9.toInt())
        p.color = 0xFFAAD3DF.toInt(); c.drawRect(150f, 180f, 256f, 256f, p); p.color = 0xFFC8FACC.toInt(); c.drawRect(20f, 30f, 80f, 90f, p)
        p.color = 0xFFE892A2.toInt(); p.strokeWidth = 4f; c.drawLine(0f, 120f, 256f, 140f, p); p.color = 0xFF333333.toInt(); p.textSize = 13f; c.drawText("Mississauga", 90f, 70f, p)
        ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }
    private val http = Http { url -> if (!online) throw java.io.IOException() else when {
        "adsb.fi" in url -> Reply(200, feed.toByteArray()); "openstreetmap" in url -> Reply(200, tile)
        "wikipedia" in url && "pageimages" in url -> Reply(200, """{"query":{"pages":[{"pageimage":"X.jpg"}]}}""".toByteArray())
        "wikipedia" in url -> Reply(200, """{"query":{"pages":[{"imageinfo":[{"thumburl":"https://upload/x.jpg","extmetadata":{"Artist":{"value":"TEST"},"LicenseShortName":{"value":"CC0"}}}]}]}}""".toByteArray())
        "upload" in url -> Reply(200, tile); else -> Reply(404, ByteArray(0)) } }

    private lateinit var activity: Activity
    private fun pass(ms: Long) { repeat((ms / 100).toInt()) { Thread.sleep(3); Snapshot.sendApplyNotifications(); shadowOf(Looper.getMainLooper()).idleFor(100, TimeUnit.MILLISECONDS) } }

    private fun open(size: String, dpi: Int = 320, setup: (OverheadModel) -> Unit = {}): OverheadModel {
        val (w, h) = size.split('x').map { it.toInt() }
        RuntimeEnvironment.setQualifiers("w${w}dp-h${h}dp-${if (w > h) "land" else "port"}-${dpi}dpi")
        val model = OverheadModel(RuntimeEnvironment.getApplication(), http); setup(model)
        val controller = Robolectric.buildActivity(ComponentActivity::class.java).setup(); activity = controller.get()
        (activity as ComponentActivity).setContent { OverheadScreen(model) }
        model.start()
        for (i in 0 until 60) { pass(500); if (model.metadata != null && model.panel != Panel.Connecting) break }
        pass(3000)
        return model
    }

    private fun save(name: String) {
        val view = activity.window.decorView; pass(500)
        val b = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888); view.draw(Canvas(b))
        val folder = File(System.getProperty("pictures")!!).apply { mkdirs() }
        File(folder, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun smallPhone() { val m = open("568x320"); val c = (m.panel as Panel.Plane).content; assertEquals("ACA100", c.callsign); assertEquals("YVR → YYZ", c.route); save("small"); m.stop() }
    private fun phoneSideways() { val m = open("840x360", 420); save("phone"); m.change { it.copy(headerSize = HeaderSize.OFF) }; save("phone-off"); m.stop() }
    private fun phoneUpright() { val m = open("360x800", 420); save("upright"); m.stop() }
    private fun tallUprightChristmas() { val m = open("412x915", 420) { it.change { s -> s.copy(theme = Theme.CHRISTMAS) } }; save("christmas-upright"); m.stop() }
    private fun tabletChristmas() { val m = open("1280x800", 240) { it.change { s -> s.copy(theme = Theme.CHRISTMAS) } }; save("christmas-tablet"); m.stop() }
    private fun squareFoldable() { val m = open("673x841"); save("foldable"); m.change { it.copy(theme = Theme.DAYLIGHT, headerSize = HeaderSize.SMALL) }; save("daylight"); m.stop() }
    private fun tinyPhone() { val m = open("320x480", 240); save("tiny"); m.stop() }
    private fun clocks() {
        val m = open("740x360", 420) { it.change { s -> s.copy(theme = Theme.CHRISTMAS) } }
        m.change { it.copy(overheadKm = 1) }; pass(1500); assertTrue(m.panel is Panel.Idle); save("christmas-clock"); m.stop()
        online = false; val n = open("360x740", 320); assertTrue(n.panel is Panel.Connecting || n.panel is Panel.NoData); save("no-data"); n.stop()
    }
    private fun pages() {
        val m = open("740x360", 420)
        for ((name, page) in listOf("help" to Page.Help, "settings" to Page.Settings, "location" to Page.Location, "colours" to Page.Colours, "pick" to Page.PickColour(Part.HEADER), "type" to Page.Type("B789", "BOEING 787-9"))) { m.page = page; save("page-$name") }
        m.stop()
    }
    private fun movingClearsOldAircraft() { val m = open("740x360"); m.move(Coordinate(51.5, -0.1), null); pass(300); assertNotEquals(173.0, m.observer.elevationMetres, 0.1); Thread.sleep(2500); pass(3000); assertEquals(Panel.Idle(0, null), m.panel); m.stop() }

    /** Sends real touches to the screen, in units of the layout. */
    private fun touch(action: Int, vararg at: Pair<Float, Float>) {
        val now = android.os.SystemClock.uptimeMillis()
        val ids = at.indices.map { i -> MotionEvent.PointerProperties().apply { id = i; toolType = MotionEvent.TOOL_TYPE_FINGER } }.toTypedArray()
        val spots = at.map { (px, py) -> MotionEvent.PointerCoords().apply { x = px; y = py; pressure = 1f; size = 1f } }.toTypedArray()
        activity.window.decorView.dispatchTouchEvent(MotionEvent.obtain(now, now, action, at.size, ids, spots, 0, 0, 1f, 1f, 0, 0, android.view.InputDevice.SOURCE_TOUCHSCREEN, 0)); pass(50)
    }
    private fun zoom() {
        val m = open("568x320", 160); m.change { Settings() }; pass(500)
        fun tap(x: Float, y: Float) { touch(MotionEvent.ACTION_DOWN, x to y); touch(MotionEvent.ACTION_UP, x to y); pass(500) }
        val x = 255.6f - 20; val out = 320f - 22 - 20; val closer = out - 36
        tap(x, closer); assertEquals(10, m.settings.radarKm); save("zoom-in"); tap(x, closer); assertEquals(5, m.settings.radarKm); tap(x, closer); assertEquals(5, m.settings.radarKm)
        repeat(3) { tap(x, out) }; assertEquals(50, m.settings.radarKm); pass(4000); save("zoom-out")
        val two = MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
        fun pinch(from: Float, to: Float) {
            touch(MotionEvent.ACTION_DOWN, 130f - from to 150f); touch(two, 130f - from to 150f, 130f + from to 150f)
            for (i in 1..10) { val d = from + (to - from) * i / 10; touch(MotionEvent.ACTION_MOVE, 130f - d to 150f, 130f + d to 150f) }
            touch(MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), 130f - to to 150f, 130f + to to 150f); touch(MotionEvent.ACTION_UP, 130f - to to 150f)
        }
        pinch(40f, 62f); assertEquals(25, m.settings.radarKm); pinch(60f, 38f); assertEquals(50, m.settings.radarKm)
        m.change { Settings() }; m.stop()
    }
    /** One test, because Compose keeps its drawing clock from the first test in a process. */
    @Test fun drawsEveryScreen() { zoom(); smallPhone(); phoneSideways(); phoneUpright(); tallUprightChristmas(); tabletChristmas(); squareFoldable(); tinyPhone(); clocks(); online = true; pages(); movingClearsOldAircraft() }
}
