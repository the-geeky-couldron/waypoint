#!/usr/bin/env bash
# Temporary: the corrected map with the arrival journey, and with every map test in its usual order.
set -u
arm=$1; P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
run() { t=$SECONDS
  timeout 2400 adb shell am instrument -w -e class "$2" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/r.txt" 2>&1
  echo "TRIAL $arm $1 $((SECONDS-t))s $(grep -E "^OK|^Tests run|AssertionError|Exception|^Error|^[0-9]+\) " "$out/r.txt" | sort -u | tr '\n' ' ' | cut -c1-1500)"; }
if [ "$arm" = maps ]; then run all "$(python3 scripts/device_tests.py list maps)"; else for n in 1 2 3; do run "$n" "$P.NavigationJourneyTest"; done; run screen "$P.MainScreenBehaviourTest,$P.MapOrientationTest"; fi
exit 0
