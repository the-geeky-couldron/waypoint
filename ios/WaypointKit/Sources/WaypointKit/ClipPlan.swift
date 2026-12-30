import Foundation

/// Chooses recorded clips for a spoken direction: `distance + manoeuvre`, or one recording of the whole
/// sentence where there is one. Street names are left out on purpose. Follows Android's ClipPlan.
public enum ClipPlan {
    private static let metres = [20, 30, 40, 50, 60, 70, 80, 90, 100, 120, 140, 150, 160, 180, 200, 250, 300, 350, 400, 450, 500, 600, 700, 800, 900]
    private static let kilometres: [(Double, String)] = [(1, "1"), (1.5, "1p5"), (2, "2"), (3, "3"), (4, "4"), (5, "5"), (10, "10")]
    private static let feet = [50, 100, 150, 200, 250, 300, 400, 500, 600, 800]
    private static let miles: [(Double, String)] = [(0.1, "0p1"), (0.2, "0p2"), (0.25, "0p25"), (0.3, "0p3"), (0.4, "0p4"), (0.5, "0p5"), (0.6, "0p6"),
        (0.7, "0p7"), (0.75, "0p75"), (0.8, "0p8"), (0.9, "0p9"), (1, "1"), (1.5, "1p5"), (2, "2"), (3, "3"), (5, "5")]
    private static let words: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
        "eight": 8, "nine": 9, "ten": 10, "half a": 0.5, "a half": 0.5, "a quarter": 0.25, "a quarter of a": 0.25,
        "three quarters of a": 0.75, "three quarters": 0.75, "one and a half": 1.5]
    private static let distance = #"\b(?:in|after|for|then in)\s+(three quarters of a|three quarters|a quarter of a|a quarter|one and a half|half a|a half|an?|one|two|three|four|five|six|seven|eight|nine|ten|\d+(?:[.,]\d+)?)\s*(kilometres?|kilometers?|km|metres?|meters?|m|feet|foot|ft|miles?|mi)\b"#

    private static func nearest(_ value: Double, _ grid: [Int]) -> String { "\(grid.min { abs(Double($0) - value) < abs(Double($1) - value) }!)" }
    private static func nearest(_ value: Double, _ grid: [(Double, String)]) -> String { grid.min { abs($0.0 - value) < abs($1.0 - value) }!.1 }

    /// Ferrostar says "Turn left" and gives the distance separately, so that is matched to a clip instead.
    static func distance(fromTrigger value: Double, imperial: Bool) -> String {
        guard value.isFinite, value >= 25 else { return "dist_now" }
        if imperial {
            let length = value * 3.28084
            return length < 900 ? "dist_ft_" + nearest(length, feet) : "dist_mi_" + nearest(value / 1609.344, miles)
        }
        return value < 950 ? "dist_m_" + nearest(value, metres) : "dist_km_" + nearest(value / 1000, kilometres)
    }

    /// The clips that say this direction, or nil when the normal voice should.
    public static func plan(_ text: String, available: Set<String>, triggerMetres: Double? = nil, imperial: Bool = false, catchphrase: Bool = false) -> [String]? {
        let text = text.lowercased()
        // A street name such as “Left Bank Road” must not reverse a right exit.
        let cue = text.range(of: " onto ").map { String(text[..<$0.lowerBound]) } ?? text
        guard let move = manoeuvre(cue) else { return nil }
        var clips: [String]
        if move.hasPrefix("evt_") { clips = [move] } else {
            let far = spokenDistance(cue) ?? triggerMetres.map { distance(fromTrigger: $0, imperial: imperial) } ?? "dist_now"
            // A recording of the whole sentence keeps its natural tone; rarer distances join two clips.
            let whole = "comb_\(far.dropFirst(5))__\(move.dropFirst(4))"
            clips = available.contains(whole) ? [whole] : [far, move]
        }
        if catchphrase, let extra = available.filter({ $0.hasPrefix("catch_") }).randomElement() { clips.append(extra) }
        if clips.allSatisfy(available.contains) { return clips }
        return available.contains(move) ? clips.filter(available.contains) : nil
    }

    private static func manoeuvre(_ text: String) -> String? {
        let side = text.contains("left") ? "left" : text.contains("right") ? "right" : nil
        if matches(text, "arriv|reached your destination|destination") {
            return text.contains("on the left") ? "evt_arrive_left" : text.contains("on the right") ? "evt_arrive_right" : "evt_arrive"
        }
        if matches(text, "recalculat|rerout|new route") { return "evt_reroute" }
        if matches(text, "u-turn|u turn|turn around") { return "man_uturn" }
        if matches(text, "roundabout|rotary|traffic circle") {
            guard let found = groups(text, #"exit\s*(\d)|(\d)(?:st|nd|rd|th)|\b(first|second|third|fourth)\b"#) else { return "man_roundabout" }
            let exit = Int(found[1]) ?? Int(found[2]) ?? ["first": 1, "second": 2, "third": 3][found[3]] ?? 4
            return (1...4).contains(exit) ? "man_roundabout_\(exit)" : "man_roundabout"
        }
        if text.contains("merge") { return "man_merge" }
        if let side {
            if matches(text, #"\b(exit|ramp)\b"#) { return "man_exit_\(side)" }
            if text.contains("keep") { return "man_keep_\(side)" }
            if text.contains("sharp") { return "man_sharp_\(side)" }
            if matches(text, "slight|bear|veer|fork") { return "man_slight_\(side)" }
            if text.contains("turn") { return "man_\(side)" }
        }
        if matches(text, "continue|straight|head|proceed") { return "man_straight" }
        return side.map { "man_\($0)" }
    }

    private static func spokenDistance(_ text: String) -> String? {
        guard let found = groups(text, distance), let number = words[found[1]] ?? Double(found[1].replacingOccurrences(of: ",", with: ".")) else { return nil }
        let unit = found[2]
        if unit.hasPrefix("k") { return number < 0.95 ? "dist_m_" + nearest(number * 1000, metres) : "dist_km_" + nearest(number, kilometres) }
        if unit.hasPrefix("mi") { return number < 0.08 ? "dist_ft_" + nearest(number * 5280, feet) : "dist_mi_" + nearest(number, miles) }
        if unit.hasPrefix("f") { return number >= 900 ? "dist_mi_" + nearest(number / 5280, miles) : "dist_ft_" + nearest(number, feet) }
        return number >= 950 ? "dist_km_" + nearest(number / 1000, kilometres) : "dist_m_" + nearest(number, metres)
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
    private static func groups(_ text: String, _ pattern: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}

/// Decides what to play for one world's recordings, and remembers what was played so it does not repeat itself.
public struct ClipLibrary: Sendable {
    public enum Choice: Equatable, Sendable { case play([String]), alreadySaid, speak }
    private let variants: [String: [String]]
    private var last: [String: String] = [:]
    private var lastCatchphrase: TimeInterval?
    private var lastArrival: TimeInterval?

    /// `names` is the manifest: a clip may have several recordings, ending in __1, __2 and so on.
    public init(names: [String]) {
        variants = Dictionary(grouping: names) { $0.replacingOccurrences(of: #"__\d+$"#, with: "", options: .regularExpression) }
    }

    /// `chance` answers whether this may be the one direction in four that gets a catchphrase.
    public mutating func choose(_ text: String, triggerMetres: Double?, imperial: Bool, at now: TimeInterval,
                                chance: () -> Bool = { Int.random(in: 0..<4) == 0 }) -> Choice {
        guard !variants.isEmpty else { return .speak }
        let lower = text.lowercased()
        let room = (triggerMetres ?? 0) >= 150 || lower.contains("arriv") || lower.contains("recalc")
        let catchphrase = room && lastCatchphrase.map { now - $0 > 45 } ?? true && chance()
        guard let plan = ClipPlan.plan(text, available: Set(variants.keys), triggerMetres: triggerMetres, imperial: imperial, catchphrase: catchphrase) else { return .speak }
        if plan[0].hasPrefix("evt_arrive") {
            // Waypoint and Ferrostar may both announce the arrival.
            if let lastArrival, now - lastArrival < 15 { return .alreadySaid }
            lastArrival = now
        }
        if plan.contains(where: { $0.hasPrefix("catch_") }) { lastCatchphrase = now }
        return .play(plan.map { name in
            let options = variants[name] ?? [name]
            let choice = options.filter { $0 != last[name] }.randomElement() ?? options[0]
            last[name] = choice
            return choice
        })
    }
}
