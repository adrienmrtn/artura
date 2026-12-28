package com.vikstudios.artura.services

import java.time.LocalDate
import com.vikstudios.artura.widget.WidgetMidnight
import com.vikstudios.artura.widget.WidgetFeed
import com.vikstudios.artura.main.LessonLink
import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.vikstudios.artura.R
import com.vikstudios.artura.app.MainActivity
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.core.L
import java.util.Calendar

/** Daily reminder and end-of-trial notice (local notifications, like iOS). */
object Reminder {
    private const val channelId = "artura.daily"
    private const val dailyCode = 1
    private const val trialCode = 2
    private const val prefsKey = "artura.reminder.minutes"

    private fun prefs(context: Context) = context.getSharedPreferences("artura", Context.MODE_PRIVATE)

    /** Android 13+ asks for the permission at run time; the screen calls `PermissionRequester` and reports the answer here. */
    fun isAllowed(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(channelId, L("Daily reminder"), NotificationManager.IMPORTANCE_DEFAULT))
    }

    private fun pending(context: Context, kind: String, code: Int): PendingIntent =
        PendingIntent.getBroadcast(context, code, Intent(context, ReminderReceiver::class.java).putExtra("kind", kind),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** Schedules the daily notification at the chosen time (minutes since midnight). */
    fun scheduleDaily(context: Context, minutes: Int) {
        prefs(context).edit().putInt(prefsKey, minutes).apply()
        val alarms = context.getSystemService(AlarmManager::class.java)
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        alarms.setRepeating(AlarmManager.RTC_WAKEUP, next.timeInMillis, AlarmManager.INTERVAL_DAY, pending(context, "daily", dailyCode))
    }

    fun cancelDaily(context: Context) {
        prefs(context).edit().remove(prefsKey).apply()
        context.getSystemService(AlarmManager::class.java).cancel(pending(context, "daily", dailyCode))
    }

    /** Notifies one day before the free trial ends (3 days by default). */
    fun scheduleTrialEnding(context: Context, trialDays: Int = 3) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val at = System.currentTimeMillis() + maxOf(1, trialDays - 1) * 24L * 3600 * 1000
        alarms.set(AlarmManager.RTC_WAKEUP, at, pending(context, "trial", trialCode))
    }

    /**
     * Alarms are gone after a reboot or an update of the app, and at the wrong hour once the clock or the time
     * zone has changed: put the daily one back.
     */
    fun restore(context: Context) {
        val prefs = prefs(context)
        if (prefs.contains(prefsKey)) scheduleDaily(context, prefs.getInt(prefsKey, 510))
    }

    /** The daily alarm rang: set again from the chosen time, which a change to summer or winter time shifts. */
    fun rang(context: Context, kind: String) {
        val prefs = prefs(context)
        if (kind != "trial" && prefs.contains(prefsKey)) scheduleDaily(context, prefs.getInt(prefsKey, 510))
    }

    fun show(context: Context, kind: String) {
        AppLanguage.init(context)
        ensureChannel(context)
        if (!isAllowed(context)) return
        // The artwork the app has prepared for today, as on the widget. A tap opens its lesson.
        val artwork = if (kind == "trial") null else WidgetFeed.load(context)[LocalDate.now().toString()]
        val (title, body) = when {
            kind == "trial" -> L("Your free trial ends tomorrow") to L("Keep going with Artura Pro, or cancel in one tap.")
            artwork != null -> L("Your artwork of the day is waiting") to "${artwork.title} · ${artwork.artist}"
            else -> L("Your artwork of the day is waiting") to L("Five minutes to look, understand, and remember.")
        }
        val tap = if (kind == "trial") Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        else LessonLink.intent(context, artwork?.id ?: LessonLink.today, from = "reminder")
        val open = PendingIntent.getActivity(context, if (kind == "trial") trialCode else dailyCode, tap,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(if (kind == "trial") trialCode else dailyCode, notification)
        } catch (_: SecurityException) {}
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> {
                Reminder.restore(context)
                // Perhaps another day already.
                WidgetMidnight.redraw(context, goAsync())
            }
            else -> {
                val kind = intent.getStringExtra("kind") ?: "daily"
                Reminder.show(context, kind)
                Reminder.rang(context, kind)
            }
        }
    }
}
