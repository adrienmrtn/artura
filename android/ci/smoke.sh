#!/bin/bash
# Installs the release APK on the running emulator, opens the app twice and fails if it crashes
# or is not on screen. Run by the "Android release check" workflow.
set -u
APK="$1"
OUT="${2:-smoke}"
PKG=com.vikstudios.artura
mkdir -p "$OUT"
fail=0

adb install -r "$APK" || exit 1
adb logcat -c

for run in 1 2; do
  adb shell am start -W -n $PKG/.app.MainActivity --ez noAnalytics true  # kept out of the statistics
  sleep 25
  adb exec-out screencap -p > "$OUT/launch$run.png"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > "$OUT/ui$run.xml"
  echo "--- launch $run: texts on screen"
  grep -o 'text="[^"]\+"\|content-desc="[^"]\+"' "$OUT/ui$run.xml" | sort -u | head -40
  if [ -z "$(adb shell pidof $PKG)" ]; then echo "::error::launch $run: the app is not running"; fail=1; fi
  if ! adb shell dumpsys activity activities | grep -i 'resumed' | grep -q $PKG; then
    echo "::error::launch $run: the app is not on screen"; fail=1
  fi
  adb shell am force-stop $PKG
done

adb logcat -d > "$OUT/logcat.txt"
if grep -q "FATAL EXCEPTION\|ANR in $PKG" "$OUT/logcat.txt"; then
  echo "::error::crash or freeze found in the device log"
  grep -A 40 "FATAL EXCEPTION\|ANR in $PKG" "$OUT/logcat.txt" | head -200
  fail=1
fi
echo "--- warnings and errors of the app"
grep -E " [EW] " "$OUT/logcat.txt" | grep -i "artura\|AndroidRuntime\|Purchases\|Billing\|ProStore" | head -80
exit $fail
