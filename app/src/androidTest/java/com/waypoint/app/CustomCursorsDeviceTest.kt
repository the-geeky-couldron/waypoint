package com.waypoint.app

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Color
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class CustomCursorsDeviceTest {
    private val inst=InstrumentationRegistry.getInstrumentation()
    private val context=inst.targetContext
    private val created=mutableListOf<String>()
    private fun save(name: String, bytes: ByteArray)=CustomCursors.save(context,name,bytes).also { created+=it }
    private fun preferences()=context.getSharedPreferences("custom-cursor-test",0)

    @After fun removeCreated() {
        created.forEach { CustomCursors.delete(context,it) }
        preferences().edit().clear().commit()
    }

    /** Tall picture: red top half, transparent bottom half. */
    private fun picture(width: Int=300, height: Int=600): ByteArray {
        val bitmap=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888)
        for(y in 0 until height/2)for(x in 0 until width)bitmap.setPixel(x,y,Color.RED)
        return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG,100,it) }.toByteArray()
    }

    @Test fun pictureKeepsTransparencyAndTurnsClockwise() = runBlocking {
        val model=save("My arrow.png",picture())
        val upright=requireNotNull(CustomCursors.loadPicture(context,model,0,100))
        assertEquals(50 to 100,upright.width to upright.height)
        assertEquals(255,Color.alpha(upright.getPixel(25,20)))
        assertEquals(0,Color.alpha(upright.getPixel(25,80)))
        val turned=requireNotNull(CustomCursors.loadPicture(context,model,1,100))
        assertEquals(100 to 50,turned.width to turned.height)
        assertEquals("The top now points right",255,Color.alpha(turned.getPixel(80,25)))
        assertEquals(0,Color.alpha(turned.getPixel(20,25)))
    }

    @Test fun selectionAndTurnSurviveRestartAndRemovalFallsBack() {
        val app=context.applicationContext as Application
        val model=save("My arrow.png",picture())
        inst.runOnMainSync {
            NavigationController(app,preferencesName="custom-cursor-test").apply { setCursorModel(model);turnCursor(model) }
            val restored=NavigationController(app,preferencesName="custom-cursor-test")
            assertEquals(model,restored.state.value.cursorModel)
            assertEquals(1,restored.state.value.cursorTurn)
            restored.removeCustomCursor(model)
            assertNull(restored.state.value.cursorModel)
            assertFalse(restored.state.value.cursorModelEnabled)
            assertFalse(model in restored.state.value.customCursors)
        }
    }

    @Test fun refusesUnusableFiles() {
        val text=assertThrows(CursorImportException::class.java) { save("notes.png","not a picture".toByteArray()) }
        assertEquals(R.string.cursor_error_type,text.reason)
        val broken=context.assets.open("$CURSOR_MODEL_ASSET_DIRECTORY/Waypoint.glb").use { it.readBytes() }.dropLast(4).toByteArray()
        val model=assertThrows(CursorImportException::class.java) { save("broken.glb",broken) }
        assertEquals(R.string.cursor_error_model,model.reason)
    }

    @Test fun importedModelRenders() {
        val bytes=context.assets.open("$CURSOR_MODEL_ASSET_DIRECTORY/Waypoint.glb").use { it.readBytes() }
        val model=save("Mine.glb",bytes)
        val done=CountDownLatch(1)
        var image: Bitmap?=null
        var error: String?=null
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity -> activity.setContent {
                CursorModelView(model,Modifier.size(128.dp).graphicsLayer { alpha=0f },
                    onSnapshot={image=it;done.countDown()},onError={error=it;done.countDown()})
            } }
            assertTrue("Snapshot completes",done.await(20,TimeUnit.SECONDS))
        }
        assertNull(error)
        assertTrue(requireNotNull(image).hasVisiblePixels())
    }
}
