package com.vikstudios.artura.widget

import kotlinx.coroutines.flow.update
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.glance.appwidget.updateAll
import com.vikstudios.artura.data.AppJson
import com.vikstudios.artura.data.Artwork
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import kotlin.coroutines.coroutineContext

/**
 * Prepares the widget from the app (port of WidgetFeed.swift): the artworks of the coming days, with their
 * pictures, in the app's files. The widget then follows the feed, even offline.
 */
object WidgetFeed {
    /** Days prepared in advance: how long the widget follows the feed without the app being opened. */
    const val daysAhead = 14
    /** Longest side of the pictures, in pixels (widgets travel as RemoteViews, with a size limit). */
    private const val pictureSize = 720

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var running: Job? = null
    private val serializer = MapSerializer(String.serializer(), DailyArtwork.serializer())

    private val changes = MutableStateFlow(0)
    /** Goes up each time the prepared days, or the day, change: a widget being drawn reads them again. */
    val revision: StateFlow<Int> get() = changes

    private fun folder(context: Context) = File(context.filesDir, "Widget").apply { mkdirs() }
    private fun daysFile(context: Context) = File(folder(context), "days.json")
    fun pictureFile(context: Context, id: String) = File(folder(context), "$id.jpg")

    /** The artworks prepared by the app, by date ("2026-12-25"). */
    fun load(context: Context): Map<String, DailyArtwork> = try {
        AppJson.decodeFromString(serializer, daysFile(context).readText())
    } catch (_: Exception) { emptyMap() }

    /** The artwork of each date, in the app's language. Called each time the app is opened. */
    @Synchronized
    fun update(context: Context, days: List<Pair<LocalDate, Artwork>>) {
        if (days.isEmpty()) return
        val app = context.applicationContext
        val previous = running
        previous?.cancel()
        running = scope.launch {
            // One at a time: two updates never write the folder together.
            previous?.join()
            write(app, days)
        }
    }

    private suspend fun write(context: Context, days: List<Pair<LocalDate, Artwork>>) {
        val prepared = days.associate { (day, art) ->
            day.toString() to DailyArtwork(art.id, art.title, art.artist, art.yearLabel, art.image, art.teaser)
        }
        // Today's picture first, so that the widget is not redrawn without it when it can be had.
        val remote = days.map { it.second }.filter { it.image.startsWith("http") }
        remote.firstOrNull()?.let { savePicture(context, it) }
        coroutineContext.ensureActive()
        replace(daysFile(context)) { it.writeText(AppJson.encodeToString(serializer, prepared)) }
        redraw(context)

        remote.drop(1).forEach {
            coroutineContext.ensureActive()
            savePicture(context, it)
        }
        coroutineContext.ensureActive()
        // The pictures of past days are not needed any more.
        val kept = remote.map { "${it.id}.jpg" }.toSet()
        folder(context).listFiles().orEmpty().filter { it.name.endsWith(".jpg") && it.name !in kept }.forEach { it.delete() }
    }

    /** Draws the widgets on the home screen again, even those Glance still keeps alive. */
    suspend fun redraw(context: Context) {
        changes.update { it + 1 }
        try {
            DailyArtworkWidget().updateAll(context)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {}
    }

    /** Downloads and reduces a picture, unless it is already there. */
    private fun savePicture(context: Context, artwork: Artwork) {
        val file = pictureFile(context, artwork.id)
        if (file.exists()) return
        try {
            val connection = URL(artwork.image).openConnection() as HttpURLConnection
            connection.connectTimeout = 15_000
            connection.readTimeout = 15_000
            val data = try {
                if (connection.responseCode != 200) return
                connection.inputStream.use { it.readBytes() }
            } finally {
                connection.disconnect()
            }
            val picture = reduce(data) ?: return
            replace(file) { target -> target.outputStream().use { picture.compress(Bitmap.CompressFormat.JPEG, 85, it) } }
        } catch (_: Exception) {}
    }

    private fun reduce(data: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= pictureSize) sample *= 2
        val bitmap = BitmapFactory.decodeByteArray(data, 0, data.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        return shrink(bitmap)
    }

    /** At most `pictureSize` pixels on the longest side. */
    fun shrink(bitmap: Bitmap): Bitmap {
        val longest = maxOf(bitmap.width, bitmap.height)
        if (longest <= pictureSize) return bitmap
        val k = pictureSize.toFloat() / longest
        return Bitmap.createScaledBitmap(bitmap, (bitmap.width * k).toInt().coerceAtLeast(1), (bitmap.height * k).toInt().coerceAtLeast(1), true)
    }

    /** Written aside, then renamed: the widget never reads half a file. */
    private fun replace(file: File, write: (File) -> Unit) {
        val temporary = File(file.parentFile, "${file.name}.tmp")
        write(temporary)
        temporary.renameTo(file)
    }
}
