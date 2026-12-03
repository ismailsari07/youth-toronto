package ca.papemosque.app.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.os.Build
import android.util.Log

/**
 * Debug builds only (src/debug): asks the launcher to pin one of the real
 * prayer widgets, for the Google Play screenshot run (screenshots/take_android.sh),
 * which then taps the launcher's "Add" button.
 * adb shell am start -n ca.papemosque.app/.widget.WidgetPinActivity --es widget medium|small
 */
class WidgetPinActivity : Activity() {
    private var asked = false

    // Not in onCreate: Android accepts the request only from a foreground
    // (resumed) activity, and throws IllegalStateException otherwise.
    override fun onResume() {
        super.onResume()
        if (asked) return
        asked = true
        val provider = when (intent.getStringExtra("widget")) {
            "small" -> SmallPrayerWidget::class.java
            else -> MediumPrayerWidget::class.java
        }
        val manager = AppWidgetManager.getInstance(this)
        val pinned = try {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(this, provider), null, null)
        } catch (e: IllegalStateException) {
            Log.w("PapeShots", "pin ${provider.simpleName}: ${e.message}")
            false
        }
        Log.i("PapeShots", "pin ${provider.simpleName}: $pinned")
        finish()
    }
}
