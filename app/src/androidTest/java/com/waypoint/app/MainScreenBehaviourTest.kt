package com.waypoint.app

import android.content.Context
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import com.waypoint.app.places.NearbyPlace
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView

class MainScreenBehaviourTest {
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val context = inst.targetContext
    private val app = context.applicationContext as WaypointApplication
    private val device = UiDevice.getInstance(inst)
    private val prefs = context.getSharedPreferences("waypoint", Context.MODE_PRIVATE)
    private lateinit var original: NavState

    @Suppress("UNCHECKED_CAST")
    private val state = NavigationController::class.java.getDeclaredField("_state")
        .apply { isAccessible = true }.get(app.navigation) as MutableStateFlow<NavState>

    @Before fun openOnTheMap() {
        prefs.edit().putBoolean("onboardingCompleted", true).putBoolean("mapOpened", true)
            .putInt("welcomeShownVersion", BuildConfig.VERSION_CODE).commit()
        app.markWhatsNewSeen()
        app.updateAlerts.markExplained()
        original = state.value
        device.wakeUp()
    }

    @After fun restore() { inst.runOnMainSync { app.navigation.stopNavigation(); state.value = original } }

    private fun find(selector: BySelector, what: String): UiObject2 =
        device.wait(Until.findObject(selector), 10_000) ?: throw AssertionError("$what is missing")

    /** Opens Settings and returns its list, not a scrollable view of the map screen beneath the sheet. */
    private fun openSettings(): UiObject2 {
        val title = By.text(context.getString(R.string.settings_title))
        find(By.desc(context.getString(R.string.nav_settings)).pkg(context.packageName), "Settings button").click()
        find(title, "Settings page")
        device.waitForIdle()
        return find(By.scrollable(true).hasDescendant(title), "Settings list")
    }

    /** The sheet opens at half height, so lower rows need a scroll and a moment to settle. */
    private fun findRow(list: UiObject2, text: String): UiObject2 {
        val row = By.text(text)
        fun look(): UiObject2? {
            if (Build.VERSION.SDK_INT >= 33) inst.uiAutomation.clearCache()
            return device.wait(Until.findObject(row), 1_500)
        }
        look()?.let { return it }
        // A slow emulator can shorten a swipe, so allow spare ones and look again after every one.
        repeat(16) {
            // The default margins are relative, so the swipe stays long enough on a small screen.
            list.scroll(Direction.DOWN, .6f)
            look()?.let { return it }
        }
        val seen = device.findObjects(By.pkg(context.packageName)).mapNotNull { runCatching { it.text }.getOrNull() }
        throw AssertionError("$text is missing. List: ${runCatching { list.visibleBounds }.getOrNull()}. On screen: $seen")
    }

    /** A new screen once waited for the system bars without end and stayed empty, for example after the text size changed. */
    @Test fun theRecreatedScreenIsNotEmpty() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            val settings = By.desc(context.getString(R.string.nav_settings)).pkg(context.packageName)
            find(settings, "Settings button")
            repeat(3) {
                scenario.recreateAndWait(device)
                find(settings, "Settings button after the screen was recreated")
            }
        }
    }

    @Test fun backAsksBeforeEndingATrip() {
        val end = Coordinate(51.5014, -0.1419)
        ActivityScenario.launch(MainActivity::class.java).use {
            inst.runOnMainSync {
                app.navigation.setVisible(false)
                state.value = state.value.copy(fix = Coordinate(51.5081, -0.1280), gpsReady = true, navigating = true,
                    selected = Place("back-test", "Demonstration", "Synthetic place", end))
            }
            val question = By.text(context.getString(R.string.route_end_question))
            find(By.desc(context.getString(R.string.route_end_description)), "End navigation button")
            device.pressBack()
            find(question, "End navigation question")
            assertTrue("Back must not stop the trip by itself", state.value.navigating)
            find(By.text(context.getString(R.string.route_keep)), "Keep navigating").click()
            assertTrue("The question must close", device.wait(Until.gone(question), 5_000))
            assertTrue(state.value.navigating)
            device.pressBack()
            find(question, "End navigation question")
            find(By.text(context.getString(R.string.route_end_description)), "End navigation").click()
            assertTrue("Confirming must end the trip", waitUntil(5_000) { !state.value.navigating && state.value.selected == null })
        }
    }

    @Test fun backFromASettingsPageReturnsToSettings() {
        ActivityScenario.launch(MainActivity::class.java).use {
            val list = openSettings()
            val row = By.text(context.getString(R.string.settings_offline_maps))
            findRow(list, context.getString(R.string.settings_offline_maps)).click()
            val offlinePage = By.text(context.getString(R.string.offline_heading))
            find(offlinePage, "Offline maps page")
            device.pressBack()
            assertTrue("Back must leave the offline maps page", device.wait(Until.gone(offlinePage), 5_000))
            find(row, "The same Settings row after Back")
            device.pressBack()
            assertTrue("A second Back must close Settings", device.wait(Until.gone(row), 5_000))
        }
    }

    @Test fun settingsRowTogglesFromItsLabel() {
        val before = state.value.imperial
        ActivityScenario.launch(MainActivity::class.java).use {
            val list = openSettings()
            try {
                findRow(list, context.getString(R.string.settings_imperial)).click()
                assertTrue("Tapping the label must switch units", waitUntil(5_000) { state.value.imperial != before })
            } finally {
                inst.runOnMainSync { if (state.value.imperial != before) app.navigation.toggleUnits() }
            }
        }
    }

    @Test fun nearbyPinOpensAPlaceThatLoadedAfterTheMap() {
        val center = Coordinate(51.5081, -0.1280)
        val place = NearbyPlace("late-place", "Demonstration", center, "cafe", "food", "", null, null, null, "Test", 1.0)
        val places = mutableStateOf<List<NearbyPlace>>(emptyList())
        var opened: NearbyPlace? = null
        var map: MapLibreMap? = null
        var view: MapView? = null
        var replaced: MapView? = null
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                app.navigation.setVisible(false)
                // The main screen's own map stays attached for a moment and never loads once it is replaced.
                replaced = findMap(activity.window.decorView)
                activity.setContent {
                    WorldMap(NavState(), {}, {}, Modifier.fillMaxSize(), cameraCenterOverride = center, cameraZoomOverride = 17.0,
                        cameraTiltOverride = 0.0, nearbyPlaces = places.value, onNearbyPlaceClick = { opened = it })
                }
            }
            assertTrue("Map was not composed", waitUntil(10_000) {
                scenario.onActivity { view = findMap(it.window.decorView)?.takeIf { found -> found !== replaced } }
                view != null
            })
            scenario.onActivity { view!!.getMapAsync { map = it } }
            assertTrue("Map did not load", waitUntil(20_000) {
                var ready = false
                scenario.onActivity { ready = map?.style != null }
                ready
            })
            // The pin is drawn from local data, so this does not wait for online map tiles.
            scenario.onActivity { places.value = listOf(place) }
            var x = 0
            var y = 0
            assertTrue("The pin was not drawn", waitUntil(30_000) {
                var drawn = false
                scenario.onActivity {
                    val point = map!!.projection.toScreenLocation(LatLng(center.lat, center.lon))
                    drawn = map!!.queryRenderedFeatures(point, "nearby-place-marker").isNotEmpty()
                    val origin = IntArray(2).also(view!!::getLocationOnScreen)
                    x = origin[0] + point.x.toInt()
                    y = origin[1] + point.y.toInt()
                }
                drawn
            })
            device.click(x, y)
            assertTrue("The pin must open its own place", waitUntil(5_000) { opened?.id == place.id })
        }
    }

    private fun waitUntil(timeoutMs: Long, condition: () -> Boolean): Boolean {
        val deadline = SystemClock.elapsedRealtime() + timeoutMs
        while (SystemClock.elapsedRealtime() < deadline) {
            if (condition()) return true
            SystemClock.sleep(100)
        }
        return condition()
    }

    private fun findMap(view: View): MapView? {
        if (view is MapView) return view
        if (view is ViewGroup) for (index in 0 until view.childCount) findMap(view.getChildAt(index))?.let { return it }
        return null
    }
}
