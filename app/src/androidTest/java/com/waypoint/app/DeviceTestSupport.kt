package com.waypoint.app

import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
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
    if (android.os.Build.VERSION.SDK_INT >= 33) inst.uiAutomation.grantRuntimePermission(name, android.Manifest.permission.POST_NOTIFICATIONS)
}

/** Runs [block] with animations on, whatever the device is set to, and puts the setting back. */
internal fun withAnimations(device: UiDevice, block: () -> Unit) {
    val before = device.executeShellCommand("settings get global animator_duration_scale").trim()
    device.executeShellCommand("settings put global animator_duration_scale 1")
    try { block() } finally {
        device.executeShellCommand(if (before.toFloatOrNull() == null) "settings delete global animator_duration_scale"
            else "settings put global animator_duration_scale $before")
    }
}
