import SwiftUI
import UniformTypeIdentifiers
import WaypointKit

/// Choosing, importing, turning and removing position cursors.
struct CursorSettings: View {
    @Bindable var cursors: Cursors
    @State private var shown: String?
    @State private var picture: UIImage?
    @State private var problem: String?
    @State private var importProblem: String?
    @State private var choosingFile = false
    @State private var importing = false

    private struct Request: Equatable { let id: String?, turns: Int }
    private var request: Request { Request(id: shown, turns: shown.flatMap { cursors.turns[$0] } ?? 0) }

    var body: some View {
        Form {
            Section {
                Text("Choose an included model or import your own.").font(.footnote).foregroundStyle(.secondary)
                Toggle("Replace the position cursor", isOn: $cursors.enabled).disabled(cursors.selected == nil)
            }
            if let shown {
                Section {
                    ZStack {
                        if let picture { Image(uiImage: picture).accessibilityLabel("\(tr(CursorLibrary.title(shown))) 3D preview") }
                        else if let problem { Text(tr(problem)).font(.footnote).multilineTextAlignment(.center) }
                        else { ProgressView() }
                    }.frame(maxWidth: .infinity, minHeight: 156)
                    Button(cursors.selected == shown && cursors.enabled ? "Selected" : "Use this model") { cursors.choose(shown) }.disabled(picture == nil)
                    if CursorLibrary.isImported(shown) {
                        Button("Turn 90°") { cursors.turn(shown) }
                        Button("Remove", role: .destructive) { cursors.remove(shown); self.shown = cursors.selected ?? Cursors.included.first }
                    }
                }
            }
            Section {
                ForEach(cursors.all, id: \.self) { id in
                    Button { shown = id } label: {
                        HStack {
                            Text(CursorLibrary.isImported(id) ? CursorLibrary.title(id) : tr(CursorLibrary.title(id))).foregroundStyle(Color.primary)
                            Spacer()
                            if shown == id { Image(systemName: "checkmark") }
                        }.frame(minHeight: 32).contentShape(Rectangle())
                    }.accessibilityAddTraits(shown == id ? .isSelected : [])
                }
            }
            Section {
                Button { choosingFile = true } label: { HStack { Text(importing ? "Importing…" : "Import your own cursor"); if importing { Spacer(); ProgressView() } } }.disabled(importing)
                if let importProblem { Label(tr(importProblem), systemImage: "exclamationmark.triangle.fill").font(.footnote) }
                Text("Use a PNG, JPEG or WebP picture, or a 3D model in GLB format, up to 10 MB. Pictures should point up; a transparent background looks best. The file stays on this phone.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Position cursor").navigationBarTitleDisplayMode(.inline)
        .onAppear { if shown == nil { shown = cursors.selected ?? Cursors.included.first } }
        .task(id: request) {
            let wanted = request
            guard let id = wanted.id else { return }
            picture = nil
            problem = nil
            let drawn = await Task.detached(priority: .userInitiated) { CursorArtist.preview(id, turns: wanted.turns) }.value
            guard !Task.isCancelled else { return }
            picture = drawn
            if drawn == nil { problem = CursorLibrary.isPicture(id) ? "This file can’t be used. Choose a PNG, JPEG or WebP picture, or a GLB model." : "This 3D model can’t be used. Try a simpler GLB file with its textures included." }
        }
        // Few apps know the GLB type, so everything is offered and the content is checked.
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.data]) { result in
            guard case .success(let file) = result else { return }
            importing = true
            importProblem = nil
            Task {
                do { shown = try await cursors.add(file) }
                catch CursorProblem.size { importProblem = "Choose a file smaller than 10 MB." }
                catch CursorProblem.limit { importProblem = "You can keep up to 12 imported cursors. Remove one first." }
                catch CursorProblem.model { importProblem = "This 3D model can’t be used. Try a simpler GLB file with its textures included." }
                catch { importProblem = "This file can’t be used. Choose a PNG, JPEG or WebP picture, or a GLB model." }
                importing = false
            }
        }
    }
}
