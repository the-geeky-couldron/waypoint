# iOS validation

This record covers the iOS preview **3.0.1**. Android's results in [the existing validation record](../docs/validation.md) apply to Android. Nothing here was checked on a real iPhone unless it says so.

Pending on iPhone: preview a route with large text and check the details and route choices remain reachable. Start guidance, pan, pinch and tilt in both orientations. The banner should stay put and follow should resume eight seconds after release.

## Automated checks

GitHub's macOS runners check every change to the iPhone app. The [iOS workflow](https://github.com/the-geeky-couldron/waypoint/actions/workflows/ios.yml) keeps the result for each revision, and a version can be released only after all of these pass.

| Check | What it covers |
| --- | --- |
| 150 core tests | Routing, guidance rules, transit, nearby and offline places, cursors, voices, quests, imports and saved data |
| 31 staging tests | Android's worlds, maps, fonts, recordings and translations arrive complete and match the originals |
| 23 native tests | Fonts, artwork, recordings, map styles, 3D models, voice effects, alerts and photos, inside the app on iOS |
| 18 screen tests | The flows listed below, in an iPhone simulator |
| Device build | A release build for arm64 iPhones, packaged without a signature and inspected (114 MiB) |

The core and staging tests also run on Linux. All 78 staged map styles pass the official MapLibre style validator, which is run by hand as shown below.

### Search and guidance regressions since 3.0.1

Five additional core tests cover pasted destinations, provider calls, numbered street addresses and aliases, generated ramp prompts in both unit systems and road names that contain a direction. The 150 tests above describe the released preview.

For a native check, paste a `geo:` URI with a leading space and verify that search waits for confirmation. On a synthetic route with no provider prompts, take a right exit onto Left Bank Road. Check the banner and listen for a right exit, not a left turn or a straight-ahead cue.

## What the simulator tests do

- **Portrait map:** drag the map during guidance, verify following stays paused through a new GPS fix, then tap Locate before the eight-second timeout.
- **Trip:** ask for permission, preview a made-up route, start it, take a wrong turn, get a new route, go to the background and arrive.
- **Other routes and transit:** choose another route on the map and plan a made-up bus trip.
- **Offline maps:** save a small area, turn off the app's connection, then find a saved place.
- **Nearby places and pins:** open a made-up place, use it as the destination, and tap a quest pin.
- **Quests:** complete, undo and rename across a relaunch, and wait for a real focus alert with the app in the background.
- **Cursors and controls:** draw the included 3D models and choose one, convert pictures and refuse unusable files, and change the size and side of the controls. Picking a file in the iOS file browser is not covered.
- **Worlds:** load all 78 day and night styles, and open all 38 worlds to look for buttons that overlap or leave the screen, also in landscape.
- **Languages and text size:** run the app in German, Hindi and Chinese, and with the largest accessibility text.

Trips, timetables and nearby places in these tests are made up, so they do not show whether the online services answer. The simulator can't show how speech sounds, how GPS behaves on a road, or whether guidance lasts with the screen locked.

## Problems these tests found

The first runs failed and led to fixes in the app: map code that the compiler on Intel Macs could not finish, button names that VoiceOver read in English in every language, the first spoken direction losing its world's effect, a question about notifications that never appeared, hidden MapLibre buttons offered to VoiceOver, a focus alert that was lost when the app noticed the end of the timer before iOS had shown it, and menus that closed or lost a tap whenever a position reading redrew the page. With ten readings a second the old settings page lost 24 of 24 picks, and with one a second 6 of 24. The new page lost none of 48.

The Intel runner has no graphics chip and is much slower. In December 2026, a full run there passed 36 of 39 native and screen tests. The other three ran out of time or were disturbed by a late GPS warning, and now allow for that. Use the Apple silicon runner for a result that counts.

## Device report

No device result exists for 3.0.1. On 5 November 2026, the device tester reported navigation working on an iPhone installed through LiveContainer with the earlier 0.2.0 preview. The supplied screenshots show the themed phone UI and rendered maps for Night City and Los Santos, with selected destinations and route preview controls. They are included in the [README](../README.md#ios-port-work-in-progress), with [capture and editing notes](../docs/images/ios/README.md).

The reported device is an iPhone 18 Pro on iOS 27.0.1, using LiveContainer. Its host version was not supplied. This is a user report without a recorded route or test checklist. The screenshots show destination selection rather than active guidance. They do not establish spoken output, rerouting, arrival, background use or full Android parity. No current-location capture was supplied. The 3.0.1 device checks remain pending.

## Still to check on an iPhone

Spoken directions with the ring switch off and the screen locked, real GPS and rerouting on a road, permission changes, saved data after an update, delivered quest alerts, shared links and installer refresh. Use the [device checklist](DEVICE_CHECKS.md). The new translations also need reading by native speakers.

Use synthetic fixtures or fixed public landmarks. Do not publish personal routes, coordinates, device identifiers or unredacted captures.

## Reproducing checks

With a full Xcode installation selected, run the core tests and build the device app:

```sh
swift test --package-path ios/WaypointKit
bash scripts/build_ios.sh
python3 scripts/check_repo_hygiene.py
python3 -m unittest discover -s scripts -p 'test_ios_*.py'
python3 scripts/verify_ios_package.py ios/build/release/Waypoint-iOS-unsigned.ipa
```

The [build guide](README.md#swiftpm-and-xtool) also documents the xtool route used for the local IPA. Core XCTest execution requires the XCTest framework/runtime; Command Line Tools alone do not include it.

To run the native parser and UI suites, generate the project and select an available iPhone simulator:

```sh
python3 scripts/prepare_ios.py
xcodegen generate --spec ios/project.yml
xcodebuild test -project ios/Waypoint.xcodeproj -scheme Waypoint \
  -destination 'platform=iOS Simulator,name=<available iPhone simulator>' \
  CODE_SIGNING_ALLOWED=NO
```

For style validation, install the existing validator dependency and check the staged styles:

```sh
npm ci --prefix tools/style-validation
python3 scripts/prepare_ios.py
node - <<'JS'
const fs = require('node:fs');
const {validateStyleMin} = require('./tools/style-validation/node_modules/@maplibre/maplibre-gl-style-spec');
let failures = 0;
for (const name of fs.readdirSync('ios/Generated/styles').filter(name => name.endsWith('.json'))) {
  const errors = validateStyleMin(JSON.parse(fs.readFileSync(`ios/Generated/styles/${name}`, 'utf8')));
  for (const error of errors) console.error(`${name}: ${error.message}`);
  failures += errors.length;
}
console.log(`${failures} style errors`);
process.exitCode = failures ? 1 : 0;
JS
```

Record the command, result, source revision and test environment when adding evidence. Keep failures and tests that have not run visible in the record.
