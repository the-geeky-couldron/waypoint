<div align="center">
  <picture>
    <source media="(max-width: 640px)" srcset="docs/images/promo/hero-mobile.jpg" />
    <img src="docs/images/promo/hero.jpg" width="100%" alt="Waypoint's Old West map in light mode on a phone beside Android Auto guidance in the same world, drawn from public Hampstead Heath demonstration captures." />
  </picture>
  <h1>Real streets. Another world.</h1>
  <p>38 game-inspired maps, personal quests and spoken directions<br />on your phone and Android Auto.</p>
  <p>
    <a href="https://github.com/the-geeky-couldron/waypoint/releases/latest"><img src="https://img.shields.io/github/v/release/the-geeky-couldron/waypoint?label=latest%20release&amp;color=497c6f" alt="Latest Waypoint release version" /></a>
    <a href="https://github.com/the-geeky-couldron/waypoint/releases"><img src="https://img.shields.io/github/downloads/the-geeky-couldron/waypoint/total?label=Downloads&amp;color=497c6f" alt="Waypoint Downloads" /></a>
    <a href="https://github.com/the-geeky-couldron/waypoint/stargazers"><img src="https://img.shields.io/github/stars/the-geeky-couldron/waypoint?label=GitHub%20stars&amp;color=497c6f" alt="Waypoint GitHub stars" /></a>
  </p>
  <p><a href="https://github.com/the-geeky-couldron/waypoint/releases/latest"><img src="docs/images/promo/download.jpg" width="340" alt="Download Waypoint for Android from GitHub Releases" /></a></p>
  <p><strong>Android 8.0+</strong> · No ads or paywall · No Waypoint account<br />Every world included · Made in India, open to the world</p>
  <p><a href="https://upstar.dev/r/the-geeky-couldron/waypoint"><picture><source media="(prefers-color-scheme: dark)" srcset="https://upstar.dev/badge/the-geeky-couldron/waypoint/award/kotlin-dark.svg"><img alt="Upstar: #10 Riser Of The Week in Kotlin, November 2026" src="https://upstar.dev/badge/the-geeky-couldron/waypoint/award/kotlin.svg" width="250" height="55"></picture></a></p>
  <p><a href="https://discord.gg/TQ9cEx6rsu"><strong>Join the Waypoint Discord</strong></a> · a channel for each of the 38 worlds</p>
  <p><a href="https://ko-fi.com/thegeekycouldron"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/kofi/support_me_on_kofi_dark.png" /><img src="docs/images/kofi/support_me_on_kofi_blue.png" width="245" height="50" alt="Support Waypoint on Ko-fi" /></picture></a> · optional tips, handled by Ko-fi</p>
  <p><a href="https://repolode.com/en/repo/the-geeky-couldron/waypoint"><img src="https://repolode.com/badge/the-geeky-couldron/waypoint" alt="Featured on Repolode" height="30" /></a></p>
</div>

<p align="center">
  <a href="#your-map-your-world">Explore the worlds</a> ·
  <a href="#your-world-on-the-dashboard">Android Auto</a> ·
  <a href="#ios-port-work-in-progress">iOS port</a> ·
  <a href="#get-waypoint">Install</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#privacy-and-services">Privacy</a> ·
  <a href="#open-project">Guides</a> ·
  <a href="#waypoints-release-journey">Release journey</a>
</p>

---

## What's new in 3.0.0

- **Waypoint on iPhone:** a first preview for iPhone and iPad, with all 38 worlds, spoken directions, transit, offline maps, Quests and eight languages. [How to install it →](ios/README.md)
- **Los Santos directions fixed:** two voice clips that ran for 15 and 18 seconds are gone, and the good recordings play instead.
- **Updated engines:** newer versions of the software behind 3D cursors and turn-by-turn navigation.

[Full release notes →](docs/releases/current.html)

## Coming in the next update: a clearer navigation view

- **The right zoom for your speed:** close on city streets, wider on fast roads, and closer again before a turn.
- **Your route stays in sight:** it shows through 3D buildings, and street names stand upright on top of it.
- **Less clutter:** while you ride or drive, only the stops you may need stay on the map.

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/navigation-1-mobile.jpg" />
  <img src="docs/images/promo/navigation-1.jpg" width="100%" alt="Navigation view in three worlds: Los Santos with a purple route, Night City with a yellow route showing through red 3D buildings, and Vice Coast with a pink route. The vehicle sits low on the screen and the street ahead fills the rest." />
</picture>

<details>
<summary><strong>See Skyrim, Manhattan and Home Console</strong></summary>

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/navigation-2-mobile.jpg" />
  <img src="docs/images/promo/navigation-2.jpg" width="100%" alt="Navigation view in three more worlds: Skyrim beside the Thames, Manhattan with blue 3D buildings around the Tower of London, and the pale Home Console map." />
</picture>

</details>

<p><sub>Map previews of public London streets, drawn from Waypoint's own styles without the turn card and buttons. Map data © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>, © <a href="https://openmaptiles.org/">OpenMapTiles</a>. <a href="docs/images/promo/README.md">Artwork notes</a>.</sub></p>

## Choose your 3D cursor

Choose a bundled **Car**, **Motorcycle** or **Bicycle** for the phone map. The model follows your travel direction while map tilt stays a separate control. Settings previews show each vehicle upright from a three-quarter front angle. Android Auto keeps its standard marker.

<table>
  <thead><tr><th>Car</th><th>Motorcycle</th><th>Bicycle</th></tr></thead>
  <tbody><tr>
    <td><img src="docs/images/promo/cursor-car.png" width="180" alt="Blue car shown upright from a three-quarter front angle, with its roof, front and side visible." /></td>
    <td><img src="docs/images/promo/cursor-motorcycle.png" width="180" alt="Blue motorcycle shown upright from a three-quarter front angle, with its front wheel and side visible." /></td>
    <td><img src="docs/images/promo/cursor-bicycle.png" width="180" alt="Blue and gold bicycle shown upright from a three-quarter front angle, with both wheels and its frame visible." /></td>
  </tr></tbody>
</table>

<p><sub>Live previews from the app. Available in Waypoint 2.7.5.</sub></p>

You can also **import your own cursor** in Settings (Waypoint 2.9.0 and later): a PNG, JPEG or WebP picture pointing up, or a GLB 3D model, up to 10 MB. If it faces the wrong way, tap **Turn 90°**.

## Waypoint’s release journey

Waypoint began with 27 game-inspired map worlds and has grown to 38, alongside navigation, quests and community-requested improvements.

| Release | Milestone |
| --- | --- |
| [0.2.1](https://github.com/the-geeky-couldron/waypoint/releases/tag/v0.2.1) | First public Android build with 27 worlds |
| [1.0.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v1.0.0) | First stable release with search and spoken routes |
| [2.0.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.0.0) | 38 worlds, personal quests and bicycle routes |
| [2.7.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.7.0) | Readable map symbols, steady camera pitch and an improved landscape HUD |
| [2.7.5](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.7.5) | Three 3D vehicle cursors and clearer phone-map controls |
| [2.8.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.8.0) | Trevor navigation voice in Los Santos, steadier camera and cursor fixes |
| [2.8.1](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.8.1) | English and French localization and in-app navigation voice volume |
| [2.8.2](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.8.2) | Auto-expiring Christmas & New Year 2027 theme and faster CI |
| [2.8.3](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.8.3) | Adaptive map label sizing, wider Android Auto routes and KingInstaller setup guide |
| [2.9.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v2.9.0) | Routing fix for Android 8 and 9, imported cursors, quest pins and six more languages |
| [3.0.0](https://github.com/the-geeky-couldron/waypoint/releases/tag/v3.0.0) | First iPhone preview, Los Santos voice fixes and updated engines |

**[Follow every release and see APK download growth →](docs/milestones.html)** Counts on the journey page are GitHub download events, not unique people or active installs.

## Your tasks, with rewards

Tap **Quests** beside Map, Worlds and Saved, then **Add a quest**. A title is all you need. Add a note, saved place, reminder, focus timer or character picture whenever it helps. Complete tasks yourself, with Undo if you tap by mistake.

A completed quest earns 20 XP; a finished focus session of at least ten minutes adds 10 XP once per quest. Your level, badges, avatar frames and short story chapters carry across every world. All navigation and worlds stay available from the beginning, and you can hide progression in **Your journey**.

Quests and pictures stay privately on your phone. Updates preserve them; uninstalling removes them. No account, subscription, cloud sync or theme-pack installation is needed. [Quest guide →](docs/quests.md)

## Your map, your world

Pick a world during onboarding, then explore real geography through its roads, typography, markers and navigation controls. Switch styles without losing your destination. The globe, world gallery and map are designed as one journey; the map itself remains readable while you travel.

After the first run, Waypoint opens your last selected world.

**Cartography made for Waypoint:** all 38 worlds use map styles authored from scratch for this project, with their own road treatments, labels, textures and destination markers. Most place symbols are original Waypoint artwork; Night City's atlas also uses seven Cyberpunk 2077 glyphs under the permission documented in the [map icon notes](docs/poi-icon-sources.md#night-city). Most worlds switch between day and night variants; Machine Atlas keeps its cream palette at every hour. MapLibre renders the live geography; the app does not use MapLibre's sample styles or presets. [How the artwork is made →](docs/game-artwork-sources.md)

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/worlds-1-mobile.jpg" />
  <img src="docs/images/promo/worlds-1.jpg" width="100%" alt="Waypoint's Los Santos and Old West map styles, presented in phone mockups." />
</picture>

<details>
<summary><strong>Explore Night City, The Continent, Sheikah Slate and Pixel World</strong></summary>

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/worlds-2-mobile.jpg" />
  <img src="docs/images/promo/worlds-2.jpg" width="100%" alt="Waypoint's Night City and The Continent map styles, presented in phone mockups." />
</picture>

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/worlds-3-mobile.jpg" />
  <img src="docs/images/promo/worlds-3.jpg" width="100%" alt="Waypoint's Sheikah Slate and Pixel World map styles, presented in phone mockups." />
</picture>

</details>

<p><sub>These compositions use sanitised native map captures at a fixed public London demonstration position. <a href="docs/images/promo/README.md">Artwork notes</a>.</sub></p>

<details>
<summary><strong>See all 38 worlds</strong></summary>

| World | Inspiration |
| --- | --- |
| Los Santos | Grand Theft Auto V |
| Old West | Red Dead Redemption 2 |
| Night City | Cyberpunk 2077 |
| Pixel World | Minecraft |
| Green Terminal | Fallout |
| San Andreas | Grand Theft Auto: San Andreas |
| Midnight Run | Need for Speed Heat |
| The Continent | The Witcher 3 |
| Vice Coast | Grand Theft Auto: Vice City |
| Liberty City | Grand Theft Auto IV |
| Nudle Maps | Watch Dogs 2 |
| Sheikah Slate | The Legend of Zelda: Breath of the Wild |
| Skyrim | The Elder Scrolls V: Skyrim |
| Lands Between | Elden Ring |
| Horizon | Forza Horizon |
| Animus | Assassin’s Creed Origins |
| Hope County | Far Cry 5 |
| Tsushima | Ghost of Tsushima |
| Bridges | Death Stranding |
| The Embrace | Horizon Zero Dawn |
| Manhattan | Marvel’s Spider-Man |
| Highlands | Hogwarts Legacy |
| Surface Map | Starfield |
| Bohemia | Kingdom Come: Deliverance II |
| Steelport | Saints Row: The Third |
| Medici | Just Cause 3 |
| Lost Heaven | Mafia: Definitive Edition |
| Dark Zone | The Division |
| Sea Chart | Sea of Thieves |
| DOS Atlas | DOS / ASCII interfaces |
| Aincrad | Sword Art Online |
| Tactical Radar | Counter-Strike |
| Vector Command | DEFCON |
| Field Ops | Call of Duty |
| 16-bit Quest | Retro console adventures |
| Home Console | Wii U / console menus |
| Exclusion Zone | S.T.A.L.K.E.R.: Shadow of Chernobyl |
| Machine Atlas | NieR:Automata |

</details>

## Your world, on the dashboard

With a supported installation, connect your phone and open Waypoint from the car launcher. The projected map follows the world selected on your phone, with a full route line, turn cues and a camera that follows travel. Search or pick a saved destination on the car screen; shared destinations ask before Waypoint previews a route.

**Launcher availability:** a plain GitHub-sideloaded APK will not appear in a real car’s launcher even with Android Auto’s **Unknown sources** enabled, because Android requires Play Store install attribution for Car App Library navigation apps. [Full Android Auto setup and device guide →](docs/guide.md#android-auto)

<details>
<summary><strong>Unofficial Android Auto sideload setup (KingInstaller — any Android device)</strong></summary>

On stock Android phones without a Google Play testing channel, you can install `Waypoint.apk` with [KingInstaller](https://github.com/fcaronte/KingInstaller) so Android records `Installed by: com.android.vending` and `Requested by: com.google.android.packageinstaller` (no root required on most devices):

1. **Uninstall any plain-sideloaded copy of Waypoint** first so Android creates a fresh install record. *(Note: uninstalling clears local saved places and quests.)*
2. **Try Classic mode first (Android 10–13 / select OEMs):** open KingInstaller, pick `Waypoint.apk` and tap **Install**. Check KingInstaller’s result—if it reports **AA Compatible**, skip to step 5.
3. **Use Shizuku mode (required on Pixel & Android 14–17, Samsung, Honor, Realme, Xiaomi/POCO/Redmi):**
   - Install and start **Shizuku** (or **Shizuku-Next**) via **Developer options → Wireless debugging**.
   - **Xiaomi / POCO / Redmi (MIUI/HyperOS):** also enable **Install via USB** and **USB debugging (Security settings)** in Developer options.
   - **OnePlus / OPPO / Realme:** enable **Disable permission monitoring** in Developer options.
   - In KingInstaller, switch to **Shizuku** mode (**Shizuku Trick**), grant Shizuku permission, and install `Waypoint.apk`.
4. **Root fallback (if vendor restrictions block Shizuku):** enable **Root Trick** in KingInstaller (or use a root Play-UID installer).
5. **Enable Waypoint in Android Auto:** force-stop **Android Auto**, open **Android Auto settings → Customize launcher**, and enable **Waypoint**.
6. **Future updates:** install every Waypoint update through **KingInstaller** too. Using Waypoint’s built-in GitHub updater resets the install record and hides Waypoint from Android Auto again.

*This is an unofficial third-party workaround—compatibility depends on your phone, ROM and future Android Auto updates. Plain `adb install -i com.android.vending` leaves `initiatingPackageName=com.android.shell`, which modern Android Auto rejects.*

</details>

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/promo/android-auto-mobile.jpg" />
  <img src="docs/images/promo/android-auto.jpg" width="100%" alt="Actual Android Auto Desktop Head Unit captures of Waypoint's Old West map in light mode, before and after a simulated turn on a public Hampstead Heath route." />
</picture>

<p><sub>Captured in the Android Auto Desktop Head Unit with a fixed public London demonstration route. The route and guidance state were simulated for the screenshots; no personal location was used. <a href="docs/images/promo/README.md">Capture and artwork notes</a>.</sub></p>

The car preview shows other routes on the map with their time difference. **Routes** opens the list before you start, and **Other routes** appears during guidance when a different way is available; the same pick applies on the phone.

Android Auto keeps Google Maps available in the launcher. Open Waypoint there to use it as the current navigation app; installing it cannot change Android Auto's choice on its own. The car UI uses host-safe controls for search, saved destinations, voice, recenter and zoom. The phone remains the place to choose Car, Motorcycle, Bicycle or Walk.

## Built for the journey

- **Drive, cycle, ride or walk.** Choose a car, motorcycle, bicycle or walking route, then follow spoken turns, remaining distance and ETA.
- **Take the route into the car.** Android Auto shows Waypoint's selected world, moving map, route and next turn. Search, saved destinations, route choices and map controls stay within the car's template UI.
- **Make map names easier to read.** Turn on Adaptive name size in Settings and adjust its strength to scale map labels for the phone or Android Auto display. Enlarged road names can overlap in dense areas.
- **Keep your bearings.** Locate recentres on your actual position; the map follows movement and can recalculate after a confirmed wrong turn. A 2D/3D control changes camera tilt without speed-based zoom shifting the chosen pitch.
- **Find useful places.** Search destinations, drop a pin, and see world-specific blips for food, pubs, shops, schools, hospitals and other mapped places. Icons appear progressively as you zoom so dense streets stay legible.
- **Pick up where you left off.** Save places, revisit recent destinations and switch worlds during a trip. Shared `geo:` and `google.navigation:` links ask for confirmation before Waypoint looks up or previews the imported destination.
- **Stay under the limit.** While you drive, the phone HUD shows the posted speed limit beside your speed, turns your speed red when you pass it and speaks one gentle alert. Limits come from OpenStreetMap `maxspeed` tags, so they appear only where mappers have recorded one. Switch it off in Settings.
- **Hear the directions.** Adjust Waypoint's processed voice guidance and recorded clips from 0% to 100% in Settings without changing music or device volume. The setting is saved on the device.
- **Switch languages.** Choose English, French, Italian, Spanish, German, Brazilian Portuguese, Hindi or Simplified Chinese in Settings using Android's per-app language support. The choice stays saved across restarts and compatible in-place updates.
- **See which bus to take.** Choose a destination, then **Bus & transit** to list the next buses, trams, metro and trains with the line, direction, boarding stop and live times where operators share them. Coverage depends on open timetable data and this first version is a trip list, not stop-by-stop guidance.
- **Join the community.** The [Waypoint Discord](https://discord.gg/TQ9cEx6rsu) has a private channel for each of the 38 worlds, release notes and bug reports; Settings and What's New link to it.
- **Support the project if you choose.** The [Waypoint Ko-fi page](https://ko-fi.com/thegeekycouldron) accepts optional tips. Payments are handled by Ko-fi, not the app.
- **Send feedback in context.** Settings opens a draft GitHub issue with the current world and app version. You review it in your browser before submitting; a GitHub account is needed to post the issue.

<img src="docs/images/promo/identity.jpg" width="100%" alt="Waypoint's launcher emblem and compact navigation identity." />

## iOS port (work in progress)

A native iPhone and iPad app for iOS 17 or later is in [`ios/`](ios/README.md). It shares its version number with the Android app and has its phone features: all 38 worlds with day and night maps, spoken guidance for four travel modes, transit, nearby places, offline maps, imported cursors, Quests and eight languages.

Previews are published on [GitHub Releases](https://github.com/the-geeky-couldron/waypoint/releases) under tags that start with `ios-v`. They are unsigned, so installing one needs SideStore, AltStore Classic or LiveContainer. CarPlay is not included. The [feature comparison](ios/PARITY.md) lists the other differences, and the [validation record](ios/VALIDATION.md) separates simulator results from checks that need a real iPhone. The promotional screenshots above show Android.

These device screenshots are from the earlier 0.2.0 preview and show selected destinations in Night City and Los Santos:

<p align="center">
  <img src="docs/images/ios/night-city-apple-valley.png" width="30%" alt="iOS Night City map with Apple Valley selected and route preview controls." />
  <img src="docs/images/ios/night-city-destination.png" width="30%" alt="iOS Night City map with a public destination in Ecuador selected." />
  <img src="docs/images/ios/los-santos-destination.png" width="30%" alt="iOS Los Santos map showing the same destination and route preview controls." />
</p>

<p><sub>The captures show selected destinations, with no current-location view included. Status-bar items were removed without cropping, and metadata was stripped. <a href="docs/images/ios/README.md">Screenshot notes</a>.</sub></p>

## Get Waypoint

**[Download Waypoint.apk from GitHub Releases →](https://github.com/the-geeky-couldron/waypoint/releases/latest)**

1. Open the APK and follow Android’s installation prompts.
2. Complete onboarding, choose a world and open the map.
3. Tap **Locate** and grant precise location. Search for a destination or hold the map to drop a pin.
4. Choose **Car**, **Motorcycle**, **Bicycle** or **Walk**. Review the route, then tap **Start navigation**.

### Updating

Installed versions check for a newer stable GitHub release on foreground entry, at most once every 30 minutes; you can check manually in Settings at any time. If an update is available, an in-app prompt appears when the idle map is visible. Review the release notes, choose **Download update**, and confirm installation in Android.

The APK is checked against its checksum, package, version and installed signing identity. Waypoint shows What’s New once after a compatible update and keeps saved places and settings. If you installed Waypoint via **KingInstaller** for Android Auto launcher visibility, install updates through KingInstaller too so Android preserves the install record. This source tree is **Waypoint 3.0.0**; see the [release notes](docs/releases/current.html) and [changelog](CHANGELOG.md).

## Build from source

### iOS

The [iOS build guide](ios/README.md#build) covers Xcode/XcodeGen and the user-folder xtool setup used for the preview IPA. Build outputs and signing material stay outside Git.

### Android

You need **JDK 17**, Android **SDK Platform 37.2** and **Build Tools 36.0.0**. Set `ANDROID_HOME` or put your SDK path in the ignored `local.properties` file.

```sh
git clone https://github.com/the-geeky-couldron/waypoint.git
cd waypoint
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

The Android build uses Kotlin, Jetpack Compose and MapLibre Native. The checked-in app does not need a map API key or the optional artwork-generation tools.

The Language control in Settings selects English, French, Italian, Spanish, German, Brazilian Portuguese, Hindi or Simplified Chinese using Android's per-app language support. The choice is retained across restarts and in-place app updates (same package and signing identity); uninstalling or clearing app data resets it. Android stores the choice on Android 13 and later, while AndroidX persists it on older versions.

Interface translations use Android XML resources in `app/src/main/res/values`, `values-fr`, `values-it`, `values-es`, `values-de`, `values-pt`, `values-hi` and `values-zh-rCN`, including formatted strings, plurals and compass directions. Matching `values-en-rGB` resources keep British English coverage consistent. Compose resolves resources using the activity's current locale; no translation service or runtime text replacement is used. Keep persisted identifiers, artwork lookup keys, user-entered text, place names and provider data separate from translated display labels.

Coverage in every translation includes the world catalogue, saved places, quest editor, details, journey and completion rewards, key settings, onboarding, feedback/community links, offline-map management, nearby discovery and privacy controls, transit planning, route previews, map controls, navigation status and update dialogs. Coverage is not yet exhaustive: some sensor/download/error messages, themed map legends, notifications, release-note content and provider-supplied navigation instructions can still appear in English. Provider names, hours, addresses and user-entered text are displayed as received rather than automatically translated.

Local release builds stay unsigned unless you supply distribution signing credentials; see the [release guide](docs/releasing.md).

For maintainers, the [development layout](docs/development/architecture.md) explains the source folders, asset generators and validation commands. The finished images in this README are kept in the repository; their working captures stay outside Git.

## Privacy and services

Waypoint has no app-owned account, analytics backend or recorded route history. Saved places, quests, pictures and personal progress stay on your device. Location and destinations are sent to providers when a map, search or route needs them. No live-traffic provider is configured, so Waypoint does not send location updates to a traffic service. The app’s update check contacts GitHub without location data.

The optional Ko-fi link opens Ko-fi in your browser. Waypoint does not process or store payment details; Ko-fi handles any payment you choose to make.

| Feature | Service |
| --- | --- |
| Map tiles and labels | OpenFreeMap using OpenStreetMap data |
| Search and reverse geocoding | Photon; Android Geocoder when available |
| Car routes | OSRM, with Valhalla if OSRM cannot be reached |
| Motorcycle, bicycle and walking routes | Valhalla |
| Posted speed limits (car guidance, can be switched off) | Overpass API using OpenStreetMap `maxspeed` tags; sends your position about once a minute while guiding |
| Bus and transit trips (only when you open Bus & transit) | Transitous (MOTIS); sends your position and the destination |
| Terrain | Mapzen |
| Google Maps link import and destination handoff | Google Maps, only when you choose either action |
| New-release checks | GitHub Releases, automatically in the background and when checking in Settings; no location data |
| Voice | Android text-to-speech, with pre-recorded Trevor navigation clips for Los Santos; no voice service receives audio or location data |
| Guidance progress and rerouting | Ferrostar 0.61.0 (0.59.0 on iPhone) using OSRM and Valhalla routes |
| Live traffic and traffic-adjusted ETA | Not configured; remaining ETA is based on the selected OSRM or Valhalla route through Ferrostar |

### Practical limits

Speed limits and transit trips are best-effort: many roads have no `maxspeed` tag, the public Overpass and Transitous services can be slow or busy, and transit coverage varies by city. Android Auto does not show the speed-limit sign yet.

The public map, search and routing endpoints require internet access and can be unavailable or rate-limited. Live traffic is not available in this build; Ferrostar remains authoritative for route progress, rerouting and remaining ETA using the selected routing response. Waypoint has no offline routing or lane guidance.

GPS and place coverage vary by device and location; real-road and long-duration testing are still needed. Read the [service and privacy guide](docs/guide.md#location-and-privacy) and [validation record](docs/validation.md) for the practical limits.

## Open project

| Guide | What it covers |
| --- | --- |
| [App guide](docs/guide.md) | Setup, navigation and service behavior |
| [Release guide](docs/releasing.md) | Signing, GitHub releases and updates |
| [Map typography](docs/map-fonts.md) | Fonts and map glyphs |
| [Visual sourcebook](docs/visual-sourcebook.md) | Cartography decisions and references |
| [Design system](DESIGN.md) | Colors, type, map treatments and interface rules |
| [Release journey](docs/milestones.html) | Published releases and aggregate APK download growth |
| [Product notes](PRODUCT.md) | Scope and product behavior |
| [Development layout](docs/development/architecture.md) | Source structure, assets and checks |
| [Security review](docs/security.md) | Reviewed boundaries, source fixes and remaining validation |
| [Contributing](CONTRIBUTING.md) | Tests, public examples and repository hygiene |
| [Discord](https://discord.gg/TQ9cEx6rsu) | Community channels for each world, release notes and bug reports |

### License and attribution

Waypoint is an unofficial fan work, not approved or endorsed by CD PROJEKT RED or other game publishers. The **code is GPL-3.0-only**. The [third-party notices](THIRD_PARTY_NOTICES.md) cover components and data used by this project; [font licenses](docs/licenses/), [map icon notes](docs/poi-icon-sources.md) and [artwork notes](docs/game-artwork-sources.md) record the asset details, including the Night City game glyph exception.

Report security concerns through [SECURITY.md](SECURITY.md).

---

<div align="center">
  <img src="docs/images/waypoint-icon.png" width="64" alt="Waypoint launcher icon" />
  <p><strong>Every world included. Every journey your own.</strong></p>
  <p><a href="https://github.com/the-geeky-couldron/waypoint/releases/latest">Get Waypoint on GitHub →</a></p>
</div>
