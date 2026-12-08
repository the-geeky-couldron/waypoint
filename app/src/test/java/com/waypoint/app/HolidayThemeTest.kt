package com.waypoint.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZonedDateTime

class HolidayThemeTest {
    @Test fun christmasPhaseActiveBeforeDec27Utc() {
        val instants = listOf(
            Instant.parse("2026-12-05T00:00:00Z"),
            Instant.parse("2026-12-25T12:00:00Z"),
            Instant.parse("2026-12-26T23:59:59.999Z"),
        )
        instants.forEach { now ->
            assertEquals(HolidayPhase.CHRISTMAS, holidayPhaseAt(now))
            assertTrue(isHolidayWindowActive(now))
            assertEquals(HOLIDAY_LAUNCHER_ALIAS, desiredLauncherAlias(now, userEnabled = true))
        }
    }

    @Test fun newYearPhaseActiveFromDec27ThroughJan1Utc() {
        val instants = listOf(
            Instant.parse("2026-12-27T00:00:00Z"),
            Instant.parse("2026-12-31T23:59:59Z"),
            Instant.parse("2027-01-01T00:00:00Z"),
            Instant.parse("2027-01-01T23:59:59.999Z"),
        )
        instants.forEach { now ->
            assertEquals(HolidayPhase.NEW_YEAR, holidayPhaseAt(now))
            assertTrue(isHolidayWindowActive(now))
            assertEquals(HOLIDAY_LAUNCHER_ALIAS, desiredLauncherAlias(now, userEnabled = true))
        }
    }

    @Test fun autoDisappearsAtExactJan2MidnightGmt() {
        val instants = listOf(
            Instant.parse("2027-01-02T00:00:00Z"),
            Instant.parse("2027-01-02T00:00:00.001Z"),
            Instant.parse("2027-06-15T12:00:00Z"),
        )
        instants.forEach { now ->
            assertEquals(HolidayPhase.NONE, holidayPhaseAt(now))
            assertFalse(isHolidayWindowActive(now))
            assertEquals(DEFAULT_LAUNCHER_ALIAS, desiredLauncherAlias(now, userEnabled = true))
            assertEquals(DEFAULT_LAUNCHER_ALIAS, desiredLauncherAlias(now, userEnabled = false))
            assertNull(nextHolidayBoundaryDelayMs(now))
        }
    }

    @Test fun expirationFollowsStrictGmtAcrossTimezones() {
        val beforeIst = ZonedDateTime.parse("2027-01-02T05:29:59+05:30").toInstant()
        val atIst = ZonedDateTime.parse("2027-01-02T05:30:00+05:30").toInstant()
        assertEquals(HolidayPhase.NEW_YEAR, holidayPhaseAt(beforeIst))
        assertEquals(HolidayPhase.NONE, holidayPhaseAt(atIst))

        val beforeEst = ZonedDateTime.parse("2027-01-01T18:59:59-05:00").toInstant()
        val atEst = ZonedDateTime.parse("2027-01-01T19:00:00-05:00").toInstant()
        assertEquals(HolidayPhase.NEW_YEAR, holidayPhaseAt(beforeEst))
        assertEquals(HolidayPhase.NONE, holidayPhaseAt(atEst))
    }

    @Test fun userOptOutDisablesVisualsAndIconWhileSettingsToggleDisappearsAfterCutoff() {
        val christmas = Instant.parse("2026-12-24T18:00:00Z")
        val optedOutState = HolidayThemeState(windowPhase = holidayPhaseAt(christmas), userEnabled = false)
        assertTrue(optedOutState.isWindowOpen)
        assertFalse(optedOutState.isActive)
        assertEquals(HolidayPhase.NONE, optedOutState.effectivePhase)
        assertEquals(DEFAULT_LAUNCHER_ALIAS, desiredLauncherAlias(christmas, userEnabled = false))

        val afterCutoff = Instant.parse("2027-01-02T00:00:00Z")
        val expiredState = HolidayThemeState(windowPhase = holidayPhaseAt(afterCutoff), userEnabled = true)
        assertFalse(expiredState.isWindowOpen)
        assertFalse(expiredState.isActive)
        assertEquals(HolidayPhase.NONE, expiredState.effectivePhase)
    }

    @Test fun boundaryDelayTightensNearTransitionsAndStopsAfterExpiration() {
        assertEquals(60_000L, nextHolidayBoundaryDelayMs(Instant.parse("2026-12-10T00:00:00Z")))
        assertEquals(10_000L, nextHolidayBoundaryDelayMs(Instant.parse("2026-12-26T23:59:50Z")))
        assertEquals(15_000L, nextHolidayBoundaryDelayMs(Instant.parse("2027-01-01T23:59:45Z")))
        assertEquals(1_000L, nextHolidayBoundaryDelayMs(Instant.parse("2027-01-01T23:59:59.500Z")))
        assertNull(nextHolidayBoundaryDelayMs(Instant.parse("2027-01-02T00:00:00Z")))
    }

    @Test fun postCutoffPaletteMatchesDefaultBrandAndDiffersFromHolidayPhases() {
        val defaultPalette = holidayPaletteFor(HolidayPhase.NONE)
        val christmasPalette = holidayPaletteFor(HolidayPhase.CHRISTMAS)
        val newYearPalette = holidayPaletteFor(HolidayPhase.NEW_YEAR)

        assertEquals(WaypointColors.page, defaultPalette.page)
        assertEquals(WaypointColors.accent, defaultPalette.accent)
        assertNotEquals(defaultPalette.accent, christmasPalette.accent)
        assertNotEquals(christmasPalette.page, newYearPalette.page)
    }
}
