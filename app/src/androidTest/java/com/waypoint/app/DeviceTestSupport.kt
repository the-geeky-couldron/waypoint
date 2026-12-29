package com.waypoint.app

import android.Manifest
import android.animation.ValueAnimator
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.StaleObjectException
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.maplibre.android.maps.MapLibreMap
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
    if (Build.VERSION.SDK_INT >= 33) inst.uiAutomation.grantRuntimePermission(name, Manifest.permission.POST_NOTIFICATIONS)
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
    val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
    fun shown(): Boolean {
        // From Android 13 on, the test can otherwise keep looking at the page as it was before the scroll.
        if (Build.VERSION.SDK_INT >= 33) automation.clearCache()
        return device.wait(Until.hasObject(By.text(text)), 1000)
    }
    // Half a page at a time, with a moment to settle, so that nothing slips past unseen.
    repeat(16) {
        if (shown()) return
        retryWhenRedrawn { device.findObject(By.scrollable(true))?.scroll(Direction.DOWN, .5f) }
    }
    assertTrue("$text is on the page", shown())
}

/**
 * Shows [content] in place of the app's page and returns the map in it once its style has loaded.
 * The app's own map stays attached for a moment and never loads after that, so it must not be taken by mistake.
 */
internal fun ActivityScenario<MainActivity>.showMap(content: @Composable () -> Unit): Pair<MapView, MapLibreMap> {
    var replaced: MapView? = null
    var view: MapView? = null
    var map: MapLibreMap? = null
    onActivity { activity ->
        (activity.application as WaypointApplication).navigation.setVisible(false)
        replaced = findMapView(activity.window.decorView)
        activity.setContent(content = content)
    }
    waitFor("The map of this test is on the screen") {
        onActivity { activity -> view = findMapView(activity.window.decorView)?.takeIf { it !== replaced } }
        view != null
    }
    onActivity { view!!.getMapAsync { map = it } }
    waitFor("The map style has loaded", 45_000) {
        var loaded = false
        onActivity { loaded = map?.style != null }
        loaded
    }
    return view!! to map!!
}

/** Android stops an app that loses a permission, so a test that needs location off can only run before those that allow it. */
internal fun requireLocationOff() {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val allowed = listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        .any { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
    assertFalse("Location must be off for this test: run it on a fresh install, before the tests that allow location", allowed)
}

/** Temporary: waits for the map and tells what every thread does while it is not there. */
internal fun stuckTrial(device: UiDevice) {
    val tag = "WaypointStuck"
    val start = SystemClock.elapsedRealtime()
    val inst = InstrumentationRegistry.getInstrumentation()
    val app = inst.targetContext.applicationContext as WaypointApplication
    var done = false
    val watcher = Thread {
        for (at in longArrayOf(2500, 5000, 9000, 15000, 25000)) {
            while (!done && SystemClock.elapsedRealtime() - start < at) SystemClock.sleep(50)
            if (done) return@Thread
            android.util.Log.w(tag, "AT $at onboardingDone=${app.navigation.hasCompletedOnboarding()}")
            Thread.getAllStackTraces().filterKeys { it.name == "main" || it.name.startsWith("GLThread") || it.name.contains("ender") || it.name.contains("Map") }
                .forEach { (thread, stack) -> android.util.Log.w(tag, "STACK ${thread.name} ${thread.state}: " + stack.take(16).joinToString(" < ") { it.className.substringAfterLast('.') + "." + it.methodName + ":" + it.lineNumber }) }
        }
    }.apply { start() }
    var told = 0
    var open = false
    while (!open && SystemClock.elapsedRealtime() - start < 30_000) {
        open = device.hasObject(By.text("Worlds"))
        val waited = SystemClock.elapsedRealtime() - start
        if (!open && waited > 6000L * (told + 1)) {
            told++
            fun texts() = device.findObjects(By.pkg(inst.targetContext.packageName)).mapNotNull { runCatching { it.text ?: it.contentDescription }.getOrNull() }.distinct().take(14)
            android.util.Log.w(tag, "SEES at $waited: ${texts()}")
            if (told == 2) { inst.uiAutomation.clearCache(); android.util.Log.w(tag, "SEES after clearing the cache: ${texts()}") }
        }
        SystemClock.sleep(50)
    }
    done = true
    android.util.Log.w(tag, "OPEN=$open after ${SystemClock.elapsedRealtime() - start} ms, told=$told")
    assertTrue("The map opens after the welcome pages", open)
}
