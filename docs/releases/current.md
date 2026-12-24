# Waypoint 3.0.0

Waypoint comes to iPhone as a first preview. On Android, this update removes two faulty Los Santos voice clips and updates the 3D cursor and navigation engines.

## Waypoint on iPhone

- **A first preview:** Waypoint now has an iPhone and iPad app for iOS 17 or later, written in Swift. It has all 38 worlds, spoken directions for four travel modes, transit, nearby places, offline maps, imported cursors, Quests and eight languages.
- **Installing it:** The iPhone app isn't on the App Store. You install it with SideStore, AltStore Classic or LiveContainer. The [install guide](https://github.com/the-geeky-couldron/waypoint/blob/main/ios/README.md) explains how.
- **What to expect:** It has been tested in Apple's iPhone simulator, but this version hasn't been confirmed on a real iPhone yet. CarPlay isn't included.
- **One version number:** The Android and iPhone apps now share the same version number.

## Los Santos directions

- **Two faulty clips removed:** The recordings for "in 150 meters, slight right" and "in 500 feet, take the fourth exit" ran for 15 and 18 seconds. Waypoint now always uses the other recording for each.

## Under the hood

- Updated the engines behind 3D cursors and turn-by-turn navigation, and the tools that build the app.

## Credits

- **sanskarjaiswal2001** — started the iPhone app in [PR #13](https://github.com/the-geeky-couldron/waypoint/pull/13).

Compatible updates preserve saved places, quests and settings.
