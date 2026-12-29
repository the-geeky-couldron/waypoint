"""Temporary. Adds the recording to a checkout of the app. Usage: patch.py <checkout>"""
import pathlib, sys
app = pathlib.Path(sys.argv[1]) / "ios/Waypoint"

def edit(name, pairs):
    path = app / name
    text = path.read_text(encoding="utf-8")
    for old, new in pairs:
        assert text.count(old) == 1, (name, text.count(old), old)
        text = text.replace(old, new)
    path.write_text(text, encoding="utf-8")

edit("WorldMap.swift", [("        context.coordinator.map = map\n", "        context.coordinator.map = map\n        Probe.begin(map, model)\n")])
edit("ContentView.swift", [
    ("VStack(spacing: 8) { routeHeader; if model.navigating { guidance }; notices; Spacer(minLength: 0); routeControls }",
     'VStack(spacing: 8) { routeHeader.probed("header"); if model.navigating { guidance.probed("banner") }; notices.probed("notices"); Spacer(minLength: 0); routeControls.probed("controls") }'),
    ("ScrollView { destinationDetails(destination) } }", 'ScrollView { destinationDetails(destination) }.probed("details") }'),
    ("                                destinationActions\n", '                                destinationActions.probed("actions")\n'),
    ("                                    routeHeader\n                                    if model.navigating { guidance }\n                                    notices\n                                }\n                            }\n",
     '                                    routeHeader.probed("header")\n                                    if model.navigating { guidance.probed("banner") }\n                                    notices.probed("notices")\n                                }\n                            }.probed("top")\n'),
    ("                            routeControls\n", '                            routeControls.probed("controls")\n'),
    ("fittingPanel { destinationDetails(destination) }\n", 'fittingPanel { destinationDetails(destination) }.probed("details")\n'),
    ("destinationActions.fixedSize(horizontal: false, vertical: true)\n", 'destinationActions.fixedSize(horizontal: false, vertical: true).probed("actions")\n'),
    ("ScrollView { content() }.scrollBounceBehavior(.basedOnSize)", 'ScrollView { content() }.scrollBounceBehavior(.basedOnSize).probed("scrolling")'),
])
edit("NavigationModel.swift", [
    ("func search(_ query: String, expanded: Bool = false) async throws -> PlaceSearchResult {\n",
     'func search(_ query: String, expanded: Bool = false) async throws -> PlaceSearchResult {\n        Probe.log("SEARCH [\\(query)]")\n'),
    ("            standard: { try await Self.mapService.search($0, near: $1) })",
     '            standard: { query, near in Probe.log("PROVIDER photon [\\(query)]"); return try await Self.mapService.search(query, near: near) })'),
    ("fallback: { try await ApplePlaceSearch.find($0, near: $1) }",
     'fallback: { query, near in Probe.log("PROVIDER apple [\\(query)]"); return try await ApplePlaceSearch.find(query, near: near) }'),
    ("        return try await searchService!.search(query, near: coordinate, local: saved + recent, expanded: expanded)\n",
     '''        do {
            let result = try await searchService!.search(query, near: coordinate, local: saved + recent, expanded: expanded)
            Probe.log("RESULT [\\(query)] \\(result.places.count) places, first=[\\(result.places.first.map { "\\($0.name), \\($0.address)" } ?? "-")] note=[\\(result.note ?? "-")]")
            return result
        } catch {
            Probe.log("REFUSED [\\(query)] \\(error)")
            throw error
        }
'''),
    ('        if ProcessInfo.processInfo.arguments.contains("-waypoint-trip-fixture") { select(TripFixture.destination) }\n',
     '''        if ProcessInfo.processInfo.arguments.contains("-waypoint-trip-fixture") { select(TripFixture.destination) }
        if let parts = Probe.argument("-probe-destination")?.components(separatedBy: ";"), parts.count == 4, let latitude = Double(parts[0]), let longitude = Double(parts[1]) {
            select(Place(id: "probe", name: parts[2], address: parts[3], coordinate: Coordinate(latitude: latitude, longitude: longitude)))
        }
'''),
    ("        followPolicy.gestureStarted(at: ElapsedClock.now)\n", '        followPolicy.gestureStarted(at: ElapsedClock.now)\n        Probe.log("GESTURE start")\n'),
    ("func mapGestureEnded() { followPolicy.gestureEnded(at: ElapsedClock.now) }", 'func mapGestureEnded() { followPolicy.gestureEnded(at: ElapsedClock.now); Probe.log("GESTURE end") }'),
])
edit("WorldSpeechSynthesizer.swift", [
    ("            Self.activateAudio()\n", '            Self.activateAudio()\n            Probe.log("SAY [\\(instruction)] \\(Int(now.distance)) m before the turn, imperial=\\(now.imperial) volume=\\(now.volume)")\n'),
    ("                guard let self else { return }\n                guard themed, let effect", '                guard let self else { return }\n                Probe.log("VOICE [\\(words)]")\n                guard themed, let effect'),
    ("    @MainActor private func finished() {\n", '    @MainActor private func finished() {\n        Probe.log("SOUND ended")\n'),
    ("    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }\n",
     '''    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { Probe.log("SPEECH started [\\(utterance.speechString)] with \\(utterance.voice?.identifier ?? "the default voice")") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Probe.log("SPEECH ended [\\(utterance.speechString)]"); releaseAudio(synthesizer) }
'''),
])
edit("ClipPlayer.swift", [
    ("        case .speak: return false\n        case .alreadySaid: return true\n",
     '        case .speak: Probe.log("CLIPS none for this direction"); return false\n        case .alreadySaid: Probe.log("CLIPS already said"); return true\n'),
    ("            players = ready\n", '            players = ready\n            Probe.log("CLIPS playing \\(clips.joined(separator: "+")) \\(String(format: "%.1f", ready.map(\\.duration).reduce(0, +))) s")\n'),
])
