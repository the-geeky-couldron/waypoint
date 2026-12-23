# Waypoint for iOS 0.4.0

This preview is based on Waypoint 2.9.0 for Android.

## Maps

- Day and night maps, panels and place icons in every world except Machine Atlas, which stays light. **Settings → Map appearance** offers Automatic, Light and Dark.
- Each world uses its own map textures, route line, destination marker, map key and the full set of 49 place icons.
- Save map areas to use without a connection.
- Explore nearby places and see them as pins on the map.
- Use an included 3D vehicle, or import your own picture or 3D model, as the position cursor.
- Choose the size and side of the map controls.

## Navigation

- Choose between several routes, or look up buses, trams and trains.
- Spoken directions play with the ring switch off or the screen locked, and lower other audio while they speak. Worlds with recorded clips and voice effects use them.
- The posted speed limit appears while you drive, with one spoken warning if you go over it. Limits come from OpenStreetMap and can be missing or out of date. You can turn this off in Settings.
- Car routes try a second server if the first cannot be reached, and connection messages say what to try.

## Quests and places

- Quests have reminders, focus alerts, a character with a photo, frames and story chapters.
- Open quests with a place appear on the map. Tap a pin to open its quest.
- Removing a saved place offers Undo, and one damaged entry no longer hides the others.

## Languages

English, French, Italian, Spanish, German, Brazilian Portuguese, Hindi and Simplified Chinese. Directions are spoken in English.

## Install or update

Requires iOS 17 or later. Download Waypoint-iOS-unsigned.ipa and import it through the same LiveContainer container, SideStore or AltStore Classic installation. Keep the existing identity or container to retain saved places and settings. Check the download against SHA256SUMS-iOS.

## Not included

CarPlay, a share extension, Android's optional Google lookups and its holiday theme. See the [feature comparison](https://github.com/the-geeky-couldron/waypoint/blob/main/ios/PARITY.md).

This build was tested in the iPhone simulator. Speech, wrong-turn recovery, arrival, permission changes, locked-screen use and updates still need checks on a real iPhone. See the [validation record](https://github.com/the-geeky-couldron/waypoint/blob/main/ios/VALIDATION.md).
