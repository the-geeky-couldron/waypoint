# iPhone checks for the 3.0.3 preview

Record the IPA version/build, source revision, iPhone model, iOS version and installation method. The earlier LiveContainer navigation report covers 0.2.0. Leave each result pending until it has been checked on the new build.

Reported test device: iPhone 18 Pro, iOS 27.0.1, LiveContainer. The host version remains to be recorded. These environment details do not mark any 3.0.3 check as passed.

Keep personal locations and routes private. A short outcome and any non-location error text are enough for the public record.

| Check | Expected result | Result |
| --- | --- | --- |
| Update in the same installation/container | Saved places, selected world and preferences survive. | Pending |
| Save, rename and relaunch | The new name persists; the destination address and location do not change. | Pending |
| Quests | Add/edit a task, link a saved place, complete and Undo. XP reverses with Undo. The task survives relaunch. | Pending |
| Quest alerts | Set a reminder a few minutes ahead and lock the phone. The alert arrives; Complete and Snooze 10 min work. During navigation it makes no sound. | Pending |
| Focus | Pause/resume and reopen the app. Expiry asks for confirmation and does not complete the task. Early finish earns no focus bonus. | Pending |
| Worlds by day and night | In several worlds, switch Map appearance between Light and Dark. Text stays readable and place icons, textures and markers match. | Pending |
| Quest pins | Add a quest with a saved place. Its pin appears on the map, opens that quest when tapped and hides while navigating. | Pending |
| Nearby places | Open Nearby, choose a category and a place. Its details load and it can become the destination. Pins open the same place. | Pending |
| Offline maps | Save a small area, turn on Airplane Mode and reopen the app. The streets show and saved place names can be found. | Pending |
| Other routes and transit | A longer car trip shows other routes to tap. Bus and transit lists real departures in a city. | Pending |
| Cursors | Import one picture and one GLB model. Both face the direction of travel, flat and tilted. | Pending |
| Map key and scale | The key opens in several worlds and matches the map. The scale bar changes with zoom and units. | Pending |
| Languages | Change Waypoint's language in iOS Settings. Texts fit, especially in German, Hindi and Polish. | Pending |
| Undo | Remove a saved place, then tap Undo. It returns to the same position in the list. | Pending |
| Compact screen, landscape and large text | Long destination content scrolls; Preview route or Start navigation remains reachable. | Pending |
| VoiceOver | World cards announce the world and game name, including the selected state. Primary controls have useful labels. | Pending |
| Bicycle | Preview a cycling route and check its mode, route and ETA. It must not silently use the car profile. | Pending |
| Heading and follow | Stationary GPS course does not override the compass. A navigation gesture pauses following; it resumes after eight seconds or immediately with Locate. | Pending |
| Ring switch and other audio | With the ring switch off and music playing, directions are heard, the music gets quieter and then returns to its level. | Pending |
| Speed limit | While driving, the sign matches the road. Going clearly over it gives one spoken warning. The Settings switch turns it off. | Pending |
| Spoken turns and units | Hear useful directions in both distance preferences, including a change after preview. Extra themed wording stays clear of nearby or urgent turns. Recorded clips and world effects are clear at full volume. | Pending |
| Wrong turn and route failure | Recalculation follows the mode's deviation rules. A failed request retains guidance and reports the failure; a stopped trip cannot be replaced by a later response. | Pending |
| Arrival | Guidance ends at the destination. A linked quest remains incomplete until explicitly completed. | Pending |
| Permission changes | Denial/revocation stops guidance and explains how to restore access. Reduced accuracy is identified; restoring permission reacquires a fresh fix. | Pending |
| Locked/background guidance | With the tested installation's permission, guidance and speech continue as expected. Returning to the app shows current progress. | Pending |
| Shared destinations | Coordinates and supported map links wait for confirmation. Short links resolve after confirmation. Incoming proposals cannot replace active guidance. | Pending |
| Release notes and channels | What's New appears once after an update and can be reopened. Update links and feedback target upstream. | Pending |

For LiveContainer, record the host version/instance as well. A hosted result does not establish SideStore/AltStore behavior, and a direct installation does not establish LiveContainer behavior.
