package ca.papemosque.app.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same rules as the iOS widget's PrayerEntry.make. */
class PrayerWidgetModelTest {
    private val day1 = "2026-12-01"
    private val day2 = "2026-12-02"

    private fun p(key: String, at: Long, day: String, iqamah: String? = "Iqamah") =
        """{"key":"$key","name":"N-$key","at":$at,"time":"T$at","athan":"Athan T$at",""" +
            (if (iqamah == null) "" else """"iqamah":"$iqamah",""") + """"day":"$day"}"""

    private val json = """
        {"version":1,"locale":"tr","strings":{"nextPrayer":"SIRADAKİ NAMAZ"},"prayers":[
        ${p("Fajr", 100, day1)}, ${p("Sunrise", 200, day1, null)}, ${p("Dhuhr", 300, day1)},
        ${p("Asr", 400, day1)}, ${p("Maghrib", 500, day1)}, ${p("Isha", 600, day1)},
        ${p("Fajr", 1100, day2)}, ${p("Sunrise", 1200, day2, null)}, ${p("Dhuhr", 1300, day2)}
        ]}
    """.trimIndent()

    private val data = StoredData.parse(json)!!

    private fun ready(now: Long) = PrayerWidgetModel.stateAt(now, data, "en") as WidgetState.Ready

    @Test fun parsesTheAppsDocument() {
        assertEquals("tr", data.locale)
        assertEquals("SIRADAKİ NAMAZ", data.nextPrayerLabel)
        assertEquals(9, data.prayers.size)
        assertNull(data.prayers[1].iqamah)
    }

    @Test fun nextIsTheFirstPrayerAfterNowNeverSunrise() {
        assertEquals("Dhuhr", ready(150).next.key) // after Fajr, Sunrise is skipped
        assertEquals("Dhuhr", ready(250).next.key)
        assertEquals("Fajr", ready(700).next.key) // after Isha: tomorrow's Fajr
        assertEquals(day2, ready(700).next.day)
    }

    @Test fun aPrayerAtExactlyNowIsAlreadyPast() {
        assertEquals("Asr", ready(300).next.key)
    }

    @Test fun highlightCountsSunriseCurrentDoesNot() {
        val s = ready(250)
        assertEquals("Sunrise", s.highlighted?.key)
        assertEquals("Fajr", s.current?.key)
    }

    @Test fun beforeFajrTheListIsLastNightsDay() {
        val s = ready(1000)
        assertEquals("Isha", s.highlighted?.key)
        assertTrue(s.day.all { it.day == day1 })
        assertEquals(6, s.day.size)
    }

    @Test fun beforeAnyStoredTimeTheListIsTheNextPrayersDay() {
        val s = ready(50)
        assertNull(s.highlighted)
        assertEquals("Fajr", s.next.key)
        assertTrue(s.day.all { it.day == day1 })
    }

    @Test fun pastTheLastPrayerItSaysOpenTheAppInTheAppsLanguage() {
        val s = PrayerWidgetModel.stateAt(1300, data, "en")
        assertEquals(WidgetState.Missing("tr"), s)
        assertTrue(WidgetText.openApp("tr").contains("Pape Mosque'u açın"))
    }

    @Test fun noDocumentFollowsTheDevice() {
        assertEquals(WidgetState.Missing("fr"), PrayerWidgetModel.stateAt(0, null, "fr"))
        assertTrue(WidgetText.openApp("fr").startsWith("Ouvrez"))
        assertTrue(WidgetText.openApp(null).startsWith("Open"))
    }

    @Test fun unreadableOrOtherVersionsAreNoData() {
        assertNull(StoredData.parse(null))
        assertNull(StoredData.parse(""))
        assertNull(StoredData.parse("{broken"))
        assertNull(StoredData.parse(json.replace("\"version\":1", "\"version\":2")))
    }

    @Test fun redrawsAtEveryStoredTimeSunriseIncludedThenStops() {
        assertEquals(200L, PrayerWidgetModel.nextChangeAt(150, data))
        assertEquals(1300L, PrayerWidgetModel.nextChangeAt(1250, data))
        assertNull(PrayerWidgetModel.nextChangeAt(1300, data))
        assertNull(PrayerWidgetModel.nextChangeAt(0, null))
    }
}
