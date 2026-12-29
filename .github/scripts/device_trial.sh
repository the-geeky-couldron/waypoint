#!/usr/bin/env bash
# Temporary: runs each device test class that CI leaves out on its own, twice, and prints what passes.
set -u
shard=$1; of=$2; out="$RUNNER_TEMP/trial"; mkdir -p "$out"
adb logcat -v time > "$out/device.log" 2>&1 &
mapfile -t classes < <(awk -v s="$shard" -v n="$of" 'NR%n==s' .github/device-trial.txt)
adb shell wm size 720x1520; adb shell wm density 280
results=app/build/outputs/androidTest-results/connected
run() {
  local class=$1 round=$2 start=$SECONDS code
  rm -rf "$results"; touch "$out/start"
  timeout 540 ./gradlew --console=plain -PtestBuildType=preview -Pandroid.injected.androidTest.leaveApksInstalledAfterRun=true :app:connectedPreviewAndroidTest -Pandroid.testInstrumentationRunnerArguments.class="$class" > "$out/$class.$round.log" 2>&1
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
        if problems: bad+=1; why.append(case.get('name')+': '+' '.join((problems[0].text or problems[0].get('message') or '').split())[:420])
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
for class in "${classes[@]}"; do
  run "$class" 1 && run "$class" 2
  adb wait-for-device
done
exit 0
