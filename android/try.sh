#!/bin/bash
# Installs the APK on the running emulator, tries several screen sizes and fails if the app crashed.
set -e
mkdir -p shots; APP=com.overhead.tracker; N=$1
adb install -r Overhead.apk
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put system accelerometer_rotation 0
shot() { adb exec-out screencap -p > "shots/$N-$1.png"; }
size() { adb shell wm size "$1"; adb shell wm density "$2"; sleep 8; }
adb shell am start -W -n $APP/.MainActivity
sleep 45; shot first
size 1080x2400 420; shot upright
adb shell settings put system user_rotation 1; sleep 10; shot sideways
size 640x1136 320; shot small
size 1600x2560 320; shot tablet
adb shell settings put system user_rotation 0; sleep 6; shot tablet-upright
size 1080x2400 420
# MENU is in the top right corner.
adb shell input tap 1030 130; sleep 4; shot menu
adb shell input keyevent BACK; sleep 2
adb shell am start -a android.intent.action.VIEW -d "'overhead://location?lat=51.47&lon=-0.45'"; sleep 25; shot london
# The minus button, in the corner of the map.
adb shell input tap 1003 979; sleep 12; shot zoomout
adb shell input keyevent HOME; sleep 3; adb shell am start -W -n $APP/.MainActivity; sleep 5; shot back
# The Christmas look, through MENU, is covered by the drawing tests.
adb shell dumpsys meminfo $APP | grep -E "TOTAL" | head -2
adb shell pidof $APP
adb logcat -d -b crash | tee "shots/$N-crash.txt"
! grep -q "$APP" "shots/$N-crash.txt"
