# Changelog

For the full notes and community acknowledgements, see the [Waypoint release page](docs/releases/current.html) or [Markdown release notes](docs/releases/current.md). Published releases are available on [GitHub Releases](https://github.com/the-geeky-couldron/waypoint/releases).

## Unreleased

- Fixed the map swinging back and forth when you keep driving after you arrive ([#171](https://github.com/the-geeky-couldron/waypoint/issues/171)). It now stays with you and faces the way you drive. The route overview before a trip no longer swings while you are moving either.
- Fixed the Android Auto map always facing north when no trip was running ([#170](https://github.com/the-geeky-couldron/waypoint/issues/170)). It now faces the way you drive, also after you arrive, and keeps that direction at a stop. Turn on **Settings → North-up map** on your phone to keep north at the top.
- Dragging the Android Auto map now moves it the right way up and down, and also when the map is turned. A map you have dragged keeps its direction until you recentre it.
- Updated `ws` (`8.23.4`), which fixes security alerts in the tool that checks the motion source. The apps don't contain it.

## 3.0.3

- Added Polish to **Settings → Language** ([#164](https://github.com/the-geeky-couldron/waypoint/issues/164)). It covers the same texts as the other translations, including Android Auto. Spoken directions stay in English.
- Fixed headings on the welcome pages being cut off on narrow phones in German, French, Italian and Portuguese. They now use smaller letters when needed.
- Updated MapLibre Android (`13.8.1`) and `@maplibre/maplibre-gl-style-spec` (`27.7.0`).
- Updated `minimatch` (`11.0.25`), which fixes a security alert in the tool that checks the motion source. The apps don't contain it.

### iPhone

- Added Polish. The app follows the phone's language, or the one you choose for Waypoint in iOS Settings.

## 3.0.2

- Fixed the recorded Los Santos voice saying the wrong direction when a road name contains one, such as "left" for "Turn right onto Left Bank Road".
- Importing a damaged or deliberately harmful 3D cursor can no longer close the app. Such files are refused with a message.
- Fixed damaged place data being able to stop a search for nearby places.
- Fixed the app sometimes staying empty after Android rebuilt its screen, as it does when you turn the phone or change the text size.
- Fixed saved places being too dark to read in worlds with a light panel, such as Machine Atlas.
- Fixed the welcome pages sometimes sending you to your Home screen when you tapped "Continue without location". Android's navigation bar now stays visible there, every button stands above it, and the globe no longer covers the buttons on small phones.
- Fixed the reward card covering Back and the rewards button for eight seconds after you finish a quest. A tap meant for the page could close the card instead.
- Fixed "Add a quest", Save in the quest editor and "Use this world" reaching under Android's navigation bar on tablets and on phones held sideways. The last entries of the saved places and search lists now stop above it too.
- Updated the AndroidX Car App Library (`1.9.0-alpha04`), KSP (`2.3.16`), `@maplibre/maplibre-gl-style-spec` (`27.6.0`), the `org.json` test library (`20261213`), and the Gradle setup and Pages upload actions.

### iPhone

- Restored map gestures during portrait navigation, kept pasted coordinates and links out of automatic place search, and fixed searches for addresses such as "10, 5th Avenue". Ramp and exit directions now work when the router omits instructions.
- Fixed the turn arrow following a word in the road name. "Continue onto Wright Street" showed a right turn.
- Fixed the map jumping when you touch it while navigating. The place under your finger now stays there as you move or zoom the map.
- Fixed Start navigation and the speed gauge running off a small screen with very large text, and the turn arrow, route choices and trip time being cut off when the phone is sideways.
- Fixed a small but overloaded 3D cursor file being able to freeze the import or use up the phone's memory.

## 3.0.1

- The map now behaves more like Google Maps while you navigate. It zooms out as you drive faster, moves closer before a turn, always points the way you are travelling and uses a gentler tilt. Walking and cycling stay closer in. The phone and Android Auto use the same settings.
- Your route now shows through 3D buildings, so a tower no longer hides the next turn. Street names and place symbols stay on top of the route instead of disappearing under it.
- Street and river names stand upright when the map is tilted, so they are no longer squashed.
- Place, destination, quest and position markers now have the same size on every phone, and are drawn sharply. Before, their size depended on the screen. Your position keeps one size while you navigate.
- Shops, sights and other places you are unlikely to need at the wheel are hidden while you navigate by car, motorcycle, bicycle or transit. They stay visible when you walk and return when the trip ends.
- Repaired 148 map icons across 35 worlds that had no frame, a cut-off frame or a frame of another size, showed scraps of a neighbouring icon, or were drawn in another style. In Nudle Maps, the ferry, car repair and office icons were in the wrong places.
- At night, every icon in a world now has the same frame colour.

### iPhone

- The iPhone app has the same navigation view, route, street names, marker sizes and repaired icons.
- Fixed the focus timer sometimes giving no alert when Waypoint was still running in the background as the time ran out.
- Fixed the menus in Settings closing or losing your choice while the phone reported its position and compass.

## 3.0.0

- Removed two faulty Los Santos recordings that ran for 15 and 18 seconds: "in 150 meters, slight right" and "in 500 feet, take the fourth exit". Each direction keeps its other recording.
- Updated Gradle (`9.9.4`), Filament (`1.82.0`), Ferrostar (`0.61.0`), `@maplibre/maplibre-gl-style-spec` (`27.4.0`), and the ESLint, Prettier and type packages used for the motion source ([#124](https://github.com/the-geeky-couldron/waypoint/pull/124), [#128](https://github.com/the-geeky-couldron/waypoint/pull/128)).
- The Android and iPhone apps now share one version number and this changelog.
- The website's landing, release journey and 3.0.0 pages have a street map made of dots, where a route follows your pointer or finger. It stays still when your device asks for reduced motion. The page header is no longer cut off on phones.

### iPhone

- Added the first public preview of Waypoint for iPhone and iPad: a native Swift app for iOS 17 or later with all 38 worlds, spoken guidance, transit, nearby places, offline maps, imported cursors, Quests and eight languages. It is unsigned and installs through SideStore, AltStore Classic or LiveContainer. See the [iPhone release notes](ios/releases/3.0.0.md) and the [feature comparison](ios/PARITY.md).
- iPhone previews are published through the same gates as the Android app: tests, build attestation, a version check and the owner's approval.
- Credited **sanskarjaiswal2001**, who started the iPhone app in [PR #13](https://github.com/the-geeky-couldron/waypoint/pull/13).

## 2.9.0

- Fixed routing on Android 8 and 9, where every route failed with "Handshake failed". The public routing servers now require TLS 1.3, so Waypoint bundles the Conscrypt TLS library for those versions ([#83](https://github.com/the-geeky-couldron/waypoint/issues/83)).
- Car routes now fall back to Valhalla when the OSRM connection fails, and map service connection errors explain what to try instead of showing raw system messages.
- Added Italian, Spanish, German, Brazilian Portuguese, Hindi and Simplified Chinese to **Settings → Language** ([#112](https://github.com/the-geeky-couldron/waypoint/issues/112)). Like French, they cover the interface; turn instructions and world voices are still spoken in English.
- Added a **Directions size** setting (Standard, Large, Extra large) for the turn panel Waypoint draws on the Android Auto map, on the phone and in the car's map settings. The car's own turn card keeps the size set by the car ([#107](https://github.com/the-geeky-couldron/waypoint/issues/107)).
- Active quests with a place now appear as pins on the phone map. Tap a pin to open the quest; overlapping pins open the quest list. Pins are hidden while navigating ([#117](https://github.com/the-geeky-couldron/waypoint/issues/117)).
- Added **Import your own cursor** in Settings: use a PNG, JPEG or WebP picture, or a GLB 3D model, up to 10 MB as the phone map's position cursor, turn it in 90° steps, and keep up to 12. Android Auto keeps its standard marker ([#103](https://github.com/the-geeky-couldron/waypoint/issues/103)).
- Added a **Map appearance** setting (Automatic, Light, Dark) for the phone and Android Auto. Automatic keeps the existing 19:00 to 06:00 dark maps.
- Back now asks before ending navigation, and returns from Offline maps or Feedback to Settings instead of closing the whole sheet.
- Grouped Settings under clear headings, made each switch row tappable, and showed messages above the sheet instead of behind it.
- Added **Undo** after removing a saved place, which restores its position in the list.
- Fixed nearby-place pins that could open a generic pin, offline search suggestions flickering on GPS updates, Google place photos often being missed, and dropped-pin coordinates using a decimal comma. One damaged saved place no longer hides the others.
- Stopped writing spoken directions and guidance error details to the device log. Google web data is cleared when the place sheet closes and when the Google setting is turned off.
- Changed when satellite status starts and stops, because overlapping it with a GPS start or stop could freeze Android's location service.
- Translated route messages, GPS status, notifications, quest errors and Android Auto menus that still appeared in English.
- Moved Settings, search, map attribution and route geometry out of `MainActivity.kt`, and removed unused screen code, text and a font.
- Raised processed navigation speech by up to 35%, with a soft limiter so boosted peaks do not clip. Recorded clips keep their level and use the whole volume slider.
- Credited **Suussonic**, who contributed the louder navigation voice in [PR #126](https://github.com/the-geeky-couldron/waypoint/pull/126).

## 2.8.3

- Added an optional **Adaptive name size** switch and saved **Size adjustment** slider (0%–100%, default 30%) in Settings in English and French, scaling road, place and POI map labels to phone and Android Auto display dimensions without reloading styles. Enlarged road names can overlap at ≥1.15× while preserving city/region placement.
- Widened the selected navigation route on Android Auto with zoom-dependent width and contrasting day/night casing across all 38 worlds.
- Added a collapsible in-app **Sideloading setup (KingInstaller)** guide in Settings → **Android Auto** (English and French) plus full device-specific instructions in README, docs and wiki for stock Android (including Shizuku mode on Pixel / Android 14–17 and OEM notes).
- Updated Gradle (`9.9.3`), AGP (`9.5.3`), Kotlin Compose (`2.5.0`), KSP (`2.3.15`), Android SDK Platform `37.2`, Compose BOM (`2026.12.00`), AppCompat (`1.8.0`), MapLibre (`13.8.0`), Filament (`1.81.0`), Ferrostar (`0.60.0`), UIAutomator (`2.4.1`), `@maplibre/maplibre-gl-style-spec` (`27.1.0`), `tools/waypoint-motion` (`remotion` `4.0.547`, `eslint` `10.15.0`), `tools/waypoint-discord-bot` (`ws` `8.23.1`), pinned GitHub Actions, and configured Dependabot version PRs to target `dev`.
- Credited **Suussonic**, who contributed adaptive map label sizing and Android Auto route improvements in [PR #115](https://github.com/the-geeky-couldron/waypoint/pull/115).

## 2.8.2

- Added an auto-expiring Christmas and New Year 2027 launcher icon (`@mipmap/ic_launcher_holiday`) featuring Waypoint's navigation arrow with a Santa hat, champagne-gold route and brackets, holly berries, winter snow, and New Year starbursts, plus a matching Material You monochrome layer.
- Added a two-phase seasonal app-shell theme (Christmas evergreen/crimson/snow shifting to New Year 2027 midnight evergreen/champagne-gold sparkles on `2026-12-27 00:00 GMT`) with a temporary **Holiday theme** opt-out switch in Settings. Both the icon, visuals, and Settings toggle disappear automatically at `2027-01-02T00:00:00Z` (2 January 2027, 00:00 GMT) using the device's UTC clock, while active navigation and Android Auto stay unobstructed.
- Sped up GitHub Actions CI startup and wall-clock time by launching independent verification, build, release-preflight, and emulator jobs in parallel after repository integrity checks, enabling Gradle build caching and 4-worker parallelism on non-signing jobs, disabling emulator animations during instrumentation checks, and tightening release polling.

## 2.8.1

- Added English and French language selection in Settings using Android's per-app language support (`values/`, `values-en-rGB/`, `values-fr/` and `locales_config.xml`). The choice persists across restarts and compatible in-place updates without an account or network service, covering Settings, 3D cursor options, map controls, search, the world catalogue, saved places, quests, Your journey, onboarding, offline maps, nearby places, transit planning, route previews, feedback links, update dialogs and Android Auto strings.
- Added a saved Settings slider for navigation voice volume from 0% to 100% in 10% steps, affecting processed synthesized guidance and recorded clips without changing music or device volume. Plain Android text-to-speech fallback does not yet support this slider.
- Clarified that the phone already shows current speed and the mapped posted limit during car guidance; posted-limit coverage depends on OpenStreetMap `maxspeed` tags.
- Updated `tools/waypoint-motion` transitive dependency overrides (`cross-spawn`, `minimatch`, `terser`, `ws`) to resolve npm security advisories in the motion source check.
- Credited **Suussonic**, who opened [PR #99](https://github.com/the-geeky-couldron/waypoint/pull/99) (multilanguage support) and [PR #108](https://github.com/the-geeky-couldron/waypoint/pull/108) (navigation voice volume control).

## 2.8.0

- Added pre-recorded Trevor navigation clips in Los Santos for turns, distances, roundabouts, rerouting and arrival. Uncovered instructions and complete playback failures fall back to Android text-to-speech; clips are included only for Los Santos.
- Fixed navigation camera shake by stopping GPS fixes from restarting camera animations; the follow loop now owns position, bearing, zoom and tilt while guiding.
- Fixed arrival guidance being cancelled when navigation stops.
- Settings previews now show each vehicle from a three-quarter front angle, and Car, Motorcycle and Bicycle remain visible in flat and tilted map views.

## 2.7.5

- Added an optional phone-map 3D position cursor with bundled Car, Motorcycle and Bicycle models. The cursor follows travel direction independently of map tilt; Android Auto keeps its standard marker.
- Improved the cursor preview angle and size, and clarified map control labels and spacing on compact screens.
- Credited **Suussonic**, who opened [PR #65](https://github.com/the-geeky-couldron/waypoint/pull/65) and contributed the cursor feature.

## 2.7.0

- Increased map place icon size across all worlds so symbols are easier to recognize on a phone.
- Kept navigation pitch steady as speed and turn framing change the map zoom; added speed and posted-limit readouts to phone landscape guidance, including a clear zero-speed reading.
- Added optional Ko-fi support links in the app, website and README. The links open Ko-fi directly; no third-party widget code runs in Waypoint.
- Added a separate animated release journey page, with first-release and cumulative APK download totals and a dated history of published versions.
- Thanked Venus Starlight for reporting the automatic-tilt and landscape HUD behavior in the Waypoint Discord.

## 2.6.6

- Reduced map-animation work on low-memory devices, including car displays, by pacing map updates at 30 fps on devices reported as low-RAM or with 4 GB of system memory or less.
- Fixed the map snapping back to the current location after a manual zoom, pan or rotation; navigation follow now resumes after an eight-second grace period, while browsing stays paused until recentering.
- Improved A.T.L.A.S. ticket recovery and duplicate-issue handling in the community support workflow.

## 2.6.5

- Stabilized navigation camera behavior at a stop and after guidance ends; improved heading filtering, road alignment and route following through turns.
- Tuned Android Auto camera direction, tilt, zoom and viewport sizing for split-screen use.
- Added optional Google Maps web suggestions, place details and photos alongside open place search, plus region downloads with offline open-place names and search.
- Restored Liberty City landmark blips, improved full-world zoom-out rendering and adjusted the 3D building/route layer order in Night City.
- Refined updater progress hierarchy and scrolling, and expanded release, workflow, artifact and emulator checks.

## 2.6.0

- Added a speed-limit warning for car guidance on the phone. The HUD shows the posted limit from OpenStreetMap `maxspeed` data, turns your speed red when you pass it by more than 3 km/h or mph, and says the limit once through the guidance voice with a one-minute gap between alerts. It can be switched off in Settings.
- Added a first version of bus and transit directions ([#51](https://github.com/the-geeky-couldron/waypoint/issues/51)). A destination's **Bus & transit** button lists the next trips with the line, direction, boarding stop, stops, walking time and live times where the operator supplies them, using Transitous open timetable data.
- Added the Waypoint Discord invite to Settings and to the What's New window.
- The website's day and night section now compares real map captures of the same place with a slider and a world switcher, and the site gained a Discord section and the new Upstar Riser of the Week badge.
- Documented the Overpass and Transitous requests in the privacy and services tables.

## 2.5.4

- Reviewed all 38 worlds' day and night place icon atlases and repaired damaged cells, including Home Console's split icons. Recorded reproducible crop mappings and added contact-sheet review and CI validation with Pillow 13.0.0.
- Restored direct-match Cyberpunk 2077 symbols in Night City and a consistent player marker across travel modes on phone and Android Auto.
- Restored Machine Atlas's cream palette, charcoal text, rust accent, and monochrome symbols at every hour; aligned its phone controls with the other worlds.
- Added a camera-aware phone scale bar, persisted Compact/Standard/Large floating-control sizes and Left/Right placement, and scrolling for truncated world names.
- Improved compact landscape route previews, guidance scale-bar clearance, and map-control and map-key spacing across all worlds.

## 2.5.3

- Removed the fixed 150 MiB client-side APK download cap for users who install this version. Downloads still require enough free space and must match the release's declared size, SHA-256 digest, package, version, and signing certificate.
- Retained the 150 MiB signed-release publishing check so users of earlier Waypoint versions can update directly.
- Updated MapLibre to 13.7.1 using its OpenGL ES build for broad device compatibility, along with Gradle 9.8.2, TypeScript 6.0.3, and the JSON test dependency.

## 2.5.2

- Updated the Android Gradle plugin, Gradle wrapper, Kotlin and KSP tooling, Compose, Google Play services, OkHttp, MockWebServer, and other compatible Android dependencies from the reviewed Dependabot PRs.
- Updated pinned GitHub Actions and the motion source toolchain; adapted Android builds and Compose code to the new tooling.
- Kept the release APK within the 150 MiB download limit enforced by older installed updaters.

## 2.5.1

- Reduced the APK download size so older installed versions can update through Waypoint again, including versions that showed "The update has an invalid download size."
- Kept all 38 worlds and the features introduced in 2.5.0.
- Added a release build check against the 150 MiB limit built into earlier updaters.

## 2.5.0

- Reworked the map artwork across Waypoint’s 38 worlds with generated, Waypoint-specific materials, symbols and markers. The terrestrial map still uses real streets, places and routes; MapLibre remains the renderer, while its stock preset styles are not used as the source of Waypoint’s artwork.
- Improved road-following camera behavior, recentering and Android Auto route choices so the vehicle follows the selected road route through turns and alternatives.
- Refreshed the release screenshots and reorganized the map-asset and development documentation.
- Added a merge-to-main release flow that verifies the successful signed Android build, then publishes the APK, checksum, changelog and GitHub release page behind the existing release approval gate.

Earlier releases: [2.0.1](docs/releases/2.0.1.md), [2.0.0](docs/releases/2.0.0.md), [1.5.0](docs/releases/1.5.0.md).
