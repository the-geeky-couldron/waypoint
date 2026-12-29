#!/usr/bin/env bash
# Temporary: repeats the end of the welcome pages and prints what the app does when the map does not open.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb shell wm size 720x1520; adb shell wm density 280
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
if [ "$LAYOUT" = pictures ]; then
  python3 -m pip install --quiet --break-system-packages pillow
  for look in "720x1520 280 1.0" "720x1280 320 1.0" "720x1560 320 1.3" "1520x720 280 1.0"; do
    set -- $look; adb shell wm size "$1"; adb shell wm density "$2"; adb shell settings put system font_scale "$3"; sleep 3
    adb shell am instrument -w -e class $P.WelcomePicturesTrial $P.preview.test/androidx.test.runner.AndroidJUnitRunner 2>&1 | grep -E "^OK|Error|Exception|at $P" | head -5 | sed "s/^/TRIAL PICTURES $1 /"
    rm -rf "$out/pictures"; adb pull /sdcard/Android/data/$P.preview/files/pictures "$out/pictures" > /dev/null 2>&1
    python3 - "$out/pictures" "$1@$2x$3" <<'PY'
import base64, io, sys
from pathlib import Path
from PIL import Image
for shot in sorted(Path(sys.argv[1]).glob('*.png')):
    image=Image.open(shot).convert('RGB'); image.thumbnail((520,620))
    data=io.BytesIO(); image.save(data,'JPEG',quality=50)
    print('TRIAL SHOT',sys.argv[2],shot.stem,base64.b64encode(data.getvalue()).decode(),flush=True)
PY
  done
  exit 0
fi
for round in $(seq 1 4); do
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
