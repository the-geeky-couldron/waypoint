package com.waypoint.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import java.time.Instant

internal const val DEFAULT_LAUNCHER_ALIAS = "com.waypoint.app.MainActivityDefault"
internal const val HOLIDAY_LAUNCHER_ALIAS = "com.waypoint.app.MainActivityHoliday"
internal const val ACTION_HOLIDAY_THEME_EXPIRED = "com.waypoint.app.action.HOLIDAY_THEME_EXPIRED"

private const val HOLIDAY_ALARM_REQUEST_CODE = 20270102

/** Pure decision rule for which launcher alias should be active at a given UTC instant. */
internal fun desiredLauncherAlias(
    now: Instant = currentHolidayInstant(),
    userEnabled: Boolean = true,
): String = if (effectiveHolidayPhase(now, userEnabled) != HolidayPhase.NONE) {
    HOLIDAY_LAUNCHER_ALIAS
} else {
    DEFAULT_LAUNCHER_ALIAS
}

internal object HolidayIconManager {
    private fun expirationPendingIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            HOLIDAY_ALARM_REQUEST_CODE,
            Intent(context, HolidayThemeReceiver::class.java).setAction(ACTION_HOLIDAY_THEME_EXPIRED),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun isEffectivelyEnabled(
        pm: PackageManager,
        component: ComponentName,
        manifestDefaultEnabled: Boolean,
    ): Boolean = when (pm.getComponentEnabledSetting(component)) {
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED_USER,
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED_UNTIL_USED -> false
        else -> manifestDefaultEnabled
    }

    /**
     * Switches between the festive and default launcher aliases idempotently.
     * Enables the target alias before disabling the previous alias with DONT_KILL_APP.
     * Returns true only when component state was actually updated.
     */
    fun syncLauncherIcon(context: Context, now: Instant = currentHolidayInstant()): Boolean = runCatching {
        val appContext = context.applicationContext
        val pm = appContext.packageManager
        val pkg = appContext.packageName
        val userEnabled = isHolidayThemeUserEnabled(appContext)
        val wantHoliday = desiredLauncherAlias(now, userEnabled) == HOLIDAY_LAUNCHER_ALIAS

        val holidayAlias = ComponentName(pkg, HOLIDAY_LAUNCHER_ALIAS)
        val defaultAlias = ComponentName(pkg, DEFAULT_LAUNCHER_ALIAS)

        val holidayEnabled = isEffectivelyEnabled(pm, holidayAlias, manifestDefaultEnabled = true)
        val defaultEnabled = isEffectivelyEnabled(pm, defaultAlias, manifestDefaultEnabled = false)

        if (wantHoliday && holidayEnabled && !defaultEnabled) return false
        if (!wantHoliday && !holidayEnabled && defaultEnabled) return false

        val toEnable = if (wantHoliday) holidayAlias else defaultAlias
        val toDisable = if (wantHoliday) defaultAlias else holidayAlias
        pm.setComponentEnabledSetting(
            toEnable,
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        pm.setComponentEnabledSetting(
            toDisable,
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
        true
    }.getOrDefault(false)

    /** Never toggle launcher aliases while guiding or projected to Android Auto. */
    fun syncIfSafe(
        context: Context,
        navigating: Boolean,
        carConnected: Boolean,
        now: Instant = currentHolidayInstant(),
    ): Boolean {
        if (navigating || carConnected) return false
        return syncLauncherIcon(context, now)
    }

    /**
     * Schedules an inexact wakeup right after 2027-01-02T00:00:00Z so the festive launcher
     * icon reverts automatically even if the user does not open the app on Jan 2.
     */
    fun scheduleExpirationAlarm(context: Context, now: Instant = currentHolidayInstant()) {
        runCatching {
            val appContext = context.applicationContext
            val alarms = appContext.getSystemService(AlarmManager::class.java) ?: return
            val intent = expirationPendingIntent(appContext)
            if (!now.isBefore(HOLIDAY_THEME_END_UTC)) {
                alarms.cancel(intent)
                return
            }
            alarms.setAndAllowWhileIdle(
                AlarmManager.RTC,
                HOLIDAY_THEME_END_UTC.toEpochMilli(),
                intent,
            )
        }
    }

    fun syncAndSchedule(
        context: Context,
        navigating: Boolean = false,
        carConnected: Boolean = false,
        now: Instant = currentHolidayInstant(),
    ) {
        scheduleExpirationAlarm(context, now)
        syncIfSafe(context, navigating = navigating, carConnected = carConnected, now = now)
    }
}
