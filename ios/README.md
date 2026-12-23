# Waypoint for iOS

A native SwiftUI app for iPhone and iPad on iOS 17 or later, started by a community contributor in [pull request #13](https://github.com/the-geeky-couldron/waypoint/pull/13). It has the same version number as the Android app and shares its MapLibre styles, map fonts, patterns and online providers, with Ferrostar 0.59.0 for guidance.

It has the phone features of Waypoint for Android, including offline maps, transit, nearby places, imported cursors, Quests and eight languages. Read the [feature comparison](PARITY.md) for the few differences. The [validation record](VALIDATION.md) lists completed checks and tests that still need to run.

This is an experimental preview. Navigation was reported working through LiveContainer on 0.2.0, and [device screenshots](../docs/images/ios/README.md) show the Night City and Los Santos phone UI. Speech, background guidance and GPS edge cases still need checks on a real iPhone. CarPlay, Android's APK installer and satellite counts are outside this port. The GitHub README's promotional artwork shows Android; its iOS section contains the device screenshots.

## Install through SideStore or AltStore Classic

1. Set up [SideStore](https://docs.sidestore.io/docs/installation/install) or [AltStore Classic](https://faq.altstore.io/altstore-classic/your-altstore) using its official instructions. Enable Developer Mode on the device if the installer requests it.
2. Open [upstream Releases](https://github.com/the-geeky-couldron/waypoint/releases) and look for an `ios-v*` preview containing **Waypoint-iOS-unsigned.ipa**. Newer test builds are attached to each passing run of the [iOS workflow](https://github.com/the-geeky-couldron/waypoint/actions/workflows/ios.yml) for 14 days; downloading it needs a GitHub account.
3. In SideStore or AltStore Classic, open **My Apps**, tap **+**, and choose the downloaded IPA. The installer signs it with your account and installs it.
4. Open Waypoint, choose a world and tap **Open map**. Tap **Locate**, allow location access with **Precise Location** enabled, then search for a destination or hold the map to drop a pin.
5. Choose Car, Motorcycle, Bicycle or Walk, tap **Preview route**, and review it before starting navigation.

An existing installation opens directly into the new themed HUD. Use **Settings → Replay introduction** to see the expanded onboarding. Each world arranges Search, Worlds, Saved, Settings, Locate and map tilt differently. The introduction supports multiple favourite games and keeps those preferences on the device.

To open a shared `geo:` or `google.navigation:` destination, paste it into **Search places** and tap **Open shared destination**. Review the confirmation before allowing a lookup or route preview. Direct external dispatch depends on your installer/LiveContainer host. An import never replaces active guidance. Updates appear as release links; install the newer IPA through your existing installer.

The IPA is unsigned and cannot be installed by tapping it directly in Files. It contains one arm64 device app, no app extensions and no restricted CarPlay entitlement. SideStore/AltStore handles signing and refresh. Free-account signatures normally need refreshing within seven days; follow the installer's current guidance and account limits. AltStore PAL is a different distribution system and does not use the IPA-import route described here.

LiveContainer can also import the IPA. Navigation is reported working there, with device captures of the themed maps and destination controls. See the [validation record](VALIDATION.md#device-report) for the report's scope and remaining checks. Keep the same app container when updating to retain local data, and manage location permission on the LiveContainer instance hosting Waypoint.

For updates, import the newer IPA using the same installer, account and app identity. Avoid deleting the existing app if you want to keep its saved places. Checksums are published in **SHA256SUMS-iOS**:

```sh
shasum -a 256 -c SHA256SUMS-iOS
```

## Location troubleshooting

If the position becomes stale, tap **Locate** to restart location acquisition. Keep the app in the foreground and allow time for a precise fix with a clear view of the sky. A cached position stays marked stale until a new reading arrives; route preview and navigation still require a fresh, accurate fix.

Map loading uses an independent connection to the tile provider. If the map is blank, wait for the loading message and tap **Retry map**. Map errors are shown separately from GPS warnings, so a location issue cannot hide a map-loading failure. Check connectivity to `tiles.openfreemap.org` if loading fails across all worlds.

When running inside **LiveContainer**, check **iOS Settings → Privacy & Security → Location Services → LiveContainer** (or the specific LiveContainer instance hosting the app). Allow **While Using the App** and enable **Precise Location**, then reopen Waypoint and tap **Locate**. Guest apps share the host's permissions; see [LiveContainer's permission discussion](https://github.com/LiveContainer/LiveContainer/issues/401). Background location while hosted still needs separate device validation. A direct SideStore/AltStore installation can help distinguish host-specific behavior.

## Build

### SwiftPM and xtool

An unsigned IPA can also be built with [xtool](https://github.com/xtool-org/xtool), using the existing Command Line Tools as the host toolchain and the iOS platform files from a user-folder Xcode installation. This path was tested with xtool 1.24.0, Swift 6.4 Command Line Tools and Xcode 27.2 in `~/Applications`, without administrator access.

Install xtool from its official release or Homebrew tap, and ensure your Xcode app contains the iOS SDK. Then run:

```sh
bash scripts/build_ios_xtool.sh
```

If xtool is not on your `PATH`, or Xcode is in another location:

```sh
WAYPOINT_XTOOL="/path/to/xtool.app/Contents/MacOS/xtool" \
WAYPOINT_XCODE_APP="$HOME/Applications/Xcode.app" \
bash scripts/build_ios_xtool.sh
```

The script uses Swift Build through xtool, stages iOS platform links under the ignored `ios/build/` directory, and packages `ios/build/release/Waypoint-iOS-unsigned.ipa`. Signing and Apple-account login are handled later by SideStore or AltStore. Toolchain and platform compatibility can vary with installed versions.

### Xcode build

Install **Xcode 26 or later**, its iOS SDK and command-line tools, and [XcodeGen](https://github.com/yonaskolb/XcodeGen). Select the full Xcode installation in `xcode-select`.

```sh
brew install xcodegen
swift test --package-path ios/WaypointKit
bash scripts/build_ios.sh
```

The output is `ios/build/release/Waypoint-iOS-unsigned.ipa`. The packaging script verifies its arm64 architecture and iOS device Mach-O platform, strips embedded signature resources and provisioning profiles, checks ZIP integrity and writes its SHA-256 checksum. Apple credentials are not required to compile this unsigned build.

The shared data can be staged and tested on any computer, without the artwork that needs macOS:

```sh
python3 scripts/prepare_ios.py --data-only
python3 -m unittest discover -s scripts -p 'test_ios_*.py'
```

For development in Xcode:

```sh
python3 scripts/prepare_ios.py
xcodegen generate --spec ios/project.yml
open ios/Waypoint.xcodeproj
```

Generated projects, staged resources, package build caches and IPAs are ignored. Shared resources are staged from the Android tree rather than duplicated in Git. Change `ios/project.yml` rather than the generated project. To install directly from Xcode, configure your own development team and enable signing locally.

## CI and releases

The iOS workflow has two parallel macOS jobs. One runs the core and staging tests, then builds and checks the unsigned device IPA. The other runs the native and UI tests in the iPhone simulator, including a made-up trip. Branch builds upload the IPA as a workflow artifact. A push to `main` then goes through the same gates as an Android release: build attestation, a version and release-notes check, and the owner's approval in the protected `release` environment. After approval, the workflow creates the `ios-v*` tag, publishes the tested IPA as a prerelease and announces it in Discord. The tag prefix and the prerelease mark keep iOS releases out of the Android update channel. Check the actual run status before treating CI as validation; the workflow file alone is not a test result.

Both apps use the version in `version.properties`. For each release, set the same `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/project.yml`, write `ios/releases/<version>.md` and add an **iPhone** part to the newest section of `CHANGELOG.md`. `scripts/check_version.py` rejects a release where any of these is missing. Commit the resolved Swift package file when dependencies change; the build stages it into the generated project before resolving packages.

## Privacy, services and validation

- Map tiles and labels: OpenFreeMap / OpenStreetMap; terrain: Mapzen.
- Place search: Photon, with Apple's address geocoder as fallback. The query and optional nearby position go to the selected provider. Saved/recent matches and the bounded cache stay on the device.
- Car routes: OSRM, with Valhalla if OSRM cannot be reached. Motorcycle, Bicycle and Walk: Valhalla using distinct costing profiles.
- Speed limits: Overpass / OpenStreetMap. While driving with guidance and **Speed limit warning** on, the current position is sent now and then.
- Nearby places and pins: open place files on GitHub. Saved map areas: OpenFreeMap. Optional place photos, off until you turn them on: Wikimedia Commons, which receives each place's position.
- Bus and transit: Transitous, which receives your position and the destination when you plan a trip.
- Satellite imagery in some worlds: Esri, which is asked for the area on screen.
- Route, search and speed limit requests are not cached on disk and keep no cookies.
- Guidance: Ferrostar on-device, with iOS text-to-speech and Core Location.
- Saved places, recent destinations and selected world: local app preferences. No account or analytics service.
- City label: Core Location reverse geocoding. Release checks and feedback: the upstream GitHub repository, without location data. Update links are restricted to its `ios-v*` releases.

Quests stores its task/focus/reward data in private app storage. Completion is explicit and supports Undo; arrival never completes a task. Reminders are kept and delivered by the phone. See [Quests on iOS](QUESTS.md) and the [feature comparison](PARITY.md).

Paste a supported Google Maps link, coordinates or address to propose a destination. Short links are resolved only after confirmation and only through allowed HTTPS Google Maps hosts. Share destination and Open in Google Maps send the selected destination when tapped. The destination card keeps Preview route or Start navigation visible while longer content scrolls.

Location is requested only after **Locate** or an explicit route preview. Background location is enabled only while navigating. Ending a trip releases background location and the screen-awake state. The map can be browsed without granting location. Search needs no GPS fix, while route preview and navigation require a recent position with adequate accuracy. Online providers can be unavailable or rate-limited. Saved areas keep map streets and place names, not routes. There is no offline routing, live traffic or lane guidance.

Core tests cover provider selection, coordinate order, malformed responses, bounded geometry, upcoming-turn prompts, font transport, GPS recovery, destination imports and release selection. A compiled IPA does not establish real-road safety or installation compatibility. Before expanding the release beyond a preview, validate on a physical device: the themed layouts and map gestures, installation and refresh, permission denial/revocation, reduced accuracy, background/locked-screen voice, arrival, wrong-turn rerouting, lost connectivity, and saved-place persistence across updates.

The code is licensed under [GPL-3.0](../LICENSE), like the rest of Waypoint. Bundled font and style notices are staged into the app's **Settings → Licences and map attribution** screen. See the repository's [font notices](../docs/licenses/) and [privacy guide](../docs/guide.md#location-and-privacy).
