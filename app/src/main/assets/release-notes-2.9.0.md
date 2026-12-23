# Waypoint 2.9.0

This update fixes routing on Android 8 and 9, lets you use your own picture or 3D model as the map cursor, shows your quests as pins on the map, adds a light or dark map setting and six interface languages, and makes Waypoint's Android Auto directions easier to read and hear.

## Routing works again on Android 8 and 9

- **"Handshake failed" fixed:** The public routing servers now require a newer secure connection than Android 8 and 9 provide on their own. Waypoint now includes it for those versions, so routes can load again.
- **A backup for car routes:** If the main routing server can't be reached, car routes try a second one.
- **Clearer messages:** When a map service can't be reached, Waypoint explains what to try instead of showing system text.

## Import your own cursor

- **Pictures and 3D models:** In Settings → **Position cursor**, tap **Import your own cursor** and choose a PNG, JPEG or WebP picture, or a GLB 3D model, up to 10 MB. Preview it first, and tap **Turn 90°** if it faces the wrong way.
- **Private to your phone:** You can keep up to 12 imported cursors. They stay on your phone, and pictures are saved without location or other photo details. Imported cursors appear on the phone map; Android Auto keeps its standard marker.

## Quests on the map

- **Quest pins:** Active quests with a place now appear as pins on the phone map. Tap a pin to open its quest; overlapping pins open the quest list. Pins are hidden while navigating.

## Choose light or dark maps

- **Map appearance:** In Settings, choose Automatic, Light or Dark for the phone and Android Auto. Automatic keeps the switch at 19:00 and 06:00. Machine Atlas always stays light.

## Louder navigation voice

- Processed spoken directions are louder at the same volume setting, with peaks smoothed so they don't distort. Recorded Los Santos clips keep their level.

## Bigger directions on Android Auto

- **Directions size:** Choose Standard, Large or Extra large for the turn panel Waypoint draws on the car map, from your phone or the car's map settings. The car's own turn card keeps the size set by the car.

## Easier to use

- **Back asks first:** Pressing Back during navigation asks before ending your trip. The End button still stops it straight away.
- **Tidier Settings:** Options are grouped under clear headings, and you can tap anywhere on a row to switch it. Back from Offline maps or Feedback returns to Settings.
- **Undo:** Removed a saved place by mistake? Tap **Undo** to put it back.
- **Fixes:** Nearby-place pins open the right place, offline search suggestions stay steady while you move, Google place photos are found more often, and one damaged saved place no longer hides the rest.
- **More private:** Spoken directions are no longer written to the phone's log, and web data from optional Google place photos is cleared after use.

## Six more languages

- Choose **Italian, Spanish, German, Portuguese (Brazil), Hindi or Chinese (Simplified)** in Settings → **Language**, alongside English and French. Turn instructions and world voices are still spoken in English, and a few messages stay in English.
- These translations are new. If something reads wrong in your language, please [open an issue](https://github.com/the-geeky-couldron/waypoint/issues).

## Credits

- **Suussonic** — contributed the louder navigation voice in [PR #126](https://github.com/the-geeky-couldron/waypoint/pull/126).
- **darkresuction-dotcom** — asked for Italian in [issue #112](https://github.com/the-geeky-couldron/waypoint/issues/112).
- **matthewhalbritter-rgb** — suggested quest pins in [issue #117](https://github.com/the-geeky-couldron/waypoint/issues/117).
- Thank you to the Waypoint Discord members who reported the routing failure ([#83](https://github.com/the-geeky-couldron/waypoint/issues/83)) and small car directions ([#107](https://github.com/the-geeky-couldron/waypoint/issues/107)), and asked for custom cursors ([#103](https://github.com/the-geeky-couldron/waypoint/issues/103)).

Compatible updates preserve saved places, quests and settings.
