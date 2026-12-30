#!/usr/bin/env bash
# Temporary: repeat the Android Auto settings test after the quest tests and log what turns the screen.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
adb shell cmd window logging enable-text WM_DEBUG_ORIENTATION 2>&1 | head -2
adb logcat -G 16M
end=$((SECONDS+1500)); n=0; bad=0
while [ $SECONDS -lt $end ]; do
  n=$((n+1)); adb logcat -c; t=$SECONDS
  timeout 420 adb shell am instrument -w -e class "$P.QuestUiFlowTest,$P.AndroidAutoSettingsUiTest" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/$n.txt" 2>&1
  r=$(grep -m1 -E "^OK|AssertionError|Exception|Error" "$out/$n.txt" | cut -c1-260)
  echo "TRIAL run $n $((SECONDS-t))s $r"
  adb logcat -d -s WaypointTrial:W | grep "WaypointTrial" | sed 's/^/TRIAL    /' | cut -c1-900
  if grep -q "Actual layout orientation" "$out/$n.txt"; then
    bad=$((bad+1))
    adb logcat -d -v time | grep -n "TestRunner: started: setupRemains" | tail -1
    adb logcat -d -v time | sed -n '/started: setupRemains/,/TrialEnd/p' | grep -aiE "rotation|orientation|TestRunner|WaypointTrial|font|DisplayManager|overrid|Config changes" | cut -c1-420 | sed 's/^/TRIAL LOG /' | tail -n 170
    [ $bad -ge 2 ] && break
  fi
done
echo "TRIAL TOTAL runs=$n orientation-failures=$bad"
exit 0
