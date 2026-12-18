#!/bin/bash
# Runs the SHOTS build on the emulator and brings back the pictures the app took of its own pages.
# The screen is kept light (430x932 points at 2x); the app draws its pictures at 3x itself.
P=com.muntaqayat.muntaqayat
A="timeout 40 adb"
$A install build/app/outputs/flutter-apk/app-debug.apk
$A shell wm size 860x1864
$A shell wm density 320
$A logcat -c
$A shell monkey -p $P -c android.intent.category.LAUNCHER 1 > /dev/null
mkdir -p out
pull() {
  for f in $($A shell run-as $P ls app_flutter 2>/dev/null | tr -d '\r' | grep '^shot_'); do
    [ -s out/$f ] || { $A exec-out run-as $P cat app_flutter/$f > out/$f.part && mv out/$f.part out/$f; }
  done
}
for i in $(seq 1 40); do
  sleep 8
  pull
  $A logcat -d 2>/dev/null | grep -q "SHOTS DONE" && break
  $A get-state > /dev/null 2>&1 || { echo "the emulator is gone"; break; }
done
sleep 3; pull
$A logcat -d | grep -E "SAVED|SHOTS DONE" | head -30
echo "---- flutter log"; $A logcat -d -s flutter:V | tail -25
rm -f out/*.part
ls -l out
exit 0
