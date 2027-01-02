#!/usr/bin/env bash
# Temporary: the update test on fresh installs, with and without reading the card afresh.
set -u
arm=$1; P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
for n in 1 2 3 4; do for cache in keep clear; do
  adb uninstall $P.preview > /dev/null 2>&1; adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null; t=$SECONDS
  timeout 300 adb shell am instrument -w -e cache "$cache" -e class "$P.UpdateUiTest" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/r.txt" 2>&1
  echo "TRIAL $arm-$n cache=$cache $((SECONDS-t))s $(grep -E "^OK|AssertionError|Exception|^Error" "$out/r.txt" | sort -u | tr '\n' ' ' | cut -c1-300)"
done; done
exit 0
