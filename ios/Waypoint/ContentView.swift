import SwiftUI
import WaypointKit

private enum Panel: String, Identifiable {
    case search, worlds, saved, settings, steps, whatsNew, quests, transit, nearby, offline, key
    var id: String { rawValue }
}

struct ContentView: View {
    @Bindable var model: NavigationModel
    @State private var panel: Panel?
    @State private var searchQuery = ""
    @State private var selectedQuest: UUID?
    @State private var selectedPlace: NearbyPlace?
    @State private var replayIntroPending = false
    @State private var showImportConfirmation = false
    @State private var introPresented = false
    /// The largest text for the controls over the map. Any larger, and Start navigation leaves a small screen.
    /// Place details keep growing, and so do directions and notices when the phone is upright.
    private static let controlText = ...DynamicTypeSize.xxxLarge

    private func fittingPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ViewThatFits(in: .vertical) {
            content().fixedSize(horizontal: false, vertical: true)
            ScrollView { content() }.scrollBounceBehavior(.basedOnSize)
        }
    }

    var body: some View {
        ZStack {
            WorldMap(model: model).ignoresSafeArea()
            if model.choosingArea {
                OfflineAreaPicker(model: model) { model.choosingArea = false; panel = .offline }
            } else if model.destination == nil && !model.navigating {
                AtlasChrome(model: model, actions: AtlasActions(search: { query in searchQuery = query; panel = .search }, worlds: { panel = .worlds }, saved: { panel = .saved }, settings: { panel = .settings }, quests: { selectedQuest = nil; panel = .quests }, nearby: { selectedPlace = nil; panel = .nearby }, key: { panel = .key }))
                notices.padding(.horizontal, 16).padding(.top, 160).frame(maxHeight: .infinity, alignment: .top)
            } else {
                GeometryReader { size in
                    if size.size.width > size.size.height && size.size.height < 500 {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 8) {
                                // There is little height here. Larger text would push the turn arrow out of sight,
                                // and on a small phone long directions scroll so that the controls stay on the screen.
                                ViewThatFits(in: .vertical) {
                                    directions.fixedSize(horizontal: false, vertical: true)
                                    ScrollView { directions }.scrollBounceBehavior(.basedOnSize)
                                }.dynamicTypeSize(Self.controlText).frame(maxHeight: .infinity, alignment: .top)
                                routeControls
                            }
                            VStack(spacing: 10) {
                                if !model.navigating, let destination = model.destination { ScrollView { destinationDetails(destination) } }
                                destinationActions.fixedSize(horizontal: false, vertical: true)
                            }.frame(width: min(340, size.size.width * 0.43))
                        }.padding(12)
                    } else {
                        VStack(spacing: 10) {
                            fittingPanel {
                                VStack(spacing: 10) {
                                    routeHeader
                                    if model.navigating { guidance }
                                    notices
                                }
                            }
                            Spacer(minLength: 24).allowsHitTesting(false)
                            routeControls
                            if !model.navigating, let destination = model.destination {
                                fittingPanel { destinationDetails(destination) }
                                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { model.cardTop = $0 }
                            }
                            destinationActions.fixedSize(horizontal: false, vertical: true)
                        }.padding(16)
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if panel == nil && !model.showWelcome { QuestCelebration(quests: model.quests, world: model.world.id) { selectedQuest = nil; panel = .quests }.padding(12) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { attribution }
        .tint(model.world.theme.accent)
        // Controls follow the world's panels, and the status bar follows the map behind it.
        .environment(\.colorScheme, model.world.lightInterface ? .light : .dark)
        .preferredColorScheme(model.world.lightMap ? .light : .dark)
        .sheet(item: $panel, onDismiss: {
            if replayIntroPending { replayIntroPending = false; model.showWelcome = true }
            else if model.pendingImport != nil && !model.showWelcome { showImportConfirmation = true }
        }) { panel in
            Group {
                switch panel {
                case .search: SearchView(model: model, initialQuery: searchQuery)
                case .worlds: WorldsView(model: model)
                case .saved: PlacesView(model: model)
                case .settings: SettingsView(model: model, replayIntroduction: { replayIntroPending = true; self.panel = nil }, chooseArea: chooseArea)
                case .steps: RouteStepsView(model: model)
                case .whatsNew: NavigationStack { ReleaseNotesView(model: model) }
                case .transit: if let place = model.destination { TransitView(model: model, place: place) }
                case .nearby: NearbyView(model: model, selected: selectedPlace).presentationDetents([.fraction(0.62), .large])
                case .offline: NavigationStack { OfflineMapsView(maps: model.offline, choose: chooseArea).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } } }
                case .key: MapKeyView(model: model).presentationDetents([.fraction(0.62), .large])
                case .quests: QuestsView(model: model, selected: selectedQuest)
                }
            }.tint(model.world.theme.accent).preferredColorScheme(model.world.lightInterface ? .light : .dark)
        }
        .fullScreenCover(isPresented: $model.showWelcome, onDismiss: { introPresented = false; if model.pendingImport != nil { showImportConfirmation = true } }) { WelcomeView(model: model).onAppear { introPresented = true } }
        .onOpenURL { model.offerImport($0.absoluteString) }
        .onChange(of: model.navigating) { _, navigating in if navigating && panel == .quests { panel = nil } }
        // An alert can open a quest from anywhere in the app, or start it.
        .onChange(of: model.questRequest, initial: true) { _, request in
            guard let request, !model.navigating else { return }
            model.questRequest = nil
            selectedQuest = request.quest
            panel = .quests
        }
        .onChange(of: model.nearbyRequest) { _, place in
            guard let place else { return }
            model.nearbyRequest = nil
            guard panel == nil, !model.navigating else { return }
            selectedPlace = place
            panel = .nearby
        }
        .onChange(of: model.pendingImport) { _, proposal in
            guard proposal != nil else { return }
            if panel != nil { panel = nil }
            else if !model.showWelcome { showImportConfirmation = true }
        }
        .alert("Open shared destination?", isPresented: $showImportConfirmation) {
            Button("Cancel", role: .cancel) { model.pendingImport = nil }
            Button("Open destination") {
                guard !model.navigating, let proposal = model.pendingImport else { return }
                model.pendingImport = nil
                model.acceptImport(proposal) { query in searchQuery = query; panel = .search }
            }
        } message: { Text(importDescription) }
        .task { await model.checkForUpdate(quiet: true) }
        .onChange(of: shouldShowReleaseNotes, initial: true) { _, show in if show { panel = .whatsNew } }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                model.checkGPS()
                model.refreshFollow()
                model.refreshAppearance()
            }
        }
    }
    private func chooseArea() {
        panel = nil
        model.choosingArea = true
    }
    private var shouldShowReleaseNotes: Bool {
        model.releaseNotesPending && !model.showWelcome && !introPresented && !showImportConfirmation && !model.navigating && model.destination == nil && model.pendingImport == nil && panel == nil
    }
    private var importDescription: String {
        var value = tr(model.pendingImport?.title ?? "")
        if case .point(let coordinate, _) = model.pendingImport {
            value += "\n" + String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
        }
        return value + "\n" + tr("Waypoint will look up this place or preview a route after you continue.")
    }
    private var directions: some View {
        VStack(spacing: 8) { routeHeader; if model.navigating { guidance }; notices }
    }
    private var routeControls: some View {
        HStack(alignment: .bottom) {
            if model.navigating {
                VStack(spacing: 0) {
                    Text(model.speedText).font(model.world.font(30)).foregroundStyle(model.overSpeedLimit ? Color(hex: "FF2D1F") : model.world.theme.foreground)
                    Text(model.imperial ? "mph" : "km/h").font(.caption)
                }.padding(12).atlasPanel(model.world).dynamicTypeSize(Self.controlText)
                if let limit = model.speedLimit { SpeedLimitSign(limit: SpeedLimit.display(limit, imperial: model.imperial), over: model.overSpeedLimit) }
            }
            Spacer()
            HStack {
                control("Map tilt", "view.3d") { model.tilted.toggle() }
                control("Locate", "location.viewfinder", model.locate)
                    .accessibilityAddTraits(model.followLocation ? .isSelected : [])
            }
        }
    }
    @ViewBuilder private var notices: some View {
        VStack(spacing: 6) {
            if let update = model.availableUpdate, !model.navigating, model.destination == nil, !model.showWelcome {
                HStack { Text("Waypoint \(update.version) is available").font(.footnote); Spacer(); Link("View update", destination: update.url); Button { model.availableUpdate = nil } label: { Image(systemName: "xmark").frame(width: 32, height: 32) }.accessibilityLabel("Later") }.padding(12).atlasPanel(model.world)
            }
            if let problem = model.mapError {
                HStack(alignment: .top) { Image(systemName: "map.fill"); Text(tr(problem)).font(.footnote); Spacer(minLength: 0); Button("Retry map") { model.retryMap() }.font(.footnote.bold()) }.padding(12).atlasPanel(model.world)
            }
            if let problem = model.locationProblem ?? (model.gpsStale ? "GPS position is stale. Waiting for a fresh location." : nil) ?? model.message {
                HStack(alignment: .top) {
                    Image(systemName: problem == NavigationModel.arrival ? "flag.checkered" : "exclamationmark.triangle.fill"); Text(tr(problem)).font(.footnote); Spacer(minLength: 0)
                    if model.locationProblem == nil && !model.gpsStale { Button { model.message = nil } label: { Image(systemName: "xmark").frame(minWidth: 32, minHeight: 32) }.accessibilityLabel("Dismiss") }
                }.padding(12).atlasPanel(model.world)
            }
        }
    }
    private var routeHeader: some View {
        HStack {
            Button { panel = .worlds } label: {
                HStack {
                    if let image = SharedArt.image("world_emblem_\(model.world.id)") { Image(uiImage: image).resizable().scaledToFit().frame(width: 32, height: 32) }
                    VStack(alignment: .leading, spacing: 2) { Text(model.world.title).font(model.world.font(23, title: true)); Text(model.world.inspiration).font(.system(size: 10)).foregroundStyle(model.world.theme.muted) }
                    Image(systemName: "chevron.down")
                }.padding(10)
            }.buttonStyle(.plain).accessibilityLabel("Worlds")
            Spacer(minLength: 0)
            control("Settings", "slider.horizontal.3") { panel = .settings }
        }.atlasPanel(model.world).dynamicTypeSize(Self.controlText)
    }
    private var guidance: some View {
        VStack(alignment: .leading, spacing: 6) {
            currentTurn
            if let next = model.followingInstruction {
                HStack(spacing: 10) {
                    Text("Then").font(model.world.font(16)).foregroundStyle(model.world.theme.muted)
                    Image(systemName: maneuverSymbol(next)).font(.title3)
                }.padding(.horizontal, 14).padding(.vertical, 8).atlasPanel(model.world).padding(.leading, 12)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Then \(next)")
            }
        }
    }
    private var currentTurn: some View {
        Button { panel = .steps } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: maneuverSymbol(model.instruction)).font(.largeTitle).foregroundStyle(model.world.theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(!model.hasFreshFix ? tr("Finding GPS") : model.navigation?.isCalculatingNewRoute == true ? tr("Rerouting…") : model.distanceText(model.navigation?.currentProgress?.distanceToNextManeuver ?? 0)).font(model.world.font(32)).foregroundStyle(model.world.theme.accent)
                    Text(model.hasFreshFix ? model.instruction : tr("Waiting for a fresh, accurate location")).font(.system(size: 16)).multilineTextAlignment(.leading).lineLimit(3)
                    if let road = model.navigation?.currentRoadName { Text(road).font(.caption).foregroundStyle(model.world.theme.muted) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down")
            }.padding(16).atlasPanel(model.world)
        }.buttonStyle(.plain).accessibilityLabel("\(model.instruction). Show route steps")
    }
    private func destinationDetails(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.navigating {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) { Text(place.name).font(model.world.font(24)); Text(place.address).font(.caption).foregroundStyle(model.world.theme.muted) }
                    Spacer(minLength: 0)
                    Button { model.toggleSaved(place) } label: { Image(systemName: model.saved.contains(where: { $0.id == place.id }) ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44) }.accessibilityLabel("Save destination")
                    Button { model.clearDestination() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Clear destination")
                }
                TravelModePicker(model: model).pickerStyle(.menu)
                Button { panel = .transit } label: { Label("Bus & transit", systemImage: "bus") }
                Button("Add a quest here") { model.questPlaceDraft = place; selectedQuest = nil; panel = .quests }
                ShareLink("Share destination", item: NavigationSharing.mapURL(for: place, mode: model.mode))
                Link("Open in Google Maps", destination: NavigationSharing.mapURL(for: place, mode: model.mode))
            }
        }.padding(14).atlasPanel(model.world)
    }
    private var destinationActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.navigating, model.routeOptions.count > 1 { RouteChips(model: model) }
            if model.route != nil {
                HStack(spacing: 12) {
                    if model.navigating { Button { model.stop() } label: { Label("End trip", systemImage: "xmark").labelStyle(.iconOnly).frame(width: 44, height: 50) }.accessibilityLabel("End navigation") }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) { Text("\(max(1, Int(ceil(model.duration / 60)))) min").font(model.world.font(29)).foregroundStyle(model.world.theme.accent); Text(model.distanceText(model.distance)).font(.subheadline) }
                        HStack(spacing: 4) { Text(Date().addingTimeInterval(model.duration), style: .time); Text("arrival") }.font(.caption).foregroundStyle(model.world.theme.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Button { panel = .steps } label: { VStack(spacing: 4) { Image(systemName: "list.bullet"); Text("Steps").font(.caption) }.frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Route steps")
                    if model.navigating { Button { model.toggleMute() } label: { Image(systemName: model.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill").frame(width: 44, height: 44) }.accessibilityLabel(model.voiceEnabled ? "Mute guidance" : "Unmute guidance") }
                }.lineLimit(1).minimumScaleFactor(0.5)
            }
            if !model.navigating {
                if model.routing { HStack { ProgressView(); Text(tr(model.mode.findingRoute)) }.frame(maxWidth: .infinity).padding(8) }
                else {
                    Button(model.route == nil ? "Preview route" : "Start navigation") { if model.route == nil { model.preview() } else { model.start() } }
                        .font(model.world.font(21)).frame(maxWidth: .infinity, minHeight: 50).foregroundStyle(Color(hex: model.world.theme.panelHex)).background(model.world.theme.accent).clipShape(AtlasShape(cut: model.world.id == "night_city" ? 10 : 0))
                }
            }
        }.padding(14).atlasPanel(model.world).dynamicTypeSize(Self.controlText)
    }
    private var attribution: some View {
        HStack(spacing: 10) {
            if !model.navigating { MapScaleBar(model: model) }
            HStack(spacing: 4) {
                Link("© OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/copyright")!); Text("·")
                Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org")!); Text("·")
                Link("MapLibre", destination: URL(string: "https://maplibre.org")!)
                if model.world.imagery { Text("·"); Link(destination: MapCredits.imagery) { Text(verbatim: "Esri") } }
            }.font(.system(size: 10)).padding(6).atlasPanel(model.world)
        }.frame(maxWidth: .infinity).padding(.bottom, 2)
    }
    private func control(_ title: String, _ icon: String, _ perform: @escaping () -> Void) -> some View {
        let side: CGFloat = model.controlSize == .compact ? 48 : model.controlSize == .large ? 66 : 56
        return Button(action: perform) { VStack(spacing: 4) { Image(systemName: icon).font(.system(size: side * 0.36)); Text(tr(title)).font(SharedArt.font("roboto_condensed", 12)) }.frame(minWidth: side, minHeight: side) }.buttonStyle(.plain).atlasPanel(model.world).dynamicTypeSize(Self.controlText).accessibilityLabel(tr(title))
    }
}

/// The posted limit as a round road sign. Its ring brightens while the driver is over it.
private struct SpeedLimitSign: View {
    let limit: Int
    let over: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Text("\(limit)").font(.system(size: limit >= 100 ? 18 : 22, weight: .heavy)).foregroundStyle(Color(hex: "111111"))
            .frame(width: 56, height: 56).background(.white, in: Circle())
            .overlay { Circle().strokeBorder(Color(hex: over ? "FF2D1F" : "D81E14"), lineWidth: 6) }
            .scaleEffect(over ? 1.12 : 1).animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: over)
            .accessibilityElement(children: .ignore).accessibilityLabel(over ? "Over the speed limit of \(limit)" : "Speed limit \(limit)")
    }
}

/// Route choices as one scrolling row of chips named by what differs, not "Route 1" and "Route 2".
private struct RouteChips: View {
    let model: NavigationModel
    var body: some View {
        let fastest = model.routeOptions.min { $0.option.seconds < $1.option.seconds }, shortest = model.routeOptions.min { $0.option.metres < $1.option.metres }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.routeOptions) { offered in
                    let selected = offered.id == model.chosenOption
                    let extra = RouteChoice.minutesSlower(offered.option.seconds, than: fastest?.option.seconds ?? 0)
                    Button { model.choose(offered.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(offered.id == fastest?.id ? "Fastest" : offered.id == shortest?.id ? "Shorter" : "Alternative").font(.subheadline.bold())
                            HStack(spacing: 4) {
                                Text("\(max(1, Int(ceil(offered.option.seconds / 60)))) min")
                                Text(verbatim: "· " + model.distanceText(offered.option.metres) + (extra > 0 ? " · +\(extra) min" : ""))
                            }.font(.caption).foregroundStyle(model.world.theme.accent)
                            if let road = offered.option.mainRoad { Text("via \(road)").font(.caption).foregroundStyle(model.world.theme.muted).lineLimit(1) }
                        }.frame(maxWidth: 190, minHeight: 44, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(selected ? model.world.theme.accent.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 10))
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? model.world.theme.accent : model.world.theme.muted.opacity(0.45)) }
                    }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}
