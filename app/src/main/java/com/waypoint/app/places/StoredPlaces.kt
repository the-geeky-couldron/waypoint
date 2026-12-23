package com.waypoint.app

import java.util.Locale
import org.json.JSONArray

/** Reads saved places one by one, so a damaged entry cannot take the others with it. */
internal fun parseStoredPlaces(stored: String?): List<Place> {
    val entries = runCatching { JSONArray(stored ?: "[]") }.getOrNull() ?: return emptyList()
    return (0 until entries.length()).mapNotNull { index ->
        runCatching {
            val entry = entries.getJSONObject(index)
            Place(entry.getString("id"), entry.getString("name"), entry.getString("address"),
                Coordinate(entry.getDouble("lat"), entry.getDouble("lon")), entry.optString("kind", "place"), entry.optString("source"))
        }.getOrNull()?.takeIf { it.point.isValid() }
    }.distinctBy { it.id }
}

/** Puts a removed place back where it was, unless it has been saved again since. */
internal fun List<Place>.restoring(place: Place, index: Int): List<Place> =
    if (any { it.id == place.id }) this else toMutableList().apply { add(index.coerceIn(0, size), place) }

/** Always a decimal point: a decimal comma would make "52,5, 13,4" unreadable. */
internal fun coordinateText(point: Coordinate, decimals: Int = 5): String =
    String.format(Locale.ROOT, "%.${decimals}f, %.${decimals}f", point.lat, point.lon)

private const val SEARCH_MOVE_METERS = 250.0

/** Keeps offline suggestions steady while GPS updates arrive; only a real move changes the search position. */
internal fun searchOrigin(previous: Coordinate?, fix: Coordinate?): Coordinate? = when {
    fix == null -> previous
    previous == null || distance(previous, fix) >= SEARCH_MOVE_METERS -> fix
    else -> previous
}
