package ca.papemosque.app.widget

import android.app.Activity
import android.graphics.Color
import android.os.Bundle
import android.util.TypedValue
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Debug builds only (src/debug): draws the real widget views from sample data,
 * to look at them without a launcher.
 * adb shell am start -n ca.papemosque.app/.widget.WidgetPreviewActivity --es lang tr
 */
class WidgetPreviewActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val lang = intent.getStringExtra("lang") ?: "tr"
        val now = System.currentTimeMillis() / 1000
        val data = StoredData.parse(sample(lang, now))
        val ready = PrayerWidgetModel.stateAt(now, data, lang)
        val missing = WidgetState.Missing(lang)
        val small = SmallPrayerWidget()
        val medium = MediumPrayerWidget()

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(16))
            setBackgroundColor(Color.rgb(222, 226, 232))
        }
        fun add(title: String, width: Int, view: android.widget.RemoteViews) {
            column.addView(TextView(this).apply { text = title; setPadding(0, dp(12), 0, dp(4)) })
            val holder = FrameLayout(this)
            holder.addView(view.apply(this, holder))
            column.addView(holder, LinearLayout.LayoutParams(dp(width), dp(170)))
        }
        add("small · exact alarms (countdown)", 170, small.views(this, ready, now, true))
        add("small · no exact alarms", 170, small.views(this, ready, now, false))
        add("medium · exact alarms", 350, medium.views(this, ready, now, true))
        add("small · open the app", 170, small.views(this, missing, now, true))
        add("medium · open the app", 350, medium.views(this, missing, now, true))
        setContentView(ScrollView(this).apply { addView(column) })
        // Also saved as an image (files/widget_preview_<lang>.png), so it can be
        // looked at without the screen: adb shell run-as ca.papemosque.app cat ...
        column.post {
            val bitmap = android.graphics.Bitmap.createBitmap(
                column.width, column.height, android.graphics.Bitmap.Config.ARGB_8888,
            )
            column.draw(android.graphics.Canvas(bitmap))
            java.io.File(filesDir, "widget_preview_$lang.png").outputStream().use {
                bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
            }
        }
    }

    private fun dp(v: Int) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    /** Dhuhr an hour ago, Asr in 1 h 24 min, as the app would write them. */
    private fun sample(lang: String, now: Long): String {
        val names = when (lang) {
            "tr" -> listOf("İmsak", "Güneş", "Öğle", "İkindi", "Akşam", "Yatsı")
            "fr" -> listOf("Fajr", "Lever du soleil", "Dhohr", "Asr", "Maghrib", "Icha")
            else -> listOf("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")
        }
        val times = when (lang) {
            "tr" -> listOf("05:43", "07:11", "13:11", "16:23", "19:02", "20:19")
            "fr" -> listOf("5 h 43", "7 h 11", "13 h 11", "16 h 23", "19 h 02", "20 h 19")
            else -> listOf("5:43 AM", "7:11 AM", "1:11 PM", "4:23 PM", "7:02 PM", "8:19 PM")
        }
        val (athan, iqamah, label) = when (lang) {
            "tr" -> Triple("Ezan", "Cemaat", "SIRADAKİ NAMAZ")
            "fr" -> Triple("Adhan", "Iqama", "PROCHAINE PRIÈRE")
            else -> Triple("Athan", "Iqamah", "NEXT PRAYER")
        }
        val keys = listOf("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")
        val offsets = listOf(-27_000L, -21_700L, -3_600L, 5_040L, 14_000L, 18_000L)
        val prayers = keys.indices.joinToString(",") { i ->
            val iq = if (keys[i] == "Sunrise") "" else """"iqamah":"$iqamah ${times[i]}","""
            """{"key":"${keys[i]}","name":"${names[i]}","at":${now + offsets[i]},"time":"${times[i]}",""" +
                """"athan":"$athan ${times[i]}",$iq"day":"2026-12-02"}"""
        }
        return """{"version":1,"locale":"$lang","strings":{"nextPrayer":"$label"},"prayers":[$prayers]}"""
    }
}
