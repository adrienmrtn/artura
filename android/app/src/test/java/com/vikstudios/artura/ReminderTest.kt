package com.vikstudios.artura

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import com.vikstudios.artura.app.AppGraph
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.main.LessonLink
import com.vikstudios.artura.services.Analytics
import com.vikstudios.artura.services.Reminder
import com.vikstudios.artura.widget.WidgetMidnight
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

/** The daily reminder names the artwork of the day and opens it; the alarms come back when Android drops them. */
@RunWith(RobolectricTestRunner::class)
class ReminderTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val alarms get() = shadowOf(context.getSystemService(AlarmManager::class.java))
    private val prefs get() = context.getSharedPreferences("artura", Context.MODE_PRIVATE)
    private val days get() = File(context.filesDir, "Widget/days.json")

    @Before fun start() {
        AppGraph.init(context)
        Analytics.disabled = true
        AppLanguage.set("en")
        LessonLink.requested = null
        prefs.edit().clear().commit()
        days.delete()
        shadowOf(context as Application).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
    }

    /** Text of the reminder shown, and the artwork a tap on it asks for. */
    private fun shown(): Pair<String, String?> {
        Reminder.show(context, "daily")
        val notification = shadowOf(context.getSystemService(NotificationManager::class.java)).allNotifications.last()
        LessonLink.read(shadowOf(notification.contentIntent).savedIntent)
        return notification.extras.getCharSequence("android.text").toString() to LessonLink.requested
    }

    @Test fun theReminderNamesTheArtworkOfTheDay() {
        days.parentFile!!.mkdirs()
        days.writeText("""{"${LocalDate.now()}":{"id":"perle","title":"Girl with a Pearl Earring","artist":"Johannes Vermeer",""" +
            """"yearLabel":"1665","image":"perle","teaser":"t"}}""")
        assertEquals("Girl with a Pearl Earring · Johannes Vermeer" to "perle", shown())
    }

    @Test fun withoutAPreparedDayItOpensTheArtworkOfThatDay() {
        days.parentFile!!.mkdirs()
        days.writeText("{}")
        assertEquals("Five minutes to look, understand, and remember." to LessonLink.today, shown())
    }

    @Test fun theAlarmsComeBack() {
        Reminder.scheduleDaily(context, 9 * 60)
        Reminder.restore(context)
        // Still one.
        assertEquals(listOf("daily"), kinds())
        val manager = context.getSystemService(AlarmManager::class.java)
        alarms.scheduledAlarms.toList().forEach { manager.cancel(it.operation!!) }
        assertEquals(emptyList<String>(), kinds())
        Reminder.restore(context)
        assertEquals(listOf("daily"), kinds())
        Reminder.cancelDaily(context)
        Reminder.restore(context)
        assertEquals(emptyList<String>(), kinds())
    }

    private fun kinds() = alarms.scheduledAlarms
        .mapNotNull { shadowOf(it.operation).savedIntent.getStringExtra("kind") }.sorted()

    @Test fun androidTellsWhenTheClockChanges() {
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)) {
            val receivers = context.packageManager.queryBroadcastReceivers(Intent(action).setPackage(context.packageName), 0)
            assertTrue(action, receivers.any { it.activityInfo.name.endsWith("ReminderReceiver") })
        }
    }

    @Test fun theWidgetChangesAtMidnightEvenWhenTheClockDoes() {
        val paris = ZoneId.of("Europe/Paris")
        assertEquals(ZonedDateTime.of(2027, 3, 29, 0, 0, 1, 0, paris).toInstant().toEpochMilli(),
            WidgetMidnight.next(LocalDate.of(2027, 3, 28), paris))
    }
}
