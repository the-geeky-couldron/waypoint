#!/usr/bin/env bash
# Temporary: runs each device test class that CI leaves out on its own, twice, and prints what passes.
set -u
shard=$1; of=$2; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb logcat -v time > "$out/device.log" 2>&1 &
mapfile -t classes < <(awk -v s="$shard" '$1==s {print $2}' .github/device-trial.txt)
adb shell wm size 720x1520; adb shell wm density 280
results=app/build/outputs/androidTest-results/connected
run() {
  local class=$1 round=$2 start=$SECONDS code
  rm -rf "$results"; touch "$out/start"
  timeout 1500 ./gradlew --console=plain -PtestBuildType=preview -Pandroid.injected.androidTest.leaveApksInstalledAfterRun=true :app:connectedPreviewAndroidTest -Pandroid.testInstrumentationRunnerArguments.class="$class" > "$out/${class:0:60}.$round.log" 2>&1
  code=$?
  python3 - "$class" "$round" "$code" $((SECONDS-start)) "$results" <<'P'
import sys
from pathlib import Path
from xml.etree import ElementTree
name,round_,code,took,root=sys.argv[1:]
total=bad=skipped=0; why=[]
for report in Path(root).rglob('*.xml'):
    try: cases=ElementTree.parse(report).getroot().iter('testcase')
    except ElementTree.ParseError: continue
    for case in cases:
        total+=1
        problems=case.findall('failure')+case.findall('error')
        if case.find('skipped') is not None: skipped+=1
        if problems: bad+=1; why.append(case.get('classname','').split('.')[-1]+'.'+case.get('name')+': '+' '.join((problems[0].text or problems[0].get('message') or '').split())[:420])
print(f"TRIAL round {round_} {'PASS' if code=='0' and total and not bad else 'FAIL'} {name.removeprefix('com.waypoint.app.')} tests={total} failed={bad} skipped={skipped} exit={code} {took}s",flush=True)
for line in why: print('TRIAL    why',line,flush=True)
P
  if [ $code != 0 ]; then
    rm -rf "$out/files"; adb pull /sdcard/Android/data/com.waypoint.app.preview/files "$out/files" > /dev/null 2>&1
    find "$out/files" -name '*.xml' -newer "$out/start" 2>/dev/null | head -3 | while read -r dump; do
      echo "TRIAL    seen $(basename "$dump"): $(grep -oE '(text|content-desc)="[^"]+"' "$dump" | cut -d'"' -f2 | sort -u | tr '\n' '|' | cut -c1-600)"
    done
  fi
  adb uninstall com.waypoint.app.preview > /dev/null 2>&1; adb uninstall com.waypoint.app.preview.test > /dev/null 2>&1
  return $code
}
python3 -m pip install --quiet --break-system-packages pillow
# A failed class runs once more with pictures of the last seconds, so that the timed rounds stay undisturbed.
watched() {
  local live="$out/live"; rm -rf "$live"; mkdir -p "$live"
  ( while true; do adb exec-out screencap -p > "$live/$(date +%s%3N).png" 2>/dev/null; sleep 1.5; done ) & local camera=$!
  run "$1" 3; kill "$camera"; wait "$camera" 2>/dev/null
  python3 - "$live" <<'P'
import base64, io, sys
from pathlib import Path
from PIL import Image
kept=[]; seen=set()
for shot in sorted(Path(sys.argv[1]).glob('*.png'),reverse=True):
    try: image=Image.open(shot).convert('RGB').resize((252,532))
    except Exception: continue
    key=image.resize((21,44)).convert('L').point(lambda v: v//32).tobytes()
    if key in seen: continue
    seen.add(key); kept.append((shot.stem,image))
    if len(kept)==9: break
for name,image in reversed(kept):
    data=io.BytesIO(); image.save(data,'JPEG',quality=45)
    print('TRIAL SHOT',name,base64.b64encode(data.getvalue()).decode(),flush=True)
P
}
for class in "${classes[@]}"; do
  if run "$class" 1; then run "$class" 2 || watched "$class"; else watched "$class"; fi
  adb wait-for-device
done
grep -aoE 'WaypointInsets.*' "$out/device.log" | sed -E 's/\( *[0-9]+\)//' | sort | uniq -c | sort -rn | head -8 | sed 's/^/TRIAL INSETS /'
exit 0
