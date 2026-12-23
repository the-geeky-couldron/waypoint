import SwiftUI
import WaypointKit

/// The distance on the map, drawn beside the map credits.
struct MapScaleBar: View {
    static let width: CGFloat = 92, height: CGFloat = 26
    let model: NavigationModel
    var body: some View {
        let scale = model.scaleMetres.flatMap { MapScale(available: $0, imperial: model.imperial) }
        let theme = model.world.theme
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: scale?.label ?? "").font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.foreground)
                .shadow(color: theme.panel, radius: 1).shadow(color: theme.panel, radius: 1)
            Canvas { context, size in
                let end = size.width * (scale?.fraction ?? 1)
                var line = Path()
                line.move(to: CGPoint(x: 1, y: 0)); line.addLine(to: CGPoint(x: 1, y: size.height))
                line.move(to: CGPoint(x: 1, y: size.height / 2)); line.addLine(to: CGPoint(x: end - 1, y: size.height / 2))
                line.move(to: CGPoint(x: end - 1, y: 0)); line.addLine(to: CGPoint(x: end - 1, y: size.height))
                context.stroke(line, with: .color(theme.panel), lineWidth: 4)
                context.stroke(line, with: .color(theme.foreground), lineWidth: 1.75)
            }.frame(height: 8)
        }
        .frame(width: Self.width, height: Self.height).opacity(scale == nil ? 0 : 1).allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel("Map scale: \(scale?.label ?? "")").accessibilityHidden(scale == nil)
    }
}

enum MapCredits {
    static let imagery = URL(string: "https://www.esri.com/en-us/legal/copyright-proprietary-rights")!
    static let terrain = URL(string: "https://github.com/tilezen/joerd/blob/master/docs/attribution.md")!
}

/// Every mark on the map in this world's own words, beside what it really is.
struct MapKeyView: View {
    let model: NavigationModel
    @Environment(\.dismiss) private var dismiss
    @State private var icons = [String: UIImage]()
    private var world: World { model.world }
    private var key: MapKey { world.mapKey }
    private var columns: [GridItem] {
        key.layout == "grid" ? [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .leading)] : [GridItem(.flexible(), alignment: .leading)]
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: key.title).font(world.font(20, title: true))
                        Text(verbatim: "LIVE PLACE DATA · OSM").font(world.font(13)).foregroundStyle(world.theme.muted)
                    }
                    section("NAVIGATION MARKS") {
                        row(key.route) { routeLine }
                        row(key.position) { Image(uiImage: positionMark).resizable().scaledToFit() }
                        row(key.destination) { Image(uiImage: MapArtwork.destination(world)).resizable().scaledToFit() }
                    }
                    ForEach(key.groups) { group in
                        section(group.title) {
                            ForEach(MapArtwork.categories.filter { $0.group == group.id }) { category in
                                row(key.aliases[category.id] ?? category.label, note: key.aliases[category.id] == nil ? nil : category.label) {
                                    if let icon = icons[category.id] { Image(uiImage: icon).resizable().scaledToFit() } else { Color.clear }
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Divider().overlay(world.theme.accent)
                        Text("Map data and credits").font(world.font(15)).foregroundStyle(world.theme.accent).accessibilityAddTraits(.isHeader)
                        Link("© OpenStreetMap contributors", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                        Link("Map tiles · OpenFreeMap", destination: URL(string: "https://openfreemap.org")!)
                        if world.terrain { Link("Terrain · Mapzen and data providers", destination: MapCredits.terrain) }
                        if world.imagery { Link(destination: MapCredits.imagery) { Text(verbatim: "Esri, Maxar, Earthstar Geographics, and the GIS User Community").multilineTextAlignment(.leading) } }
                    }.font(.footnote)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
            }
            .foregroundStyle(world.theme.foreground).background(world.theme.panel)
            .navigationTitle("Map key").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.task(id: world.artFile) { icons = MapArtwork.placeIcons(world) }
    }
    private var positionMark: UIImage {
        if world.id == "night_city" || model.mode == .walk { return MapArtwork.player(world) }
        return VehicleArtwork.image(world.vehicle, kind: model.mode == .bicycle ? "BICYCLE" : model.mode == .motorcycle ? world.vehicle.bike : world.vehicle.car)
    }
    private var routeLine: some View {
        Canvas { context, size in
            let line = world.routeLine(model.mode, navigating: false), width: CGFloat = 3
            var path = Path()
            path.move(to: CGPoint(x: 2, y: size.height / 2)); path.addLine(to: CGPoint(x: size.width - 2, y: size.height / 2))
            context.stroke(path, with: .color(Color(uiColor: line.color)),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, dash: line.dash.contains(0) ? [] : line.dash.map { $0 * width * 1.5 }))
        }
    }
    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(world.theme.accent)
            Text(verbatim: title).font(world.font(15)).foregroundStyle(world.theme.accent).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10, content: rows)
        }
    }
    private func row(_ name: String, note: String? = nil, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 10) {
            mark().frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(world.font(15))
                if let note { Text(verbatim: note).font(world.font(12)).foregroundStyle(world.theme.muted) }
            }
        }.accessibilityElement(children: .combine)
    }
}
