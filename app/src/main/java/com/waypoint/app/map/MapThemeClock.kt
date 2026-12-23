package com.waypoint.app

import android.content.Context
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.CompositionLocalProvider
import kotlinx.coroutines.delay
import java.time.LocalTime

/** Shared local-time phase for the map's colors, patterns and HUD surfaces. */
internal val LocalNightMapTheme = compositionLocalOf { false }

/** Automatic follows the clock; Light and Dark keep one map appearance at every hour, on the phone and in the car. */
enum class MapThemeMode(@param:StringRes val label: Int) {
    AUTOMATIC(R.string.settings_map_theme_automatic),
    LIGHT(R.string.settings_map_theme_light),
    DARK(R.string.settings_map_theme_dark),
}

internal fun mapThemeModeFromPreference(value: String?): MapThemeMode =
    MapThemeMode.entries.firstOrNull { it.name == value } ?: MapThemeMode.AUTOMATIC

internal fun isMapNight(mode: MapThemeMode, time: LocalTime = LocalTime.now()): Boolean = when (mode) {
    MapThemeMode.AUTOMATIC -> isNightAtLocalTime(time)
    MapThemeMode.LIGHT -> false
    MapThemeMode.DARK -> true
}

/** In Automatic, the device's local clock drives a quiet switch at 06:00 and 19:00. */
@Composable
internal fun MapThemeClock(mode: MapThemeMode, content: @Composable () -> Unit) {
    var isNight by remember(mode) { mutableStateOf(isMapNight(mode)) }
    LaunchedEffect(mode) {
        while (mode == MapThemeMode.AUTOMATIC) {
            isNight = isMapNight(mode)
            delay(60_000L)
        }
    }
    CompositionLocalProvider(LocalNightMapTheme provides isNight, content = content)
}

/** Test hook: pins the map to day or night so documentation captures do not depend on the hour. */
@Volatile internal var mapThemeNightOverride: Boolean? = null

internal fun isNightAtLocalTime(time: LocalTime = LocalTime.now()): Boolean =
    mapThemeNightOverride ?: (time.hour >= 19 || time.hour < 6)

/** Machine Atlas keeps its paper palette and marker assets when the clock turns dark. */
internal fun effectiveNightMapTheme(world: World, night: Boolean): Boolean =
    night && world != World.NIER

internal fun mapThemeStyleFile(world: World, night: Boolean, tilted: Boolean): String {
    val effectiveNight = effectiveNightMapTheme(world, night)
    return when {
        world == World.DIVISION && tilted -> if (effectiveNight) "division_holo_night" else "division_holo"
        world == World.DIVISION -> if (effectiveNight) "division_night" else "division"
        effectiveNight -> "${world.file}_night"
        else -> world.file
    }
}

internal fun resolveMapThemeStyleFile(
    world: World,
    night: Boolean,
    tilted: Boolean,
    availableFiles: Set<String>,
): String {
    val requested = mapThemeStyleFile(world, night, tilted)
    if (requested in availableFiles) return requested
    val flatStyle = world.file
    if (flatStyle in availableFiles) return flatStyle
    return flatStyle
}

internal fun mapThemeStyleFiles(context: Context): Set<String> =
    context.assets.list("styles").orEmpty()
        .filter { it.endsWith(".json") }
        .map { it.removeSuffix(".json") }
        .toSet()
