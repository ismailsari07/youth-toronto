package ca.papemosque.app.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import ca.papemosque.app.MainActivity
import ca.papemosque.app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import java.util.Locale

/** The key the app writes (PrayerWidgetSync.dataKey). */
const val DATA_KEY = "prayer_widget_data"

/**
 * Android's prayer widgets (since 1.4.1): [SmallPrayerWidget] (next prayer
 * and countdown) and [MediumPrayerWidget] (also the day's times). They read
 * the document the app writes through home_widget, choose what to show with
 * [PrayerWidgetModel] and draw it again at the next stored time.
 *
 * The countdown is a Chronometer counting down to the next athan. It shows
 * only when Android lets the app set exact alarms (the reminders' permission),
 * because the redraw at the athan is what stops it: a late redraw would show
 * a negative count. Without that permission the redraw is "while idle" and
 * may come a few minutes late, so the widget shows the athan and iqamah
 * times without a countdown. Every time shown is the app's own text from
 * real rows; nothing is computed or estimated here.
 */
abstract class PrayerWidgetProvider : AppWidgetProvider() {
    protected abstract val layout: Int
    protected abstract val showsDay: Boolean
    private val requestCode: Int get() = javaClass.name.hashCode()

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        redraw(context, manager, ids)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_REFRESH,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_LOCALE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
                if (ids.isNotEmpty()) redraw(context, manager, ids)
            }
        }
    }

    override fun onDisabled(context: Context) {
        alarmManager(context).cancel(refreshIntent(context))
    }

    private fun redraw(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val data = StoredData.parse(HomeWidgetPlugin.getData(context).getString(DATA_KEY, null))
        val now = System.currentTimeMillis() / 1000
        val exact = canSetExactAlarms(context)
        val state = PrayerWidgetModel.stateAt(now, data, Locale.getDefault().language)
        for (id in ids) {
            manager.updateAppWidget(id, views(context, state, now, exact))
        }
        scheduleRefresh(context, PrayerWidgetModel.nextChangeAt(now, data), exact)
    }

    /** Also used by the debug-only WidgetPreviewActivity (src/debug). */
    internal fun views(context: Context, state: WidgetState, now: Long, exact: Boolean): RemoteViews {
        val v = RemoteViews(context.packageName, layout)
        v.setOnClickPendingIntent(R.id.widget_root, openPrayerTab(context))
        when (state) {
            is WidgetState.Missing -> {
                v.setViewVisibility(R.id.widget_ready, View.GONE)
                v.setViewVisibility(R.id.widget_missing, View.VISIBLE)
                v.setTextViewText(R.id.widget_open_app, WidgetText.openApp(state.locale))
                // Never the layout's placeholder rows: no data, no times.
                if (showsDay) v.setViewVisibility(R.id.widget_day, View.GONE)
            }
            is WidgetState.Ready -> {
                v.setViewVisibility(R.id.widget_missing, View.GONE)
                v.setViewVisibility(R.id.widget_ready, View.VISIBLE)
                v.setTextViewText(R.id.widget_label, state.label)
                v.setTextViewText(R.id.widget_name, state.next.name)
                v.setTextViewText(R.id.widget_athan, state.next.athan)
                val iqamah = state.next.iqamah
                v.setViewVisibility(R.id.widget_iqamah, if (iqamah == null) View.GONE else View.VISIBLE)
                v.setTextViewText(R.id.widget_iqamah, iqamah ?: "")
                if (exact) {
                    val base = SystemClock.elapsedRealtime() + (state.next.at - now) * 1000
                    v.setChronometer(R.id.widget_countdown, base, null, true)
                    v.setChronometerCountDown(R.id.widget_countdown, true)
                    v.setViewVisibility(R.id.widget_countdown, View.VISIBLE)
                } else {
                    v.setChronometer(R.id.widget_countdown, SystemClock.elapsedRealtime(), null, false)
                    v.setViewVisibility(R.id.widget_countdown, View.GONE)
                }
                if (showsDay) {
                    v.setViewVisibility(R.id.widget_day, View.VISIBLE)
                    drawDay(v, state)
                }
            }
        }
        return v
    }

    private fun drawDay(v: RemoteViews, state: WidgetState.Ready) {
        for ((i, row) in ROWS.withIndex()) {
            val prayer = state.day.getOrNull(i)
            if (prayer == null) {
                v.setViewVisibility(row.row, View.GONE)
                continue
            }
            val on = prayer == state.highlighted
            v.setViewVisibility(row.row, View.VISIBLE)
            v.setTextViewText(row.name, prayer.name)
            v.setTextViewText(row.time, prayer.time)
            v.setInt(row.row, "setBackgroundResource", if (on) R.drawable.widget_row_highlight else 0)
            val color = if (on) COLOR_ON else COLOR_OFF
            v.setTextColor(row.name, color)
            v.setTextColor(row.time, color)
        }
    }

    /** At [at] (Unix seconds), or nothing when no stored time is left. */
    private fun scheduleRefresh(context: Context, at: Long?, exact: Boolean) {
        val alarms = alarmManager(context)
        val pending = refreshIntent(context)
        alarms.cancel(pending)
        if (at == null) return
        val millis = at * 1000
        if (exact) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC, millis, pending)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC, millis, pending)
        }
    }

    private fun refreshIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            requestCode,
            Intent(context, javaClass).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** The app on its Prayer tab (go_router /prayer), like the iOS widget. */
    private fun openPrayerTab(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            Intent(Intent.ACTION_VIEW, Uri.parse(PRAYER_TAB_URI), context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun alarmManager(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun canSetExactAlarms(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager(context).canScheduleExactAlarms()

    private data class Row(val row: Int, val name: Int, val time: Int)

    companion object {
        const val ACTION_REFRESH = "ca.papemosque.app.widget.REFRESH"
        const val PRAYER_TAB_URI = "papemosque:///prayer"
        private const val COLOR_ON = 0xFFFFFFFF.toInt()
        private const val COLOR_OFF = 0xC7FFFFFF.toInt()
        private val ROWS = listOf(
            Row(R.id.widget_row_0, R.id.widget_row_0_name, R.id.widget_row_0_time),
            Row(R.id.widget_row_1, R.id.widget_row_1_name, R.id.widget_row_1_time),
            Row(R.id.widget_row_2, R.id.widget_row_2_name, R.id.widget_row_2_time),
            Row(R.id.widget_row_3, R.id.widget_row_3_name, R.id.widget_row_3_time),
            Row(R.id.widget_row_4, R.id.widget_row_4_name, R.id.widget_row_4_time),
            Row(R.id.widget_row_5, R.id.widget_row_5_name, R.id.widget_row_5_time),
        )
    }
}

/** 2×2: the next prayer, its countdown, athan and iqamah. */
class SmallPrayerWidget : PrayerWidgetProvider() {
    override val layout = R.layout.prayer_widget_small
    override val showsDay = false
}

/** 4×2: the same, beside the day's times with the current one highlighted. */
class MediumPrayerWidget : PrayerWidgetProvider() {
    override val layout = R.layout.prayer_widget_medium
    override val showsDay = true
}
