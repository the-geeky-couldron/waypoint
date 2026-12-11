package com.waypoint.app

import org.json.JSONArray
import org.json.JSONObject
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.PropertyFactory.textSize
import org.maplibre.android.style.layers.PropertyFactory.textAllowOverlap
import org.maplibre.android.style.layers.PropertyFactory.textIgnorePlacement
import org.maplibre.android.style.layers.SymbolLayer
import kotlin.math.max
import kotlin.math.roundToInt

/** Scale by the actual display's longest dimension in dp, with bounded, stable steps. */
internal const val DEFAULT_ADAPTIVE_NAME_STRENGTH = 30
internal const val ROAD_LABEL_OVERLAP_MIN_SCALE = 1.15f
internal val POI_LABEL_SIZE_STOPS = listOf(12f to 11f, 16f to 12f, 18f to 14f, 20f to 16f)
internal val NEARBY_LABEL_SIZE_STOPS = listOf(13f to 11f, 15f to 12f, 17f to 13f, 19f to 14f, 21f to 15f)

internal fun enlargedRoadLabelsMayOverlap(scale: Float): Boolean =
    scale >= ROAD_LABEL_OVERLAP_MIN_SCALE

internal fun adaptiveMapLabelScale(enabled: Boolean, widthDp: Float, heightDp: Float, strength: Int): Float {
    if (!enabled) return 1f
    val longest = max(widthDp, heightDp).takeIf { it.isFinite() && it > 0f } ?: 400f
    val screenBoost = .1f + ((longest - 400f) / 1000f).coerceIn(0f, .6f)
    return 1f + (screenBoost * strength.coerceIn(0, 100)).roundToInt() / 100f
}

/** Original zoom expressions are retained so toggling never compounds sizes. */
internal class AdaptiveMapLabels(styleJson: String) {
    private var roadAllowOverlap = false
    private var roadIgnorePlacement = false
    private val _unsupportedLayerIds = mutableSetOf<String>()
    val unsupportedLayerIds: Set<String> get() = _unsupportedLayerIds
    private val sizes = buildMap<String, Any> {
        val layers = JSONObject(styleJson).getJSONArray("layers")
        for (i in 0 until layers.length()) {
            val layer = layers.getJSONObject(i)
            if (layer.optString("type") != "symbol") continue
            val layout = layer.optJSONObject("layout") ?: continue
            if (!layout.has("text-field")) continue
            if (layer.optString("id") == "waypoint-road-labels") {
                roadAllowOverlap = layout.optBoolean("text-allow-overlap", false)
                roadIgnorePlacement = layout.optBoolean("text-ignore-placement", false)
            }
            val size = layout.opt("text-size")
            when (size) {
                is Number -> put(layer.getString("id"), size.toFloat())
                is JSONArray -> if (isSupportedMapLabelExpression(size))
                    put(layer.getString("id"), size.toString())
                else _unsupportedLayerIds += layer.getString("id")
                null -> continue
                else -> _unsupportedLayerIds += layer.getString("id")
            }
        }
    }

    fun apply(style: Style, scale: Float) {
        sizes.forEach { (id, original) ->
            val layer = style.getLayerAs<SymbolLayer>(id) ?: return@forEach
            when (original) {
                is Float -> layer.setProperties(textSize(original * scale))
                is String -> layer.setProperties(textSize(scaledMapLabelExpression(original, scale)))
            }
        }
        val enlargedOverlap = enlargedRoadLabelsMayOverlap(scale)
        val allowOverlap = roadAllowOverlap || enlargedOverlap
        style.getLayerAs<SymbolLayer>("waypoint-road-labels")?.setProperties(
            textAllowOverlap(allowOverlap),
            textIgnorePlacement(roadIgnorePlacement || (!roadAllowOverlap && enlargedOverlap)),
        )
    }
}

private fun isSupportedMapLabelExpression(expression: JSONArray): Boolean =
    expression.optString(0) == "interpolate" &&
        expression.optJSONArray(2)?.optString(0) == "zoom" &&
        expression.length() >= 7 &&
        (expression.length() - 3) % 2 == 0

internal fun scaledMapLabelExpression(original: String, scale: Float): Expression {
    val expression = JSONArray(original)
    if (scale != 1f) {
        for (index in 4 until expression.length() step 2) {
            expression.put(index, JSONArray().put("*").put(expression.get(index)).put(scale.toDouble()))
        }
    }
    return Expression.Converter.convert(expression.toString())
}

internal fun mapLabelSize(stops: List<Pair<Float, Float>>, scale: Float): Expression =
    Expression.interpolate(Expression.linear(), Expression.zoom(),
        *stops.map { (zoom, size) -> Expression.stop(zoom, size * scale) }.toTypedArray())
