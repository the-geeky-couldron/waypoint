package com.waypoint.app

import android.os.SystemClock
import android.util.Log
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.Test
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import kotlin.math.abs

/** Temporary: the whole app, with its cards, when the driver passes the destination. */
class TrialArrivalTest {
    @Test fun passTheDestination() {
        val inst=InstrumentationRegistry.getInstrumentation();val device=UiDevice.getInstance(inst)
        skipFirstRunScreens()
        val app=inst.targetContext.applicationContext as WaypointApplication
        @Suppress("UNCHECKED_CAST")
        val flow=app.navigation.javaClass.getDeclaredField("_state").apply{isAccessible=true}.get(app.navigation) as MutableStateFlow<NavState>
        val start=Coordinate(51.5081,-.136);val end=Coordinate(51.5081,-.126)
        val road=RoadRoute(listOf(start,end),listOf(Maneuver(start,"depart","straight","Demo Street",700.0,60.0),Maneuver(end,"arrive","","",0.0,0.0)),700.0,60.0)
        withAnimations(device) { ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            var view:MapView?=null;var map:MapLibreMap?=null
            scenario.onActivity { app.navigation.setVisible(false) }
            waitFor("map",20000) { scenario.onActivity { view=findMapView(it.window.decorView) };view!=null }
            scenario.onActivity { view!!.getMapAsync { map=it } }
            waitFor("style",45000) { var ok=false;inst.runOnMainSync { ok=map?.style!=null };ok }
            inst.runOnMainSync { flow.value=flow.value.copy(fix=Coordinate(51.5081,-.1262),gpsReady=true,accuracy=4f,headingReliable=true,headingSource=HeadingSource.COURSE,bearing=90f,speed=8f,
                navigating=true,selected=Place("demo","Demo destination","London",end),route=road,progress=NavigationEngine(road).update(Coordinate(51.5081,-.1262)),cameraRequest=flow.value.cameraRequest+1) }
            SystemClock.sleep(4000)
            inst.runOnMainSync { flow.value=flow.value.copy(fix=end).arrivedAtDestination() }
            val began=SystemClock.elapsedRealtime();var nextFix=began+1000
            var last=Float.NaN;var turned=0f;var worst=0f;var zooms=mutableListOf<Double>();val line=StringBuilder();var nextLine=began
            while(SystemClock.elapsedRealtime()-began<9000) {
                val now=SystemClock.elapsedRealtime()
                if(now>=nextFix) { nextFix+=1000;inst.runOnMainSync { val at=flow.value.fix!!;flow.value=flow.value.copy(fix=at.copy(lon=at.lon+.00012)) } }
                inst.runOnMainSync {
                    val c=map!!.cameraPosition;val b=c.bearing.toFloat()
                    if(now-began>2500) { if(!last.isNaN())turned+=abs(headingDelta(last,b));last=b;worst=maxOf(worst,abs(headingDelta(b,90f)));zooms+=c.zoom }
                    if(now>=nextLine) { nextLine=now+250;line.append("%d:%.0f/%.1f ".format(now-began,b,c.zoom)) }
                }
                SystemClock.sleep(30)
            }
            line.chunked(700).forEach { Log.i("WaypointTrial","time:bearing/zoom $it") }
            Log.i("WaypointTrial","after 2.5 s: turned %.0f degrees in total, worst %.0f from the course, zoom %.2f to %.2f".format(turned,worst,zooms.min(),zooms.max()))
            val done=device.wait(Until.findObject(By.text("Done")),3000)?.visibleBounds
            var y=0f;var h=0;var top=0
            inst.runOnMainSync { val at=flow.value.fix!!;y=map!!.projection.toScreenLocation(LatLng(at.lat,at.lon)).y;h=view!!.height;val xy=IntArray(2);view!!.getLocationOnScreen(xy);top=xy[1] }
            Log.i("WaypointTrial","traveller on screen at y=${(y+top).toInt()} map=$top..${top+h} done=$done arrivedTitle=${device.findObject(By.textContains("rrived"))?.visibleBounds}")
        } }
    }
}
