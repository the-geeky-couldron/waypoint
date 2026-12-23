package com.waypoint.app.places

import org.junit.Assert.*
import org.junit.Test

/** The script is a raw string, so its patterns reach the page exactly as written. */
class PhotoScraperTest {
    private val script = photoScraper("place", "bridge")
    private fun pattern(start: String, end: String) =
        Regex(script.substringAfter(start, "").substringBefore(end).also { assertTrue("Missing $start", it.isNotEmpty()) })

    @Test fun photoButtonsAreFoundInsideLongerLabels() {
        val label = pattern("if(/", "/.test(label)")
        listOf("photos", "all photos", "see photos", "photo of the entrance").forEach { assertTrue(it, label.containsMatchIn(it)) }
        assertFalse(label.containsMatchIn("photography shop"))
    }

    @Test fun photoAddressesAskForAModestSize() {
        val sized = pattern("found[k].replace(/", "/,'=w640-h480'")
        assertEquals("https://x/p=w640-h480", "https://x/p=w4032-h3024-k-no".replace(sized, "=w640-h480"))
        val square = pattern("'=w640-h480').replace(/", "/,'=s640'")
        assertEquals("https://x/p=s640", "https://x/p=s4096-k".replace(square, "=s640"))
    }
}
