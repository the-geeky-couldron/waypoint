#!/usr/bin/env bash
# Temporary: repeats the end of the welcome pages and prints what the app does when the map does not open.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb shell wm size 720x1520; adb shell wm density 280
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
for round in $(seq 1 7); do
  for test in OnboardingIssuesTest#welcomeButtonsStayAboveAndroidsNavigationBar OnboardingIssuesTest#multipleFavoritesSurviveBackRecreationAndCompletion WelcomeUiTest#welcomeSelectsAWorldBeforeOpeningTheMap; do
    adb logcat -c; start=$SECONDS
    r=$(timeout 240 adb shell am instrument -w -e class $P.$test $P.preview.test/androidx.test.runner.AndroidJUnitRunner 2>&1)
    if grep -q "^OK (" <<<"$r"; then v=PASS; else v=FAIL; fi
    echo "TRIAL $LAYOUT $round $v ${test##*#} $((SECONDS-start))s"
    [ $v = PASS ] || grep -E "Error|Exception|at $P" <<<"$r" | head -5 | cut -c1-300 | sed 's/^/TRIAL    why /'
    adb logcat -d -v time > "$out/$round-${test##*#}.log"
    grep -aE "WaypointStuck" "$out/$round-${test##*#}.log" | sed -E 's/^[0-9-]+ //; s/W\/WaypointStuck\( *[0-9]+\)//' | cut -c1-1800 | sed 's/^/TRIAL    /'
    [ $v = PASS ] || grep -aE "FATAL|ANR in|START u0|ImmersiveMode" "$out/$round-${test##*#}.log" | tail -25 | cut -c1-260 | sed 's/^/TRIAL    log /'
  done
done
exit 0
