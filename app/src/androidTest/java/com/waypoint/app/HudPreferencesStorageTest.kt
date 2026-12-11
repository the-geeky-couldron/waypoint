package com.waypoint.app

import android.app.Application
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.cancel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HudPreferencesStorageTest {
    @Test fun mapControlPresetsPersistAndOriginalSideResets() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.applicationContext as Application
        val prefs = app.getSharedPreferences("hud-presets-test", 0)
        prefs.edit().clear().commit()
        val repository = object : NavigationRepository {
            override suspend fun search(query: String, near: Coordinate): List<Place> = emptyList()
            override suspend fun reverse(point: Coordinate): String = "Example place"
            override suspend fun route(from: Coordinate, to: Coordinate, mode: TravelMode): RoadRoute =
                error("No route expected")
        }
        val controllers = mutableListOf<NavigationController>()
        fun newController(): NavigationController = NavigationController(app, repository, "hud-presets-test", null)
            .also { controllers += it }
        fun field(controller: NavigationController, name: String) = controller.javaClass
            .getDeclaredField(name).apply { isAccessible = true }.get(controller)
        try {
            instrumentation.runOnMainSync {
                val first = newController()
                assertEquals(HudSize.STANDARD, first.state.value.hudSize)
                assertNull(first.state.value.hudSide)
                assertEquals(false, first.state.value.adaptiveNameSize)
                assertEquals(DEFAULT_ADAPTIVE_NAME_STRENGTH, first.state.value.adaptiveNameStrength)
                first.setHudSize(HudSize.LARGE)
                first.setHudSide(HudSide.LEFT)
                first.setAdaptiveNameSize(true)
                first.setAdaptiveNameStrength(70)
            }
            assertEquals("LARGE", prefs.getString("hudSize", null))
            assertEquals("LEFT", prefs.getString("hudSide", null))
            assertEquals(true, prefs.getBoolean("adaptiveNameSize", false))
            assertEquals(70, prefs.getInt("adaptiveNameStrength", -1))

            instrumentation.runOnMainSync {
                val restored = newController()
                assertEquals(HudSize.LARGE, restored.state.value.hudSize)
                assertEquals(HudSide.LEFT, restored.state.value.hudSide)
                assertEquals(true, restored.state.value.adaptiveNameSize)
                assertEquals(70, restored.state.value.adaptiveNameStrength)
                restored.setAdaptiveNameSize(false)
                restored.setHudSide(null)
            }
            assertNull(prefs.getString("hudSide", null))
            assertEquals(false, prefs.getBoolean("adaptiveNameSize", true))
        } finally {
            instrumentation.runOnMainSync {
                controllers.forEach { controller ->
                    (field(controller, "scope") as CoroutineScope).cancel()
                    (field(controller, "guidance") as FerrostarGuidance).shutdown()
                }
            }
            prefs.edit().clear().commit()
        }
    }
}
