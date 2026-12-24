package com.waypoint.app

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.util.DisplayMetrics
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class VehicleMarkerTest {
    @Test fun everyWorldHasUnclippedCarAndMotorcycleArtworkAtCarDisplayDensity() {
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        val folder=File(context.getExternalFilesDir(null),"vehicle-markers").apply { mkdirs() }
        val gallery=Bitmap.createBitmap(1800,((World.entries.size+4)/5)*216,Bitmap.Config.ARGB_8888).apply { density=DisplayMetrics.DENSITY_DEFAULT }
        val canvas=Canvas(gallery)
        val paint=Paint(Paint.ANTI_ALIAS_FLAG)
        World.entries.forEachIndexed { index,world ->
            val x=index%5*360f;val y=index/5*216f
            val dark=index%2==0
            paint.color=if(dark)Color.rgb(28,39,43) else Color.rgb(231,224,201)
            canvas.drawRect(x,y,x+360,y+216,paint)
            paint.color=if(dark)Color.WHITE else Color.rgb(26,35,39)
            paint.textSize=14f
            canvas.drawText(world.title,x+12,y+24,paint)
            listOf(TravelMode.CAR,TravelMode.MOTORCYCLE,TravelMode.BICYCLE).forEachIndexed { column,mode ->
                val bitmap=mapVehicle(world,mode)
                assertEquals("${world.file} $mode width on the map",PLAYER_ICON_DP,mapWidth(bitmap),.1f)
                assertEquals(96*MARKER_DETAIL,bitmap.width);assertEquals(104*MARKER_DETAIL,bitmap.height)
                val pixels=IntArray(bitmap.width*bitmap.height);bitmap.getPixels(pixels,0,bitmap.width,0,0,bitmap.width,bitmap.height)
                assertTrue("${world.file} $mode is visible",pixels.count { Color.alpha(it)>0 }>400*MARKER_DETAIL*MARKER_DETAIL)
                for(px in 0 until bitmap.width) {
                    assertEquals("${world.file} $mode clipped top",0,Color.alpha(bitmap.getPixel(px,0)))
                    assertEquals("${world.file} $mode clipped bottom",0,Color.alpha(bitmap.getPixel(px,bitmap.height-1)))
                }
                for(py in 0 until bitmap.height) {
                    assertEquals("${world.file} $mode clipped side",0,Color.alpha(bitmap.getPixel(0,py)))
                    assertEquals("${world.file} $mode clipped side",0,Color.alpha(bitmap.getPixel(bitmap.width-1,py)))
                }
                canvas.drawBitmap(bitmap,null,RectF(x+12+column*120,y+44,x+108+column*120,y+148),null)
                paint.textSize=12f
                canvas.drawText(mode.label.uppercase(),x+12+column*120,y+181,paint)
                File(folder,"${world.file}-${mode.name.lowercase()}.png").outputStream().use {
                    bitmap.compress(Bitmap.CompressFormat.PNG,100,it)
                }
                bitmap.recycle()
            }
        }
        File(folder,"all-world-vehicles.png").outputStream().use { gallery.compress(Bitmap.CompressFormat.PNG,100,it) }
        gallery.recycle()
    }

    @Test fun themedMountsAndTravelModeSelectionReplaceOnlyKnownHeadingArrows() {
        assertEquals(WorldTransport.HORSE,World.OLD_WEST.vehicleLivery().car)
        assertEquals(WorldTransport.MINECART,World.PIXEL.vehicleLivery().car)
        assertEquals(WorldTransport.SHIP,World.SEA_CHART.vehicleLivery().car)
        assertEquals(WorldTransport.BROOM,World.HOGWARTS.vehicleLivery().bike)
        assertEquals("vehicle-car",playerMarkerImage(TravelMode.CAR,true))
        assertEquals("vehicle-bike",playerMarkerImage(TravelMode.MOTORCYCLE,true))
        assertEquals("vehicle-bicycle",playerMarkerImage(TravelMode.BICYCLE,true))
        assertEquals("nav-arrow",playerMarkerImage(TravelMode.WALK,true))
        assertEquals("position-uncertain",playerMarkerImage(TravelMode.CAR,false))
    }

    @Test fun nightCityUsesOneClippedSafeCaretForEveryTravelMode() {
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        TravelMode.entries.forEach { mode ->
            assertEquals("$mode known heading","nav-arrow",playerMarkerImage(World.NIGHT_CITY,mode,true))
            assertEquals("$mode unknown heading","position-uncertain",playerMarkerImage(World.NIGHT_CITY,mode,false))
        }
        assertEquals("vehicle-car",playerMarkerImage(World.OLD_WEST,TravelMode.CAR,true))

        val bitmap=mapPlayer(context,World.NIGHT_CITY)
        assertEquals(96,bitmap.width)
        assertEquals(104,bitmap.height)
        assertEquals("Night City caret width on the map",PLAYER_ICON_DP,mapWidth(bitmap),.1f)
        val pixels=IntArray(bitmap.width*bitmap.height)
        bitmap.getPixels(pixels,0,bitmap.width,0,0,bitmap.width,bitmap.height)
        assertTrue("Night City caret is visible",pixels.count { Color.alpha(it)>0 }>1000)
        assertEquals("Night City caret stays open",0,Color.alpha(bitmap.getPixel(48,65)))
        for(x in 0 until bitmap.width) {
            assertEquals(0,Color.alpha(bitmap.getPixel(x,0)))
            assertEquals(0,Color.alpha(bitmap.getPixel(x,bitmap.height-1)))
        }
        for(y in 0 until bitmap.height) {
            assertEquals(0,Color.alpha(bitmap.getPixel(0,y)))
            assertEquals(0,Color.alpha(bitmap.getPixel(bitmap.width-1,y)))
        }
        val procedural=mapPlayer(World.NIGHT_CITY)
        assertFalse("Night City loads its dedicated asset",bitmap.sameAs(procedural))
        procedural.recycle()
        bitmap.recycle()
    }

    @Test fun everyMarkerHasTheSameSizeOnEveryPhone() {
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        World.entries.forEach { world ->
            for(night in listOf(false,true)) {
                assertEquals("${world.file} destination",DESTINATION_ICON_DP,mapWidth(mapDestination(context,world,night)),.2f)
                for(kind in listOf("place","restaurant","fuel","office"))
                    assertEquals("${world.file} $kind",POI_ICON_DP,mapWidth(mapPoi(context,kind,world,night)),.2f)
            }
            assertEquals("${world.file} position",PLAYER_ICON_DP,mapWidth(mapPlayer(context,world)),.1f)
            assertEquals("${world.file} quest",QUEST_ICON_DP,mapWidth(mapQuestMarker(world)),.1f)
        }
    }

    /** The width MapLibre gives a picture, in dp. */
    private fun mapWidth(bitmap:Bitmap)=bitmap.width*DisplayMetrics.DENSITY_DEFAULT/bitmap.density.toFloat()
}
