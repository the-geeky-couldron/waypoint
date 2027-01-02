#!/usr/bin/env bash
# Temporary: the car map's direction, and the update test on the last day of the holiday theme and the day after.
set -u
arm=$1; P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
run() { name=$1; shift; t=$SECONDS; adb logcat -c
  timeout 600 adb shell am instrument -w "$@" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/r.txt" 2>&1
  echo "TRIAL $arm $name $((SECONDS-t))s $(grep -E "^OK|^Tests run|AssertionError|Exception|^Error|^[0-9]+\) " "$out/r.txt" | sort -u | tr '\n' ' ' | cut -c1-900)"
  adb logcat -d -s WaypointTrial:I | grep WaypointTrial | sed 's/.*WaypointTrial[^:]*: /TRIAL LOG /' | head -12; }
if [ "$arm" = car ]; then
  for n in 1 2 3; do run "direction-$n" -e class "$P.CarMapRenderingTest#mapWithoutATripTurnsWithTheCarUnlessNorthUpIsOn"; done
  run render -e class "$P.CarMapRenderingTest,$P.CarMotionContinuityTest,$P.CarPermissionRecoveryTest"
else
  for n in 1 2; do for day in 2027-01-01T12:00:00Z 2027-01-02T12:00:00Z; do for test in old new; do
    run "$day-$test-$n" -e day "$day" -e scroll "$test" -e class "$P.UpdateUiTest"; done; done; done
fi
exit 0
