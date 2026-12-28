package com.vikstudios.artura.main

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.vikstudios.artura.app.FullScreenCover
import com.vikstudios.artura.app.LocalContent
import com.vikstudios.artura.app.MainActivity
import com.vikstudios.artura.data.Artwork
import com.vikstudios.artura.services.Analytics

/**
 * The lesson asked for from the widget or a reminder. It waits until the app can show it: after the launch screen, the
 * onboarding, the catalog. It then opens above whatever is on screen, which is found again on closing.
 */
object LessonLink {
    /** Stands for the artwork of the day the app is opened, whatever it is (reminders without a name). */
    const val today = "today"

    /** Id of the artwork to open, or `today`. */
    var requested by mutableStateOf<String?>(null)

    /** The lessons on screen. */
    val open = mutableStateListOf<String>()

    /** What a tap on the widget or a reminder starts: the app already open is brought back, not opened twice. */
    fun intent(context: Context, id: String, from: String = "widget"): Intent = Intent(context, MainActivity::class.java)
        .setAction(Intent.ACTION_VIEW)
        .setData(Uri.Builder().scheme("artura").authority("artwork").appendPath(id).build())
        .putExtra("from", from)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    fun read(intent: Intent?) {
        val link = intent?.data ?: return
        if (link.scheme != "artura" || link.authority != "artwork") return
        // Reopened from the recent apps: the same intent comes back, the tap is an old one.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val id = link.lastPathSegment ?: return
        Analytics.track(if (intent.getStringExtra("from") == "reminder") "reminder_opened" else "widget_opened", mapOf("artwork" to id))
        requested = id
    }
}

/** Shows the lesson asked for from the widget or a reminder once the app is `ready`. Placed once, at the root. */
@Composable
fun LinkedLesson(ready: Boolean) {
    val content = LocalContent.current
    var lesson by remember { mutableStateOf<Artwork?>(null) }
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(LessonLink.requested, ready, content.artworks.size) {
        val id = LessonLink.requested ?: return@LaunchedEffect
        if (!ready) return@LaunchedEffect
        val artwork = (if (id == LessonLink.today) content.artworkOfTheDay else content.artwork(id)) ?: return@LaunchedEffect
        // Already reading it: the lesson stays where it was.
        if (artwork.id !in LessonLink.open) {
            lesson = artwork
            visible = true
        }
        LessonLink.requested = null
    }
    val shown = lesson ?: return
    // A new cover for each artwork, so that it opens above the others.
    key(shown.id) {
        FullScreenCover(visible, onDismiss = { visible = false }) { CourseFlow(shown, alwaysFree = true) { visible = false } }
    }
}
