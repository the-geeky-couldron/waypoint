import SwiftUI

struct ReleaseNotesView: View {
    let model: NavigationModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Waypoint for iOS \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").font(.title2.bold())
                Group {
                    Text("Day and night maps").font(.headline)
                    Text("Maps, panels and place icons now have a dark version in every world except Machine Atlas. In Settings, Map appearance can follow the time of day or stay light or dark.")
                    Text("Navigation").font(.headline)
                    Text("Directions now play when the ring switch is off or the screen is locked, and lower your music while they speak. The posted speed limit appears while you drive, with one spoken warning if you go over it. You can turn this off in Settings.")
                    Text("Routes").font(.headline)
                    Text("If the car route server cannot be reached, Waypoint tries a second one. Connection messages now say what went wrong and what to try.")
                    Text("Quests and places").font(.headline)
                    Text("Open quests with a place appear on the map. Tap a pin to open its quest. Removing a saved place now offers Undo, and one damaged entry no longer hides your other places.")
                    Text("Maps").font(.headline)
                    Text("Each world uses its own textures, route line, destination marker and the full set of 49 place icons from Waypoint 2.9.0 for Android.")
                    Text("Still being tested").font(.headline)
                    Text("Speech, rerouting, arrival and locked-screen use still need checks on real iPhones. Offline maps, transit, imported cursors, other languages and CarPlay are not included yet.")
                }
                Link("iOS releases", destination: URL(string: "https://github.com/the-geeky-couldron/waypoint/releases")!)
                Button("Explore map") { model.markReleaseNotesSeen(); dismiss() }.buttonStyle(.borderedProminent)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }
        .navigationTitle("What's new")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.markReleaseNotesSeen(); dismiss() } } }
        .onDisappear { model.markReleaseNotesSeen() }
    }
}
