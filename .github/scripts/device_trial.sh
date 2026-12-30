#!/usr/bin/env bash
# Temporary: repeats the quest screens with the reward card at its old and its new place.
set -u
P=com.waypoint.app; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb shell wm size 720x1520; adb shell wm density 280
adb install -r -t app/build/outputs/apk/preview/app-preview.apk > /dev/null
adb install -r -t app/build/outputs/apk/androidTest/preview/app-preview-androidTest.apk > /dev/null
adb shell pm list packages | grep waypoint
for round in $(seq 1 6); do
  for test in QuestUiFlowTest#rewardCardLeavesTheTitleBarInReach QuestUiFlowTest#everydayTasksTimersSharingAndWorldPreviews; do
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
# Pictures of the card, taken while its test runs once more.
python3 -m pip install --quiet --break-system-packages pillow
adb shell am instrument -w -e class $P.QuestUiFlowTest#rewardCardLeavesTheTitleBarInReach $P.preview.test/androidx.test.runner.AndroidJUnitRunner > /dev/null 2>&1 &
for i in $(seq 10 45); do adb exec-out screencap -p > "$out/shot-$i.png"; sleep 0.3; done
wait
python3 - "$out" <<'PY'
import base64, io, sys
from pathlib import Path
from PIL import Image, ImageChops
last=None
for shot in sorted(Path(sys.argv[1]).glob('shot-*.png')):
    try: image=Image.open(shot).convert('RGB')
    except Exception: continue
    image.thumbnail((420,760)); small=image.resize((40,80))
    if last and max(ImageChops.difference(small,last).convert('L').getdata())<40: continue
    last=small; data=io.BytesIO(); image.save(data,'JPEG',quality=50)
    print('TRIAL SHOT',shot.stem,base64.b64encode(data.getvalue()).decode(),flush=True)
PY
exit 0
