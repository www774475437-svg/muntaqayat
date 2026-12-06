"""Runs on GitHub after `flutter create`: Arabic app name, permissions,
notification receivers, desugaring, the «بيت اليوم» home-screen widget,
launch colour and the permanent signing key."""
import glob
import re
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
m = manifest.read_text(encoding="utf-8")
m = re.sub(r'android:label="[^"]*"', 'android:label="منتقيات الشعر"', m, count=1)
for p in ["android.permission.INTERNET", "android.permission.POST_NOTIFICATIONS",
          "android.permission.RECEIVE_BOOT_COMPLETED", "android.permission.RECORD_AUDIO"]:
    if p not in m:
        m = m.replace("<application", f'<uses-permission android:name="{p}"/>\n    <application', 1)

# Voice search needs to see the phone's speech service.
if "android.speech.RecognitionService" not in m:
    q = '<intent><action android:name="android.speech.RecognitionService"/></intent>'
    if "<queries>" in m:
        m = m.replace("<queries>", "<queries>" + q, 1)
    else:
        m = m.replace("<application", "<queries>" + q + "</queries>\n    <application", 1)

# «استمع وردّد» needs the phone's text-to-speech engine.
if "android.intent.action.TTS_SERVICE" not in m:
    m = m.replace("<queries>", '<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>', 1)

extra = """
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
        <receiver android:name=".VerseWidgetProvider" android:exported="true" android:label="بيت اليوم">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/verse_widget_info" />
        </receiver>
        <receiver android:name=".VerseSmallWidget" android:exported="true" android:label="بيت اليوم (صغير)">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/versesmallwidget_info" />
        </receiver>
        <receiver android:name=".VerseLargeWidget" android:exported="true" android:label="بيت اليوم (كبير)">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/verselargewidget_info" />
        </receiver>
        <receiver android:name=".PicksWidget" android:exported="true" android:label="منتقيات تُقلَّب">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/pickswidget_info" />
        </receiver>
        <receiver android:name=".QawafiWidget" android:exported="true" android:label="قوافي">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/qawafiwidget_info" />
        </receiver>
"""
if "ScheduledNotificationReceiver" not in m:
    m = m.replace("</application>", extra + "    </application>", 1)
# a tap on a widget opens the app on what it shows (home_widget reads this action)
if "es.antonborri.home_widget.action.LAUNCH" not in m:
    m = re.sub(r'(<activity[^>]*android:name="\.MainActivity"[^>]*>)',
               r'\1\n            <intent-filter>\n                <action android:name="es.antonborri.home_widget.action.LAUNCH" />\n            </intent-filter>', m, count=1)
manifest.write_text(m, encoding="utf-8")
print("Manifest patched")

exec(open('tool/android_widgets.py', encoding='utf-8').read())

# --- build.gradle.kts: desugaring and the permanent signing key ---------
kts = Path("android/app/build.gradle.kts")
g = kts.read_text(encoding="utf-8")
if "isCoreLibraryDesugaringEnabled" not in g:
    g = re.sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", g, count=1)
if "desugar_jdk_libs" not in g:
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
if "keyProps" not in g:
    g = "import java.util.Properties\n" + g
    g = g.replace("android {", '''val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {''', 1)
    g = g.replace("    buildTypes {", '''    signingConfigs {
        if (keyProps.isNotEmpty()) {
            create("release") {
                storeFile = file(keyProps["storeFile"] as String)
                storePassword = keyProps["storePassword"] as String
                keyAlias = keyProps["keyAlias"] as String
                keyPassword = keyProps["keyPassword"] as String
            }
        }
    }

    buildTypes {''', 1)
    g = g.replace('signingConfig = signingConfigs.getByName("debug")',
                  'signingConfig = if (keyProps.isNotEmpty()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")', 1)
# R8 keep rules: stop release shrinking from removing WorkManager's Room database class.
pro = Path("android/app/proguard-rules.pro")
pro.write_text("""-keep class androidx.work.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class **_Impl { *; }
-dontwarn androidx.work.**
""", encoding="utf-8")
if "proguard-rules.pro" not in g:
    if "isMinifyEnabled" not in g:
        g = re.sub(r"(buildTypes\s*\{\s*release\s*\{)",
                   r'\1\n            isMinifyEnabled = true\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                   g, count=1)
    else:
        g = re.sub(r"(buildTypes\s*\{\s*release\s*\{)",
                   r'\1\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                   g, count=1)
kts.write_text(g, encoding="utf-8")
print("build.gradle.kts patched")

for d in ["drawable", "drawable-v21"]:
    lb = Path(f"android/app/src/main/res/{d}/launch_background.xml")
    if lb.exists():
        lb.write_text('''<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item><color android:color="#F7F4EE" /></item>
</layer-list>
''', encoding="utf-8")
print("Launch background set")
