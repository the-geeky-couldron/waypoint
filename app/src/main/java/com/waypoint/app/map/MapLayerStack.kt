package com.waypoint.app

import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.FillExtrusionLayer
import org.maplibre.android.style.layers.Layer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.PropertyFactory.lineColor
import org.maplibre.android.style.layers.PropertyFactory.lineDasharray
import org.maplibre.android.style.layers.PropertyFactory.lineOpacity
import org.maplibre.android.style.layers.SymbolLayer

/** Put 3D buildings above roads and routes while keeping street names readable. */
internal fun Style.raiseBuildingExtrusionsAboveRoads() {
    val roadLabels = getLayer("waypoint-road-labels") ?: return
    getLayers().filterIsInstance<FillExtrusionLayer>().forEach { extrusion ->
        removeLayer(extrusion)
        addLayerBelow(extrusion, roadLabels.id)
    }
}

/** Route paint covers the roads, but passes behind 3D buildings and under every name and place symbol. */
internal fun Style.addRouteLayerBelowBuildings(layer: Layer) {
    val above = getLayers().firstOrNull { it is FillExtrusionLayer || it is SymbolLayer }
    if (above == null) addLayer(layer) else addLayerBelow(layer, above.id)
}

/** How strongly the route shows through a building that stands in front of it. */
internal const val ROUTE_BEHIND_BUILDINGS_OPACITY = .6f

/**
 * A second, fainter route line over the buildings, so a tower never hides the next turn. It has the colour of the
 * route line, so it only shows where a building covers that line. Maps without 3D buildings do not need it.
 */
internal fun Style.addRouteLayerOverBuildings(layer: LineLayer) {
    val lastExtrusion = getLayers().lastOrNull { it is FillExtrusionLayer } ?: return
    addLayerAbove(layer.withProperties(lineOpacity(ROUTE_BEHIND_BUILDINGS_OPACITY)), lastExtrusion.id)
}

/** Keep the route line and its copy over the buildings in the same colour, pattern and strength. */
internal fun Style.styleRouteLine(line: String, overBuildings: String, color: String, dash: Array<Float>, opacity: Float) {
    getLayerAs<LineLayer>(line)?.setProperties(lineColor(color), lineOpacity(opacity), lineDasharray(dash))
    getLayerAs<LineLayer>(overBuildings)?.setProperties(
        lineColor(color), lineOpacity(opacity * ROUTE_BEHIND_BUILDINGS_OPACITY), lineDasharray(dash))
}
