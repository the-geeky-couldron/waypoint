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
                    Text("Choose between several routes on the map, or look up buses, trams and trains. If the car route server cannot be reached, Waypoint tries a second one.")
                    Text("Places").font(.headline)
                    Text("Explore nearby places, see them as pins, and save map areas to use without a connection. Removing a saved place offers Undo.")
                    Text("Quests").font(.headline)
                    Text("Quests can remind you, tell you when a focus session is over and have a character with a photo. Open quests with a place appear on the map.")
                    Text("Make it yours").font(.headline)
                    Text("Use a 3D vehicle or your own picture or model as the position cursor. Choose the size and side of the map controls. The map key explains the icons of each world.")
                    Text("Languages").font(.headline)
                    Text("Waypoint follows your phone’s language in English, French, Italian, Spanish, German, Portuguese, Hindi, Polish and Chinese. Spoken directions stay in English.")
                    Text("Still being tested").font(.headline)
                    Text("Speech, rerouting, arrival and locked-screen use still need checks on real iPhones. CarPlay is not included.")
                }
                Link("iOS releases", destination: URL(string: "https://github.com/the-geeky-couldron/waypoint/releases")!)
                Button { model.markReleaseNotesSeen(); dismiss() } label: { Text("Explore map").foregroundStyle(model.world.buttonInk) }.buttonStyle(.borderedProminent)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }
        .navigationTitle("What's new")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.markReleaseNotesSeen(); dismiss() } } }
        .onDisappear { model.markReleaseNotesSeen() }
    }
}
