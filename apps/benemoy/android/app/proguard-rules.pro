# R8 rules for the release build (minifyEnabled true).
# Plugins ship their own consumer rules; only gaps are listed here.

# The Flutter engine references Play Core (deferred components), which this app does not use.
-dontwarn com.google.android.play.core.**

# flutter_local_notifications stores scheduled notifications with Gson (reflection).
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Readable Crashlytics stack traces (mapping file is uploaded by the Crashlytics Gradle plugin).
-keepattributes SourceFile,LineNumberTable
-keep public class * extends java.lang.Exception
