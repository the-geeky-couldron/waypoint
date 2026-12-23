package com.waypoint.app

import org.junit.Assert.*
import org.junit.Test

class CarDirectionsSizeTest {
    @Test fun standardKeepsTheExistingScale() {
        for ((width, height) in listOf(800 to 400, 1920 to 1080, 400 to 480, 1280 to 400))
            assertEquals(carHudScale(width, height), carGuidanceScale(CarDirectionsSize.STANDARD, width, height), .001f)
    }
    @Test fun largerSizesGrowOnAWideDisplay() {
        val scales = CarDirectionsSize.entries.map { carGuidanceScale(it, 1920, 1080) }
        assertEquals(scales.sorted().distinct(), scales)
        assertEquals(3.2f, scales.last(), .001f)
    }
    @Test fun enlargedPanelStaysAboveTheVehicleAndInsideThePane() {
        for (width in 400..1920 step 80) for (height in 300..1080 step 60) {
            val base = carHudScale(width, height)
            val scale = carGuidanceScale(CarDirectionsSize.EXTRA_LARGE, width, height)
            assertTrue(scale >= base)
            if (scale > base) {
                assertTrue((CAR_GUIDANCE_MARGIN + CAR_GUIDANCE_TALL_HEIGHT) * scale <= height * .55f + .5f)
                assertTrue((CAR_GUIDANCE_WIDTH + 2 * CAR_GUIDANCE_MARGIN) * scale <= width + .5f)
            }
        }
    }
    @Test fun unknownPreferenceFallsBackAndTheCarRowCycles() {
        assertEquals(CarDirectionsSize.STANDARD, carDirectionsSizeFromPreference("HUGE"))
        assertEquals(CarDirectionsSize.LARGE, carDirectionsSizeFromPreference("LARGE"))
        assertEquals(CarDirectionsSize.STANDARD, CarDirectionsSize.EXTRA_LARGE.next())
    }
}
