# Release (R8) rules for the app's own needs. Flutter's Gradle plugin adds its own.

# flutter_local_notifications keeps pending prayer reminders as Gson JSON and
# reads them back after a reboot or an app update (ScheduledNotificationBootReceiver).
# Its models are read by reflection, and R8 would rename their fields differently
# in each build, so reminders saved by one build couldn't be read by the next.
# The plugin ships no rules of its own (21.0.0).
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature, *Annotation*, EnclosingMethod, InnerClasses
