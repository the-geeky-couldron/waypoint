#!/usr/bin/env bash
# Temporary: prints where the bottom buttons and Android's bar really stand.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
python3 -m pip install --quiet --break-system-packages pillow
echo "TRIAL navigation mode $(adb shell settings get secure navigation_mode)"
for look in "720x1520 280 Sideways buttons" "720x1520 280 Sideways gestures" "1600x2560 320 - buttons" "1600x2560 320 Sideways gestures" "720x1520 280 - gestures" "720x1520 280 Sideways buttons"; do
  set -- $look; adb shell wm size "$1"; adb shell wm density "$2"; o=com.android.internal.systemui.navbar.threebutton; [ "$4" = buttons ] || o=com.android.internal.systemui.navbar.gestural; adb shell cmd overlay enable-exclusive --category $o; sleep 6; [ "$3" = - ] && turn= || turn=$3; echo "TRIAL navigation mode $(adb shell settings get secure navigation_mode)"; adb logcat -c; rm -f "$out"/shot-*.png
  adb shell am instrument -w -e class "$P.QuestUiFlowTest#rewardCardLeavesThePageControlsInReach$turn" $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/look.txt" 2>&1 &
  for i in $(seq 10 45); do adb exec-out screencap -p > "$out/shot-$i.png"; sleep 0.2; done
  wait
  if grep -q "^OK (" "$out/look.txt"; then v=PASS; else v=FAIL; fi
  echo "TRIAL LOOK $LAYOUT $v $look $(grep -m1 -E "AssertionError|Exception" "$out/look.txt" | cut -c1-300)"
  adb logcat -d -s WaypointTrial:W | grep WaypointTrial | sed 's/.*WaypointTrial[^:]*: /TRIAL    /'
  python3 - "$out" "$LAYOUT $look" <<'PY'
import base64, io, sys
from pathlib import Path
from PIL import Image, ImageChops
last=None
for shot in sorted(Path(sys.argv[1]).glob('shot-*.png')):
    try: image=Image.open(shot).convert('RGB')
    except Exception: continue
    image.thumbnail((560,620)); small=image.resize((40,80))
    if last and max(ImageChops.difference(small,last).convert('L').getdata())<40: continue
    last=small; data=io.BytesIO(); image.save(data,'JPEG',quality=50)
    print('TRIAL SHOT',sys.argv[2].strip().replace(' ','/'),shot.stem,base64.b64encode(data.getvalue()).decode(),flush=True)
PY
done
exit 0
