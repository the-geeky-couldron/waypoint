import SwiftUI
import WaypointKit

extension Quest.Portrait {
    var title: String { switch self { case .scout: "Scout"; case .guide: "Guide"; case .companion: "Companion" } }
    var symbol: String { switch self { case .scout: "person.fill"; case .guide: "safari"; case .companion: "pawprint.fill" } }
}
extension QuestFrame {
    var title: String { switch self { case .simple: "Simple"; case .scout: "Scout"; case .explorer: "Explorer"; case .wayfinder: "Wayfinder" } }
    var shape: AnyShape {
        switch self {
        case .simple: AnyShape(Circle())
        case .scout: AnyShape(RoundedRectangle(cornerRadius: 12))
        case .explorer: AnyShape(CutCorners())
        case .wayfinder: AnyShape(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 4, bottomTrailingRadius: 18, topTrailingRadius: 4))
        }
    }
    var width: CGFloat { switch self { case .simple: 1; case .scout, .explorer: 2; case .wayfinder: 3 } }
}
private struct CutCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(12, rect.width * 0.3)
        return Path { path in
            path.addLines([CGPoint(x: rect.minX + cut, y: rect.minY), CGPoint(x: rect.maxX - cut, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + cut), CGPoint(x: rect.maxX, y: rect.maxY - cut),
                           CGPoint(x: rect.maxX - cut, y: rect.maxY), CGPoint(x: rect.minX + cut, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY - cut), CGPoint(x: rect.minX, y: rect.minY + cut)])
            path.closeSubpath()
        }
    }
}

/// A quest's character, or the person's own avatar when no quest is given.
struct QuestPortrait: View {
    let quests: QuestModel
    var quest: Quest?
    var frame = QuestFrame.simple
    let side: CGFloat
    @State private var picture: UIImage?
    var body: some View {
        ZStack {
            Rectangle().fill(TintShapeStyle().opacity(0.14))
            if let picture { Image(uiImage: picture).resizable().scaledToFill() }
            else { Image(systemName: (quest?.portrait ?? .scout).symbol).resizable().scaledToFit().foregroundStyle(.tint).padding(side * 0.24) }
        }
        .frame(width: side, height: side).clipShape(frame.shape).overlay { frame.shape.stroke(.tint, lineWidth: frame.width) }
        .accessibilityHidden(true)
        .task(id: quest?.photo) { picture = quest?.photo.flatMap(quests.photos.image) }
    }
}

struct QuestLevel: View {
    let book: QuestBook
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Level \(book.level) · \(book.xp) XP").font(.headline)
            ProgressView(value: book.levelProgress).accessibilityHidden(true)
            Text(book.questsToNextLevel == 1 ? "Complete \(1) more quest to reach Level \(book.level + 1)." : "Complete \(book.questsToNextLevel) more quests to reach Level \(book.level + 1).")
                .font(.footnote).foregroundStyle(.secondary)
        }.padding(.vertical, 4)
    }
}

struct QuestProfileView: View {
    let quests: QuestModel
    private struct Chapter { let quests: Int, title: String, text: String }
    private static let chapters = [
        Chapter(quests: 5, title: "A place to begin", text: "Five small promises, kept. The map has not changed, but your place in it has. Every journey begins with something ordinary that you decide to do."),
        Chapter(quests: 20, title: "Making your own way", text: "The familiar paths now carry a different story: the things you finished, the time you made, the people and places you chose. You are drawing a route of your own."),
        Chapter(quests: 50, title: "The road ahead", text: "Fifty quests behind you, and no final destination to chase. Take a moment to look back. The next chapter can be as small as a quiet afternoon or as wide as a new horizon."),
    ]
    private var book: QuestBook { quests.book }
    private var done: Int { book.rewards.count }
    private func setting(_ key: WritableKeyPath<QuestBook, Bool>) -> Binding<Bool> { Binding(get: { book[keyPath: key] }, set: { value in _ = quests.change { $0[keyPath: key] = value } }) }

    var body: some View {
        List {
            Section {
                Text("A little progress, every day").font(.title2.bold())
                Text("Your tasks and rewards stay on this phone. Every world and navigation feature is available from the start.")
                Toggle("Show levels and rewards", isOn: setting(\.showProgress))
                Toggle("In-app completion sounds", isOn: setting(\.sound))
            }
            if book.showProgress {
                Section { QuestLevel(book: book) }
                Section("Your badges") {
                    if done == 0 { Text("Complete your first quest to earn First step.") }
                    if done >= 1 { Text("First step") }
                    if done >= 10 { Text("Finding your rhythm") }
                    if done >= 50 { Text("Seasoned adventurer") }
                    if book.focusedCount >= 5 { Text("Time well spent") }
                }
                Section("Avatar frame") {
                    HStack { Spacer(); QuestPortrait(quests: quests, frame: book.frame, side: 72); Spacer() }.padding(.vertical, 6)
                    ForEach(book.frames, id: \.self) { frame in
                        Button { _ = quests.change { $0.frame = frame } } label: {
                            HStack { Text(tr(frame.title)).foregroundStyle(Color.primary); Spacer(); if book.frame == frame { Image(systemName: "checkmark") } }
                        }.accessibilityAddTraits(book.frame == frame ? .isSelected : [])
                    }
                    Text("New frames at Levels 2, 5 and 10.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Your story") {
                    ForEach(Self.chapters, id: \.quests) { chapter in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr(chapter.title)).font(.headline)
                            Group { if done >= chapter.quests { Text(tr(chapter.text)) } else { Text("Opens after \(chapter.quests) completed quests. \(done) completed so far.") } }.foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                }
                Section { Text("Each quest earns 20 XP. Finishing its focus timer of at least 10 minutes adds 10 XP once. No streaks to maintain, and no points to lose for taking your time.").font(.footnote) }
            }
            Section("On this phone") { Text("App updates preserve your quests. Uninstalling Waypoint removes them. There is no account, and Waypoint does not sync them.") }
        }.navigationTitle("Your journey").navigationBarTitleDisplayMode(.inline)
    }
}
