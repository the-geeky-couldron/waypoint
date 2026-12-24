package com.waypoint.app

import kotlin.math.PI
import kotlin.math.atan
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.tan

/** The follow-camera pose for a driving navigation view. */
internal data class NavigationCameraPose(val zoom: Double, val tilt: Double, val bearing: Double)

/**
 * Zoom by speed in metres per second, close to what Google Maps shows while driving. MapLibre counts zoom in
 * 512 px tiles, so each level here looks like the next higher level in Google Maps.
 */
private val NAV_SPEED_ZOOMS = listOf(5.5 to NAV_ZOOM, 14.0 to 16.6, 22.0 to 15.9, 31.0 to 15.2)
private const val NAV_WALK_ZOOM = 17.8
/** How close the camera comes at a turn, and how far it may move in from the zoom for the current speed. */
private const val NAV_TURN_ZOOM = 17.6
private const val NAV_TURN_ZOOM_GAIN = 1.2
private const val NAV_TURN_MARGIN_DP = 72.0
private const val NAV_WORLD_PIXELS_AT_ZOOM_ZERO = 512.0
private const val NAV_EARTH_CIRCUMFERENCE_METERS = 40_075_016.686
private const val NAV_CAMERA_FOV_RADIANS = 0.6435011087932844 // 36.87 degrees
private val NON_ACTIONABLE_CAMERA_STEPS = setOf("depart", "continue", "new name")

/** Streets stay close in slow traffic, and faster roads show more of what is ahead. */
internal fun navigationSpeedZoom(speedMetersPerSecond: Double): Double {
    if (!speedMetersPerSecond.isFinite() || speedMetersPerSecond <= NAV_SPEED_ZOOMS.first().first) return NAV_ZOOM
    for ((slow, fast) in NAV_SPEED_ZOOMS.zipWithNext()) if (speedMetersPerSecond < fast.first) {
        return slow.second + (fast.second - slow.second) * (speedMetersPerSecond - slow.first) / (fast.first - slow.first)
    }
    return NAV_SPEED_ZOOMS.last().second
}

/** The zoom between turns: by speed on the road, and steady while cycling or walking. */
internal fun navigationBaseZoom(mode: TravelMode, speedMetersPerSecond: Double): Double = when (mode) {
    TravelMode.CAR, TravelMode.MOTORCYCLE -> navigationSpeedZoom(speedMetersPerSecond)
    TravelMode.BICYCLE -> NAV_ZOOM
    TravelMode.WALK -> NAV_WALK_ZOOM
}

/** Navigation zoom can change with speed and turns; keep the requested pitch steady between fixes. */
internal fun navigationTilt(wantedTilt: Double = DRIVE_TILT): Double =
    if (!wantedTilt.isFinite()) 0.0 else wantedTilt.coerceIn(0.0, DRIVE_TILT)

/**
 * Zoom level that brings a maneuver to just below the turn card. Distances are projected through
 * the same pitched camera geometry as the map, so the result grows as the turn comes closer.
 * Returns NaN when the available viewport cannot frame the point safely.
 */
internal fun navigationTurnZoom(
    groundMeters: Double,
    latitude: Double,
    mapHeightPx: Int,
    density: Double,
    chromeBottomPx: Double,
    wantedTilt: Double = DRIVE_TILT,
    topPaddingFraction: Double = DRIVE_TOP_PADDING_FRACTION,
): Double {
    if (!groundMeters.isFinite() || groundMeters <= 0.0 || !latitude.isFinite() ||
        mapHeightPx <= 0 || !density.isFinite() || density <= 0.0 ||
        !chromeBottomPx.isFinite() || !topPaddingFraction.isFinite() || !wantedTilt.isFinite()) return Double.NaN

    val heightDp = mapHeightPx / density
    val arrowY = mapHeightPx * (1.0 + topPaddingFraction) / 2.0
    val upDp = (arrowY - chromeBottomPx) / density - NAV_TURN_MARGIN_DP
    if (heightDp <= 0.0 || upDp <= 0.0) return Double.NaN

    val tilt = Math.toRadians(navigationTilt(wantedTilt))
    val cameraDistanceDp = 0.5 * heightDp / tan(NAV_CAMERA_FOV_RADIANS / 2.0)
    val angle = tilt + atan(upDp / cameraDistanceDp)
    if (angle >= PI / 2.0 - 1e-6) return Double.NaN
    val groundAheadDp = cameraDistanceDp * cos(tilt) * tan(angle) - cameraDistanceDp * kotlin.math.sin(tilt)
    if (!groundAheadDp.isFinite() || groundAheadDp <= 0.0) return Double.NaN
    val scale = NAV_EARTH_CIRCUMFERENCE_METERS * cos(Math.toRadians(latitude.coerceIn(-85.0, 85.0)))
    return log2(scale * groundAheadDp / (NAV_WORLD_PIXELS_AT_ZOOM_ZERO * groundMeters))
}

/** Move in as a turn comes into view, so its lanes and side roads are clear. A turn that is still far off changes nothing. */
internal fun navigationZoomForTurn(baseZoom: Double, turnZoom: Double): Double =
    if (!turnZoom.isFinite()) baseZoom
    else max(baseZoom, min(turnZoom, min(NAV_TURN_ZOOM, baseZoom + NAV_TURN_ZOOM_GAIN)))

/** Build a stable follow pose from the active route and measured navigation viewport. */
internal fun navigationCameraPose(
    state: NavState,
    currentBearing: Float,
    mapHeightPx: Int,
    density: Double,
    chromeBottomPx: Double,
    wantedTilt: Double,
    headingOverride: Float? = null,
): NavigationCameraPose {
    // The map faces the way the traveller is going. It never swings ahead towards the next road.
    val bearing = when {
        state.keepMapNorthUp -> 0.0
        headingOverride != null && headingOverride.isFinite() -> headingOverride.toDouble()
        else -> mapCameraBearing(state, currentBearing).toDouble()
    }
    val turn = if (!state.keepMapNorthUp && !state.routing && !state.offRoute) {
        nextCameraManeuver(state.route, state.progress?.nextStep ?: 0)
    } else null
    val origin = state.fix
    val turnZoom = if (turn != null && origin != null) {
        navigationTurnZoom(
            groundMeters = distance(origin, turn.point), latitude = origin.lat,
            mapHeightPx = mapHeightPx, density = density, chromeBottomPx = chromeBottomPx,
            wantedTilt = wantedTilt,
        )
    } else Double.NaN
    val zoom = navigationZoomForTurn(navigationBaseZoom(state.mode, state.speed.toDouble()), turnZoom)
    return NavigationCameraPose(zoom, navigationTilt(wantedTilt), wrappedBearing(bearing))
}

private fun nextCameraManeuver(route: RoadRoute?, index: Int): Maneuver? {
    val steps = route?.steps ?: return null
    for (stepIndex in index.coerceIn(0, steps.size) until steps.size) {
        val maneuver = steps[stepIndex]
        if (maneuver.type !in NON_ACTIONABLE_CAMERA_STEPS) return maneuver
    }
    return null
}

private fun wrappedBearing(value: Double): Double = if (value.isFinite()) (value % 360.0 + 360.0) % 360.0 else 0.0
