package com.waypoint.app

import org.junit.Assert.*
import org.junit.Test

class QuestMapPinsTest {
    private val library = QuestRecord(id = "a", title = "Visit the library", latitude = 51.5, longitude = -.12)

    @Test fun onlyActiveQuestsWithAValidPlaceAppear() {
        val pins = questMapPins(listOf(library, library.copy(id = "done", completedAt = 1L),
            library.copy(id = "nowhere", latitude = null), library.copy(id = "invalid", latitude = 120.0)))
        assertEquals(listOf(QuestMapPin("a", "Visit the library", Coordinate(51.5, -.12))), pins)
    }
    @Test fun longTitlesAreShortenedForTheMap() {
        val title = questMapPins(listOf(library.copy(title = "x".repeat(160)))).single().title
        assertEquals(40, title.length)
        assertTrue(title.endsWith("…"))
    }
    @Test fun oneQuestOpensDirectlyAndOverlappingQuestsOpenTheList() {
        assertEquals("a", questToOpen(listOf("a", "a")))
        assertNull(questToOpen(listOf("a", "b")))
        assertNull(questToOpen(emptyList()))
    }
}
