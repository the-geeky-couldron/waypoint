#!/usr/bin/env bash
# Temporary: compare the old and the corrected Android Auto settings test, and log who changes the rotation.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
adb shell cmd window logging enable-text WM_DEBUG_ORIENTATION 2>&1 | head -2
adb logcat -G 16M
for n in 1 2 3; do for arm in old new; do
  adb logcat -c; t=$SECONDS
  timeout 420 adb shell am instrument -w -e arm $arm -e class "$P.QuestUiFlowTest#rewardCardLeavesThePageControlsInReachSideways,$P.AndroidAutoSettingsUiTest" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/$n-$arm.txt" 2>&1
  wrong=$(adb logcat -d -s WaypointTrial:W | grep -c "WRONG")
  echo "TRIAL run $n arm=$arm $((SECONDS-t))s wrong=$wrong $(grep -m2 -E "^OK|AssertionError|Exception|^Error" "$out/$n-$arm.txt" | tr '\n' ' ' | cut -c1-300)"
  adb logcat -d -v time | grep -aiE "WaypointTrial|freezeDisplayRotation|thawDisplayRotation|freezeRotation|thawRotation|setUserRotation|caller=|(Unf|F)reezing rotation|Setting orientation" | cut -c1-520 | sed 's/^/TRIAL LOG /' | head -n 90
done; done
adb shell cmd window help | grep -iE "rotation" | sed 's/^/TRIAL HELP /'
exit 0
