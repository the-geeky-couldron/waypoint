package com.waypoint.app

import org.junit.Assert.*
import org.junit.Test

class MapCameraPolicyTest {
    // Fixed public coordinates (Trafalgar Square), never a real device location.
    private val fix = Coordinate(51.5080, -0.1281)

    @Test fun tiltToggleFlipsPitchOnlyAndNeverRaisesACameraRequest() {
        val viewing = NavState(fix = fix, selected = Place("p", "Somewhere", "", Coordinate(48.8584, 2.2945)),
            tilted = false, cameraRequest = 7, focusUserCameraRequest = 3, passiveCameraRequest = 5)
        val toggled = viewing.withTiltToggled()
        assertTrue(toggled.tilted)
        assertEquals(7, toggled.cameraRequest)
        assertEquals(3, toggled.focusUserCameraRequest)
        assertEquals(viewing.copy(tilted = true), toggled)
        assertEquals(viewing, toggled.withTiltToggled())
    }

    @Test fun pitchChangeIgnoresNegligibleDifferences() {
        assertNull(pitchChange(45.0, 45.2))
        assertEquals(0.0, pitchChange(45.0, 0.0)!!, 0.0)
        assertEquals(45.0, pitchChange(0.0, 45.0)!!, 0.0)
    }

    @Test fun mapFollowsHeadingByDefaultAndCanLockNorthWithoutChangingItsCenter() {
        val headingUp = NavState(headingReliable = true, bearing = 73f)
        assertEquals(73f, mapCameraBearing(headingUp, -22f), 0f)
        assertTrue(mapCameraBearingIsControlled(headingUp))

        val northUp = headingUp.copy(keepMapNorthUp = true)
        assertEquals(0f, mapCameraBearing(northUp, 73f), 0f)
        assertTrue(mapCameraBearingIsControlled(northUp))
        assertEquals(22f, mapCameraBearing(NavState(), 22f), 0f)
    }

    @Test fun stoppedRoutePreviewKeepsFollowingThePhoneHeadingUnlessNorthIsLocked() {
        val route=RoadRoute(listOf(fix,Coordinate(51.51,-.1281)),emptyList(),220.0,60.0)
        val preview=NavState(route=route,selected=Place("p","Somewhere","",route.points.last()),headingReliable=true,bearing=124f)
        assertEquals(124f,mapCameraBearing(preview,0f),0f)
        assertTrue(mapCameraBearingIsControlled(preview))
        assertEquals(0f,mapCameraBearing(preview.copy(keepMapNorthUp=true),124f),0f)
    }

    @Test fun browsingAwayShowsRecentreAndBeingCentredHidesIt() {
        assertTrue(cameraAwayFromUser(false, false, 4_000_000.0, 0.3))
        assertFalse(cameraAwayFromUser(false, false, 3.0, 0.3))
        assertFalse(cameraAwayFromUser(false, false, null, 0.3))
        // Zoomed far out, a few pixels of drift is still "centred".
        assertFalse(cameraAwayFromUser(false, false, 600.0, 400.0))
    }

    @Test fun guidanceUsesTheFollowPause() {
        assertTrue(cameraAwayFromUser(true, true, 0.0, 0.3))
        assertFalse(cameraAwayFromUser(true, false, 9_000.0, 0.3))
    }

    @Test fun locateOnlyFliesBackWhenAwayAndDoesNothingWhenCentred() {
        assertEquals(LocateAction.REQUEST_PERMISSION, locateAction(false, false, false, true))
        assertEquals(LocateAction.ENABLE_GPS, locateAction(true, false, false, false))
        assertEquals(LocateAction.ENABLE_GPS, locateAction(true, true, false, true))
        assertEquals(LocateAction.RECENTRE, locateAction(true, true, true, true))
        assertEquals(LocateAction.NONE, locateAction(true, true, true, false))
    }

    @Test fun replayedRequestsCannotMoveAMapTheUserHasTakenOver() {
        val gate = CameraRequestGate()
        assertTrue(gate.accept(1, passive = false))
        // Style reload or new insets: same request replays while the user has not touched the map.
        assertTrue(gate.accept(1, passive = false))
        gate.userMovedCamera()
        assertFalse(gate.accept(1, passive = false))
    }

    @Test fun passiveRequestsRespectAPanButExplicitOnesDoNot() {
        val gate = CameraRequestGate()
        assertTrue(gate.accept(1, passive = false))
        gate.userMovedCamera()
        assertFalse("first fix must not yank a panned map", gate.accept(2, passive = true))
        assertFalse(gate.accept(2, passive = true))
        assertTrue("recentre or a new destination always moves", gate.accept(3, passive = false))
        assertTrue(gate.accept(3, passive = false))
    }

    @Test fun newReadingsNeverRepeatARequest() {
        val gate = CameraRequestGate()
        val next = Coordinate(51.5081, -0.1281)
        for (focusUser in listOf(false, true)) {
            assertTrue(gate.accept(if (focusUser) 2 else 1, passive = false, fix = fix))
            assertFalse("driving on must not pull the map back", gate.acceptPosition(next, focusUser))
            // New insets or a new style still repeat it, and count from the reading they used.
            assertTrue(gate.accept(if (focusUser) 2 else 1, passive = false, fix = next))
            assertFalse(gate.acceptPosition(fix, focusUser))
        }
    }

    @Test fun aRequestFollowsItsOwnReadingToTheRoadButAnOverviewStays() {
        val gate = CameraRequestGate()
        assertTrue(gate.accept(1, passive = false, fix = fix))
        assertTrue("the same reading, now matched to the road", gate.acceptPosition(fix, focusUser = true))
        assertFalse(gate.acceptPosition(fix, focusUser = false))
        gate.userMovedCamera()
        assertFalse(gate.acceptPosition(fix, focusUser = true))
    }

    @Test fun aRequestWithoutAPositionIsCompletedByTheFirstOneOnly() {
        val gate = CameraRequestGate()
        assertTrue(gate.accept(1, passive = false, fix = null))
        assertFalse(gate.acceptPosition(null, focusUser = false))
        assertTrue(gate.acceptPosition(fix, focusUser = false))
        assertFalse(gate.acceptPosition(Coordinate(51.5081, -0.1281), focusUser = false))
    }

    @Test fun arrivalEndsGuidanceAndReturnsTheMapToTheTraveller() {
        val guiding = NavState(fix = fix, selected = Place("p", "Somewhere", "", fix), navigating = true, offRoute = true,
            routing = true, cameraRequest = 7, focusUserCameraRequest = 3)
        assertTrue(guiding.mapShowsDestination)
        val arrived = guiding.arrivedAtDestination()
        assertTrue(arrived.arrived)
        assertFalse(arrived.navigating || arrived.offRoute || arrived.routing)
        assertEquals(8, arrived.cameraRequest)
        assertEquals(8, arrived.focusUserCameraRequest)
        // The destination stays selected for its card, but no longer holds the map.
        assertEquals(guiding.selected, arrived.selected)
        assertFalse(arrived.mapShowsDestination)
        assertTrue(MapFollowPolicy().shouldFollow(arrived.navigating, arrived.mapShowsDestination, 0))
        assertFalse(NavState(fix = fix).mapShowsDestination)
    }

    @Test fun passiveRequestMovesAnUntouchedMap() {
        val gate = CameraRequestGate()
        assertTrue(gate.accept(1, passive = true))
    }
}
