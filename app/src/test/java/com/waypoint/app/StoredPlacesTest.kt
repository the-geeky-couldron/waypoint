package com.waypoint.app

import java.util.Locale
import org.junit.Assert.*
import org.junit.Test

class StoredPlacesTest {
    private fun place(id: String) = Place(id, "Place $id", "", Coordinate(1.0, 2.0))
    private fun entry(id: String, lat: String = "1.0") =
        """{"id":"$id","name":"Place $id","address":"","lat":$lat,"lon":2.0,"kind":"place","source":""}"""

    @Test fun oneDamagedEntryDoesNotHideTheOthers() {
        val stored = """[${entry("a")},{"id":"broken"},null,"text",${entry("far", "900")},${entry("b")}]"""
        assertEquals(listOf(place("a"), place("b")), parseStoredPlaces(stored))
    }

    @Test fun missingOrUnreadableStorageIsEmpty() {
        assertTrue(parseStoredPlaces(null).isEmpty())
        assertTrue(parseStoredPlaces("not json").isEmpty())
    }

    @Test fun repeatedIdsAreKeptOnceBecauseListsNeedUniqueKeys() {
        assertEquals(listOf(place("a")), parseStoredPlaces("[${entry("a")},${entry("a")}]"))
    }

    @Test fun undoRestoresTheOriginalPosition() {
        val places = listOf(place("a"), place("b"), place("c"))
        assertEquals(places, (places - place("b")).restoring(place("b"), 1))
        assertEquals("Already saved again", places, places.restoring(place("b"), 0))
        assertEquals("List became shorter", listOf(place("a"), place("c")), listOf(place("a")).restoring(place("c"), 2))
    }

    @Test fun coordinatesKeepADecimalPointInEveryLanguage() {
        val original = Locale.getDefault()
        try {
            Locale.setDefault(Locale.GERMANY)
            assertEquals("52.52000, 13.40500", coordinateText(Coordinate(52.52, 13.405)))
        } finally { Locale.setDefault(original) }
    }

    @Test fun searchPositionIgnoresGpsJitterButFollowsAMove() {
        val start = Coordinate(51.5, -0.12)
        val jitter = Coordinate(51.5005, -0.12)
        val moved = Coordinate(51.503, -0.12)
        assertEquals(start, searchOrigin(null, start))
        assertSame(start, searchOrigin(start, jitter))
        assertSame(start, searchOrigin(start, null))
        assertEquals(moved, searchOrigin(start, moved))
    }
}
