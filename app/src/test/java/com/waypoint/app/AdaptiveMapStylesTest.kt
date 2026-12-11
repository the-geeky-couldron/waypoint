package com.waypoint.app

import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AdaptiveMapStylesTest {
    @Test fun everyBundledStyleHasSupportedLabelSizes() {
        val stylesDirectory=File("src/main/assets/styles")
        val styles=stylesDirectory.listFiles().orEmpty().filter { it.extension=="json" }
        assertTrue("No map styles found in ${stylesDirectory.absolutePath}",styles.isNotEmpty())
        styles.forEach { file ->
            val labels=AdaptiveMapLabels(file.readText())
            assertTrue("${file.name} has unsupported text-size expressions: ${labels.unsupportedLayerIds}",
                labels.unsupportedLayerIds.isEmpty())
        }
    }

    @Test fun scalingPreservesZoomAndDataDependentStops() {
        val original = """["interpolate",["linear"],["zoom"],8,["match",["get","class"],"city",15,10],18,12]"""
        val scaled = JSONArray(scaledMapLabelExpression(original, 1.5f).toString())
        assertEquals("interpolate", scaled.getString(0))
        assertEquals("zoom", scaled.getJSONArray(2).getString(0))
        assertEquals(8, scaled.getInt(3))
        assertEquals("*", scaled.getJSONArray(4).getString(0))
        assertEquals("match", scaled.getJSONArray(4).getJSONArray(1).getString(0))
        assertEquals(1.5, scaled.getJSONArray(4).getDouble(2), 0.001)
        val restored = JSONArray(scaledMapLabelExpression(original, 1f).toString())
        assertEquals("match", restored.getJSONArray(4).getString(0))
        assertEquals(12, restored.getInt(6))
    }
}
