# Waypoint 3.0.2

Directions no longer mistake a street name for a turn, and the iPhone map stays under your finger.

## Directions

- **Los Santos voice:** Trevor no longer says the wrong way when a street name contains one, such as "left" for "Turn right onto Left Bank Road".

## Safer files and searches

- **Your own 3D cursors:** Waypoint checks a model more closely before it draws it. A damaged or harmful file is refused with a message and can't close the app.
- **Nearby places:** One damaged entry in the place data no longer stops a search.
- **Checked builds:** GitHub publishes a download only if it was built from Waypoint's own release code. More tests now run for every change.

## Android screens

- **No more empty screen:** The app could stay blank after Android rebuilt its screen, as it does when you turn the phone or change the text size.
- **Saved places:** Names and addresses are readable in worlds with a light panel, such as Machine Atlas.
- **Welcome pages:** "Continue without location" could send you to your Home screen instead of the map. Android's navigation bar now stays visible there, with every button above it.
- **Quests:** The card that appears when you finish a quest no longer covers Back and the rewards button.
- **Phones held sideways and tablets:** "Add a quest", Save and "Use this world" no longer reach under Android's navigation bar.

## iPhone preview

- The turn arrow follows the direction, not the street name. Ramps and exits have their own cues when the route service sends none.
- You can move, zoom and tilt the map while navigating in portrait, and the place under your finger stays there.
- Buttons, route choices and the speed gauge fit small screens and very large text.
- Pasted coordinates and links wait for you to confirm them, and addresses such as "10, 5th Avenue" can be found again.

It has its own [download and notes](https://github.com/the-geeky-couldron/waypoint/releases/tag/ios-v3.0.2).

## Credits for this release

- **sanskarjaiswal2001** — contributed the portrait map gestures, search fixes, and ramp and exit directions for iPhone in [PR #154](https://github.com/the-geeky-couldron/waypoint/pull/154).

Compatible updates preserve saved places, quests and settings.
