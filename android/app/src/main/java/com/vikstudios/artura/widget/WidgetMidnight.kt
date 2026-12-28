package com.vikstudios.artura.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.ZoneId

/**
 * Changes the artwork of the widget at midnight. Android gives no exact alarm without a permission: this one rings
 * within ten minutes of midnight, or when the phone is next woken up, so before anyone can see yesterday's artwork for long.
 */
object WidgetMidnight {
    private const val window = 10 * 60 * 1000L

    fun next(today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()): Long =
        today.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli() + 1000

    /** Only while a widget is on the home screen. One alarm: setting it again replaces it. */
    fun schedule(context: Context) {
        val widgets = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, DailyArtworkWidgetReceiver::class.java))
        if (widgets.isEmpty()) return
        val pending = PendingIntent.getBroadcast(context, 3, Intent(context, WidgetMidnightReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        context.getSystemService(AlarmManager::class.java).setWindow(AlarmManager.RTC, next(), window, pending)
    }

    /** Draws the widgets again with the artwork of now, and waits for the next midnight. */
    fun redraw(context: Context, result: BroadcastReceiver.PendingResult?) {
        schedule(context)
        CoroutineScope(Dispatchers.Default).launch {
            try {
                WidgetFeed.redraw(context.applicationContext)
            } finally {
                result?.finish()
            }
        }
    }
}

class WidgetMidnightReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = WidgetMidnight.redraw(context, goAsync())
}
