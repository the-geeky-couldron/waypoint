import SwiftUI
import WaypointKit

/// Which bus, tram or train to take to the chosen place. Planned only when opened, never automatically.
struct TransitView: View {
    let model: NavigationModel
    let place: Place
    @Environment(\.dismiss) private var dismiss
    @State private var trips: [TransitTrip]?
    @State private var problem: LocalizedStringKey?
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("To \(place.name)").foregroundStyle(.secondary)
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                        Button("Try again") { attempt += 1 }
                    } else if let trips {
                        if trips.isEmpty { Text("No public transport found for this trip. Timetables come from open data and coverage differs by city, so some areas have none yet.") }
                        else if trips.allSatisfy(\.rides.isEmpty) { Text("This is close enough to walk. About \(trips[0].minutes) min on foot.") }
                    } else {
                        HStack { ProgressView(); Text("Finding the next buses, trams and trains…") }
                    }
                }
                if let trips, trips.contains(where: { !$0.rides.isEmpty }) {
                    ForEach(Array(trips.enumerated()), id: \.offset) { TripSection(trip: $0.element, accent: model.world.theme.accent) }
                }
                Section { Text("Timetables: Transitous, built on open transit data. Live times show where the operator supplies them. Planning a trip sends your position and this destination to api.transitous.org.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Bus & transit").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task(id: attempt) { await plan() }
    }

    private func plan() async {
        problem = nil
        trips = nil
        guard model.hasFreshFix, let fix = model.fix else {
            problem = "Waiting for your location. Turn on GPS to plan a bus or train trip."
            return
        }
        do {
            let found = try await NavigationModel.mapService.transit(from: Coordinate(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude), to: place.coordinate)
            if !Task.isCancelled { trips = found }
        } catch { if !Task.isCancelled { problem = "Public transport is unavailable right now. Try again." } }
    }
}

private struct TripSection: View {
    let trip: TransitTrip
    let accent: Color
    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "\(clock(trip.departs)) → \(clock(trip.arrives))").font(.title3.bold()).foregroundStyle(accent)
                Spacer()
                Text("\(trip.minutes) min")
            }.accessibilityElement(children: .ignore).accessibilityLabel(Text("Leave \(clock(trip.departs)), arrive \(clock(trip.arrives)), \(trip.minutes) minutes"))
            ForEach(Array(trip.legs.enumerated()), id: \.offset) { _, leg in
                if !leg.isWalk { ride(leg) }
                else if leg.minutes >= 2 {
                    Label {
                        if let metres = leg.metres { Text("Walk \(leg.minutes) min (\(metres) m) to \(leg.to)") } else { Text("Walk \(leg.minutes) min to \(leg.to)") }
                    } icon: { Image(systemName: "figure.walk") }.foregroundStyle(.secondary)
                }
            }
        }
    }
    private func ride(_ leg: TransitLeg) -> some View {
        let line = [String(localized: leg.kind.title), leg.line ?? ""].joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return Label {
            VStack(alignment: .leading, spacing: 3) {
                Group { if let headsign = leg.headsign { Text("Take \(line) toward \(headsign)") } else { Text("Take \(line)") } }.bold()
                Group {
                    if leg.liveTimes { Text("From \(leg.from) at \(clock(leg.departs)) (live)") } else { Text("From \(leg.from) at \(clock(leg.departs))") }
                }.font(.subheadline)
                Text("Get off at \(leg.to) at \(clock(leg.arrives))").font(.subheadline).foregroundStyle(.secondary)
                if let stops = leg.stops { Group { if stops == 1 { Text("\(1) stop") } else { Text("\(stops) stops") } }.font(.footnote).foregroundStyle(.secondary) }
            }
        } icon: { Image(systemName: leg.kind.symbol) }
    }
}

private extension TransitLeg.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .walk: "Walk"
        case .bus: "Bus"
        case .tram: "Tram"
        case .metro: "Metro"
        case .train: "Train"
        case .ferry: "Ferry"
        case .flight: "Flight"
        case .other: "Transit"
        }
    }
    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .bus, .other: "bus"
        case .tram: "tram"
        case .metro: "tram.fill.tunnel"
        case .train: "train.side.front.car"
        case .ferry: "ferry"
        case .flight: "airplane"
        }
    }
}
