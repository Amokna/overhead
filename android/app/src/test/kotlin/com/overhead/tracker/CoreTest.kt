package com.overhead.tracker

import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import java.nio.ByteBuffer
import java.util.Calendar
import java.util.GregorianCalendar

private val PEARSON = Coordinate(43.6777, -79.6248)

@RunWith(RobolectricTestRunner::class)
class CoreTest {
    private val metadata by lazy { OverheadModel.loadMetadata(RuntimeEnvironment.getApplication()) }
    private val ground = Airport("YYZ", "CYYZ", "", "Toronto", PEARSON, 569.0, false)
    private fun report(km: Double = 3.0, alt: Double? = 5000.0, rate: Double? = 0.0, onGround: Boolean = false, speed: Double? = 200.0, hex: String = "c00001", time: Long = 0) =
        Report(hex, "ACA103", position = Geo.destination(PEARSON, 90.0, km), altitudeFeet = alt, verticalRate = rate, onGround = onGround, speedKnots = speed, track = 90.0, time = time)

    @Test fun readsTheFeedAndNeverInventsValues() {
        val list = ReportReader.read("""{"ac":[
            {"hex":"C01234","flight":"ACA103  ","r":"C-FVND","t":"B789","lat":43.7,"lon":-79.5,"alt_baro":5000,"gs":210.4,"track":90,"baro_rate":-900,"seen_pos":2.5,"dbFlags":0},
            {"hex":"c0aaaa","lat":43.7,"lon":-79.5,"alt_baro":"ground"}, {"hex":"c0bbbb"}, {"hex":"c0cccc","lat":0,"lon":0}, {"hex":"c0dddd","lat":43.7,"lon":-79.5,"category":"C1"}, 7]}""", 100_000)
        assertEquals(2, list.size)
        assertEquals(Report("c01234", "ACA103", "C-FVND", "B789", position = Coordinate(43.7, -79.5), altitudeFeet = 5000.0, speedKnots = 210.4, track = 90.0, verticalRate = -900.0, time = 97_500), list[0])
        assertTrue(list[1].onGround); assertNull(list[1].altitudeFeet); assertNull(list[1].speedKnots); assertNull(list[1].callsign)
        assertThrows(Exception::class.java) { ReportReader.read("""{"error":"x"}""", 0) }
        assertThrows(Exception::class.java) { ReportReader.read("<html>", 0) }
    }

    @Test fun estimatesPhases() {
        fun phase(r: Report, before: Phase = Phase.UNKNOWN) = PhaseEstimator.estimate(r, ground, before)
        assertEquals(Phase.TAXIING, phase(report(onGround = true, speed = 15.0)))
        assertEquals(Phase.TAKEOFF, phase(report(alt = 1200.0, rate = 1800.0)))
        assertEquals(Phase.CLIMBING, phase(report(km = 20.0, alt = 7000.0, rate = 1800.0)))
        assertEquals(Phase.CRUISING, phase(report(km = 50.0, alt = 35000.0)))
        assertEquals(Phase.APPROACHING, phase(report(km = 20.0, alt = 4000.0, rate = -800.0)))
        assertEquals(Phase.LANDING, phase(report(alt = 900.0, rate = -700.0)))
        assertEquals(Phase.UNKNOWN, phase(report(alt = null, rate = null)))
        val one = PhaseEstimator(); one.observe(report(km = 50.0, alt = 35000.0), ground)
        assertEquals(Phase.CRUISING, one.observe(report(km = 50.0, alt = 34000.0, rate = -1500.0), ground)) // one odd reading isn't enough
        assertEquals(Phase.DESCENDING, one.observe(report(km = 50.0, alt = 33000.0, rate = -1500.0), ground))
    }

    @Test fun tracksAndForgetsAircraft() {
        val t = Tracker(90_000, 45_000, 90_000)
        t.update(listOf(report(time = 0, rate = null)), { ground }); t.update(listOf(report(time = 200)), { ground })
        assertEquals(1, t.aircraft["c00001"]!!.trail.size)
        t.update(listOf(report(time = 30_000, alt = 6000.0, rate = null)), { ground })
        assertEquals(2000.0, t.aircraft["c00001"]!!.report.verticalRate!!, 0.1)
        t.expire(80_000); assertTrue(t.isStale(t.aircraft["c00001"]!!, 80_000)); t.expire(121_000); assertTrue(t.aircraft.isEmpty())
        assertEquals(report().position, report(speed = null).positionAt(9_000, 30_000))
        assertEquals(200 * 1.852 / 3600 * 30, Geo.distanceKm(report().position, report().positionAt(99_000, 30_000)), 0.01)
    }

    @Test fun takesTurnsAndObeysATap() {
        val s = Selector(5.0, 25_000, true); val a = Selector.Candidate("a", 1.0); val b = Selector.Candidate("b", 2.0); val far = Selector.Candidate("far", 20.0); val all = listOf(a, b, far)
        assertEquals("a", s.choose(all, 0)); assertEquals("a", s.choose(all, 20_000)); assertEquals("b", s.choose(all, 25_000)); assertEquals("a", s.choose(all, 50_000))
        s.pin("far", 120_000); assertEquals("far", s.choose(all, 51_000)); assertEquals("far", s.choose(all, 119_000)); assertNotEquals("far", s.choose(all, 120_000))
        assertNull(s.choose(listOf(far), 130_000))
    }

    @Test fun findsBuiltInRoutes() {
        val list = BundledRoutes(ByteBuffer.wrap("AAA1,CYYZ-CYVR\nAAA10,KJFK-EGLL\nAAB2,CYYZ-CYUL-CYHZ".toByteArray()))
        assertEquals(listOf("CYYZ", "CYVR"), list.airports("AAA1")); assertEquals(listOf("KJFK", "EGLL"), list.airports("AAA10")); assertEquals(3, list.airports("AAB2")!!.size)
        for (missing in listOf("AAA", "AAA11", "ZZZ9", "A", "")) assertNull(missing, list.airports(missing))
        val leg = metadata.builtInRoute("ACA100")!!.single(); assertEquals("YVR", leg.origin.code); assertEquals("YYZ", leg.destination.code)
    }

    @Test fun rejectsRoutesThatDoNotFit() {
        val leg = metadata.builtInRoute("ACA100")!!
        assertEquals("YVR", Leg.best(listOf(leg), PEARSON, Phase.LANDING, null)?.origin?.code)
        assertNull(Leg.best(listOf(leg), Coordinate(25.8, -80.3), Phase.LANDING, null))
    }

    @Test fun asksForRoutesOnlineOnceAndSurvivesFailure() = runBlocking {
        var calls = 0; var up = false
        val service = RouteService { url -> calls++; if (!up) throw java.io.IOException() else if ("adsbdb" in url) Reply(404, ByteArray(0)) else Reply(200, """{"_airports":[{"iata":"YYZ","location":"Toronto","lat":43.6,"lon":-79.6},{"iata":"YVR","location":"Vancouver","lat":49.1,"lon":-123.1}]}""".toByteArray()) }
        assertNull(service.ask("ACA103", 0)); assertEquals("NO CONNECTION", service.status)
        up = true; assertEquals("VANCOUVER", service.ask("ACA103", 200_000)!![0][0].destination.city)
        service.ask("ACA103", 300_000); assertEquals(4, calls); assertFalse(RouteService.hasRoute("CGABC"))
    }

    @Test fun backsOffPolitely() {
        val p = RefreshPolicy(15_000); assertEquals(15_000, p.succeeded()); assertEquals(15_000, p.failed(null)); assertEquals(30_000, p.failed(null))
        assertEquals(900_000, p.failed(FetchError.from(Reply(429, ByteArray(0), "900"), 0))); repeat(9) { p.failed(null) }; assertEquals(300_000, p.failed(null))
        assertEquals("https://opendata.adsb.fi/api/v3/lat/43.68/lon/-79.62/dist/17", PositionService { Reply(200, ByteArray(0)) }.url(PEARSON, 30.0))
    }

    @Test fun writesThePanel() {
        val plane = Aircraft(report(alt = 12500.0, rate = 1250.0).copy(typeCode = "B789", registration = "C-FVND"), phase = Phase.CLIMBING); val d = metadata.details(plane.report)
        val c = PanelWriter.write(plane, d, null, true, plane.report.position, PEARSON, false)
        assertEquals("AIR CANADA", c.airline.uppercase()); assertEquals("12,500", c.altitude); assertEquals("FT", c.altitudeUnit); assertEquals("↑ +1,250 FPM", c.verticalRate); assertEquals("3.0 KM E", c.distance); assertTrue(c.isRoutePending)
        val m = PanelWriter.write(plane, d, listOf(metadata.builtInRoute("ACA100")!!), true, plane.report.position, PEARSON, true)
        assertEquals("3,810", m.altitude); assertEquals("370", m.speed); assertEquals("YVR → YYZ", m.route); assertFalse(m.isRoutePending)
        val blank = PanelWriter.write(Aircraft(Report("c0ffee", position = PEARSON, time = 0)), Details(null, null, Shape.GENERIC, null), null, false, PEARSON, PEARSON, false)
        assertEquals(listOf("C0FFEE", "UNKNOWN", "---", "---", "RATE UNKNOWN", null), listOf(blank.callsign, blank.registration, blank.altitude, blank.speed, blank.verticalRate, blank.route))
    }

    @Test fun keepsSettingsAndStaysReadable() {
        val s = Settings(switchSeconds = 60, theme = Theme.CHRISTMAS, headerSize = HeaderSize.OFF, colours = mapOf(Part.BACKGROUND to 0xFFFFFF, Part.PRIMARY to 0xFFFFFE))
        assertEquals(s, Settings.fromJson(s.toJson())); assertEquals(Settings(), Settings.fromJson("junk")); assertEquals(Settings(), Settings.fromJson(null))
        for (p in Theme.entries.map { Settings(theme = it).palette } + s.palette) {
            for (c in listOf(p.primary, p.secondary, p.aircraftType, p.airline, p.route, p.registration, p.amber, p.warning)) assertTrue(Colours.contrast(c, p.background) >= 2.9)
            assertTrue(Colours.contrast(p.headerText, p.header) >= 4.4)
        }
    }

    @Test fun playsMusicWithTheChristmasLookOnly() {
        for (theme in Theme.entries) assertEquals(theme == Theme.CHRISTMAS, Settings(theme = theme).wantsMusic)
        val off = Settings(theme = Theme.CHRISTMAS, playsMusic = false); assertFalse(off.wantsMusic); assertEquals(off, Settings.fromJson(off.toJson()))
    }

    @Test fun zoomsInSteps() {
        val s = Settings(radarKm = 25); assertEquals(10, s.zoomed(true)); assertEquals(50, s.zoomed(false))
        assertNull(Settings(radarKm = 5).zoomed(true)); assertNull(Settings(radarKm = 100).zoomed(false))
        assertEquals(30.0, Settings(radarKm = 5, overheadKm = 25).fetchRadius, 0.001)
    }

    @Test fun readsPlacesAndCredits() {
        assertEquals(Coordinate(43.65, -79.38), Observer.coordinates("43.65, -79.38")); assertNull(Observer.coordinates("10 King St")); assertNull(Observer.coordinates("99, 10"))
        assertEquals("Ann & Bo", PhotoService.plain("<a href='x'>Ann</a> &amp; Bo"))
        assertNull(PhotoService.photo("""{"query":{"pages":[{"imageinfo":[{"thumburl":"https://x/y.jpg","extmetadata":{"Artist":{"value":"A"}}}]}]}}"""))
        assertEquals("https://x/y.jpg" to "A, CC0", PhotoService.photo("""{"query":{"pages":[{"imageinfo":[{"thumburl":"https://x/y.jpg","extmetadata":{"Artist":{"value":"A"},"LicenseShortName":{"value":"CC0"}}}]}]}}"""))
    }

    @Test fun projectsAndCountsDown() {
        val p = Projection(PEARSON, 5.0, 400, 300); val (x, y) = p.place(Geo.destination(PEARSON, 90.0, 10.0))
        assertEquals(250f, x, 0.6f); assertEquals(150f, y, 0.6f); assertEquals(100f, p.place(Geo.destination(PEARSON, 0.0, 10.0)).second, 0.6f)
        fun day(m: Int, d: Int) = christmasCountdown(GregorianCalendar(2026, m, d, 23, 30))
        assertEquals("1 SLEEP LEFT", day(Calendar.DECEMBER, 24)); assertEquals("MERRY CHRISTMAS", day(Calendar.DECEMBER, 25)); assertNull(day(Calendar.DECEMBER, 26)); assertNull(day(Calendar.JULY, 1))
        for (i in 0 until 30) for (t in 0..100) { val (_, sy, _) = snowflake(i, t * 3.3, 300f, 200f, 1f); assertTrue(sy in -4f..200f) }
    }

    @Test fun fitsEveryScreen() {
        for ((w, h) in listOf(320f to 568f, 360f to 800f, 412f to 915f, 800f to 1280f, 673f to 841f, 600f to 600f)) for ((a, b) in listOf(w to h, h to w)) for (size in HeaderSize.entries) {
            val k = ScreenLayout.scale(a, b); val l = ScreenLayout.of(a / k, b / k, size)
            assertTrue("$a x $b", l.infoHeight >= 250 || !l.landscape && l.infoHeight >= 220); assertTrue(l.infoWidth >= 290)
            assertEquals(b / k, l.header + l.footer + if (l.landscape) l.mapHeight else l.mapHeight + l.infoHeight, 0.1f)
        }
    }
}
