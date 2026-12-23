import SwiftUI
import UserNotifications
import WaypointKit

struct QuestsView: View {
    enum Page: Hashable { case quest(UUID), journey }
    let model: NavigationModel
    /// The quest whose map pin or alert was tapped.
    var selected: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var path = [Page]()
    @State private var draft: QuestDraft?
    @State private var completed = false
    private var quests: QuestModel { model.quests }
    private var shown: [Quest] { quests.book.quests.filter { ($0.completedAt != nil) == completed } }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let problem = quests.problem { Text(tr(problem)).foregroundStyle(.secondary) }
                if quests.book.showProgress, !quests.book.rewards.isEmpty { Section { QuestLevel(book: quests.book) } }
                Section {
                    Picker("Quests", selection: $completed) { Text("Active").tag(false); Text("Completed").tag(true) }.pickerStyle(.segmented).labelsHidden()
                    ForEach(shown) { quest in
                        NavigationLink(value: Page.quest(quest.id)) { QuestRow(quest: quest, quests: quests) }
                            .swipeActions(edge: .leading) { if quest.completedAt == nil { Button("Complete") { quests.complete(quest.id) }.tint(.green) } }
                    }
                    if shown.isEmpty { empty }
                }
                Section { Text("Tasks stay on this device. You decide when each quest is complete. Arrival and focus timers never complete a quest for you.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Quests")
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .journey: QuestProfileView(quests: quests)
                case .quest(let id):
                    if let quest = quests.quest(id) {
                        QuestDetail(quest: quest, quests: quests, buttonInk: model.world.buttonInk, edit: { draft = QuestDraft(quest: quest, isNew: false) },
                                    navigate: { model.select($0); dismiss() }, close: { path = [] })
                    } else { ContentUnavailableView("This quest is no longer available.", systemImage: "checklist") }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { path = [.journey] } label: { QuestPortrait(quests: quests, frame: quests.book.frame, side: 30) }.accessibilityLabel("Your rewards and quest settings")
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button { add() } label: { Label("Add a quest", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 36).foregroundStyle(model.world.buttonInk) }
                    .buttonStyle(.borderedProminent).padding(.horizontal, 20).padding(.vertical, 8).background(.bar)
            }
        }
        .overlay(alignment: .bottom) { QuestCelebration(quests: quests, world: model.world.id).padding(.horizontal, 12).padding(.bottom, 72) }
        .sheet(item: $draft) { draft in
            QuestEditor(draft: draft, model: model) { path = [.quest($0)] }
        }
        .disabled(model.navigating)
        .task { while !Task.isCancelled { quests.tick(); do { try await Task.sleep(for: .seconds(1)) } catch { return } } }
        .onChange(of: selected, initial: true) { _, quest in if let quest { path = [.quest(quest)] } }
        .onAppear { if let place = model.questPlaceDraft { model.questPlaceDraft = nil; add(place: place, example: "Visit the library") } }
    }

    /// Only an everyday task starts with its details closed.
    private func add(place: Place? = nil, focus: Bool = false, example: String? = nil) {
        draft = QuestDraft(quest: Quest(title: "", place: place, hasFocus: focus), isNew: true, example: example ?? "Pick up groceries", detailed: example != nil)
    }
    @ViewBuilder private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(completed ? "Small wins belong here" : "Start with something simple").font(.headline)
            Text(completed ? "Complete a quest and it will appear here. There is no deadline to get started." : "Turn everyday tasks into quests. Complete them to earn rewards. A title is all you need.").foregroundStyle(.secondary)
        }.padding(.vertical, 8)
        if !completed {
            Button("Everyday task") { add() }
            Button("Visit a place") { add(example: "Visit the library") }
            Button("Focus session") { add(focus: true, example: "Read for a while") }
        }
    }
}

private struct QuestRow: View {
    let quest: Quest, quests: QuestModel
    private var summary: String {
        if let done = quest.completedAt { return String(localized: "Completed · \(done.formatted(date: .abbreviated, time: .omitted))") }
        if let due = quest.reminder {
            let time = due.formatted(date: .abbreviated, time: .shortened)
            return due < quests.now ? String(localized: "Ready when you are · \(time)") : String(localized: "Reminder · \(time)")
        }
        if let place = quest.place { return place.name }
        if quest.hasFocus { return String(localized: "\(quest.focusMinutes)-minute focus session") }
        return quest.notes.isEmpty ? tr("Ready when you are") : quest.notes
    }
    var body: some View {
        HStack(spacing: 14) {
            QuestPortrait(quests: quests, quest: quest, side: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(quest.title).font(.headline).lineLimit(2)
                Text(summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
        }.padding(.vertical, 4)
    }
}

private struct QuestDetail: View {
    let quest: Quest, quests: QuestModel, buttonInk: Color
    let edit: () -> Void, navigate: (Place) -> Void, close: () -> Void
    @State private var alerts = false
    @State private var confirmDelete = false
    private func time(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    QuestPortrait(quests: quests, quest: quest, side: 72)
                    if let name = quest.characterName { Text("From \(name)").foregroundStyle(.secondary) }
                    Text(quest.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if !quest.notes.isEmpty { Text(quest.notes) }
                    if let due = quest.reminder, quest.completedAt == nil { Text("Reminder · \(time(due))").foregroundStyle(.secondary) }
                }.padding(.vertical, 6)
            }
            if let place = quest.place {
                Section {
                    VStack(alignment: .leading, spacing: 3) { Text(place.name).font(.headline); if !place.address.isEmpty { Text(place.address).font(.subheadline).foregroundStyle(.secondary) } }
                    Button { navigate(place) } label: { Label("Navigate", systemImage: "location.north.fill") }
                }
            }
            if quest.hasFocus, quest.completedAt == nil { Section("Focus time") { focus } }
            Section {
                if let done = quest.completedAt {
                    Text("Completed · \(time(done))")
                    Button("Reopen quest") { quests.undo(quest.id) }
                    Text("Reopening removes this quest’s XP and achievement credit until you complete it again.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button { quests.complete(quest.id); close() } label: { Text("Complete quest").frame(maxWidth: .infinity, minHeight: 36).foregroundStyle(buttonInk) }.buttonStyle(.borderedProminent)
                }
            }
            Section { Button("Delete quest", role: .destructive) { confirmDelete = true } }
        }
        .navigationTitle("Your quest").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Edit", action: edit) } }
        .alert("Delete this quest?", isPresented: $confirmDelete) {
            Button("Delete quest", role: .destructive) { close(); quests.delete(quest.id) }
            Button("Keep quest", role: .cancel) {}
        } message: { Text("Its notes and picture will be removed from this phone. Any progress already earned will stay.") }
    }

    @ViewBuilder private var focus: some View {
        let clock = quests.book.focus.flatMap { $0.questID == quest.id ? $0 : nil }
        let seconds = clock == nil ? quest.focusMinutes * 60 : quests.focusSeconds
        switch clock?.status {
        case .needsConfirmation:
            Text("Did you finish your focus time?").font(.headline)
            Text("Your timer ended while the phone was restarting. Confirm the session to count its focus reward.").font(.footnote)
            Button("Yes, I finished") { quests.finishFocus(true) }
        case .finished:
            Text("Time well spent").font(.headline)
            Text("Your timer is finished. Complete the quest when you’re ready.").font(.footnote)
        case .running, .paused, nil:
            Text(verbatim: String(format: "%02d:%02d", seconds / 60, seconds % 60)).font(.system(.largeTitle, design: .monospaced)).accessibilityIdentifier("focus-time")
            if let clock {
                Button(clock.status == .running ? "Pause" : "Resume") { clock.status == .running ? quests.pauseFocus() : quests.resumeFocus() }
                Button("Finish early") { quests.finishFocus(false) }
            } else if let other = quests.book.focus, other.status != .finished {
                Text("Finish your current focus session before starting another.").font(.footnote).foregroundStyle(.secondary)
            } else {
                Toggle("Alert me when time is up", isOn: $alerts)
                if alerts { QuestAlertAccess() }
                Button { quests.startFocus(quest.id, alerts: alerts) } label: { Label("Start focus", systemImage: "play.fill") }
            }
        }
    }
}

/// Asks for notifications only once someone wants an alert.
struct QuestAlertAccess: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus?
    var body: some View {
        // A stack, because an empty view on its own never runs the check below.
        VStack(alignment: .leading, spacing: 10) {
            switch status {
            case nil: EmptyView()
            case .authorized, .provisional, .ephemeral:
                Text("Alerts are ready. Your phone’s sound and Do Not Disturb settings still apply.").font(.footnote).foregroundStyle(.secondary)
            case .notDetermined:
                Text("Allow notifications to receive your reminders. Your quests work without them.").font(.footnote).foregroundStyle(.secondary)
                Button("Allow notifications") { Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]); await check() } }.buttonStyle(.borderless)
            default:
                Text("Allow notifications to receive your reminders. Your quests work without them.").font(.footnote).foregroundStyle(.secondary)
                Button("Open notification settings") { if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) } }.buttonStyle(.borderless)
            }
        }.task(id: phase) { await check() }
    }
    private func check() async { status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
}

/// Rewards wait until a trip is over, then show once with an undo.
struct QuestCelebration: View {
    let quests: QuestModel, world: String
    var view: (() -> Void)?
    private var rewards: [QuestReward] { quests.quiet ? [] : quests.book.newRewards }
    private var ids: Set<UUID> { Set(rewards.map(\.questID)) }
    private func dismiss() { _ = quests.change { $0.markPresented(ids) } }

    var body: some View {
        if let first = rewards.first {
            let quest = rewards.count == 1 ? quests.quest(first.questID) : nil
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    QuestPortrait(quests: quests, quest: quest, frame: quests.book.frame, side: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rewards.count == 1 ? "Quest complete" : "\(rewards.count) quests completed").font(.headline)
                        if quests.book.showProgress { Text("+\(rewards.reduce(0) { $0 + $1.xp }) XP · Level \(quests.book.level)").font(.subheadline).foregroundStyle(.tint) }
                    }
                    Spacer()
                    Button(action: dismiss) { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Dismiss reward")
                }
                Text(quest?.title ?? tr("Your rewards are ready. Take a moment to enjoy your progress.")).lineLimit(2)
                HStack(spacing: 20) {
                    if let quest { Button("Undo") { quests.undo(quest.id) } }
                    if let view { Button("View quests") { dismiss(); view() } }
                }.frame(minHeight: 32)
            }
            .padding(14).frame(maxWidth: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)).shadow(radius: 6)
            .task(id: ids) {
                quests.celebrate(ids, world: world)
                // VoiceOver needs longer than a glance, so the card then stays until it is dismissed.
                guard !UIAccessibility.isVoiceOverRunning else { return }
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
                dismiss()
            }
        }
    }
}
