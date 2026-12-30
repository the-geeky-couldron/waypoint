#!/usr/bin/env bash
# Temporary: repeats the quest screens with the reward card at its old and its new place.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb shell wm size 720x1520; adb shell wm density 280
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell pm list packages | grep waypoint
if [ "$LAYOUT" = looks ]; then
python3 -m pip install --quiet --break-system-packages pillow
for look in "720x1520 280 1.0" "720x1280 320 1.0" "720x1560 320 1.6" "1520x720 280 1.0" "1280x720 320 1.0" "1600x2560 320 1.0" "1280x720 320 1.6"; do
set -- $look; adb shell wm size "$1"; adb shell wm density "$2"; adb shell settings put system font_scale "$3"; sleep 4; rm -f "$out"/shot-*.png
adb shell am instrument -w -e class $P.QuestUiFlowTest#rewardCardLeavesThePageControlsInReach $P.preview.test/androidx.test.runner.AndroidJUnitRunner > "$out/look.txt" 2>&1 &
for i in $(seq 10 45); do adb exec-out screencap -p > "$out/shot-$i.png"; sleep 0.2; done
wait
if grep -q "^OK (" "$out/look.txt"; then echo "TRIAL LOOK PASS $look"; else echo "TRIAL LOOK FAIL $look $(grep -m1 AssertionError "$out/look.txt" | cut -c1-260)"; fi
python3 - "$out" "$look" <<'PY'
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
    print('TRIAL SHOT',sys.argv[2].replace(' ','/'),shot.stem,base64.b64encode(data.getvalue()).decode(),flush=True)
PY
done
exit 0
fi
TESTS="QuestUiFlowTest#rewardCardLeavesThePageControlsInReach QuestUiFlowTest#rewardCardLeavesThePageControlsInReachSideways"
[ "$LAYOUT" = old ] || TESTS="$TESTS QuestUiFlowTest#everydayTasksTimersSharingAndWorldPreviews"
for round in $(seq 1 4); do
  for test in $TESTS; do
    adb shell rm -rf /sdcard/Android/data/$P.preview/files/quest-review
    start=$SECONDS
    r=$(timeout 260 adb shell am instrument -w -e class $P.$test $P.preview.test/androidx.test.runner.AndroidJUnitRunner 2>&1)
    if grep -q "^OK (" <<<"$r"; then v=PASS; else v=FAIL; fi
    echo "TRIAL $LAYOUT $round $v ${test##*#} $((SECONDS-start))s"
    [ $v = PASS ] && continue
    grep -E "Error|Exception|at $P" <<<"$r" | head -4 | cut -c1-260 | sed 's/^/TRIAL    why /'
    for f in missing-control failure; do
      adb pull /sdcard/Android/data/$P.preview/files/quest-review/$f.xml "$out/$round-$f.xml" > /dev/null 2>&1 || continue
      echo "TRIAL    screen $f: $(grep -oE '(text|content-desc)="[^"]+"' "$out/$round-$f.xml" | cut -d'"' -f2 | tr '\n' '|' | cut -c1-900)"
    done
  done
done
exit 0
