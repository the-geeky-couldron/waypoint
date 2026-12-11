# Waypoint 2.8.3

This update adds adaptive map label sizing for phone and Android Auto displays, widens projected Android Auto navigation routes across every world, adds an in-app Android Auto sideloading guide for KingInstaller and Shizuku, and brings the build toolchain and dependencies up to date.

## Adaptive map name size

- **Optional screen-aware scaling:** Turn on **Adaptive name size** in Settings to scale road, place and POI names to the phone or Android Auto surface’s longest dimension in density-independent pixels, with a saved **Size adjustment** slider from 0% to 100% (default 30%) in English and French.
- **Clearer street labels without hiding places:** Enlarged road names can overlap once scaling reaches 1.15× so fewer street names disappear in dense areas while allowing city and region labels to remain visible. Turning the setting off restores each world’s original label sizes and collision rules without reloading the style.

## Android Auto routes and setup guidance

- **Wider zoom-dependent routes across all 38 worlds:** The selected navigation route on Android Auto now scales smoothly with zoom and uses each world’s contrasting day/night route casing, matching the phone map regardless of the adaptive label setting.
- **In-app sideloading guide:** When Android Auto is not connected, Settings → **Android Auto** now includes a collapsible **Sideloading setup (KingInstaller)** guide (in English and French) explaining the unofficial KingInstaller + Shizuku setup for stock Android phones and reminding users to reinstall updates through KingInstaller to preserve launcher visibility.

## Toolchain and dependency updates

- Updated Gradle (`9.9.3`), Android Gradle Plugin (`9.5.3`), Kotlin Compose (`2.5.0`), KSP (`2.3.15`), Android SDK Platform `37.2`, Compose BOM (`2026.12.00`), AppCompat (`1.8.0`), MapLibre (`13.8.0`), Filament (`1.81.0`, updated `clearColor` for `DoubleArray`), Ferrostar (`0.60.0`), UIAutomator (`2.4.1`), `@maplibre/maplibre-gl-style-spec` (`27.1.0`), motion/Discord tooling (`ws` `8.23.1`, Remotion `4.0.547`, ESLint `10.15.0`) and pinned GitHub Actions.
- Updated `.github/dependabot.yml` so version-update PRs target `dev` directly.

## Credits

- **Suussonic** — contributed adaptive map label sizing and Android Auto route improvements in [PR #115](https://github.com/the-geeky-couldron/waypoint/pull/115).

Compatible updates preserve saved places, quests and settings.
