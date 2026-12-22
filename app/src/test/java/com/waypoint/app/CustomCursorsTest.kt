package com.waypoint.app

import org.junit.Assert.*
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class CustomCursorsTest {
    private val triangle=""""bufferViews":[{"buffer":0,"byteLength":36}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"}]"""

    private fun glb(extra: String, binary: Int=36): ByteArray {
        val json="""{"asset":{"version":"2.0"},"meshes":[{}],$extra}"""
        val padded=json.padEnd((json.length+3)/4*4,' ').toByteArray()
        return ByteBuffer.allocate(28+padded.size+binary).order(ByteOrder.LITTLE_ENDIAN).apply {
            putInt(0x46546c67);putInt(2);putInt(capacity())
            putInt(padded.size);putInt(0x4e4f534a);put(padded)
            putInt(binary);putInt(0x004e4942)
        }.array()
    }
    private fun rejects(extra: String, size: Pair<Int,Int>?=16 to 16) {
        assertThrows(extra,IllegalArgumentException::class.java) { validateImportedGlb(glb(extra)) { _,_ -> size } }
    }

    @Test fun namesStayReadableAndSafe() {
        assertEquals("My car (2)",customCursorLabel("My car (2).png"))
        assertEquals("etc passwd",customCursorLabel("../../etc/passwd.glb"))
        assertEquals("मेरी कार",customCursorLabel("मेरी कार.png"))
        assertEquals("Cursor",customCursorLabel(null))
        assertEquals("Cursor",customCursorLabel("~~.png"))
        assertEquals(40,customCursorLabel("a".repeat(300)).length)
    }
    @Test fun customIdsShowOnlyTheirLabel() {
        val id=CUSTOM_CURSOR_PREFIX+"01234567-89ab-cdef-0123-456789abcdef~My car.png"
        assertEquals("My car",cursorModelDisplayName(id))
        assertTrue(isPictureCursor(id))
        assertFalse(isPictureCursor("Waypoint.glb"))
        assertFalse(isPictureCursor(id.replace(".png",".glb")))
    }
    @Test fun acceptsOrdinaryModel() { validateImportedGlb(glb(triangle)) { _,_ -> null } }
    @Test fun rejectsGeometryOutsideTheFile() {
        rejects(triangle.replace("\"byteLength\":36","\"byteLength\":4000"))
        rejects(triangle.replace("\"count\":3","\"count\":4"))
        rejects(triangle.replace("\"bufferView\":0","\"bufferView\":7"))
        rejects(triangle.replace("\"count\":3","\"byteOffset\":9223372036854775800,\"count\":3"))
        rejects(triangle.replace("\"count\":3","\"sparse\":{},\"count\":3"))
    }
    @Test fun rejectsModelsThatWouldExhaustMemory() {
        rejects(""""accessors":[{"componentType":5126,"count":2000000000,"type":"VEC3"}]""")
        val image="$triangle,\"images\":[{\"bufferView\":0}]"
        validateImportedGlb(glb(image)) { _,_ -> 1024 to 1024 }
        rejects(image,20000 to 20000)
        rejects(image,null)
    }
    @Test fun importedModelsFaceTheDirectionOfTravel() {
        fun turn(quarters: Int, x: Float, y: Float, z: Float): List<Float> {
            val m=importedCursorAxes(quarters)
            return (0..2).map { m[it]*x+m[4+it]*y+m[8+it]*z+0f }
        }
        // glTF forward is +Z and up is +Y; the bundled models use +Y forward and +Z up.
        assertEquals(listOf(0f,1f,0f),turn(0,0f,0f,1f))
        assertEquals(listOf(0f,0f,1f),turn(0,0f,1f,0f))
        assertEquals(listOf(1f,0f,0f),turn(1,0f,0f,1f))
        assertEquals(listOf(0f,-1f,0f),turn(2,0f,0f,1f))
        assertEquals(listOf(0f,1f,0f),turn(4,0f,0f,1f))
        for(quarters in 0..3)assertEquals(listOf(0f,0f,1f),turn(quarters,0f,1f,0f))
    }
}
