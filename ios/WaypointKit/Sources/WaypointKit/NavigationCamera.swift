import Foundation

/// How close the map comes while guiding. The numbers are Android's, from NavigationCameraPolicy.kt.
///
/// MapLibre counts zoom in 512-point tiles, so each level here looks like the next higher level in Google Maps.
public enum NavigationCamera {
    public static let streetZoom = 17.2, walkingZoom = 17.8, locateZoom = 16.5
    /// The forward view while guiding, in degrees.
    public static let tilt = 45.0
    /// The share of the map above the traveller's half, so that most of it shows the road ahead.
    public static let topInset = 0.46
    /// Zoom by speed in metres per second.
    private static let speeds = [(5.5, streetZoom), (14.0, 16.6), (22.0, 15.9), (31.0, 15.2)]
    private static let turnZoom = 17.6, turnZoomGain = 1.2, turnMargin = 72.0
    private static let earthCircumference = 40_075_016.686, fieldOfView = 0.6435011087932844

    /// Streets stay close in slow traffic, and faster roads show more of what is ahead.
    public static func speedZoom(_ speed: Double) -> Double {
        guard speed.isFinite, speed > speeds[0].0 else { return streetZoom }
        for (slow, fast) in zip(speeds, speeds.dropFirst()) where speed < fast.0 {
            return slow.1 + (fast.1 - slow.1) * (speed - slow.0) / (fast.0 - slow.0)
        }
        return speeds[speeds.count - 1].1
    }

    /// The zoom that brings a turn to just below the turn card, or nil when the map is too small to show it.
    public static func zoom(toShowTurn metres: Double, latitude: Double, mapHeight: Double, cardBottom: Double, tilt: Double = tilt) -> Double? {
        guard metres.isFinite, metres > 0, latitude.isFinite, mapHeight.isFinite, mapHeight > 0, cardBottom.isFinite, tilt.isFinite else { return nil }
        let up = mapHeight * (1 + topInset) / 2 - cardBottom - turnMargin
        guard up > 0 else { return nil }
        let pitch = min(max(tilt, 0), self.tilt) * .pi / 180, away = mapHeight / 2 / tan(fieldOfView / 2), angle = pitch + atan(up / away)
        guard angle < .pi / 2 - 1e-6 else { return nil }
        let ahead = away * cos(pitch) * tan(angle) - away * sin(pitch)
        guard ahead > 0 else { return nil }
        return log2(earthCircumference * cos(min(max(latitude, -85), 85) * .pi / 180) * ahead / (512 * metres))
    }

    /// The zoom for this moment: by speed on the road, steady on foot or by bicycle, and closer as a turn comes into view.
    public static func zoom(mode: TravelMode, speed: Double, turn: Double?) -> Double {
        let base = mode == .walk ? walkingZoom : mode == .bicycle ? streetZoom : speedZoom(speed)
        guard let turn, turn.isFinite else { return base }
        return max(base, min(turn, turnZoom, base + turnZoomGain))
    }
}
