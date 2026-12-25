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
# The bells play with the Christmas look, stop in the background, and stop with any other look.
adb shell wm size reset; adb shell wm density reset; sleep 8 # older versions read taps in the screen's own size
read W H <<< "$(adb shell wm size | head -1 | grep -oE '[0-9]+x[0-9]+' | tr x ' ')"
seek() { # finds words on the page, scrolling down to them, and taps them
  local WORDS=$1
  for i in $(seq 1 14); do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    B=$(adb exec-out cat /sdcard/ui.xml | tr '>' '\n' | grep "text=\"$WORDS\"" | head -1 | grep -o 'bounds="[^"]*"' | grep -oE '[0-9]+' | tr '\n' ' ')
    if [ -n "$B" ]; then set -- $B; [ $(($4 - $2)) -gt 8 ] && { adb shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2)); sleep 3; return 0; }; fi
    adb shell input swipe $((W / 2)) $((H * 7 / 10)) $((W / 2)) $((H * 4 / 10)) 600; sleep 1
  done; echo "not found: $WORDS"; shot lost; return 1; }
# Android 8 writes "type:... -- u/pid:1/2 -- state:started", newer versions leave out the dashes.
playing() { adb shell dumpsys audio > audio.txt < /dev/null; grep "MediaPlayer" audio.txt | grep -cE "/$PID( --)? state:started" || true; }
expect() { # looks five times, a second apart; one odd reading is allowed
  PID=$(adb shell pidof $APP < /dev/null | tr -d '\r'); SEEN=""; RIGHT=0
  for i in 1 2 3 4 5; do P=$(playing); SEEN="$SEEN $P"; [ "$P" = "$2" ] && RIGHT=$((RIGHT + 1)); sleep 1; done
  echo "MUSIC $1: expected $2, saw$SEEN"
  [ $RIGHT -ge 4 ] || { echo "pid $PID"; grep -iE -A12 "players:|playbackconf" audio.txt | head -30; exit 1; }; }
expect "classic look" 0
seek MENU; seek "CHANGE COLOURS"; seek CHRISTMAS; shot christmaspage; expect "christmas" 1
adb shell input keyevent HOME; sleep 4; expect "in the background" 0
adb shell am start -W -n $APP/.MainActivity; sleep 30; expect "back again, after a loop" 1
adb shell input keyevent BACK; sleep 4; shot christmas; expect "on the display" 1
seek MENU; seek "CHANGE COLOURS"; seek CLASSIC; expect "classic again" 0
adb shell dumpsys meminfo $APP | grep -E "TOTAL" | head -2
adb shell pidof $APP
adb logcat -d -b crash | tee "shots/$N-crash.txt"
! grep -q "$APP" "shots/$N-crash.txt"
