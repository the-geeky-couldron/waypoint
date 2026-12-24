import ImageIO
import SwiftUI
import WaypointKit

/// Open places around the map, following Android's nearby sheet.
struct NearbyView: View {
    @Bindable var model: NavigationModel
    @Environment(\.dismiss) private var dismiss
    @State private var category = NearbyCategory.all
    @State private var places: [NearbyPlace]?
    @State private var failed = false
    @State private var attempt = 0
    @State private var path: [NearbyPlace]
    @State private var center: Coordinate

    init(model: NavigationModel, selected: NearbyPlace?) {
        self.model = model
        _path = State(initialValue: selected.map { [$0] } ?? [])
        _center = State(initialValue: selected?.coordinate ?? model.mapCenter ?? model.coordinate ?? Coordinate(latitude: 51.5, longitude: -0.12))
    }

    private var area: String {
        guard let here = model.coordinate, here.distance(to: center) <= NearbyPlaces.radius else { return tr("Around the map view") }
        return ["Map preview", "Current location"].contains(model.city) ? tr("Around your location") : String(localized: "Around \(model.city)")
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(NearbyCategory.allCases, id: \.self) { option in
                                Button { category = option } label: { Text(tr(option.title)).padding(.horizontal, 14).frame(minHeight: 44) }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(option == category ? Color(hex: model.world.theme.panelHex) : .primary)
                                    .background(option == category ? model.world.theme.accent : Color.secondary.opacity(0.18), in: Capsule())
                                    .accessibilityAddTraits(option == category ? [.isSelected] : [])
                            }
                        }.padding(.horizontal, 16)
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                } header: { Text(verbatim: "\(area) · \(model.distanceText(NearbyPlaces.radius))").textCase(nil) }
                Section {
                    if failed {
                        ContentUnavailableView("Nearby places are unavailable", systemImage: "icloud.slash", description: Text("Nearby places could not be loaded. Check your connection and try again."))
                        Button("Try again") { attempt += 1 }.frame(maxWidth: .infinity)
                    } else if let places {
                        if places.isEmpty {
                            ContentUnavailableView("Nothing nearby yet", systemImage: "safari", description: Text("No places found within 6 km in this category. Try another category."))
                        }
                        ForEach(places) { row($0) }
                    } else {
                        HStack { ProgressView(); Text("Reading the regional place archive…") }
                    }
                }
                PhotoChoice(model: model)
                Section { Text("Places: Overture · AllThePlaces · OpenStreetMap. Optional Wikimedia Commons photos are credited individually when enabled.").font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle("Explore nearby")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .navigationDestination(for: NearbyPlace.self) { place in
                NearbyPlaceView(model: model, place: place, distance: distance(place)) { model.select(place.place); dismiss() }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
        }
        .task(id: "\(category.rawValue):\(attempt)") {
            places = nil
            failed = false
            do {
                let found = try await NavigationModel.nearbyPlaces.nearby(center, category: category)
                guard !Task.isCancelled else { return }
                places = found
                model.nearbyResults = found
            } catch { if !Task.isCancelled { failed = true } }
        }
        .onDisappear { model.nearbyResults = nil }
    }

    private func distance(_ place: NearbyPlace) -> String { model.distanceText((model.coordinate ?? center).distance(to: place.coordinate)) }

    private func row(_ place: NearbyPlace) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: place) {
                HStack(alignment: .top, spacing: 12) {
                    PlacePicture(place: place, world: model.world, enabled: model.placePhotos).frame(width: 84, height: 78).clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: place.name).font(.headline).lineLimit(2)
                        Text(verbatim: place.kindTitle).font(.caption).foregroundStyle(model.world.theme.accent).lineLimit(1)
                        if !place.address.isEmpty { Text(verbatim: place.address).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        Text(verbatim: "\(distance(place)) · \(place.origin)").font(.caption2).foregroundStyle(.secondary)
                    }
                }.accessibilityElement(children: .combine)
            }
            HStack {
                Button { model.select(place.place); dismiss() } label: { Label("Route", systemImage: "arrow.triangle.turn.up.right.diamond").frame(minHeight: 44) }
                Spacer()
                SaveButton(model: model, place: place)
            }.buttonStyle(.borderless).font(.subheadline)
        }
    }
}

extension NearbyPlace {
    /// Data names kinds like "fast_food"; people read "Fast food".
    var kindTitle: String {
        let words = kind.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
    var symbol: String {
        ["food": "fork.knife", "park": "tree", "culture": "building.columns", "shop": "bag", "fuel": "fuelpump", "lodging": "bed.double"][group] ?? "mappin"
    }
}

private struct SaveButton: View {
    let model: NavigationModel
    let place: NearbyPlace
    var body: some View {
        let saved = model.saved.contains { $0.id == place.id }
        Button { model.toggleSaved(place.place) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44) }
            .accessibilityLabel(saved ? "Remove \(place.name) from saved places" : "Save \(place.name)")
    }
}

private struct PhotoChoice: View {
    @Bindable var model: NavigationModel
    var body: some View {
        Section {
            Toggle("Wikimedia Commons photos", isOn: $model.placePhotos)
                .accessibilityLabel("Allow Wikimedia Commons photo searches; shares place coordinates and network address")
            Text(model.placePhotos ? "On. Photo searches send place coordinates and your network address to Wikimedia Commons." : "Off by default. Photo searches send place coordinates and your network address to Wikimedia Commons.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct NearbyPlaceView: View {
    let model: NavigationModel
    let place: NearbyPlace
    let distance: String
    let choose: () -> Void

    var body: some View {
        List {
            Section {
                PlacePicture(place: place, world: model.world, enabled: model.placePhotos, credited: true).frame(maxWidth: .infinity, minHeight: 178)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: place.name).font(model.world.font(28, title: true)).fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: "\(place.kindTitle) · \(distance)").foregroundStyle(model.world.theme.accent)
                }
                HStack {
                    Button(action: choose) { Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill").frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(Color(hex: model.world.theme.panelHex)) }.buttonStyle(.borderedProminent)
                    SaveButton(model: model, place: place).buttonStyle(.bordered)
                }
            }
            Section {
                if place.address.isEmpty { Text("Address not listed").foregroundStyle(.secondary) } else { Text(verbatim: place.address).textSelection(.enabled) }
                if let hours = place.hours { Text("OpenStreetMap hours · \(hours)").foregroundStyle(.secondary) }
                if let phone = place.phone {
                    if let url = place.phoneURL { Link("Phone · \(phone)", destination: url) } else { Text("Phone · \(phone)") }
                }
                if let website = place.websiteURL { Link("Website · \(website.host ?? "")", destination: website) }
                Text("Place record · \(place.origin)").font(.caption).foregroundStyle(.secondary)
            }
            PhotoChoice(model: model)
        }
        .navigationTitle("Place details").navigationBarTitleDisplayMode(.inline)
    }
}

/// A credited Commons photo when they are on and one matches, otherwise the category's symbol.
private struct PlacePicture: View {
    let place: NearbyPlace
    let world: World
    let enabled: Bool
    var credited = false
    @State private var found: PlacePictures.Picture?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let found {
                Color.clear.overlay { Image(uiImage: found.image).resizable().scaledToFill() }.clipped()
                    .accessibilityElement().accessibilityLabel("Photo of \(place.name)").accessibilityAddTraits(.isImage)
                    .overlay(alignment: .bottom) {
                        if !credited { Text(verbatim: found.photo.credit).font(.system(size: 8)).lineLimit(1).foregroundStyle(.white).padding(2).frame(maxWidth: .infinity).background(.black.opacity(0.6)) }
                    }
                if credited { Link(destination: found.photo.page) { Text(verbatim: "\(found.photo.credit) · Wikimedia Commons").font(.caption2) } }
            } else {
                Rectangle().fill(LinearGradient(colors: [Color(hex: world.theme.panelHex), world.theme.accent.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { Image(systemName: place.symbol).font(credited ? .largeTitle : .title2).foregroundStyle(world.theme.accent) }.accessibilityHidden(true)
            }
        }
        .task(id: enabled) { found = enabled ? await PlacePictures.shared.find(place) : nil }
    }
}

/// Keeps the last few photos in memory, so scrolling back does not ask Commons again.
@MainActor private final class PlacePictures {
    struct Picture { let photo: PlacePhoto; let image: UIImage }
    static let shared = PlacePictures()
    private var known = [String: Picture?](), order = [String]()

    func find(_ place: NearbyPlace) async -> Picture? {
        if let picture = known[place.id] { return picture }
        do {
            var picture: Picture?
            if let photo = try await PlacePhotos.find(for: place), let image = Self.decode(try await PlacePhotos.image(photo)) { picture = Picture(photo: photo, image: image) }
            if known[place.id] == nil { order.append(place.id) }
            known.updateValue(picture, forKey: place.id)
            while order.count > 48 { known.removeValue(forKey: order.removeFirst()) }
            return picture
        } catch { return nil }
    }
    /// Reads the image at display size, however large the file says it is.
    private static func decode(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 900] as [CFString: Any]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
