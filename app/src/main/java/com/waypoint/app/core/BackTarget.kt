package com.waypoint.app

/** What the system Back action closes first on the main screen. */
internal enum class BackTarget { AREA_PICKER, SEARCH, NEARBY, FEEDBACK, OFFLINE_MAPS, SETTINGS, STEPS, TAB, END_TRIP_PROMPT, ROUTE_PREVIEW, NONE }

internal fun backTarget(
    areaPicking: Boolean = false, search: Boolean = false, nearby: Boolean = false, feedback: Boolean = false,
    offlineMaps: Boolean = false, settings: Boolean = false, steps: Boolean = false, otherTab: Boolean = false,
    destination: Boolean = false, navigating: Boolean = false,
): BackTarget = when {
    areaPicking -> BackTarget.AREA_PICKER
    search -> BackTarget.SEARCH
    nearby -> BackTarget.NEARBY
    settings && feedback -> BackTarget.FEEDBACK
    settings && offlineMaps -> BackTarget.OFFLINE_MAPS
    settings -> BackTarget.SETTINGS
    steps -> BackTarget.STEPS
    otherTab -> BackTarget.TAB
    destination && navigating -> BackTarget.END_TRIP_PROMPT
    destination -> BackTarget.ROUTE_PREVIEW
    else -> BackTarget.NONE
}
