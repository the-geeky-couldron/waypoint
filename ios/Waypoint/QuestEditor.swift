import PhotosUI
import SwiftUI
import WaypointKit

struct QuestDraft: Identifiable {
    let quest: Quest
    let isNew: Bool
    /// Shown in the empty title field.
    var example = "Pick up groceries"
    var detailed = true
    var id: UUID { quest.id }
}

struct QuestEditor: View {
    let draft: QuestDraft
    let model: NavigationModel
    let saved: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var quest: Quest
    @State private var details: Bool
    @State private var chosen: PhotosPickerItem?
    @State private var opening = false
    @State private var crop: Crop?
    @State private var problem: String?
    @State private var confirmDiscard = false
    private struct Crop: Identifiable { let id: String }
    private var photos: QuestPhotos { model.quests.photos }

    init(draft: QuestDraft, model: NavigationModel, saved: @escaping (UUID) -> Void) {
        self.draft = draft; self.model = model; self.saved = saved
        _quest = State(initialValue: draft.quest)
        _details = State(initialValue: draft.detailed)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Quest title", text: limited($quest.title, Quest.titleLimit), prompt: Text(tr(draft.example)))
                        .accessibilityLabel("Quest title")
                } header: { Text("What would you like to do?") } footer: { Text("A title is all you need.") }
                if details { place; reminder; timer; character }
                else { Button { details = true } label: { Label("Add details", systemImage: "chevron.down") } }
            }
            .navigationTitle(draft.isNew ? "Add a quest" : "Edit quest").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if quest == draft.quest { discard() } else { confirmDiscard = true } } }
                ToolbarItem(placement: .confirmationAction) { Button(draft.isNew ? "Add quest" : "Save changes", action: save).disabled(opening || QuestBook.title(quest.title) == nil) }
            }
            .alert("Leave without saving?", isPresented: $confirmDiscard) {
                Button("Discard changes", role: .destructive, action: discard)
                Button("Keep editing", role: .cancel) {}
            } message: { Text("Your changes to this quest will be discarded.") }
            .alert("Check this detail", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(tr(problem ?? "")) }
            .sheet(item: $crop) { crop in cropPreview(crop.id) }
            .onChange(of: chosen) { _, item in if let item { chosen = nil; open(item) } }
        }.interactiveDismissDisabled(quest != draft.quest)
    }

    @ViewBuilder private var place: some View {
        Section("Notes (optional)") { TextField("Notes (optional)", text: limited($quest.notes, Quest.noteLimit), axis: .vertical).lineLimit(3...8) }
        Section("Place") {
            if let place = quest.place {
                VStack(alignment: .leading, spacing: 3) { Text(place.name); if !place.address.isEmpty { Text(place.address).font(.footnote).foregroundStyle(.secondary) } }
            }
            NavigationLink(quest.place == nil ? "Choose a place" : "Change place") { QuestPlacePicker(model: model) { quest.place = $0 } }
            if let place = model.destination, place != quest.place { Button("Use selected destination") { quest.place = place } }
            if quest.place != nil { Button("Remove place", role: .destructive) { quest.place = nil } }
        }
    }
    private var reminder: some View {
        Section("Reminder") {
            if let due = quest.reminder {
                DatePicker("Reminder", selection: Binding(get: { due }, set: { quest.reminder = $0 }), in: min(due, Date())...)
                Button("Remove reminder", role: .destructive) { quest.reminder = nil }
                QuestAlertAccess()
            } else {
                // Whole minutes, because that is what the picker shows.
                Button("Choose date and time") { quest.reminder = Date(timeIntervalSinceReferenceDate: (Date().timeIntervalSinceReferenceDate / 60).rounded(.up) * 60 + 3600) }
            }
        }
    }
    private var timer: some View {
        Section {
            let running = model.quests.book.focus?.questID == quest.id
            Toggle("Focus timer", isOn: $quest.hasFocus).disabled(running)
            if quest.hasFocus {
                HStack { ForEach([15, 25, 45], id: \.self) { minutes in
                    Button("\(minutes) min") { quest.focusMinutes = minutes }.buttonStyle(.bordered).tint(quest.focusMinutes == minutes ? nil : Color.secondary)
                        .accessibilityAddTraits(quest.focusMinutes == minutes ? .isSelected : [])
                } }.disabled(running)
                Stepper("Focus: \(quest.focusMinutes) minutes", value: $quest.focusMinutes, in: 1...180).disabled(running)
            }
        } footer: { Text("Make a little time for this task.") }
    }
    private var character: some View {
        Section {
            HStack { Spacer(); QuestPortrait(quests: model.quests, quest: quest, side: 80); Spacer() }
            TextField("Character name (optional)", text: limited(Binding(get: { quest.characterName ?? "" }, set: { quest.characterName = $0.isEmpty ? nil : $0 }), Quest.nameLimit))
            HStack { ForEach(Quest.Portrait.allCases, id: \.self) { portrait in
                let selected = quest.photo == nil && (quest.portrait ?? .scout) == portrait
                Button(tr(portrait.title)) { replacePhoto(nil); quest.portrait = portrait }.buttonStyle(.bordered).tint(selected ? nil : Color.secondary).accessibilityAddTraits(selected ? .isSelected : [])
            } }
            PhotosPicker(selection: $chosen, matching: .images) { Text(opening ? "Opening photo…" : "Choose a photo") }.disabled(opening)
        } header: { Text("Give your quest a character") } footer: { VStack(alignment: .leading, spacing: 6) { Text("Choose a name and picture to appear on this task. Both are optional."); Text("Your picture stays on this phone.") } }
    }
    private func cropPreview(_ name: String) -> some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let image = photos.image(name) { Image(uiImage: image).resizable().scaledToFit().clipShape(Circle()).frame(maxWidth: 260).accessibilityHidden(true) }
                Text("The centre of your photo will appear in the character portrait.").multilineTextAlignment(.center)
            }.padding(24)
            .navigationTitle("Use this crop?").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { photos.remove(name); crop = nil } }
                ToolbarItem(placement: .confirmationAction) { Button("Use photo") { replacePhoto(name); crop = nil } }
            }
        }.presentationDetents([.medium]).interactiveDismissDisabled()
    }

    private func limited(_ text: Binding<String>, _ limit: Int) -> Binding<String> { Binding(get: { text.wrappedValue }, set: { text.wrappedValue = String($0.prefix(limit)) }) }
    private func open(_ item: PhotosPickerItem) {
        opening = true
        Task {
            defer { opening = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw QuestPhotos.Problem.picture }
                crop = Crop(id: try await Task.detached(priority: .userInitiated) { [photos = self.photos] in try photos.keep(data) }.value)
            }
            catch QuestPhotos.Problem.size { problem = "Choose a photo smaller than 16 MB." }
            catch { problem = "This photo could not be opened. Try another." }
        }
    }
    /// The saved quest keeps its picture until the change is saved.
    private func replacePhoto(_ name: String?) {
        if quest.photo != draft.quest.photo { photos.remove(quest.photo) }
        quest.photo = name
    }
    private func discard() { replacePhoto(draft.quest.photo); dismiss() }
    private func save() {
        if let due = quest.reminder, due != draft.quest.reminder, due <= Date() { problem = "Choose a reminder time in the future."; return }
        guard !model.navigating, model.quests.save(quest) else { problem = "Check the quest details and try again."; return }
        dismiss()
        saved(quest.id)
    }
}

/// Saved places first, then the same search as the map's.
private struct QuestPlacePicker: View {
    let model: NavigationModel
    let pick: (Place) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results = [Place]()
    @State private var loading = false
    @State private var problem: String?
    private var blank: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        List {
            if blank {
                Section("Saved places") {
                    if model.saved.isEmpty { Text("No saved places yet. Search for a place above.").foregroundStyle(.secondary) }
                    ForEach(model.saved, content: row)
                }
            } else {
                if loading { HStack { ProgressView(); Text("Searching…") } }
                if let problem { Text(tr(problem)).foregroundStyle(.secondary) }
                if !loading && problem == nil && results.isEmpty { Text("No places found. Try a street or a nearby town.").foregroundStyle(.secondary) }
                ForEach(results, content: row)
            }
            Section { Text("Your query and nearby search area go to Photon. If it finds no strong match, Apple geocoding checks the address too. Saved and recent places are matched on this device.").font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("Choose a place").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Place or address")
        .task(id: query) {
            results = []; problem = nil; loading = !blank
            guard loading else { return }
            do {
                try await Task.sleep(for: .milliseconds(450))
                let found = try await model.search(query)
                try Task.checkCancellation()
                results = found.places; problem = found.note; loading = false
            } catch {
                guard !Task.isCancelled else { return }
                problem = "Search is unavailable. Try again, or choose a saved place."; loading = false
            }
        }
    }
    private func row(_ place: Place) -> some View {
        Button { pick(place); dismiss() } label: {
            VStack(alignment: .leading, spacing: 3) { Text(place.name).foregroundStyle(Color.primary); if !place.address.isEmpty { Text(place.address).font(.footnote).foregroundStyle(.secondary) } }
        }
    }
}
