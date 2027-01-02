#!/usr/bin/env bash
# Temporary: how the map moves when a driver passes the destination, with the released and the corrected camera.
set -u
arm=$1; P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t -g app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell wm size 720x1520; adb shell wm density 280; sleep 4
run() { adb logcat -c; t=$SECONDS
  timeout 300 adb shell am instrument -w -e class "$2" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/r.txt" 2>&1
  echo "TRIAL $arm $1 $((SECONDS-t))s $(grep -E "^OK|^Tests run|AssertionError|Exception|^Error|^[0-9]+\) " "$out/r.txt" | sort -u | tr '\n' ' ' | cut -c1-900)"
  adb logcat -d -s WaypointTrial:I | grep WaypointTrial | sed 's/.*WaypointTrial[^:]*: /TRIAL LOG /' | head -40; }
run app "$P.TrialArrivalTest"
for n in 1 2 3; do run "arrival-$n" "$P.MapFollowingTest#drivingOnAfterArrivalKeepsTheMapWithTheTraveller"; run "preview-$n" "$P.MapFollowingTest#routePreviewOnTheMoveStaysStill"; done
run journey "$P.NavigationJourneyTest"
if [ "$arm" = new ]; then run following "$P.MapFollowingTest"; run orientation "$P.MapOrientationTest"; run tilt "$P.TiltRecentreTest"; run worlds "$P.MapLocateWorldsTest"; fi
exit 0
