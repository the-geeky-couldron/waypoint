package com.waypoint.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NavigationCameraPolicyTest {
    // The iPhone app has the same cases in NavigationCameraTests.swift, so that both apps frame the road alike.
    @Test fun fasterRoadsShowMoreOfWhatIsAhead() {
        listOf(-1.0 to 17.2, 0.0 to 17.2, 5.5 to 17.2, 14.0 to 16.6, 18.0 to 16.25, 22.0 to 15.9, 31.0 to 15.2,
            80.0 to 15.2, Double.NaN to 17.2).forEach { (speed, zoom) ->
            assertEquals("$speed m/s", zoom, navigationSpeedZoom(speed), 0.001)
        }
    }

    @Test fun aTurnBringsTheMapCloserAsItApproaches() {
        fun turn(meters: Double) = navigationTurnZoom(meters, 22.0, 2400, 3.0, 450.0)
        fun zoom(meters: Double) = navigationZoomForTurn(16.6, turn(meters))
        assertEquals("half the distance is one zoom level closer", 1.0, turn(200.0) - turn(400.0), 0.001)
        assertEquals("a turn that is still far off changes nothing", 16.6, zoom(1400.0), 0.001)
        assertEquals(17.6, zoom(100.0), 0.001)
        assertTrue("the map moves in on the way to the turn", zoom(400.0) > 16.6 && zoom(400.0) < 17.6)
        assertEquals("a motorway exit stays in view", 16.4, navigationZoomForTurn(15.2, 20.0), 0.001)
        assertEquals("a turn that cannot be shown changes nothing", 16.6, navigationZoomForTurn(16.6, Double.NaN), 0.001)
    }

    @Test fun walkingAndCyclingKeepASteadyZoom() {
        for (speed in listOf(0.0, 1.4, 9.0)) {
            assertEquals(17.8, navigationBaseZoom(TravelMode.WALK, speed), 0.001)
            assertEquals(17.2, navigationBaseZoom(TravelMode.BICYCLE, speed), 0.001)
        }
        assertEquals("walking is already closer than a turn needs", 17.8, navigationZoomForTurn(17.8, 25.0), 0.001)
        assertEquals("motorcycles follow the speed of the road", 16.6, navigationBaseZoom(TravelMode.MOTORCYCLE, 14.0), 0.001)
    }

    @Test fun navigationPitchStaysSteadyWhenSpeedChangesTheZoom() {
        val stopped = navigationCameraPose(NavState(navigating = true, speed = 0f), 0f, 2400, 3.0, 450.0, DRIVE_TILT)
        val moving = navigationCameraPose(NavState(navigating = true, speed = 25f), 0f, 2400, 3.0, 450.0, DRIVE_TILT)
        assertTrue("speed still pulls the camera back", moving.zoom < stopped.zoom)
        assertEquals(45.0, stopped.tilt, 0.001)
        assertEquals(45.0, moving.tilt, 0.001)
        assertEquals(0.0, navigationTilt(0.0), 0.001)
        assertEquals(0.0, navigationTilt(Double.NaN), 0.001)
    }

    @Test fun theMapFacesTheDirectionOfTravelEvenWhenTheNextRoadLiesSideways() {
        val fix = Coordinate(0.0, 0.0)
        for (east in listOf(0.001, 0.004, 0.02)) {
            val turn = Coordinate(0.0, east)
            val route = RoadRoute(listOf(fix, turn), listOf(Maneuver(turn, "turn", "left", "Next Road", 900.0, 60.0)), 900.0, 60.0)
            val pose = navigationCameraPose(NavState(fix = fix, route = route, navigating = true, speed = 14f), 0f, 2400, 3.0, 450.0, DRIVE_TILT, 0f)
            assertEquals("a turn $east degrees to the side", 0.0, pose.bearing, 0.001)
        }
    }

    @Test fun cameraPoseCanFollowTheSmoothedHeadingBetweenLocationUpdates() {
        val pose = navigationCameraPose(NavState(navigating = true), 0f, 2400, 3.0, 450.0, DRIVE_TILT, 31f)
        assertEquals(31.0, pose.bearing, 0.001)
    }

    @Test fun northUpAndReroutingDoNotAimAtAStaleTurn() {
        val fix = Coordinate(0.0, 0.0)
        val nextTurn = Coordinate(0.012, 0.0)
        val route = RoadRoute(
            points = listOf(fix, nextTurn),
            steps = listOf(
                Maneuver(fix, "depart", "straight", "", 0.0, 0.0),
                Maneuver(nextTurn, "turn", "right", "Next Road", 1400.0, 90.0),
            ), meters = 1400.0, seconds = 90.0,
        )
        val base = NavState(
            fix = fix, route = route, navigating = true, speed = 5f,
            progress = RouteProgress(0.0, 1400.0, 90.0, 0.0, 0, 1400.0, fix),
        )
        val northUp = navigationCameraPose(base.copy(keepMapNorthUp = true), 90f, 2400, 3.0, 450.0, DRIVE_TILT)
        assertEquals(0.0, northUp.bearing, 0.001)
        assertEquals(navigationSpeedZoom(5.0), northUp.zoom, 0.001)

        val rerouting = navigationCameraPose(base.copy(routing = true), 0f, 2400, 3.0, 450.0, DRIVE_TILT)
        assertEquals(navigationSpeedZoom(5.0), rerouting.zoom, 0.001)
        assertEquals(0.0, rerouting.bearing, 0.001)
    }
}
