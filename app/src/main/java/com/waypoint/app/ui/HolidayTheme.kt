package com.waypoint.app

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.delay
import java.time.Instant

/** UTC instant when the seasonal visuals shift from Christmas into New Year 2027. */
internal val HOLIDAY_NEW_YEAR_START_UTC: Instant = Instant.parse("2026-12-27T00:00:00Z")

/** Exact UTC/GMT instant when the seasonal theme and festive launcher icon auto-disappear. */
internal val HOLIDAY_THEME_END_UTC: Instant = Instant.parse("2027-01-02T00:00:00Z")

internal const val HOLIDAY_THEME_PREF_KEY = "holidayThemeEnabled"

internal enum class HolidayPhase { NONE, CHRISTMAS, NEW_YEAR }

internal data class HolidayPalette(
    val page: Color,
    val surface: Color,
    val surfaceDeep: Color,
    val accent: Color,
    val accentHover: Color,
    val festiveRed: Color,
    val paper: Color,
    val muted: Color,
    val quiet: Color,
    val outline: Color,
)

internal data class HolidayThemeState(
    val windowPhase: HolidayPhase = HolidayPhase.NONE,
    val userEnabled: Boolean = true,
) {
    val effectivePhase: HolidayPhase get() = if (userEnabled) windowPhase else HolidayPhase.NONE
    val isWindowOpen: Boolean get() = windowPhase != HolidayPhase.NONE
    val isActive: Boolean get() = effectivePhase != HolidayPhase.NONE
    val palette: HolidayPalette get() = holidayPaletteFor(effectivePhase)
}

/** Test hook: pins UTC time so unit tests and captures can verify Christmas, New Year and post-cutoff states. */
@Volatile internal var holidayClockOverride: (() -> Instant)? = null

internal fun currentHolidayInstant(): Instant = holidayClockOverride?.invoke() ?: Instant.now()

internal fun holidayPhaseAt(now: Instant = currentHolidayInstant()): HolidayPhase = when {
    !now.isBefore(HOLIDAY_THEME_END_UTC) -> HolidayPhase.NONE
    !now.isBefore(HOLIDAY_NEW_YEAR_START_UTC) -> HolidayPhase.NEW_YEAR
    else -> HolidayPhase.CHRISTMAS
}

internal fun isHolidayWindowActive(now: Instant = currentHolidayInstant()): Boolean =
    holidayPhaseAt(now) != HolidayPhase.NONE

internal fun effectiveHolidayPhase(
    now: Instant = currentHolidayInstant(),
    userEnabled: Boolean = true,
): HolidayPhase = if (userEnabled) holidayPhaseAt(now) else HolidayPhase.NONE

internal fun nextHolidayBoundaryDelayMs(now: Instant = currentHolidayInstant()): Long? {
    val next = when {
        now.isBefore(HOLIDAY_NEW_YEAR_START_UTC) -> HOLIDAY_NEW_YEAR_START_UTC
        now.isBefore(HOLIDAY_THEME_END_UTC) -> HOLIDAY_THEME_END_UTC
        else -> return null
    }
    val remaining = next.toEpochMilli() - now.toEpochMilli()
    return remaining.coerceIn(1_000L, 60_000L)
}

internal fun holidayPaletteFor(phase: HolidayPhase): HolidayPalette = when (phase) {
    HolidayPhase.CHRISTMAS -> HolidayPalette(
        page = Color(0xFF0E1913),
        surface = Color(0xFF17271E),
        surfaceDeep = Color(0xFF111E17),
        accent = Color(0xFFF2CD6B),
        accentHover = Color(0xFFFFE59A),
        festiveRed = Color(0xFFD94446),
        paper = Color(0xFFF7F6EE),
        muted = Color(0xFFB7C7BC),
        quiet = Color(0xFF9EB3A5),
        outline = Color(0xFF3F5948),
    )
    HolidayPhase.NEW_YEAR -> HolidayPalette(
        page = Color(0xFF0D141C),
        surface = Color(0xFF16202C),
        surfaceDeep = Color(0xFF101822),
        accent = Color(0xFFF5D576),
        accentHover = Color(0xFFFFEEB0),
        festiveRed = Color(0xFFE6B655),
        paper = Color(0xFFF7F6EE),
        muted = Color(0xFFB7C3CE),
        quiet = Color(0xFF9AAAB8),
        outline = Color(0xFF425163),
    )
    HolidayPhase.NONE -> HolidayPalette(
        page = WaypointColors.page,
        surface = WaypointColors.surface,
        surfaceDeep = WaypointColors.surfaceDeep,
        accent = WaypointColors.accent,
        accentHover = WaypointColors.accentHover,
        festiveRed = WaypointColors.accent,
        paper = WaypointColors.paper,
        muted = WaypointColors.muted,
        quiet = WaypointColors.quiet,
        outline = Color(0xFF51594B),
    )
}

internal fun isHolidayThemeUserEnabled(context: Context): Boolean =
    context.getSharedPreferences("waypoint", Context.MODE_PRIVATE)
        .getBoolean(HOLIDAY_THEME_PREF_KEY, true)

internal fun setHolidayThemeUserEnabled(context: Context, enabled: Boolean) {
    context.getSharedPreferences("waypoint", Context.MODE_PRIVATE)
        .edit()
        .putBoolean(HOLIDAY_THEME_PREF_KEY, enabled)
        .apply()
}

internal val LocalHolidayTheme = compositionLocalOf { HolidayThemeState() }

/** Tracks the UTC holiday phase and auto-reverts right at 2027-01-02T00:00:00Z even while open. */
@Composable
internal fun HolidayThemeClock(
    userEnabled: Boolean,
    content: @Composable () -> Unit,
) {
    var windowPhase by remember { mutableStateOf(holidayPhaseAt()) }
    LaunchedEffect(Unit) {
        while (true) {
            val now = currentHolidayInstant()
            windowPhase = holidayPhaseAt(now)
            val waitMs = nextHolidayBoundaryDelayMs(now) ?: break
            delay(waitMs)
        }
    }
    CompositionLocalProvider(
        LocalHolidayTheme provides HolidayThemeState(windowPhase = windowPhase, userEnabled = userEnabled),
        content = content,
    )
}
