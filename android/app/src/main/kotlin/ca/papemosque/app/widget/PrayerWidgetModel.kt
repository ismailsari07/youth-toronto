package ca.papemosque.app.widget

import org.json.JSONObject

// The Android widgets' reading of the document the app writes
// (lib/core/prayer_widget_sync.dart, buildPrayerWidgetData): the same rules as
// the iOS widget's PrayerEntry.make (ios/PrayerWidget/PrayerWidget.swift).
// The widget never goes to the network and never estimates: past the last
// stored prayer it says "open the app".

/** One stored time. [at] is the athan instant in Unix seconds. */
data class StoredPrayer(
    val key: String, // English name: Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha
    val name: String, // localised by the app
    val at: Long,
    val time: String, // "4:55 PM", "16:55", "16 h 55": written by the app
    val athan: String, // "Athan 4:55 PM"
    val iqamah: String?, // absent for Sunrise
    val day: String, // mosque date, yyyy-MM-dd
) {
    /** Sunrise is listed but never counted down to, as in the app. */
    val isPrayer: Boolean get() = key != "Sunrise"
}

data class StoredData(
    val locale: String,
    val nextPrayerLabel: String,
    val prayers: List<StoredPrayer>, // in time order
) {
    companion object {
        /** Null for anything but a readable version-1 document. */
        fun parse(json: String?): StoredData? {
            if (json.isNullOrBlank()) return null
            return try {
                val root = JSONObject(json)
                if (root.optInt("version") != 1) return null
                val list = root.getJSONArray("prayers")
                val prayers = (0 until list.length()).map { i ->
                    val p = list.getJSONObject(i)
                    StoredPrayer(
                        key = p.getString("key"),
                        name = p.getString("name"),
                        at = p.getLong("at"),
                        time = p.getString("time"),
                        athan = p.getString("athan"),
                        iqamah = if (p.has("iqamah") && !p.isNull("iqamah")) p.getString("iqamah") else null,
                        day = p.getString("day"),
                    )
                }.sortedBy { it.at }
                StoredData(
                    locale = root.optString("locale", "en"),
                    nextPrayerLabel = root.getJSONObject("strings").getString("nextPrayer"),
                    prayers = prayers,
                )
            } catch (e: Exception) {
                null
            }
        }
    }
}

/** What a widget shows at one moment. */
sealed class WidgetState {
    data class Ready(
        val label: String,
        val next: StoredPrayer,
        /** The prayer whose window we are in (Sunrise excluded). */
        val current: StoredPrayer?,
        /** The last time that has come, Sunrise included: the row to highlight. */
        val highlighted: StoredPrayer?,
        /** The highlighted prayer's day, Sunrise included. */
        val day: List<StoredPrayer>,
    ) : WidgetState()

    data class Missing(val locale: String?) : WidgetState()
}

object PrayerWidgetModel {
    /**
     * The first prayer after [nowSeconds], or "open the app" when there is no
     * data or it has run out. Before Fajr the list is the previous night's
     * Isha's day, from sunrise until Dhuhr the Sunrise row is highlighted.
     */
    fun stateAt(nowSeconds: Long, data: StoredData?, deviceLocale: String?): WidgetState {
        val next = data?.prayers?.firstOrNull { it.isPrayer && it.at > nowSeconds }
            ?: return WidgetState.Missing(data?.locale ?: deviceLocale)
        val current = data.prayers.lastOrNull { it.isPrayer && it.at <= nowSeconds }
        val highlighted = data.prayers.lastOrNull { it.at <= nowSeconds }
        val listDay = highlighted?.day ?: next.day
        return WidgetState.Ready(
            label = data.nextPrayerLabel,
            next = next,
            current = current,
            highlighted = highlighted,
            day = data.prayers.filter { it.day == listDay },
        )
    }

    /**
     * When the widget must be drawn again: the next stored time of any kind
     * (Sunrise moves the highlight; the last prayer turns into "open the
     * app"). Null when nothing is left to change.
     */
    fun nextChangeAt(nowSeconds: Long, data: StoredData?): Long? =
        data?.prayers?.firstOrNull { it.at > nowSeconds }?.at
}
