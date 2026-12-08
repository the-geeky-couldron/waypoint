package com.waypoint.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Non-exported receiver that reverts the seasonal launcher icon right after 2027-01-02T00:00:00Z
 * and keeps the scheduled expiration alarm restored across reboots, updates, and clock changes.
 */
class HolidayThemeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action !in SUPPORTED_ACTIONS) return
        val app = context.applicationContext as? WaypointApplication
        val navState = app?.navigation?.state?.value
        HolidayIconManager.syncAndSchedule(
            context = context.applicationContext,
            navigating = navState?.navigating == true,
            carConnected = navState?.carConnected == true,
        )
    }

    companion object {
        private val SUPPORTED_ACTIONS = setOf(
            ACTION_HOLIDAY_THEME_EXPIRED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )
    }
}
