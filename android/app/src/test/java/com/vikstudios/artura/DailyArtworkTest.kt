package com.vikstudios.artura

import android.app.Application
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.vikstudios.artura.app.AppGraph
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.data.Artwork
import com.vikstudios.artura.data.CatalogCache
import com.vikstudios.artura.data.ContentBundle
import com.vikstudios.artura.data.ContentStore
import com.vikstudios.artura.data.ScheduledArtwork
import com.vikstudios.artura.widget.DailyCatalog
import com.vikstudios.artura.widget.WidgetFeed
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.InetAddress
import java.net.ServerSocket
import java.time.LocalDate
import kotlin.concurrent.thread

/** The artwork of the day: online calendar, and the widget that follows the app. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class DailyArtworkTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val today: LocalDate = LocalDate.now()

    @Before fun start() {
        AppGraph.init(context)
        // The app's objects outlive a test, its folders do not.
        CatalogCache.init(context)
        File(context.filesDir, "Widget").deleteRecursively()
    }

    /**
     * Lets Compose finish with the state these tests changed. Otherwise its pending work is thrown away with
     * the test, and the captures that run next in the same process wait for it forever.
     */
    @After fun finish() = shadowOf(Looper.getMainLooper()).idle()

    private fun art(id: String, image: String = "art_nuit"): Artwork =
        AppGraph.content.artworks.first().copy(id = id, title = "Title $id", image = image)

    private fun waitFor(what: String, condition: () -> Boolean) {
        val end = System.currentTimeMillis() + 20_000
        while (!condition()) {
            assertTrue("timeout: $what", System.currentTimeMillis() < end)
            Thread.sleep(20)
        }
    }

    @Test fun dayNumberIsTheOneOfTheCalendar() {
        // Same numbers as DailyRule.dayNumber on iOS and private.fill_daily_artworks in Supabase.
        assertEquals(1L, ContentStore.dayNumber(LocalDate.of(1, 1, 1)))
        assertEquals(739_977L, ContentStore.dayNumber(LocalDate.of(2026, 12, 27)))
    }

    @Test fun theCalendarDecidesThenItsFallbackThenTheRule() {
        CatalogCache.saveIndex(ContentBundle(emptyList(), listOf("a", "b", "c").map { art(it) }))
        fun shown(planned: Map<String, ScheduledArtwork>): String? {
            CatalogCache.saveDaily(planned)
            return ContentStore(context).apply { activateCatalog() }.artworkOfTheDay?.id
        }
        for (id in listOf("a", "b", "c")) {
            assertEquals(id, shown(mapOf("$today" to ScheduledArtwork(id, "a"))))
            assertEquals(id, shown(mapOf("$today" to ScheduledArtwork("not-translated", id))))
        }
        val rule = listOf("a", "b", "c").sortedBy { ContentStore.stableHash(it).toULong() }[(ContentStore.dayNumber(today) % 3).toInt()]
        assertEquals(rule, shown(emptyMap()))
        assertEquals(rule, shown(mapOf("$today" to ScheduledArtwork("gone", null))))
    }

    @Test fun theWidgetShowsWhatTheAppPrepared() {
        val bundled = DailyCatalog.artworks(context)
        val usual = bundled[(ContentStore.dayNumber(today) % bundled.size).toInt()].id
        assertEquals(usual, DailyCatalog.artwork(context, today)?.id)

        WidgetFeed.update(context, (0L..2L).map { today.plusDays(it) to art("day$it") })
        waitFor("days") { WidgetFeed.load(context).size == 3 }
        assertEquals("day0", DailyCatalog.artwork(context, today)?.id)
        assertEquals("day2", DailyCatalog.artwork(context, today.plusDays(2))?.id)
        // After the prepared days: the bundled artworks again.
        assertTrue(DailyCatalog.artwork(context, today.plusDays(3))!!.id in bundled.map { it.id })
    }

    @Test fun theWidgetSpeaksTheLanguageOfTheApp() {
        AppLanguage.init(context)
        try {
            AppLanguage.set("fr")
            assertEquals("ŒUVRE DU JOUR", DailyCatalog.text(context, "ARTWORK OF THE DAY"))
            assertTrue("La Nuit étoilée" in DailyCatalog.artworks(context).map { it.title })
        } finally {
            AppLanguage.set("en")
        }
        assertEquals("ARTWORK OF THE DAY", DailyCatalog.text(context, "ARTWORK OF THE DAY"))
    }

    @Test fun picturesAreReducedAndOldOnesRemoved() {
        val picture = ByteArrayOutputStream().also {
            Bitmap.createBitmap(2000, 1000, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it)
        }.toByteArray()
        // A tiny web server: the picture for every address, except those containing "missing".
        val server = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
        thread(isDaemon = true) {
            while (!server.isClosed) runCatching {
                server.accept().use { socket ->
                    val reader = socket.getInputStream().bufferedReader()
                    val request = reader.readLine() ?: return@use
                    while (!reader.readLine().isNullOrEmpty()) Unit
                    val body = if ("missing" in request) ByteArray(0) else picture
                    val status = if ("missing" in request) "404 Not Found" else "200 OK"
                    socket.getOutputStream().apply {
                        write("HTTP/1.1 $status\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n".toByteArray())
                        write(body)
                        flush()
                    }
                }
            }
        }
        try {
            val base = "http://127.0.0.1:${server.localPort}"
            val old = WidgetFeed.pictureFile(context, "old").apply { writeText("x") }
            // The first update is replaced at once by the second one.
            WidgetFeed.update(context, listOf(today to art("replaced", "$base/replaced.jpg")))
            WidgetFeed.update(context, listOf("one", "missing", "two").mapIndexed { i, id -> today.plusDays(i.toLong()) to art(id, "$base/$id.jpg") })
            waitFor("old picture removed") { !old.exists() }
            assertEquals("one", DailyCatalog.artwork(context, today)?.id)
            for (id in listOf("one", "two")) {
                val saved = BitmapFactory.decodeFile(WidgetFeed.pictureFile(context, id).path)
                assertEquals(720 to 360, saved.width to saved.height)
            }
            assertFalse(WidgetFeed.pictureFile(context, "missing").exists())
            assertFalse(WidgetFeed.pictureFile(context, "replaced").exists())
        } finally {
            server.close()
        }
    }
}
