package com.waypoint.app

import android.os.SystemClock
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Point
import org.junit.Assert.*
import org.junit.Test
import java.io.File

class MapFollowingTest {
    @Test fun idleMovementAndNavigationPanFollowLivePosition() {
        val inst=InstrumentationRegistry.getInstrumentation()
        val device=UiDevice.getInstance(inst)
        val start=Coordinate(51.5081,-.128)
        val model=mutableStateOf(NavState(fix=start,gpsReady=true,headingReliable=true,headingSource=HeadingSource.COURSE,bearing=90f,accuracy=4f,tilted=false))
        withAnimations(device) { ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            val (_,map)=scenario.showMap { WorldMap(model.value,{},{},Modifier.fillMaxSize()) }
            SystemClock.sleep(1000)
            val moved=Coordinate(51.5081,-.126)
            inst.runOnMainSync { model.value=model.value.copy(fix=moved,speed=8f) } // A stopped phone ignores one odd reading.
            waitFor("The idle map and its pointer follow GPS") {
                var there=false
                inst.runOnMainSync {
                    val target=map.cameraPosition.target!!
                    val positions=map.style!!.getSourceAs<GeoJsonSource>("position")!!.querySourceFeatures(null)
                    there=distance(moved,Coordinate(target.latitude,target.longitude))<10 &&
                        positions.any { val p=it.geometry() as? Point;p!=null && distance(moved,Coordinate(p.latitude(),p.longitude()))<3 }
                }
                there
            }
            val end=Coordinate(51.5081,-.118)
            val road=RoadRoute(listOf(start,moved,end),listOf(Maneuver(start,"depart","straight","Demo Street",800.0,100.0),Maneuver(end,"arrive","","",0.0,0.0)),800.0,100.0)
            inst.runOnMainSync { model.value=model.value.copy(navigating=true,selected=Place("demo","Demo destination","London",end),route=road,progress=NavigationEngine(road).update(moved),cameraRequest=1) }
            SystemClock.sleep(1500)
            // A real touch gesture exercises the native MapLibre listener, not the policy alone.
            device.swipe(device.displayWidth/2,device.displayHeight/2,device.displayWidth/4,device.displayHeight/2,30)
            SystemClock.sleep(1200)
            val pan= arrayOfNulls<Coordinate>(1)
            inst.runOnMainSync { val p=map.cameraPosition.target!!;pan[0]=Coordinate(p.latitude,p.longitude) }
            assertTrue("Gesture did not pan the map",distance(moved,pan[0]!!)>20)
            SystemClock.sleep(8500)
            inst.runOnMainSync { val p=map.cameraPosition.target!!;assertTrue("Following did not resume",distance(moved,Coordinate(p.latitude,p.longitude))<10) }
            val output=File(inst.targetContext.getExternalFilesDir(null),"navigation-qa").apply{mkdirs()}
            device.takeScreenshot(File(output,"following-route.png"))
            inst.runOnMainSync { model.value=model.value.copy(world=World.RIVIA) }
            SystemClock.sleep(2500)
            inst.runOnMainSync { model.value=model.value.copy(fix=Coordinate(51.5081,-.125)) }
            SystemClock.sleep(1000)
        } }
    }

    /** Issue 171: after arrival the map took turns between the whole trip, north up, and the direction of travel. */
    @Test fun drivingOnAfterArrivalKeepsTheMapWithTheTraveller() {
        val end=Coordinate(51.5081,-.126)
        val model=mutableStateOf(drivingEast(Coordinate(51.5081,-.130),end).copy(navigating=true))
        withMap(model) { map ->
            waitFor("Guidance faces the direction of travel") { look(map).faces(90f) }
            onMain { model.value=model.value.copy(fix=end).arrivedAtDestination() }
            val street=maxOf(LOCATE_ZOOM,model.value.world.mapArt().zoom)
            waitFor("The map returns to the traveller on arrival") {
                val now=look(map);distance(end,now.centre)<15 && kotlin.math.abs(now.zoom-street)<.05 && now.faces(90f)
            }
            driveOn(model,map) { now ->
                assertTrue("The map turned away from the direction of travel: $now",now.faces(90f))
                assertEquals("The map zoomed away: $now",street,now.zoom,.1)
                assertTrue("The map left the traveller: $now",distance(model.value.fix!!,now.centre)<40)
            }
        }
    }

    /** The same two owners fought over the overview of a trip that has not started yet. */
    @Test fun routePreviewOnTheMoveStaysStill() {
        val model=mutableStateOf(drivingEast(Coordinate(51.5081,-.130),Coordinate(51.5141,-.118)))
        withMap(model) { map ->
            val middle=Coordinate(51.5111,-.124)
            waitFor("The preview shows the whole trip, facing the direction of travel") {
                val now=look(map);distance(middle,now.centre)<60 && now.faces(90f)
            }
            SystemClock.sleep(1000)
            val first=look(map)
            driveOn(model,map) { now ->
                assertTrue("The preview turned: $now",now.faces(90f))
                assertEquals("The preview zoomed: $now",first.zoom,now.zoom,.02)
                assertTrue("The preview moved: $now",distance(first.centre,now.centre)<5)
            }
        }
    }

    private data class Look(val centre:Coordinate,val zoom:Double,val bearing:Float) {
        fun faces(course:Float)=kotlin.math.abs(headingDelta(bearing,course))<5f
    }
    private fun onMain(action:()->Unit)=InstrumentationRegistry.getInstrumentation().runOnMainSync(action)
    private fun look(map:MapLibreMap):Look {
        lateinit var now:Look
        onMain { val c=map.cameraPosition;now=Look(Coordinate(c.target!!.latitude,c.target!!.longitude),c.zoom,c.bearing.toFloat()) }
        return now
    }
    private fun drivingEast(start:Coordinate,end:Coordinate):NavState {
        val road=RoadRoute(listOf(start,end),listOf(Maneuver(start,"depart","straight","Demo Street",distance(start,end),60.0),
            Maneuver(end,"arrive","","",0.0,0.0)),distance(start,end),60.0)
        return NavState(fix=start,gpsReady=true,headingReliable=true,headingSource=HeadingSource.COURSE,bearing=90f,speed=8f,accuracy=4f,
            tilted=false,selected=Place("demo","Demo destination","London",end),route=road,progress=NavigationEngine(road).update(start),cameraRequest=1)
    }
    private fun withMap(model:MutableState<NavState>,test:(MapLibreMap)->Unit) {
        withAnimations(UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())) {
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                test(scenario.showMap { WorldMap(model.value,{},{},Modifier.fillMaxSize(),routeInsets=MapViewportInsets(40,40,40,40)) }.second)
            }
        }
    }
    /** Six readings, one a second, eight metres apart. Looks at the map all the while. */
    private fun driveOn(model:MutableState<NavState>,map:MapLibreMap,check:(Look)->Unit)=repeat(6) {
        onMain { val at=model.value.fix!!;model.value=model.value.copy(fix=at.copy(lon=at.lon+.00012)) }
        val next=SystemClock.elapsedRealtime()+1000
        while(SystemClock.elapsedRealtime()<next) { check(look(map));SystemClock.sleep(40) }
    }
}
