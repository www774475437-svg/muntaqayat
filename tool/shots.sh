#!/bin/bash
# Runs the SHOTS build on the emulator and brings back the pictures the app took of its own pages.
P=com.muntaqayat.muntaqayat
adb install build/app/outputs/flutter-apk/app-debug.apk
adb shell wm size 1290x2796
adb shell wm density 480
adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
mkdir -p out
for i in $(seq 1 75); do
  sleep 10
  adb logcat -d | grep -q "SHOTS DONE" && break
  [ $i = 6 ] && adb exec-out screencap -p > out/screen_1min.png
done
adb logcat -d | grep -E "SAVED|SHOTS DONE" | head -30
echo "---- flutter log"; adb logcat -d -s flutter:V | tail -40
echo "---- crashes"; adb logcat -d -b crash | tail -30
adb shell pidof $P || echo "NOT RUNNING"
for f in $(adb shell run-as $P ls app_flutter | tr -d '\r' | grep '^shot_'); do adb exec-out run-as $P cat app_flutter/$f > out/$f; done
adb exec-out screencap -p > out/screen_last.png
ls -l out
exit 0
