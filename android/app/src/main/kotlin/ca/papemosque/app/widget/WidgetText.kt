package ca.papemosque.app.widget

/**
 * The widget's own text, shown when there is nothing to show (no data yet,
 * or the stored days have run out). Follows the app's language once the app
 * has written the document, else the device's. The same sentences as the
 * iOS widget's WidgetText.openApp (test/android/android_widget_test.dart
 * keeps them in step). The widget picker's name and description are Android
 * resources (widget_strings.xml in res/values, values-tr and values-fr),
 * chosen by Android.
 */
object WidgetText {
    fun openApp(locale: String?): String = when (locale?.take(2)?.lowercase()) {
        "fr" -> "Ouvrez Pape Mosque pour mettre à jour les horaires de prière."
        "tr" -> "Namaz vakitlerini güncellemek için Pape Mosque'u açın."
        else -> "Open Pape Mosque to update prayer times."
    }
}
