import MapLibre
import FerrostarCore
import SwiftUI
import WaypointKit

/// Leaves out MapLibre's compass and info button. The app hides both, but the map still offers them to VoiceOver:
/// the compass as its first element and the info button as its last.
private final class QuietMapView: MLNMapView {
    override func accessibilityElementCount() -> Int {
        let count = super.accessibilityElementCount()
        guard count > 1 else { return count }
        return count - skipped - (isUnused(super.accessibilityElement(at: count - 1)) ? 1 : 0)
    }
    override func accessibilityElement(at index: Int) -> Any? { super.accessibilityElement(at: index + skipped) }
    override func index(ofAccessibilityElement element: Any) -> Int {
        let index = super.index(ofAccessibilityElement: element)
        return index == NSNotFound || isUnused(element) ? NSNotFound : index - skipped
    }
    private var skipped: Int { isUnused(super.accessibilityElement(at: 0)) ? 1 : 0 }
    private func isUnused(_ element: Any?) -> Bool {
        guard let view = element as? UIView else { return false }
        return view === compassView || view === attributionButton
    }
}

struct WorldMap: UIViewRepresentable {
    let model: NavigationModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = try? model.world.styleURL(tilted: model.tilted)
        let map = QuietMapView(frame: .zero, styleURL: styleURL)
        map.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.automaticallyAdjustsContentInset = false
        map.delegate = context.coordinator
        context.coordinator.worldID = model.world.id
        context.coordinator.styleName = model.world.styleName(tilted: model.tilted)
        context.coordinator.mapReloadRequest = model.mapReloadRequest
        if styleURL == nil { context.coordinator.report("The bundled map style could not load.") }
        map.setCenter(CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12), zoomLevel: 10, animated: false)
        map.logoView.isHidden = true
        map.attributionButton.isHidden = true
        map.compassView.isHidden = true
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.dropPin(_:)))
        map.addGestureRecognizer(hold)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.selectPlace(_:)))
        tap.require(toFail: hold)
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        context.coordinator.map = map
        context.coordinator.watchLoading()
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.model = model
        let styleName = model.world.styleName(tilted: model.tilted)
        if coordinator.styleName != styleName {
            coordinator.styleName = styleName
            coordinator.ready = false
            if coordinator.worldID != model.world.id {
                coordinator.worldID = model.world.id
                coordinator.tilted = !model.tilted
            }
            coordinator.watchLoading()
            do { map.styleURL = try model.world.styleURL(tilted: model.tilted) }
            catch { coordinator.report("The bundled map style could not load.") }
        }
        if coordinator.mapReloadRequest != model.mapReloadRequest {
            coordinator.mapReloadRequest = model.mapReloadRequest
            coordinator.ready = false
            coordinator.watchLoading()
            map.reloadStyle(nil)
        }
        map.showsUserLocation = false
        // While guiding, the traveller sits below the middle so more of the road ahead is visible.
        // The inset also stays during a gesture, because changing it moves the map under the finger.
        let inset = model.navigating ? UIEdgeInsets(top: map.bounds.height * NavigationCamera.topInset, left: 0, bottom: 0, right: 0) : .zero
        if map.contentInset != inset { map.contentInset = inset }
        if coordinator.ready { coordinator.renderRoute() }
        if coordinator.choosingArea != model.choosingArea {
            coordinator.choosingArea = model.choosingArea
            let camera = map.camera
            camera.heading = 0
            camera.pitch = !model.choosingArea && model.tilted ? model.world.artTilt : 0
            map.setCamera(camera, animated: false)
            DispatchQueue.main.async { coordinator.reportView() }
        }
        if coordinator.cameraRequest != model.cameraRequest {
            coordinator.cameraRequest = model.cameraRequest
            coordinator.frameSelection()
        } else if model.followLocation, let location = coordinator.position() {
            let camera = map.camera
            camera.centerCoordinate = location
            camera.pitch = model.tilted ? (model.navigating ? NavigationCamera.tilt : model.world.artTilt) : 0
            camera.heading = model.northUp ? 0 : model.bearing ?? camera.heading
            if let zoom = coordinator.guidanceZoom(tilt: camera.pitch) {
                camera.altitude = MLNAltitudeForZoomLevel(zoom, camera.pitch, location.latitude, map.bounds.size)
            }
            map.setCamera(camera, animated: true)
        } else if model.northUp, !coordinator.northUp {
            let camera = map.camera
            camera.heading = 0
            map.setCamera(camera, animated: true)
        }
        coordinator.northUp = model.northUp
        if coordinator.tilted != model.tilted, !model.choosingArea {
            coordinator.tilted = model.tilted
            let camera = map.camera
            camera.pitch = model.tilted ? model.world.artTilt : 0
            map.setCamera(camera, animated: true)
        }
    }

    static func dismantleUIView(_ map: MLNMapView, coordinator: Coordinator) {
        coordinator.cancelLoadingWatch()
        map.delegate = nil
        map.showsUserLocation = false
    }

    final class Coordinator: NSObject, MLNMapViewDelegate, UIGestureRecognizerDelegate {
        var model: NavigationModel
        weak var map: MLNMapView?
        var worldID: String?
        var styleName: String?
        var ready = false
        var cameraRequest: UUID?
        var mapReloadRequest: UUID?
        var tilted = false
        var choosingArea = false
        var northUp = false
        private var labels = MapLabelSizes(style: Data())
        private var labelScale: Double?
        private var cursor: Cursors.Drawing?
        private var fullSizeMarker = false
        private var clearOfPlaces = false
        private var pitchStep = 0
        private var renderedRoute: [CLLocationCoordinate2D] = []
        private var userGesture = false
        private var steady = SteadyPosition()
        private var shown: (reading: Reading, position: CLLocationCoordinate2D)?
        private var roadLayers = [Bool: Set<String>]()
        private var scaleTime: TimeInterval = 0

        /// One GPS reading, so that redrawing the map does not count as another.
        private struct Reading: Equatable { let time: Date, latitude, longitude: Double, mode: TravelMode }
        /// Where the traveller is drawn: on the road they are using, and still while they are stopped.
        func position() -> CLLocationCoordinate2D? {
            guard let fix = model.fix else { return nil }
            let measured = model.navigation?.preferredUserLocation?.coordinates.clLocationCoordinate2D ?? fix.coordinate
            let reading = Reading(time: fix.timestamp, latitude: measured.latitude, longitude: measured.longitude, mode: model.mode)
            if let shown, shown.reading == reading { return shown.position }
            let point = Coordinate(latitude: measured.latitude, longitude: measured.longitude)
            let drawn = steady.update(road(near: point, accuracy: fix.horizontalAccuracy) ?? point, walking: model.mode == .walk, speed: fix.speed, accuracy: fix.horizontalAccuracy)
            let position = CLLocationCoordinate2D(latitude: drawn.latitude, longitude: drawn.longitude)
            shown = (reading, position)
            return position
        }
        /// How close the map should be while guiding, or nil when the traveller chose the zoom.
        func guidanceZoom(tilt: Double) -> Double? {
            guard model.navigating, let map, let fix = model.fix else { return nil }
            var turn: Double?
            if !model.northUp, model.navigation?.isCalculatingNewRoute != true, let metres = model.metresToTurn {
                turn = NavigationCamera.zoom(toShowTurn: metres, latitude: fix.coordinate.latitude, mapHeight: map.bounds.height,
                                             cardBottom: map.bounds.height > map.bounds.width ? map.bounds.height * 0.2 : 0, tilt: tilt)
            }
            return NavigationCamera.zoom(mode: model.mode, speed: fix.speed, turn: turn)
        }
        private func road(near point: Coordinate, accuracy: Double) -> Coordinate? {
            guard ready, let map, let style = map.style else { return nil }
            let paths = model.mode == .walk || model.mode == .bicycle
            let layers = roadLayers[paths] ?? Set(style.layers.compactMap { layer -> String? in
                guard let line = layer as? MLNLineStyleLayer, line.sourceLayerIdentifier == "transportation" else { return nil }
                let id = line.identifier.lowercased()
                guard !["casing", "rail", "ferry"].contains(where: id.contains) else { return nil }
                return id.contains("path") ? (paths ? line.identifier : nil) : id.contains("road") ? line.identifier : nil
            })
            roadLayers[paths] = layers
            guard !layers.isEmpty else { return nil }
            let screen = map.convert(CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude), toPointTo: map)
            guard map.bounds.contains(screen) else { return nil }
            let lines = map.visibleFeatures(in: CGRect(x: screen.x - 14, y: screen.y - 14, width: 28, height: 28), styleLayerIdentifiers: layers)
                .flatMap { ($0 as? MLNMultiPolyline)?.polylines ?? ($0 as? MLNPolyline).map { [$0] } ?? [] }
            let roads = lines.map { line in (0..<Int(line.pointCount)).map { Coordinate(latitude: line.coordinates[$0].latitude, longitude: line.coordinates[$0].longitude) } }
            return RoadSnap.nearest(to: point, roads: roads, heading: model.roadHeading, limit: RoadSnap.limit(accuracy: accuracy))
        }

        /// Measures the map where the scale is drawn, because a tilted map shows more ground towards the top.
        private func measureScale() {
            guard let map, map.bounds.width > 0 else { return }
            scaleTime = ElapsedClock.now
            let y = map.bounds.height - (map.window?.safeAreaInsets.bottom ?? 0) - MapScaleBar.height / 2, half = MapScaleBar.width / 2
            let ends = [-half, half].map { map.convert(CGPoint(x: map.bounds.midX + $0, y: y), toCoordinateFrom: map) }
                .map { Coordinate(latitude: $0.latitude, longitude: $0.longitude) }
            let metres = ends[0].distance(to: ends[1])
            if metres.isFinite, abs(metres / (model.scaleMetres ?? 0) - 1) > 0.01 { model.scaleMetres = metres }
        }

        func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            if reason.rawValue & 0x1FE != 0 { userGesture = true; model.mapGestureStarted() }
        }
        func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            if userGesture { userGesture = false; model.mapGestureEnded() }
            // The map can report while SwiftUI is still updating it.
            DispatchQueue.main.async { [weak self] in self?.reportView() }
        }
        func mapViewRegionIsChanging(_ mapView: MLNMapView) {
            if ElapsedClock.now - scaleTime > 0.12 { scaleTime = ElapsedClock.now; DispatchQueue.main.async { [weak self] in self?.measureScale() } }
            // A 3D cursor is drawn for the current tilt, so it follows while two fingers tilt the map.
            let step = Int((mapView.camera.pitch / 5).rounded())
            guard step != pitchStep, model.cursors.enabled else { return }
            pitchStep = step
            DispatchQueue.main.async { [weak self] in if self?.ready == true { self?.renderRoute() } }
        }
        /// Tells the model which part of the world is on screen.
        func reportView() {
            guard let map, map.bounds.width > 0 else { return }
            measureScale()
            let center = map.centerCoordinate, view = map.convert(map.bounds, toCoordinateBoundsFrom: map)
            model.mapMoved(to: Coordinate(latitude: center.latitude, longitude: center.longitude), zoom: map.zoomLevel,
                           bounds: MapBounds(south: view.sw.latitude, west: view.sw.longitude, north: view.ne.latitude, east: view.ne.longitude))
        }
        private var routeKey: Int?
        private var destinationID: String?
        private var questPins: [QuestPin]?
        private var placePins: [NearbyPlace]?
        private var otherRoutes: [String]?
        private var loadingTimeout: DispatchWorkItem?
        private var renderedFrame = false

        init(model: NavigationModel) { self.model = model }

        func watchLoading() {
            cancelLoadingWatch()
            renderedFrame = false
            let timeout = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if !self.ready {
                    self.report("The map style has not finished loading. Retry the map.")
                } else if !self.renderedFrame {
                    self.report("The map style loaded, but rendering has not started. Retry the map.")
                } else {
                    self.report("The map style loaded, but some map resources are still pending. Retry the map.")
                }
            }
            loadingTimeout = timeout
            DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: timeout)
        }

        func cancelLoadingWatch() {
            loadingTimeout?.cancel()
            loadingTimeout = nil
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            MapArtwork.install(model.world, in: style)
            let source = MLNShapeSource(identifier: "ios-route", shape: nil, options: nil)
            style.addSource(source)
            let casing = MLNLineStyleLayer(identifier: "ios-route-casing", source: source)
            casing.lineColor = NSExpression(forConstantValue: Self.casingColor(model.world))
            casing.lineWidth = Self.routeWidth(model.world.mapArt.routeWidth, extra: 4)
            casing.lineJoin = NSExpression(forConstantValue: "round")
            casing.lineCap = NSExpression(forConstantValue: "round")
            addOtherRouteLayers(to: style)
            addBelowBuildings(casing, to: style)
            let line = MLNLineStyleLayer(identifier: "ios-route-line", source: source)
            line.lineColor = NSExpression(forConstantValue: model.world.routeColor)
            line.lineWidth = Self.routeWidth(model.world.mapArt.routeWidth, extra: 0)
            line.lineJoin = NSExpression(forConstantValue: "round")
            line.lineCap = NSExpression(forConstantValue: "round")
            addBelowBuildings(line, to: style)
            addRouteOverBuildings(source, to: style)
            addQuestLayer(to: style)
            addPlaceLayer(to: style)
            for (name, icon, size) in [("ios-destination", "destination-marker", NSExpression(forConstantValue: 1)),
                                       ("ios-position", "nav-arrow", Self.markerScale)] {
                let source = MLNShapeSource(identifier: name, shape: nil, options: nil)
                style.addSource(source)
                if name == "ios-position" {
                    let accuracy = MLNCircleStyleLayer(identifier: "ios-accuracy", source: source)
                    accuracy.circleColor = NSExpression(forConstantValue: UIColor(hex: "9CCBD8"))
                    accuracy.circleOpacity = NSExpression(forConstantValue: 0.10)
                    accuracy.circleStrokeColor = NSExpression(forConstantValue: UIColor(hex: "9CCBD8"))
                    accuracy.circleStrokeOpacity = NSExpression(forConstantValue: 0.4)
                    accuracy.circleStrokeWidth = NSExpression(forConstantValue: 1)
                    style.addLayer(accuracy)
                }
                let layer = MLNSymbolStyleLayer(identifier: name, source: source)
                layer.iconImageName = NSExpression(forConstantValue: icon)
                layer.iconScale = size
                layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
                layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
                layer.iconRotationAlignment = NSExpression(forConstantValue: "map")
                style.addLayer(layer)
            }
            ready = true
            roadLayers = [:]
            labels = MapLabelSizes(style: mapView.styleURL.flatMap { try? Data(contentsOf: $0) } ?? Data())
            labelScale = nil
            cursor = nil
            fullSizeMarker = false
            clearOfPlaces = false
            routeKey = nil
            destinationID = nil
            questPins = nil
            placePins = nil
            otherRoutes = nil
            renderRoute()
            DispatchQueue.main.async { [weak self] in self?.reportView() }
        }

        /// The route covers the roads, but passes behind 3D buildings and under every name and place symbol.
        private func addBelowBuildings(_ layer: MLNStyleLayer, to style: MLNStyle) {
            if let above = style.layers.first(where: { $0 is MLNFillExtrusionStyleLayer || $0 is MLNSymbolStyleLayer }) { style.insertLayer(layer, below: above) }
            else { style.addLayer(layer) }
        }
        /// How strongly the route shows through a building that stands in front of it.
        private static let behindBuildingsOpacity = 0.6
        /// A second, fainter route line over the buildings, so a tower never hides the next turn. It has the colour of
        /// the route line, so it only shows where a building covers that line.
        private func addRouteOverBuildings(_ source: MLNShapeSource, to style: MLNStyle) {
            guard let building = style.layers.last(where: { $0 is MLNFillExtrusionStyleLayer }) else { return }
            let line = MLNLineStyleLayer(identifier: "ios-route-over-buildings", source: source)
            line.lineWidth = Self.routeWidth(model.world.mapArt.routeWidth, extra: 0)
            line.lineJoin = NSExpression(forConstantValue: "round")
            line.lineCap = NSExpression(forConstantValue: "round")
            style.insertLayer(line, above: building)
        }
        /// The position marker shrinks with the streets while browsing, and keeps its full size while guiding.
        private static let markerScale = byZoom([(10, 0.55), (14, 0.7), (17, 1)])
        private static let placeNames = [(13.0, 11.0), (15, 12), (17, 13), (19, 14), (21, 15)]
        /// Sizes map names for this screen, starting from the style's own sizes every time.
        private func sizeLabels(in style: MLNStyle) {
            guard let map else { return }
            let scale = MapLabelSizes.scale(enabled: model.largerNames, longestSide: max(map.bounds.width, map.bounds.height), strength: model.nameStrength)
            guard labelScale != scale else { return }
            if labelScale != nil || scale != 1 {
                for (id, size) in labels.sizes(scale: scale) { (style.layer(withIdentifier: id) as? MLNSymbolStyleLayer)?.textFontSize = NSExpression(mglJSONObject: size) }
                (style.layer(withIdentifier: "ios-places") as? MLNSymbolStyleLayer)?.textFontSize = Self.byZoom(Self.placeNames.map { ($0.0, $0.1 * scale) })
                let roads = style.layer(withIdentifier: "waypoint-road-labels") as? MLNSymbolStyleLayer
                roads?.textAllowsOverlap = NSExpression(forConstantValue: MapLabelSizes.roadNamesMayOverlap(scale))
                roads?.textIgnoresPlacement = NSExpression(forConstantValue: MapLabelSizes.roadNamesMayOverlap(scale))
            }
            labelScale = scale
        }
        private static func byZoom(_ stops: [(Double, Double)]) -> NSExpression {
            var steps: [Any] = ["interpolate", ["linear"], ["zoom"]]
            for (zoom, value) in stops {
                steps.append(zoom)
                steps.append(value)
            }
            return NSExpression(mglJSONObject: steps)
        }
        private static func routeWidth(_ base: Double, extra: Double) -> NSExpression {
            let near: Double = base * 2 + 8, nearest: Double = base * 2.4 + 12
            return byZoom([(10, base + extra), (14, base * 1.4 + extra), (18, near + extra), (20, nearest + extra)])
        }
        private static func casingColor(_ world: World) -> UIColor {
            if world.night { return UIColor(hex: "071018") }
            var white: CGFloat = 0
            UIColor(hex: world.groundHex).getWhite(&white, alpha: nil)
            return UIColor(hex: white < 0.45 ? "F1F4EE" : "17211F")
        }
        private func addOtherRouteLayers(to style: MLNStyle) {
            let source = MLNShapeSource(identifier: "ios-route-alt", shape: nil, options: nil)
            style.addSource(source)
            for (name, color, extra, opacity) in [("casing", Self.casingColor(model.world), 3.0, 0.85), ("line", UIColor(hex: model.world.night ? "8A949A" : "7E8A92"), -0.5, 0.95)] {
                let layer = MLNLineStyleLayer(identifier: "ios-route-alt-" + name, source: source)
                layer.lineColor = NSExpression(forConstantValue: color)
                layer.lineWidth = Self.routeWidth(model.world.mapArt.routeWidth, extra: extra)
                layer.lineOpacity = NSExpression(forConstantValue: opacity)
                layer.lineCap = NSExpression(forConstantValue: "round")
                layer.lineJoin = NSExpression(forConstantValue: "round")
                addBelowBuildings(layer, to: style)
            }
            let labels = MLNShapeSource(identifier: "ios-route-alt-labels", shape: nil, options: nil)
            style.addSource(labels)
            let text = MLNSymbolStyleLayer(identifier: "ios-route-alt-label", source: labels)
            let light = model.world.mapArt.lightLabels || model.world.night
            text.text = NSExpression(forKeyPath: "label")
            text.textFontNames = NSExpression(forConstantValue: model.world.mapFont)
            text.textFontSize = NSExpression(forConstantValue: 13)
            text.textColor = NSExpression(forConstantValue: UIColor(hex: light ? "EEEEDF" : "282E26"))
            text.textHaloColor = NSExpression(forConstantValue: UIColor(hex: light ? "18201C" : "E3DABF"))
            text.textHaloWidth = NSExpression(forConstantValue: 2)
            text.textAllowsOverlap = NSExpression(forConstantValue: true)
            text.textIgnoresPlacement = NSExpression(forConstantValue: true)
            style.addLayer(text)
        }
        private func renderOtherRoutes(in style: MLNStyle) {
            let others = model.otherRoutes
            let labels = others.map { other in
                let minutes = RouteChoice.minutesSlower(other.option.seconds, than: model.duration)
                return minutes > 0 ? "+\(minutes) min" : minutes < 0 ? "\u{2212}\(-minutes) min" : String(localized: "same time")
            }
            let key = zip(others, labels).map { $0.id.uuidString + $1 }
            guard otherRoutes != key else { return }
            otherRoutes = key
            var lines = [MLNPolylineFeature](), names = [MLNPointFeature]()
            for (rank, other) in others.enumerated() {
                let points = other.option.points, id = other.id.uuidString
                var corners = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                let line = MLNPolylineFeature(coordinates: &corners, count: UInt(corners.count))
                line.attributes = ["route_id": id]
                lines.append(line)
                // Spread the labels along their own routes so they never sit on top of each other.
                let share: Double = 0.35 + 0.2 * Double(rank)
                let middle = Int(Double(points.count) * share)
                names.append(Self.point(points[min(points.count - 1, middle)], ["route_id": id, "label": labels[rank]]))
            }
            Self.show(lines, as: "ios-route-alt", in: style)
            Self.show(names, as: "ios-route-alt-labels", in: style)
        }
        // Small steps with written types: the compiler gives up on these as single expressions.
        private static func point(_ place: Coordinate, _ attributes: [String: Any]) -> MLNPointFeature {
            let point = MLNPointFeature()
            point.coordinate = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
            point.attributes = attributes
            return point
        }
        private static func show(_ features: [any MLNShape & MLNFeature], as source: String, in style: MLNStyle) {
            let target = style.source(withIdentifier: source) as? MLNShapeSource
            target?.shape = MLNShapeCollectionFeature(shapes: features)
        }
        private func addQuestLayer(to style: MLNStyle) {
            let source = MLNShapeSource(identifier: "ios-quests", shape: nil, options: nil)
            style.addSource(source)
            let layer = MLNSymbolStyleLayer(identifier: "ios-quests", source: source)
            layer.iconImageName = NSExpression(forConstantValue: "quest-marker")
            layer.iconAnchor = NSExpression(forConstantValue: "bottom")
            layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
            layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
            layer.text = NSExpression(forKeyPath: "title")
            layer.textFontNames = NSExpression(forConstantValue: model.world.mapFont)
            layer.textFontSize = NSExpression(forConstantValue: 13)
            layer.textAnchor = NSExpression(forConstantValue: "top")
            layer.textOptional = NSExpression(forConstantValue: true)
            layer.textColor = NSExpression(forConstantValue: UIColor(hex: model.world.mapArt.lightLabels || model.world.night ? "EEEEDF" : "282E26"))
            layer.textHaloColor = NSExpression(forConstantValue: UIColor(hex: model.world.mapArt.lightLabels || model.world.night ? "18201C" : "E3DABF"))
            layer.textHaloWidth = NSExpression(forConstantValue: 1.5)
            style.addLayer(layer)
        }
        private func renderQuests(in style: MLNStyle) {
            // Quests are paused while guiding, so their pins would only cover the road.
            let pins = model.navigating ? [] : model.quests.book.mapPins
            guard questPins != pins else { return }
            questPins = pins
            Self.show(pins.map { Self.point($0.coordinate, ["quest_id": $0.id.uuidString, "title": $0.title]) }, as: "ios-quests", in: style)
        }

        private func addPlaceLayer(to style: MLNStyle) {
            let source = MLNShapeSource(identifier: "ios-places", shape: nil, options: nil)
            style.addSource(source)
            let layer = MLNSymbolStyleLayer(identifier: "ios-places", source: source)
            let light = model.world.mapArt.lightLabels || model.world.night
            layer.iconImageName = NSExpression(forKeyPath: "icon")
            layer.iconScale = Self.byZoom([(13, 0.75), (15, 0.8), (17, 0.9), (19, 1), (21, 1.1)])
            layer.text = NSExpression(forKeyPath: "name")
            layer.textFontNames = NSExpression(forConstantValue: model.world.mapFont)
            layer.textFontSize = Self.byZoom(Self.placeNames)
            layer.textAnchor = NSExpression(forConstantValue: "top")
            layer.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.15)))
            layer.textOptional = NSExpression(forConstantValue: true)
            layer.textColor = NSExpression(forConstantValue: UIColor(hex: light ? "EEEEDF" : "282E26"))
            layer.textHaloColor = NSExpression(forConstantValue: UIColor(hex: light ? "18201C" : "E3DABF"))
            layer.textHaloWidth = NSExpression(forConstantValue: 1.5)
            style.addLayer(layer)
        }
        private func renderPlaces(in style: MLNStyle) {
            let pins = model.placePins
            guard placePins != pins else { return }
            placePins = pins
            Self.show(pins.map { Self.point($0.coordinate, ["place_id": $0.id, "name": $0.name, "icon": "poi-" + $0.mapIcon]) }, as: "ios-places", in: style)
        }

        /// On the road only stops a driver may need stay on the map. Walkers keep every place, to find their way by them.
        private func clearPlaces(in style: MLNStyle) {
            let clear = model.navigating && model.mode != .walk
            guard clearOfPlaces != clear else { return }
            clearOfPlaces = clear
            for group in ["other", "discovery", "community", "support", "social"] {
                style.layer(withIdentifier: "waypoint-\(group)-places")?.isVisible = !clear
            }
        }

        func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {
            cancelLoadingWatch()
            DispatchQueue.main.async { self.model.mapError = nil }
        }

        func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) {
            cancelLoadingWatch()
            report(error.localizedDescription)
        }

        func mapViewDidFinishRenderingFrame(_ mapView: MLNMapView, fullyRendered: Bool) {
            renderedFrame = true
        }

        func report(_ message: String) {
            DispatchQueue.main.async { self.model.mapError = message }
        }

        func renderRoute() {
            guard let map, let style = map.style else { return }
            sizeLabels(in: style)
            renderQuests(in: style)
            renderPlaces(in: style)
            clearPlaces(in: style)
            renderOtherRoutes(in: style)
            let drawn = model.world.routeLine(model.mode, navigating: model.navigating)
            var opacity = model.navigation?.isCalculatingNewRoute == true ? 0.45 : 1.0
            if case .deviation = model.navigation?.currentDeviation { opacity = 0.45 }
            for (name, strength) in [("ios-route-line", 1), ("ios-route-over-buildings", Self.behindBuildingsOpacity)] {
                let line = style.layer(withIdentifier: name) as? MLNLineStyleLayer
                line?.lineColor = NSExpression(forConstantValue: drawn.color)
                line?.lineDashPattern = NSExpression(forConstantValue: drawn.dash)
                line?.lineOpacity = NSExpression(forConstantValue: opacity * strength)
            }
            (style.layer(withIdentifier: "ios-route-casing") as? MLNLineStyleLayer)?.lineOpacity = NSExpression(forConstantValue: opacity)
            var hasher = Hasher()
            hasher.combine(model.route)
            hasher.combine(model.navigation?.tripState)
            let key = hasher.finalize()
            if routeKey != key {
                routeKey = key
                renderedRoute = model.routeAhead.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                let shape: MLNPolylineFeature? = renderedRoute.count > 1
                    ? MLNPolylineFeature(coordinates: &renderedRoute, count: UInt(renderedRoute.count)) : nil
                (style.source(withIdentifier: "ios-route") as? MLNShapeSource)?.shape = shape
            }
            if destinationID != model.destination?.id {
                destinationID = model.destination?.id
                if let place = model.destination {
                    let point = MLNPointFeature()
                    point.coordinate = CLLocationCoordinate2D(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
                    (style.source(withIdentifier: "ios-destination") as? MLNShapeSource)?.shape = point
                } else { (style.source(withIdentifier: "ios-destination") as? MLNShapeSource)?.shape = nil }
            }
            if let fix = model.fix {
                let point = MLNPointFeature()
                point.coordinate = position() ?? fix.coordinate
                (style.source(withIdentifier: "ios-position") as? MLNShapeSource)?.shape = point
                let metresPerPoint = map.metersPerPoint(atLatitude: fix.coordinate.latitude)
                let radius = fix.horizontalAccuracy.isFinite && fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy < 5000 && metresPerPoint > 0
                    ? fix.horizontalAccuracy / metresPerPoint : 0
                (style.layer(withIdentifier: "ios-accuracy") as? MLNCircleStyleLayer)?.circleRadius = NSExpression(forConstantValue: radius)
                if let layer = style.layer(withIdentifier: "ios-position") as? MLNSymbolStyleLayer {
                    let known = model.hasFreshFix && model.bearing != nil
                    let marker = model.mode == .walk ? "nav-arrow" : "nav-\(model.mode.rawValue)"
                    let chosen = known ? model.cursors.mapDrawing(tilt: map.camera.pitch) : nil
                    if let chosen, chosen != cursor { style.setImage(chosen.picture, forName: "cursor") }
                    if fullSizeMarker != model.navigating {
                        fullSizeMarker = model.navigating
                        layer.iconScale = model.navigating ? NSExpression(forConstantValue: 1) : Self.markerScale
                    }
                    if (chosen == nil) != (cursor == nil) {
                        // A model is already drawn for the map's tilt.
                        layer.iconPitchAlignment = NSExpression(forConstantValue: chosen == nil ? "auto" : "viewport")
                    }
                    cursor = chosen
                    layer.iconImageName = NSExpression(forConstantValue: chosen != nil ? "cursor" : known ? marker : "position-uncertain")
                    layer.iconRotation = NSExpression(forConstantValue: known ? (model.bearing ?? 0) : 0)
                }
            } else { (style.source(withIdentifier: "ios-position") as? MLNShapeSource)?.shape = nil }
        }

        func frameSelection() {
            guard let map else { return }
            if !model.followLocation, let route = model.route, route.geometry.count > 1 {
                var coordinates = route.geometry.map(\.clLocationCoordinate2D)
                let landscape = map.bounds.width > map.bounds.height
                let height = map.bounds.height
                let covered = min(max(height - (model.cardTop ?? height), height * 0.4), height * 0.62) + 16
                let insets = landscape
                    ? UIEdgeInsets(top: min(130, map.bounds.height * 0.35), left: 24, bottom: 40, right: min(370, map.bounds.width * 0.46))
                    : UIEdgeInsets(top: min(170, height * 0.2), left: 30, bottom: covered, right: 30)
                map.setVisibleCoordinates(&coordinates, count: UInt(coordinates.count),
                                          edgePadding: insets, animated: true)
            } else if !model.followLocation, let place = model.destination {
                map.setCenter(CLLocationCoordinate2D(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude),
                              zoomLevel: 15, animated: true)
            } else if let fix = model.fix {
                map.setCenter(fix.coordinate, zoomLevel: guidanceZoom(tilt: map.camera.pitch) ?? NavigationCamera.locateZoom, animated: true)
            }
        }

        @objc func dropPin(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, !model.navigating, !model.choosingArea, let map else { return }
            let coordinate = map.convert(recognizer.location(in: map), toCoordinateFrom: map)
            guard CLLocationCoordinate2DIsValid(coordinate) else { return }
            model.select(Place(id: "pin:\(UUID().uuidString)", name: "Dropped pin", address: String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude),
                               coordinate: Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)))
        }

        @objc func selectPlace(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, !model.choosingArea, let map else { return }
            let finger = recognizer.location(in: map)
            let reach = CGRect(x: finger.x - 22, y: finger.y - 22, width: 44, height: 44)
            if let other = map.visibleFeatures(in: reach, styleLayerIdentifiers: ["ios-route-alt-label", "ios-route-alt-line", "ios-route-alt-casing"])
                .compactMap({ ($0.attribute(forKey: "route_id") as? String).flatMap(UUID.init(uuidString:)) }).first { model.choose(other); return }
            guard !model.navigating else { return }
            let quests = map.visibleFeatures(in: reach, styleLayerIdentifiers: ["ios-quests"])
                .compactMap { ($0.attribute(forKey: "quest_id") as? String).flatMap(UUID.init(uuidString:)) }
            if !quests.isEmpty { model.openQuests(QuestPin.toOpen(quests)); return }
            let place = map.visibleFeatures(in: reach, styleLayerIdentifiers: ["ios-places"]).compactMap { feature -> (distance: CGFloat, id: String)? in
                guard let id = feature.attribute(forKey: "place_id") as? String else { return nil }
                let pin = map.convert(feature.coordinate, toPointTo: map)
                return (hypot(pin.x - finger.x, pin.y - finger.y), id)
            }.min { $0.distance < $1.distance }
            if let place, let known = model.placePins.first(where: { $0.id == place.id }) { model.nearbyRequest = known; return }
            let layers = Set(["essential","utility","discovery","community","support","social","other"].map { "waypoint-\($0)-places" })
            let features = map.visibleFeatures(at: finger, styleLayerIdentifiers: layers)
            for feature in features {
                guard let point = feature as? MLNPointFeature else { continue }
                let raw = feature.attributes["name:en"] as? String ?? feature.attributes["name_en"] as? String ?? feature.attributes["name"] as? String
                guard let raw else { continue }
                let name = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(120)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, CLLocationCoordinate2DIsValid(point.coordinate) else { continue }
                model.select(Place(id: "map:\(UUID().uuidString)", name: name, address: "Selected on map", coordinate: Coordinate(latitude: point.coordinate.latitude, longitude: point.coordinate.longitude)))
                return
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}
