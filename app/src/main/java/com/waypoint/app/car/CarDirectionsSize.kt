package com.waypoint.app

import kotlin.math.min

/** Size of the turn panel Waypoint draws over the car map. The Android Auto turn card is sized by the car. */
enum class CarDirectionsSize(val factor: Float) {
    STANDARD(1f), LARGE(1.3f), EXTRA_LARGE(1.6f);

    fun next(): CarDirectionsSize = entries[(ordinal + 1) % entries.size]
}

internal fun carDirectionsSizeFromPreference(value: String?): CarDirectionsSize =
    CarDirectionsSize.entries.firstOrNull { it.name == value } ?: CarDirectionsSize.STANDARD

/** HUD scale for the current car viewport, before the directions size is applied. */
internal fun carHudScale(width: Int, height: Int): Float = min(width / 800f, height / 400f).coerceIn(.65f, 2f)

internal const val CAR_GUIDANCE_MARGIN = 12f
internal const val CAR_GUIDANCE_WIDTH = 350f
internal const val CAR_GUIDANCE_TALL_HEIGHT = 140f

/** Enlarge the turn panel only as far as it fits, so it never reaches the vehicle low on the screen. */
internal fun carGuidanceScale(size: CarDirectionsSize, width: Int, height: Int): Float {
    val base = carHudScale(width, height)
    val fits = min(width / (CAR_GUIDANCE_WIDTH + 2 * CAR_GUIDANCE_MARGIN),
        height * .55f / (CAR_GUIDANCE_MARGIN + CAR_GUIDANCE_TALL_HEIGHT))
    return min(base * size.factor, maxOf(base, fits))
}
