package com.waypoint.app

import org.junit.Assert.assertEquals
import org.junit.Test

class BackTargetTest {
    @Test fun backNeverEndsATripWithoutAsking() {
        assertEquals(BackTarget.END_TRIP_PROMPT, backTarget(destination = true, navigating = true))
        assertEquals(BackTarget.ROUTE_PREVIEW, backTarget(destination = true))
    }

    @Test fun settingsPagesReturnToSettingsFirst() {
        assertEquals(BackTarget.FEEDBACK, backTarget(settings = true, feedback = true, destination = true, navigating = true))
        assertEquals(BackTarget.OFFLINE_MAPS, backTarget(settings = true, offlineMaps = true))
        assertEquals(BackTarget.SETTINGS, backTarget(settings = true))
    }

    @Test fun overlaysCloseBeforeTheRoute() {
        assertEquals(BackTarget.SEARCH, backTarget(search = true, destination = true))
        assertEquals(BackTarget.STEPS, backTarget(steps = true, destination = true, navigating = true))
        assertEquals(BackTarget.TAB, backTarget(otherTab = true, destination = true, navigating = true))
        assertEquals(BackTarget.NONE, backTarget())
    }
}
