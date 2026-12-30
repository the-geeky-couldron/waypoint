#!/usr/bin/env bash
# Temporary: repeat the final settings test after the test that turns the phone.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
adb shell cmd window logging enable-text WM_DEBUG_ORIENTATION 2>&1 | head -2
adb logcat -G 16M
for n in 1 2 3 4; do
  t=$SECONDS
  timeout 420 adb shell am instrument -w -e class "$P.QuestUiFlowTest#rewardCardLeavesThePageControlsInReachSideways,$P.AndroidAutoSettingsUiTest" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/$n.txt" 2>&1
  echo "TRIAL run $n $((SECONDS-t))s $(grep -m2 -E "^OK|AssertionError|Exception|^Error" "$out/$n.txt" | tr '\n' ' ' | cut -c1-300) after: $(adb shell cmd window user-rotation | tr -d '\r') $(adb shell cmd window fixed-to-user-rotation | tr -d '\r')"
done
exit 0
