package com.waypoint.app

import android.os.SystemClock
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import org.junit.Assert.assertTrue
import org.junit.Test
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Point

/** Compares the pointer with the camera in the middle of a fast move, so it needs a phone that draws at full speed. */
class MapPointerDriftTest {
    @Test fun pointerAndCameraMoveTogether() {
        val inst=InstrumentationRegistry.getInstrumentation()
        val start=Coordinate(51.5081,-.128)
        val model=mutableStateOf(NavState(fix=start,gpsReady=true,headingReliable=true,headingSource=HeadingSource.COURSE,bearing=90f,accuracy=4f,tilted=false))
        withAnimations(UiDevice.getInstance(inst)) { ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            val (_,map)=scenario.showMap { WorldMap(model.value,{},{},Modifier.fillMaxSize()) }
            SystemClock.sleep(1000)
            inst.runOnMainSync { model.value=model.value.copy(fix=Coordinate(51.5081,-.126),speed=8f) }
            SystemClock.sleep(180)
            inst.runOnMainSync {
                val target=map.cameraPosition.target!!
                val positions=map.style!!.getSourceAs<GeoJsonSource>("position")!!.querySourceFeatures(null)
                assertTrue("Pointer and camera drifted during motion",positions.any { val p=it.geometry() as? Point;p!=null && distance(Coordinate(target.latitude,target.longitude),Coordinate(p.latitude(),p.longitude()))<8 })
            }
        } }
    }
}
