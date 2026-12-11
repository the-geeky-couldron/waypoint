package com.waypoint.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.assertFalse
import org.junit.Test

class AdaptiveMapLabelsTest {
    @Test fun scalingIsOptionalBoundedAndUsesBothOrientations() {
        assertEquals(1f, adaptiveMapLabelScale(false, 1600f, 900f, 100), .001f)
        assertEquals(1f, adaptiveMapLabelScale(true, 800f, 480f, 0), .001f)
        assertEquals(1.15f, adaptiveMapLabelScale(true, 800f, 480f, 30), .001f)
        assertEquals(1.5f, adaptiveMapLabelScale(true, 800f, 480f, 100), .001f)
        assertEquals(1.5f, adaptiveMapLabelScale(true, 480f, 800f, 100), .001f)
        assertEquals(1.7f, adaptiveMapLabelScale(true, 3000f, 2000f, 100), .001f)
        assertEquals(1.1f, adaptiveMapLabelScale(true, 0f, 0f, 100), .001f)
    }

    @Test fun originalZoomStopsAreScaledWithoutChangingZoom() {
        val expression = mapLabelSize(listOf(8f to 10f, 18f to 12f), 1.5f).toString()
        assertTrue(expression, expression.contains("15.0"))
        assertTrue(expression, expression.contains("18.0"))
        assertTrue(expression, expression.contains("8.0"))
    }

    @Test fun unsupportedLabelExpressionsAreSkipped() {
        val labels=AdaptiveMapLabels(
            """{"layers":[{"id":"future-label","type":"symbol","layout":{"text-field":"name","text-size":["step",["zoom"],10,12,16]}}]}"""
        )
        assertEquals(setOf("future-label"),labels.unsupportedLayerIds)
    }

    @Test fun roadLabelOverlapRequiresMeaningfulEnlargement() {
        assertFalse(enlargedRoadLabelsMayOverlap(1.03f))
        assertTrue(enlargedRoadLabelsMayOverlap(ROAD_LABEL_OVERLAP_MIN_SCALE))
    }
}
