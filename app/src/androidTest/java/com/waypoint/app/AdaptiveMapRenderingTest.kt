package com.waypoint.app

import android.graphics.Rect
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.SymbolLayer

class AdaptiveMapRenderingTest {
    private fun await(description:String,condition:()->Boolean) {
        val deadline=SystemClock.elapsedRealtime()+15_000
        while(SystemClock.elapsedRealtime()<deadline) {
            if(condition())return
            SystemClock.sleep(50)
        }
        fail("Timed out waiting for $description")
    }

    private fun findMap(view: View): MapView? {
        if (view is MapView) return view
        if (view is ViewGroup) for (i in 0 until view.childCount) findMap(view.getChildAt(i))?.let { return it }
        return null
    }

    @Test fun labelSizesUpdateAndRestoreWithoutReloadingTheStyle() {
        val inst = InstrumentationRegistry.getInstrumentation()
        val state = mutableStateOf(NavState(world = World.NIGHT_CITY))
        var map: MapLibreMap? = null
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                (activity.application as WaypointApplication).navigation.setVisible(false)
                activity.setContent { WorldMap(state.value, {}, {}, Modifier.fillMaxSize()) }
            }
            await("the map view") {
                var view: MapView? = null
                scenario.onActivity { activity -> view = findMap(activity.window.decorView); view?.getMapAsync { map = it } }
                view != null
            }
            var before: String? = null
            var poiBefore:String?=null
            var nearbyBefore:String?=null
            await("phone road and place labels") {
                inst.runOnMainSync {
                    val style=map?.style
                    before=style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()
                    poiBefore=style?.getLayerAs<SymbolLayer>("waypoint-essential-places")?.textSize?.expression?.toString()
                    nearbyBefore=style?.getLayerAs<SymbolLayer>("nearby-place-marker")?.textSize?.expression?.toString()
                }
                before!=null && poiBefore!=null && nearbyBefore!=null
            }
            assertNotNull("Road label expression", before)
            assertNotNull("POI label expression",poiBefore)
            assertNotNull("Nearby-place label expression",nearbyBefore)
            inst.runOnMainSync { state.value = state.value.copy(adaptiveNameSize = true) }
            var enlarged: String? = null
            var poiEnlarged:String?=null
            var nearbyEnlarged:String?=null
            await("enlarged phone labels") {
                inst.runOnMainSync {
                    val style=map?.style
                    enlarged=style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()
                    poiEnlarged=style?.getLayerAs<SymbolLayer>("waypoint-essential-places")?.textSize?.expression?.toString()
                    nearbyEnlarged=style?.getLayerAs<SymbolLayer>("nearby-place-marker")?.textSize?.expression?.toString()
                }
                enlarged!=before && poiEnlarged!=poiBefore && nearbyEnlarged!=nearbyBefore
            }
            assertNotEquals("Enabled size should change", before, enlarged)
            inst.runOnMainSync {
                state.value = state.value.copy(adaptiveNameStrength = 100)
            }
            await("updated phone label strength") {
                var changed=false
                inst.runOnMainSync {
                    changed=map?.style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()!=enlarged
                }
                changed
            }
            inst.runOnMainSync {
                val roadLabels=map!!.style!!.getLayerAs<SymbolLayer>("waypoint-road-labels")!!
                assertEquals(true,roadLabels.textAllowOverlap.value)
                assertEquals(true,roadLabels.textIgnorePlacement.value)
                state.value = state.value.copy(adaptiveNameSize = false)
            }
            var restored: String? = null
            var poiRestored:String?=null
            var nearbyRestored:String?=null
            await("restored phone labels") {
                inst.runOnMainSync {
                    val style=map?.style
                    restored=style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()
                    poiRestored=style?.getLayerAs<SymbolLayer>("waypoint-essential-places")?.textSize?.expression?.toString()
                    nearbyRestored=style?.getLayerAs<SymbolLayer>("nearby-place-marker")?.textSize?.expression?.toString()
                }
                restored==before && poiRestored==poiBefore && nearbyRestored==nearbyBefore
            }
            assertEquals("Original size should be restored", before, restored)
            inst.runOnMainSync {
                val roadLabels=map!!.style!!.getLayerAs<SymbolLayer>("waypoint-road-labels")!!
                assertEquals(false,roadLabels.textAllowOverlap.value)
                assertEquals(false,roadLabels.textIgnorePlacement.value)
            }
        }
    }

    @Test fun projectedMapUpdatesLabelsAndUsesWiderNightCityRoute() {
        val inst = InstrumentationRegistry.getInstrumentation()
        var view: WaypointCarLiveMap? = null
        var map: MapLibreMap? = null
        val camera = CameraPosition.Builder().target(LatLng(51.5, -.12)).zoom(16.0).build()
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            try {
                scenario.onActivity { activity ->
                    (activity.application as WaypointApplication).navigation.setVisible(false)
                    val carView = WaypointCarLiveMap(activity, WaypointCarOverlay(activity), surfaceDensity = 1f)
                    view = carView
                    activity.setContentView(carView, FrameLayout.LayoutParams(800, 480))
                    carView.start()
                    carView.update(NavState(world = World.NIGHT_CITY), camera, Rect(0, 0, 800, 480), false, true)
                    findMap(carView)!!.getMapAsync { map = it }
                }
                var before: String? = null
                await("projected road labels") {
                    inst.runOnMainSync {
                        before=map?.style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()
                    }
                    before!=null
                }
                assertNotNull("Projected road labels", before)
                inst.runOnMainSync {
                    val width = map!!.style!!.getLayerAs<LineLayer>("car-route-line")!!.lineWidth.expression
                    assertNotNull("Projected route width should vary with zoom", width)
                    assertTrue(width.toString().contains("zoom"))
                    view!!.update(NavState(world = World.NIGHT_CITY, adaptiveNameSize = true),
                        camera, Rect(0, 0, 800, 480), false, true)
                }
                await("enlarged projected road labels") {
                    var changed=false
                    inst.runOnMainSync {
                        changed=map?.style?.getLayerAs<SymbolLayer>("waypoint-road-labels")?.textSize?.expression?.toString()!=before
                    }
                    changed
                }
                inst.runOnMainSync {
                    val labels=map!!.style!!.getLayerAs<SymbolLayer>("waypoint-road-labels")!!
                    assertEquals(true, labels.textAllowOverlap.value)
                    assertEquals(true, labels.textIgnorePlacement.value)
                    view!!.update(NavState(world = World.NIGHT_CITY), camera, Rect(0, 0, 800, 480), false, true)
                }
                await("restored projected road labels") {
                    var restored=false
                    inst.runOnMainSync {
                        val labels=map?.style?.getLayerAs<SymbolLayer>("waypoint-road-labels")
                        restored=labels!=null && labels.textSize.expression?.toString()==before &&
                            labels.textAllowOverlap.value==false && labels.textIgnorePlacement.value==false
                    }
                    restored
                }
            } finally {
                scenario.onActivity { view?.destroy() }
            }
        }
    }
}
