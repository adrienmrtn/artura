package com.vikstudios.artura.widget

import android.appwidget.AppWidgetManager
import com.vikstudios.artura.main.LessonLink
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.LocalContext
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.vikstudios.artura.R
import com.vikstudios.artura.app.MainActivity
import com.vikstudios.artura.core.hexColor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// The "Artwork of the day" home screen widget (port of ArturaWidget.swift and DailyArtworkWidgetView.swift).
// The app prepares the artworks of the coming days (WidgetFeed); until it has been opened once, they come from
// the bundled content.json.
// It is redrawn at midnight (WidgetMidnight), and every hour in case that alarm is late (updatePeriodMillis).

class DailyArtworkWidget : GlanceAppWidget() {
    companion object {
        private val SMALL = DpSize(110.dp, 110.dp)
        private val MEDIUM = DpSize(250.dp, 110.dp)
        private val LARGE = DpSize(250.dp, 250.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val revision = WidgetFeed.revision.value
        val first = loadDay(context)
        val texts = WidgetTexts(
            label = DailyCatalog.text(context, "ARTWORK OF THE DAY"),
            empty = DailyCatalog.text(context, "Open Artura to see today's artwork"),
        )
        provideContent {
            // Glance keeps a widget alive for a while after drawing it: an update then only recomposes it.
            val latest by WidgetFeed.revision.collectAsState()
            var day by remember { mutableStateOf(first) }
            LaunchedEffect(latest) { if (latest != revision) day = loadDay(context) }
            WidgetContent(day.artwork, day.picture, texts)
        }
    }

    private suspend fun loadDay(context: Context): WidgetDay = withContext(Dispatchers.IO) {
        val artwork = DailyCatalog.artwork(context)
        WidgetDay(artwork, artwork?.let { loadPicture(context, it) })
    }
}

private class WidgetDay(val artwork: DailyArtwork?, val picture: Bitmap?)

private data class WidgetTexts(val label: String, val empty: String)

// The home-screen widget keeps the light colors (Palette follows the app's appearance).
private val ink = ColorProvider(hexColor(0x2D2C2B))
private val muted = ColorProvider(hexColor(0x5C5753))
private val blue = ColorProvider(hexColor(0x0061EF))
private val white = ColorProvider(Color.White)

@Composable
private fun WidgetContent(artwork: DailyArtwork?, picture: Bitmap?, texts: WidgetTexts) {
    val size = LocalSize.current
    val style = when {
        size.width < 200.dp -> DailyWidgetStyle.Small
        size.height < 200.dp -> DailyWidgetStyle.Medium
        else -> DailyWidgetStyle.Large
    }
    val root = GlanceModifier.fillMaxSize().cornerRadius(24.dp).background(Color.White)
        .clickable(
            if (artwork == null) actionStartActivity<MainActivity>()
            // Its lesson.
            else actionStartActivity(LessonLink.intent(LocalContext.current, artwork.id))
        )

    if (artwork == null) {
        Box(root.padding(14.dp), contentAlignment = Alignment.Center) {
            Text(texts.empty, style = TextStyle(color = ink, fontSize = 13.sp, fontWeight = FontWeight.Medium))
        }
        return
    }

    @Composable
    fun painting(modifier: GlanceModifier) {
        if (picture != null) Image(ImageProvider(picture), artwork.title, modifier, contentScale = ContentScale.Crop)
        else Box(modifier.background(hexColor(0xDCEBFF))) {}
    }

    @Composable
    fun label() = Text(texts.label, maxLines = 1, style = TextStyle(color = blue, fontSize = 10.sp, fontWeight = FontWeight.Bold))

    when (style) {
        DailyWidgetStyle.Small -> Box(root) {
            painting(GlanceModifier.fillMaxSize())
            // Dark gradient at the bottom, under the title.
            Image(ImageProvider(R.drawable.widget_scrim), null, GlanceModifier.fillMaxSize(), contentScale = ContentScale.FillBounds)
            Column(GlanceModifier.fillMaxSize().padding(14.dp), verticalAlignment = Alignment.Bottom) {
                Text(artwork.title, maxLines = 2, style = TextStyle(color = white, fontSize = 16.sp, fontWeight = FontWeight.Bold))
                Text(artwork.artist, maxLines = 1, style = TextStyle(color = ColorProvider(Color.White.copy(alpha = 0.85f)), fontSize = 12.sp))
            }
        }
        DailyWidgetStyle.Medium -> Row(root) {
            painting(GlanceModifier.width(size.height).fillMaxHeight())
            Column(GlanceModifier.defaultWeight().fillMaxHeight().padding(14.dp)) {
                label()
                Spacer(GlanceModifier.height(4.dp))
                Text(artwork.title, maxLines = 2, style = TextStyle(color = ink, fontSize = 18.sp, fontWeight = FontWeight.Bold))
                Spacer(GlanceModifier.height(4.dp))
                Text("${artwork.artist} · ${artwork.yearLabel}", maxLines = 1, style = TextStyle(color = muted, fontSize = 12.sp))
                Spacer(GlanceModifier.defaultWeight())
                Text(artwork.teaser, maxLines = 3, style = TextStyle(color = muted, fontSize = 12.sp))
            }
        }
        DailyWidgetStyle.Large -> Column(root) {
            painting(GlanceModifier.fillMaxWidth().defaultWeight())
            Column(GlanceModifier.fillMaxWidth().padding(16.dp)) {
                label()
                Spacer(GlanceModifier.height(4.dp))
                Text(artwork.title, maxLines = 1, style = TextStyle(color = ink, fontSize = 21.sp, fontWeight = FontWeight.Bold))
                Spacer(GlanceModifier.height(4.dp))
                Text("${artwork.artist} · ${artwork.yearLabel}", maxLines = 1, style = TextStyle(color = muted, fontSize = 13.sp))
                Spacer(GlanceModifier.height(6.dp))
                Text(artwork.teaser, maxLines = 2, style = TextStyle(color = muted, fontSize = 13.sp))
            }
        }
    }
}

/** The picture saved by the app, or the bundled one reduced to 720 px (widgets travel as RemoteViews, with a size limit). */
@SuppressLint("DiscouragedApi")
private fun loadPicture(context: Context, artwork: DailyArtwork): Bitmap? {
    if (artwork.image.startsWith("http")) return BitmapFactory.decodeFile(WidgetFeed.pictureFile(context, artwork.id).path)
    val id = context.resources.getIdentifier(artwork.image, "drawable", context.packageName)
    if (id == 0) return null
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeResource(context.resources, id, bounds)
    var sample = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 720) sample *= 2
    val bitmap = BitmapFactory.decodeResource(context.resources, id, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
    return WidgetFeed.shrink(bitmap)
}

class DailyArtworkWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = DailyArtworkWidget()

    // When a widget is added, after a reboot, and every hour.
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        WidgetMidnight.schedule(context)
    }
}

