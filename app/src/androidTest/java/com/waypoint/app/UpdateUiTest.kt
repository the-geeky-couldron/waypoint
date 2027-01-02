package com.waypoint.app

import android.content.Intent
import android.os.SystemClock
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class UpdateUiTest {
    @Test fun settingsShowsInstalledVersionAndCompletesManualCheck() {
        val inst = InstrumentationRegistry.getInstrumentation()
        val context = inst.targetContext
        val device = UiDevice.getInstance(inst)
        val prefs=context.getSharedPreferences("waypoint",0)
        val oldOnboarding=prefs.getBoolean("onboardingCompleted",false)
        val oldMapOpened=prefs.getBoolean("mapOpened",false)
        val oldWelcomeVersion=prefs.getInt("welcomeShownVersion",0)
        prefs.edit().putBoolean("onboardingCompleted",true).putBoolean("mapOpened",true)
            .putInt("welcomeShownVersion",BuildConfig.VERSION_CODE).commit()
        val arguments=InstrumentationRegistry.getArguments()
        arguments.getString("day")?.let { day -> holidayClockOverride={ java.time.Instant.parse(day) } }
        try {
        skipFirstRunScreens()
        device.wakeUp()
        context.startActivity(context.packageManager.getLaunchIntentForPackage(context.packageName)!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        assertTrue(device.wait(Until.hasObject(By.pkg(context.packageName)),10000))
        val settings = device.wait(Until.findObject(By.desc("Settings")), 5000)
            ?: device.wait(Until.findObject(By.text("Settings")),5000)
        assertNotNull(settings); settings!!.click()
        scrollTo(device, context.getString(R.string.update_title))
        assertTrue(device.hasObject(By.text(context.getString(R.string.update_installed, BuildConfig.VERSION_NAME))))
        val output = File(context.getExternalFilesDir(null), "readme").apply { mkdirs() }
        device.takeScreenshot(File(output,"updates-settings.png"))
        // The rows above the card change with the date: the holiday theme has one in December. So the title alone does not
        // say that the button under it is on the screen, but the link below the card does.
        fun where(text:Int)=device.findObject(By.text(context.getString(text)))?.visibleBounds
        android.util.Log.i("WaypointTrial","title=${where(R.string.update_title)} button=${where(R.string.update_check) ?: where(R.string.update_check_again)} checking=${where(R.string.update_checking)} link=${where(R.string.update_release_notes)}")
        if(arguments.getString("scroll")!="old")scrollTo(device, context.getString(R.string.update_release_notes))
        // Opening the app already asks GitHub once, so the button may offer a second check. Offline, the check ends with an error.
        val checks = listOf(R.string.update_check, R.string.update_check_again).map(context::getString)
        val ends = checks.drop(1) + listOf(R.string.update_current, R.string.update_download).map(context::getString)
        fun shown(labels: List<String>) = labels.firstNotNullOfOrNull { device.findObject(By.text(it)) }
        // The check from opening the app may still be running, and it may take as long as the one below.
        waitFor("Settings offers an update check", 45_000) { shown(checks) != null }
        retryWhenRedrawn { shown(checks)?.click() }
        waitFor("The update check ends", 45_000) { shown(ends) != null }
        SystemClock.sleep(500);device.takeScreenshot(File(output,"updates-live-check.png"))
        // Back first returns the full-height sheet to half height, then closes it. The page is scrolled, so its heading is
        // out of sight by now; the tabs, which the sheet covers, show that it is gone.
        val tabs = By.text("Worlds")
        repeat(2) { if (!device.hasObject(tabs)) { device.pressBack(); device.wait(Until.hasObject(tabs), 5000) } }
        assertTrue("Back closes the settings", device.hasObject(tabs))
        assertFalse("Nothing of the settings is left", device.hasObject(By.text(context.getString(R.string.settings_title))))
        } finally {
            prefs.edit().putBoolean("onboardingCompleted",oldOnboarding)
                .putBoolean("mapOpened",oldMapOpened).putInt("welcomeShownVersion",oldWelcomeVersion).commit()
        }
    }
}
