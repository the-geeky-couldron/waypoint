package com.waypoint.app

import android.animation.ValueAnimator
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.StaleObjectException
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.junit.Assert.assertTrue
import org.maplibre.android.maps.MapView

/** Skips the welcome pages, the release notes and the update question, which cover the map on a fresh install. */
internal fun skipFirstRunScreens() {
    val inst = InstrumentationRegistry.getInstrumentation()
    val app = inst.targetContext.applicationContext as WaypointApplication
    inst.runOnMainSync { app.navigation.completeOnboarding(app.navigation.favoriteWorlds()) }
    app.markWhatsNewSeen()
    app.updateAlerts.markExplained()
}

/** Waits for a result instead of a fixed time, because an emulator draws much more slowly than a phone. */
internal fun waitFor(what: String, timeoutMs: Long = 10_000, condition: () -> Boolean) {
    val deadline = SystemClock.elapsedRealtime() + timeoutMs
    var met = condition()
    while (!met && SystemClock.elapsedRealtime() < deadline) {
        SystemClock.sleep(50)
        met = condition()
    }
    assertTrue("Timed out after $timeoutMs ms: $what", met)
}

internal fun findMapView(view: View): MapView? {
    if (view is MapView) return view
    if (view is ViewGroup) for (index in 0 until view.childCount) findMapView(view.getChildAt(index))?.let { return it }
    return null
}

/** Lets the separate Preview copy show notifications. Android stops an app that loses a permission, so this is never undone. */
internal fun allowPreviewNotifications() {
    val inst = InstrumentationRegistry.getInstrumentation()
    val name = inst.targetContext.packageName
    check(name.endsWith(".preview"))
    if (Build.VERSION.SDK_INT >= 33) inst.uiAutomation.grantRuntimePermission(name, android.Manifest.permission.POST_NOTIFICATIONS)
}

/** Runs [block] with animations on, whatever the device is set to, and puts the setting back. */
internal fun withAnimations(device: UiDevice, block: () -> Unit) {
    val before = device.executeShellCommand("settings get global animator_duration_scale").trim()
    device.executeShellCommand("settings put global animator_duration_scale 1")
    try {
        waitFor("Android turned animations on") { ValueAnimator.areAnimatorsEnabled() }
        block()
    } finally {
        device.executeShellCommand(if (before.toFloatOrNull() == null) "settings delete global animator_duration_scale"
            else "settings put global animator_duration_scale $before")
    }
}

/** Android covers the first full-screen page on a new device with its own "Viewing full screen" hint. */
internal fun closeFullScreenHint(device: UiDevice) {
    if (device.wait(Until.hasObject(By.text("Viewing full screen")), 2000)) device.findObject(By.text("Got it"))?.click()
}

/** Tries again when the screen redraws between finding a control and using it. */
internal fun <T> retryWhenRedrawn(action: () -> T): T {
    repeat(4) { try { return action() } catch (_: StaleObjectException) { SystemClock.sleep(150) } }
    return action()
}

/** Recreates the screen, as a rotation does, and waits until the new one is there. */
internal fun ActivityScenario<*>.recreateAndWait(device: UiDevice) {
    val inst = InstrumentationRegistry.getInstrumentation()
    recreate()
    // From Android 13 on, the test can otherwise keep looking at the window that is gone.
    if (Build.VERSION.SDK_INT >= 33) inst.uiAutomation.clearCache()
    assertTrue("The recreated screen appears", device.wait(Until.hasObject(By.pkg(inst.targetContext.packageName)), 10_000))
}

/** Scrolls the open page down to [text]: a sheet opens at half height, so lower rows start off the screen. */
internal fun scrollTo(device: UiDevice, text: String) {
    repeat(16) {
        if (device.wait(Until.hasObject(By.text(text)), 1000)) return
        retryWhenRedrawn { device.findObject(By.scrollable(true))?.scroll(Direction.DOWN, .6f) }
    }
    assertTrue("$text is on the page", device.hasObject(By.text(text)))
}
