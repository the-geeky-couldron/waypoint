import SwiftUI
import WaypointKit

private func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

/// Saved areas with their progress, following Android's offline maps page.
struct OfflineMapsView: View {
    let maps: OfflineMaps
    let choose: () -> Void
    @State private var removing: OfflineMaps.Region?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Take the map with you").font(.title3.bold())
                    Text("Save map streets and open place names for areas you choose.").font(.footnote).foregroundStyle(.secondary)
                }
                Button(action: choose) { Label("Choose an area", systemImage: "arrow.down.circle").frame(minHeight: 44) }.disabled(maps.preparing != nil)
            }
            if let notice = maps.notice { Section { Label(tr(notice), systemImage: "exclamationmark.triangle.fill").font(.footnote) } }
            if let name = maps.preparing {
                Section { VStack(alignment: .leading, spacing: 6) { Text("Preparing \(name)").font(.headline); HStack { ProgressView(); Text("Setting up the map download…").font(.footnote) } } }
            }
            Section {
                if maps.regions.isEmpty && maps.preparing == nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nothing saved yet").font(.headline)
                        Text("Choose an area to keep its map streets and open place names on this device.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                ForEach(maps.regions) { row($0) }
            } header: { Text("Your saved areas") } footer: {
                if !maps.regions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        if maps.regions.count == 1 { Text("\(1) saved area · \(size(maps.totalBytes))") } else { Text("\(maps.regions.count) saved areas · \(size(maps.totalBytes))") }
                        Text("Map downloads are limited to 3,000 tiles or 50 MB per area. Place snapshots use up to 10 MB per area and 250 MB total. Routes, photos and live business details still need internet.")
                    }
                }
            }
        }
        .navigationTitle("Offline maps")
        .onAppear { maps.open() }
        .confirmationDialog(Text("Remove \(removing?.name ?? "")?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { region in
            Button("Remove", role: .destructive) { maps.remove(region.id) }
            Button("Keep area", role: .cancel) {}
        } message: { _ in Text("Its saved map tiles and open place names will be removed from this device.") }
    }

    private func status(_ region: OfflineMaps.Region) -> LocalizedStringKey {
        if region.problem != nil || region.placesProblem != nil { return "Needs attention" }
        if region.ready { return "Ready offline" }
        if region.working { return "Downloading" }
        return region.complete ? "Map ready" : "Paused"
    }

    private func row(_ region: OfflineMaps.Region) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: region.name).font(.headline)
                    Text(verbatim: region.center).font(.caption).foregroundStyle(.secondary)
                    Text(status(region)).font(.caption.bold()).foregroundStyle(.tint)
                }
                Spacer()
                Button(role: .destructive) { removing = region } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                    .buttonStyle(.borderless).accessibilityLabel("Remove \(region.name)")
            }
            if !region.complete {
                progress("Map data", region.progress).accessibilityLabel("\(region.name) map download progress")
                Text("\(Int(region.tiles)) tiles saved · \(size(Int64(region.bytes)))").font(.caption).foregroundStyle(.secondary)
            }
            if region.wantsPlaces {
                if let done = region.placesProgress { progress("Open place names", done).accessibilityLabel("\(region.name) open place download progress") }
                else if let bytes = region.placesBytes { Text("Open place names are ready for offline search · \(size(Int64(bytes)))").font(.caption).foregroundStyle(.secondary) }
                else if let problem = region.placesProblem { Text(tr(problem)).font(.footnote) }
                else { Text("Open place names will download with the map.").font(.caption).foregroundStyle(.secondary) }
            }
            if let problem = region.problem { Text(tr(problem)).font(.footnote) }
            if !region.ready {
                Button { if region.working { maps.pause(region.id) } else { maps.resume(region.id) } } label: {
                    Label(region.working ? "Pause download" : region.placesProblem != nil && region.complete ? "Retry place names" : region.problem != nil ? "Retry map download" : "Resume download",
                          systemImage: region.working ? "pause.fill" : "play.fill").frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered)
            }
        }.padding(.vertical, 4)
    }
    private func progress(_ title: LocalizedStringKey, _ value: Double?) -> some View {
        ProgressView(value: value) { HStack { Text(title); Spacer(); if let value { Text(value, format: .percent.precision(.fractionLength(0))) } }.font(.caption) }
    }
}

/// Shown over the map while someone frames the area to keep.
struct OfflineAreaPicker: View {
    let model: NavigationModel
    let close: () -> Void
    @State private var name = tr("Saved area")
    @State private var includePlaces = true

    var body: some View {
        let area = model.chosenArea, tiles = area?.tiles ?? 0
        GeometryReader { screen in
            ZStack(alignment: .bottom) {
                HStack {
                    Button(action: close) { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Back to offline maps")
                    VStack(alignment: .leading, spacing: 2) { Text("Save an offline area").font(.headline); Text("Frame the map, then choose what to keep").font(.caption).foregroundStyle(model.world.theme.muted) }
                    Spacer(minLength: 0)
                }.padding(8).atlasPanel(model.world).frame(maxHeight: .infinity, alignment: .top)
                // Small screens and large text scroll, so the map stays visible above.
                ViewThatFits(in: .vertical) {
                    details(area, tiles).atlasPanel(model.world)
                    ScrollView { details(area, tiles) }.atlasPanel(model.world)
                }.frame(maxHeight: screen.size.height * 0.62, alignment: .bottom)
            }.padding(12)
        }
    }

    private func details(_ area: OfflineArea?, _ tiles: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let area, area.isValid, tiles > OfflineArea.maxTiles {
                    Text("Zoom in to save this area").font(.headline).foregroundStyle(.red)
                    Text("Keep the selection under 3,000 tiles.").font(.caption)
                } else if let area, area.isValid {
                    Text("\(tiles) map tiles estimated").font(.headline)
                    Text("\(OfflineMaps.label(area)) · OpenFreeMap streets and labels").font(.caption)
                } else if area != nil {
                    Text("Adjust the map bounds").font(.headline).foregroundStyle(.red)
                    Text("Move the selection away from the date line and try again.").font(.caption)
                } else {
                    Text("Choose an area on the map").font(.headline)
                    Text("Pan or zoom until the map shows the streets you need.").font(.caption)
                }
            }
            TextField("Area name", text: $name).textFieldStyle(.roundedBorder).onChange(of: name) { _, new in if new.count > 48 { name = String(new.prefix(48)) } }
            Toggle(isOn: $includePlaces) {
                VStack(alignment: .leading, spacing: 2) { Text("Include open place names"); Text("Search these names offline across saved regions.").font(.caption).foregroundStyle(model.world.theme.muted) }
            }
            Text("Map limit: 3,000 tiles or 50 MB per area. Open place data saves up to 10 MB; live suggestions, photos and routes need internet.").font(.caption2).foregroundStyle(model.world.theme.muted)
            HStack {
                Button("Cancel", action: close).frame(minHeight: 44)
                Button { if let area { model.offline.save(area, name: name, places: includePlaces); close() } } label: { Label("Download area", systemImage: "arrow.down.circle").frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(Color(hex: model.world.theme.panelHex)) }
                    .buttonStyle(.borderedProminent)
                    .disabled(area?.fits != true || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(14)
    }
}
