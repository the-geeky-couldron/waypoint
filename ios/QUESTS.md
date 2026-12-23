# Quests on iOS

Open Quests from any world's idle map, then choose Add a quest. A title is enough. Notes, a place, a reminder and a focus duration are optional details. From a destination card, Add a quest here carries that place into the editor.

Open quests with a place appear as pins on the map. Tap a pin to open its quest; if several share the spot, the quest list opens. Pins are hidden during navigation.

Choose Complete quest yourself. Undo reverses the completion and its XP. Completed quests offer Reopen quest. Deleting a completed quest removes its title and notes while retaining an anonymous reward record. Opening navigation or arriving at a place never completes a quest.

A completion earns 20 XP. Finishing a focus session of at least ten minutes adds 10 XP when the quest is completed. Every 100 XP adds a level. Your journey shows progress and achievements, with a switch to hide progression. Quests remains usable with progression hidden.

Only one focus session can run or be paused at a time. Choose 1 to 180 minutes, then Start focus, Pause or Resume. The timer uses a [monotonic clock that includes device sleep](https://developer.apple.com/documentation/kernel/1646199-mach_continuous_time) while the phone stays on the same boot session. It restores after reopening; after a reboot, wall time provides a bounded fallback. An expired timer asks whether you finished before granting focus credit. Finish early ends it without a bonus. Task completion remains a separate action.

Reminders and focus alerts are kept and delivered by the phone; nothing is sent anywhere. Tap **Allow notifications** on a quest with a reminder or focus session to receive them. An alert offers Complete and Snooze 10 min. iOS holds 64 waiting alerts for each app, so Waypoint schedules the 60 soonest reminders.

Your journey has a character with a name and a choice of portrait. You can use a photo instead: it is cropped to a small square and saved without its location or other details. Frames unlock at levels 2, 5 and 10, and story chapters after 5, 20 and 50 completed quests.

Quest editing, sounds and completion messages wait while you navigate, and quest alerts are silent then.

Quests, linked places and earned progress stay in private storage on the phone. There is no account, upload or sync service. Keep the same installation/container when updating; uninstalling can remove the data. Physical-device persistence across an installer update remains to be checked.
