package com.waypoint.app

import org.junit.Assert.*
import org.junit.Test

class QuestColorsTest {
    @Test fun machineAtlasRetainsItsRustAndPaperPaletteAtNight() {
        val day = hudPalette(World.NIER,false)
        assertEquals(day,hudPalette(World.NIER,true))
        assertEquals(androidx.compose.ui.graphics.Color(0xFF793D2B),day.accent)
        assertEquals(androidx.compose.ui.graphics.Color(0xF7D8D4BC),day.panel)
    }

    @Test fun taskTextAndActionsRemainReadableInEveryWorld() {
        World.entries.forEach { world ->
            listOf(false,true).forEach { night ->
                val palette = hudPalette(world,night)
                val surface = palette.panel.copy(alpha = 1f)
                val accentContrast=questContrast(palette.accent,surface)
                assertTrue("${world.name} night=$night theme accent contrast=$accentContrast",accentContrast>=4.5f)
                assertTrue("${world.name} night=$night muted labels",questContrast(palette.muted,surface)>=4.5f)
                listOf(palette.foreground, palette.muted, palette.accent).forEach { ink ->
                    assertTrue("${world.name} night=$night readable task ink", questContrast(questInk(ink, surface), surface) >= 4.5f)
                }
                val primary = questInk(palette.accent, surface)
                assertTrue("${world.name} night=$night button label", questContrast(questInk(surface, primary), primary) >= 4.5f)
            }
        }
    }

    /** The saved places keep a dark page in every world, while the search page takes the world's own colour. */
    @Test fun placeNamesRemainReadableInEveryWorld() {
        val pages = listOf(Ink) + listOf(HolidayPhase.CHRISTMAS, HolidayPhase.NEW_YEAR).map { holidayPaletteFor(it).page }
        World.entries.forEach { world ->
            listOf(false,true).forEach { night ->
                val palette = hudPalette(world,night)
                (pages + palette.panel.copy(alpha = 1f)).forEach { surface ->
                    val (name,detail) = placeRowInk(palette,surface)
                    assertTrue("${world.name} night=$night name on $surface",questContrast(name,surface)>=4.5f)
                    assertTrue("${world.name} night=$night address on $surface",questContrast(detail,surface)>=4.5f)
                }
            }
        }
        val paper = hudPalette(World.NIER,false)
        assertEquals("Colours that already read well stay as they are",paper.foreground,placeRowInk(paper,paper.panel.copy(alpha = 1f)).first)
    }
}
