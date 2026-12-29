package com.waypoint.app

import android.os.SystemClock
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.junit.Test
import java.io.File

/** Temporary: photographs every welcome page. */
class WelcomePicturesTrial {
    @Test fun pictures() {
        val inst = InstrumentationRegistry.getInstrumentation()
        val context = inst.targetContext
        val device = UiDevice.getInstance(inst)
        val out = File(context.getExternalFilesDir(null), "pictures").apply { deleteRecursively(); mkdirs() }
        context.getSharedPreferences("waypoint", 0).edit().putBoolean("onboardingCompleted", false).putBoolean("mapOpened", false).commit()
        ActivityScenario.launch(MainActivity::class.java).use {
            fun next() { device.wait(Until.findObject(By.desc("Continue")), 10_000)!!.click(); SystemClock.sleep(2500) }
            fun shot(name: String) { device.takeScreenshot(File(out, "$name.png")) }
            device.wait(Until.hasObject(By.desc("Continue")), 15_000); SystemClock.sleep(2500)
            shot("0"); next(); shot("1"); next(); shot("2"); next()
            device.findObject(By.text("Red Dead Redemption 2")).click(); SystemClock.sleep(500)
            shot("4"); next(); SystemClock.sleep(2500); shot("5"); next(); SystemClock.sleep(2500); shot("6")
        }
    }
}
