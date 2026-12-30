#!/usr/bin/env bash
# Temporary: pictures of the Polish screens.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out/shots"
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
python3 -m pip install --quiet --break-system-packages pillow
adb shell wm size 720x1280; adb shell wm density 320; sleep 4; adb logcat -c
for l in pl it pt; do
  adb shell pm clear $P.preview > /dev/null
  timeout 200 adb shell am instrument -w -e language $l -e class "$P.PolishPicturesTest#a_welcome" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/w.txt" 2>&1
  adb shell "mkdir -p /sdcard/Download/$l; cp /sdcard/Android/data/$P.preview/cache/*.png /sdcard/Download/$l/"; adb pull "/sdcard/Download/$l" "$out/shots/" > /dev/null 2>&1
  for f in "$out/shots/$l"/*.png; do mv "$f" "$out/shots/$l-$(basename "$f")"; done
done
adb shell rm -rf "/sdcard/Android/data/$P.preview/cache"
for t in b_pages; do
  timeout 400 adb shell am instrument -w -e world "$WORLD" -e class "$P.PolishPicturesTest#$t" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/$t.txt" 2>&1
  echo "TRIAL $WORLD $t $(grep -m1 -E "^OK|AssertionError|Exception|Error" "$out/$t.txt" | cut -c1-300)"
done
adb logcat -d -s WaypointTrial:W | grep WaypointTrial | sed 's/.*WaypointTrial[^:]*: /TRIAL    /'
adb pull /sdcard/Android/data/$P.preview/cache "$out/shots/" > /dev/null 2>&1
python3 - "$out/shots" "$WORLD" <<'PY'
import base64, io, sys
from pathlib import Path
from PIL import Image
for shot in sorted(Path(sys.argv[1]).rglob('*.png')):
    image=Image.open(shot).convert('RGB'); image.thumbnail((420,760)); data=io.BytesIO(); image.save(data,'JPEG',quality=62)
    print('TRIAL SHOT',sys.argv[2],shot.stem,base64.b64encode(data.getvalue()).decode(),flush=True)
PY
exit 0
