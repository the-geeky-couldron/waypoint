package com.waypoint.app

import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.*
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Temporary: pictures of the Polish screens. */
@RunWith(AndroidJUnit4::class)
class PolishPicturesTest {
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val device = UiDevice.getInstance(inst)
    private val app = inst.targetContext.applicationContext as WaypointApplication
    private var number = 10
    private fun shot(name: String) { android.os.SystemClock.sleep(1200); device.takeScreenshot(File(inst.targetContext.externalCacheDir, "${number++}-$name.png")) }
    private fun find(text: String, seconds: Int = 8) = device.wait(Until.findObject(By.desc(text)), 1500) ?: device.wait(Until.findObject(By.text(text)), seconds * 1000L)
    private fun tap(text: String): Boolean {
        val found = find(text); if (found == null) { android.util.Log.w("WaypointTrial", "missing: $text"); shot("missing"); return false }
        found.click(); return true
    }
    private fun ActivityScenario<MainActivity>.polish() {
        inst.runOnMainSync { AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags("pl")) }
        waitFor("The app restarts in Polish", 20_000) { var now = ""; onActivity { if (!it.isChangingConfigurations) now = it.getString(R.string.language_tag) }; now == "pl" }
        inst.waitForIdleSync()
    }

    @Test fun a_welcome() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.polish(); shot("welcome")
            for (step in 1..7) {
                device.findObject(By.text("Minecraft"))?.click()
                if (!tap("Dalej")) break
                shot("welcome$step")
            }
        }
    }

    @Test fun b_pages() = runBlocking {
        val world = World.valueOf(InstrumentationRegistry.getArguments().getString("world") ?: "NIGHT_CITY")
        val navigation = app.navigation
        app.markWhatsNewSeen(); app.updateAlerts.markExplained()
        inst.runOnMainSync { navigation.completeOnboarding(listOf(world)); navigation.clearDestination(); navigation.changeWorld(world) }
        app.quests.repository.save(QuestRecord(title = "Podlać kwiaty"))
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.polish(); find("Misje", 15); shot("map")
            if (tap("Misje")) { shot("quests"); if (tap("Podlać kwiaty")) { shot("quest"); device.pressBack() }; if (tap("Dodaj misję")) { shot("editor"); tap("Dodaj szczegóły"); shot("editor2"); device.pressBack(); device.pressBack() } }
            if (tap("Światy")) { shot("worlds"); device.findObject(By.desc(java.util.regex.Pattern.compile("Podgląd motywu .*")))?.click(); shot("world"); device.pressBack() }
            if (tap("Zapisane")) shot("saved")
            if (tap("Mapa")) shot("map2")
            if (tap("Szukaj")) { shot("search"); device.pressBack(); device.pressBack() }
            if (tap("W pobliżu")) { shot("nearby"); device.pressBack() }
            if (tap("Ustawienia")) for (page in 1..9) {
                shot("settings$page")
                device.swipe(device.displayWidth / 2, device.displayHeight * 4 / 5, device.displayWidth / 2, device.displayHeight / 5, 40)
            }
        }
        Unit
    }
}
