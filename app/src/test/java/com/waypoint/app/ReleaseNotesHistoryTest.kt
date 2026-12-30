package com.waypoint.app

import org.junit.Assert.assertEquals
import org.junit.Test

class ReleaseNotesHistoryTest {
    @Test fun skippedPublishedVersionsAppearInOrder() {
        assertEquals(
            listOf("release-notes-1.5.0.md", "release-notes-2.0.0.md", "release-notes-2.0.1.md", "release-notes-2.5.0.md"),
            releaseNotesAfter(1_001_000, 2_005_000).map { it.asset }
        )
        assertEquals(listOf("release-notes-2.5.0.md"), releaseNotesAfter(2_000_001, 2_005_000).map { it.asset })
        assertEquals(listOf("release-notes-2.5.0.md", "release-notes-2.5.1.md"),
            releaseNotesAfter(2_000_001, 2_005_001).map { it.asset })
        assertEquals(listOf("release-notes-2.5.1.md", "release-notes-2.5.2.md"),
            releaseNotesAfter(2_005_000, 2_005_002).map { it.asset })
        assertEquals(listOf("release-notes-2.5.2.md", "release-notes-2.5.3.md"),
            releaseNotesAfter(2_005_001, 2_005_003).map { it.asset })
        assertEquals(listOf("release-notes-2.5.3.md", "release-notes-2.5.4.md"),
            releaseNotesAfter(2_005_002, 2_005_004).map { it.asset })
        assertEquals(listOf("release-notes-2.5.4.md", "release-notes-2.6.0.md", "release-notes-2.6.5.md"),
            releaseNotesAfter(2_005_003, 2_006_005).map { it.asset })
        assertEquals(listOf("release-notes-2.6.5.md"),
            releaseNotesAfter(2_006_000, 2_006_005).map { it.asset })
        assertEquals(listOf("release-notes-2.8.0.md", "release-notes-2.8.1.md"),
            releaseNotesAfter(2_007_005, 2_008_001).map { it.asset })
        assertEquals(listOf("release-notes-2.8.1.md"),
            releaseNotesAfter(2_008_000, 2_008_001).map { it.asset })
        assertEquals(listOf("release-notes-2.8.1.md", "release-notes-2.8.2.md"),
            releaseNotesAfter(2_008_000, 2_008_002).map { it.asset })
        assertEquals(listOf("release-notes-2.8.2.md"),
            releaseNotesAfter(2_008_001, 2_008_002).map { it.asset })
        assertEquals(listOf("release-notes-2.8.2.md", "release-notes-2.8.3.md"),
            releaseNotesAfter(2_008_001, 2_008_003).map { it.asset })
        assertEquals(listOf("release-notes-2.8.3.md"),
            releaseNotesAfter(2_008_002, 2_008_003).map { it.asset })
        assertEquals(listOf("release-notes-2.8.3.md", "release-notes-2.9.0.md"),
            releaseNotesAfter(2_008_002, 2_009_000).map { it.asset })
        assertEquals(listOf("release-notes-2.9.0.md"),
            releaseNotesAfter(2_008_003, 2_009_000).map { it.asset })
        assertEquals(listOf("release-notes-2.9.0.md", "release-notes-3.0.0.md"),
            releaseNotesAfter(2_008_003, 3_000_000).map { it.asset })
        assertEquals(listOf("release-notes-3.0.0.md"),
            releaseNotesAfter(2_009_000, 3_000_000).map { it.asset })
        assertEquals(listOf("release-notes-3.0.0.md", "release-notes-3.0.1.md"),
            releaseNotesAfter(2_009_000, 3_000_001).map { it.asset })
        assertEquals(listOf("release-notes-3.0.1.md"),
            releaseNotesAfter(3_000_000, 3_000_001).map { it.asset })
        assertEquals(listOf("release-notes-3.0.1.md", "release-notes-3.0.2.md"),
            releaseNotesAfter(3_000_000, 3_000_002).map { it.asset })
        assertEquals(listOf("release-notes-3.0.2.md"),
            releaseNotesAfter(3_000_001, 3_000_002).map { it.asset })
        assertEquals(listOf("release-notes-3.0.2.md", "release-notes-3.0.3.md"),
            releaseNotesAfter(3_000_001, 3_000_003).map { it.asset })
        assertEquals(listOf("release-notes-3.0.3.md"),
            releaseNotesAfter(3_000_002, 3_000_003).map { it.asset })
        assertEquals(emptyList<String>(), releaseNotesAfter(2_005_000, 2_005_000).map { it.asset })
    }
}
