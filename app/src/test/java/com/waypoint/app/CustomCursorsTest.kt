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
    private fun mesh(primitive: String, more: String="", binary: ByteArray, accessors: String): ByteArray {
        val json="""{"asset":{"version":"2.0"},"meshes":[{"primitives":[$primitive]}],"bufferViews":[{"buffer":0,"byteLength":${binary.size}}],"accessors":[$accessors]$more}"""
        val padded=json.padEnd((json.length+3)/4*4,' ').toByteArray()
        return ByteBuffer.allocate(28+padded.size+binary.size).order(ByteOrder.LITTLE_ENDIAN).apply {
            putInt(0x46546c67);putInt(2);putInt(capacity())
            putInt(padded.size);putInt(0x4e4f534a);put(padded)
            putInt(binary.size);putInt(0x004e4942);put(binary)
        }.array()
    }
    private val corners="""{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"}"""
    private fun indexed(vararg order: Int, type: Int=5123): ByteArray {
        val width=when(type) { 5121 -> 1;5123 -> 2;else -> 4 }
        val binary=ByteBuffer.allocate(36+(order.size*width+3)/4*4).order(ByteOrder.LITTLE_ENDIAN).apply {
            position(36)
            for(corner in order)when(width) { 1 -> put(corner.toByte());2 -> putShort(corner.toShort());else -> putInt(corner) }
        }.array()
        return mesh("""{"attributes":{"POSITION":0},"indices":1}""",binary=binary,
            accessors="""$corners,{"bufferView":0,"byteOffset":36,"componentType":$type,"count":${order.size},"type":"SCALAR"}""")
    }
    private fun accepts(bytes: ByteArray)=validateImportedGlb(bytes) { _,_ -> 16 to 16 }
    private fun refuses(bytes: ByteArray) { assertThrows(IllegalArgumentException::class.java) { accepts(bytes) } }

    @Test fun rejectsCornerNumbersPastTheLastCorner() {
        for(type in listOf(5121,5123,5125)) {
            accepts(indexed(0,1,2,type=type))
            refuses(indexed(0,1,3,type=type))
            refuses(indexed(0,200,1,type=type))
        }
        // The highest bit is part of the number, not a minus sign.
        refuses(indexed(0,1,-1,type=5125))
        refuses(indexed(0,1,2,type=5126))
    }
    @Test fun rejectsListsShorterThanTheRendererExpects() {
        val plain=ByteArray(64)
        fun attributes(second: String)=mesh("""{"attributes":{"POSITION":0,"NORMAL":1}}""",binary=plain,accessors="$corners,$second")
        accepts(attributes(corners))
        refuses(attributes(corners.replace("\"count\":3","\"count\":2")))
        refuses(mesh("""{"attributes":{"POSITION":0,"NORMAL":9}}""",binary=plain,accessors=corners))
        refuses(mesh("""{"attributes":{"POSITION":0},"targets":[{"POSITION":1}]}""",binary=plain,
            accessors="$corners,"+corners.replace("\"count\":3","\"count\":1")))
        val matrices="""{"bufferView":0,"componentType":5126,"count":1,"type":"MAT4"}"""
        fun skin(joints: String)=mesh("""{"attributes":{"POSITION":0}}""",""","skins":[{"inverseBindMatrices":1,"joints":[$joints]}]""",plain,"$corners,$matrices")
        accepts(skin("0"))
        refuses(skin("0,0,0"))
    }
    @Test fun rejectsScenesThatNeverEndOrNestTooDeeply() {
        fun nodes(list: String)=glb("""$triangle,"nodes":[$list]""")
        accepts(nodes("""{"children":[1,2]},{"mesh":0},{}"""))
        refuses(nodes("""{"children":[0]}"""))
        refuses(nodes("""{"children":[1]},{"children":[2]},{"children":[1]}"""))
        refuses(nodes("""{},{"children":[2]},{"children":[1]}"""))
        refuses(nodes("""{"children":[7]}"""))
        refuses(nodes("""{"children":[1,1]},{}"""))
        fun chain(length: Int)=nodes((1..length).joinToString(",") { if(it<length)"""{"children":[$it]}""" else "{}" })
        accepts(chain(300))
        refuses(chain(5000))
    }
    /** Deeply nested text would otherwise use up the parser's stack and close the app. */
    @Test fun rejectsDeeplyNestedText() {
        refuses(glb("$triangle,\"extras\":"+"[".repeat(100_000)+"]".repeat(100_000)))
        refuses(glb("$triangle,\"extras\":["+"0,".repeat(600_000)+"0]"))
    }
    @Test fun rejectsManyPicturesFromTheSamePiece() {
        val pictures=List(400) { "{\"bufferView\":0}" }.joinToString(",")
        var opened=0
        val bytes=mesh("",""","images":[$pictures]""",ByteArray(1_000_000),corners)
        assertThrows(IllegalArgumentException::class.java) { validateImportedGlb(bytes) { _,_ -> opened++;1 to 1 } }
        assertTrue("$opened pictures were opened",opened<=10)
    }
    @Test fun includedModelsPassTheChecksForImportedOnes() {
        for(name in listOf("Waypoint","Motorcycle","Bicycle"))accepts(java.io.File("src/main/assets/cursor-models/$name.glb").readBytes())
    }
    /** Damage at any place may be refused or read, but must never close the app. */
    @Test fun damagedModelsNeverCloseTheApp() {
        val random=java.util.Random(20261229)
        for(file in listOf(indexed(0,1,2),java.io.File("src/main/assets/cursor-models/Waypoint.glb").readBytes()))repeat(300) {
            var damaged=file.copyOf()
            repeat(1+random.nextInt(6)) { damaged[random.nextInt(minOf(damaged.size,4000))]=random.nextInt(256).toByte() }
            if(random.nextBoolean())damaged=damaged.copyOf(random.nextInt(damaged.size+1))
            try { accepts(damaged) } catch(_: IllegalArgumentException) {} catch(_: org.json.JSONException) {}
        }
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
