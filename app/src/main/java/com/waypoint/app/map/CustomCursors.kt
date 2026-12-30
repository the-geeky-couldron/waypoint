package com.waypoint.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.provider.OpenableColumns
import androidx.annotation.StringRes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID

internal const val CUSTOM_CURSOR_PREFIX = "custom/"
internal const val MAX_CUSTOM_CURSORS = 12
private const val MAX_CURSOR_PICTURE_SIDE = 256
private const val MAX_CURSOR_VERTICES = 3_000_000L
private const val MAX_CURSOR_PARTS = 20_000
private const val MAX_CURSOR_NODE_DEPTH = 512
private const val MAX_CURSOR_TEXTURE_SIDE = 4096
private const val MAX_CURSOR_TEXTURE_PIXELS = 32L * 1024 * 1024

internal class CursorImportException(@param:StringRes val reason: Int) : Exception()

/** Cursor ids are a bundled file name, or [CUSTOM_CURSOR_PREFIX] and an imported file name. */
internal fun isCustomCursor(model: String): Boolean = model.startsWith(CUSTOM_CURSOR_PREFIX)
internal fun isPictureCursor(model: String): Boolean = isCustomCursor(model) && model.endsWith(".png")

private val customCursorFile = Regex("[a-f0-9-]{36}~[^/\\\\]{1,40}\\.(png|glb)")

/** The original file name, kept readable but safe to use inside our own file name. */
internal fun customCursorLabel(displayName: String?): String =
    displayName.orEmpty().substringBeforeLast('.').replace(Regex("[^\\p{L}\\p{M}\\p{N}_()-]")," ").trim().replace(Regex(" +")," ").take(40).trim().ifEmpty { "Cursor" }

internal fun isGlb(bytes: ByteArray): Boolean =
    bytes.size>=4 && ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).int==0x46546c67

/**
 * The renderer reads this file in native code, so sizes and offsets that would exhaust memory or leave the file
 * are refused first. [imageSize] returns the width and height of an embedded texture, or null if unreadable.
 */
internal fun validateImportedGlb(bytes: ByteArray, imageSize: (offset: Int, length: Int) -> Pair<Int,Int>?) {
    val json=validateCursorGlb(bytes)
    val binaryStart=20+ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).getInt(12)+8
    val binarySize=(bytes.size-binaryStart).toLong()
    val views=json.optJSONArray("bufferViews")
    fun view(index: Int): JSONObject {
        require(views!=null && index in 0 until views.length()) { "Missing buffer view." }
        return views.getJSONObject(index)
    }
    for(index in 0 until (views?.length() ?: 0)) {
        val entry=view(index)
        val offset=entry.optLong("byteOffset",0)
        val length=entry.getLong("byteLength")
        require(entry.getInt("buffer")==0 && offset in 0..binarySize && length in 1..binarySize-offset) { "Geometry lies outside the file." }
    }
    var vertices=0L
    json.optJSONArray("accessors")?.let { accessors ->
        for(index in 0 until accessors.length()) {
            val entry=accessors.getJSONObject(index)
            val count=entry.getLong("count")
            require(count in 1..MAX_CURSOR_VERTICES) { "The model is too detailed." }
            vertices+=count
            require(!entry.has("sparse")) { "Sparse geometry is not supported." }
            if(entry.has("bufferView")) {
                val source=view(entry.getInt("bufferView"))
                val components=when(entry.getString("type")) { "SCALAR" -> 1;"VEC2" -> 2;"VEC3" -> 3;"VEC4","MAT2" -> 4;"MAT3" -> 9;"MAT4" -> 16
                    else -> throw IllegalArgumentException("Unknown geometry type.") }
                val width=when(entry.getInt("componentType")) { 5120,5121 -> 1;5122,5123 -> 2;5125,5126 -> 4
                    else -> throw IllegalArgumentException("Unknown geometry format.") }
                val stride=source.optLong("byteStride",0).let { if(it==0L)(components*width).toLong() else it }
                val offset=entry.optLong("byteOffset",0)
                require(stride in 1..252 && offset in 0..source.getLong("byteLength") &&
                    offset+(count-1)*stride+components*width<=source.getLong("byteLength")) { "Geometry lies outside the file." }
            }
        }
    }
    require(vertices<=MAX_CURSOR_VERTICES) { "The model is too detailed." }
    var pixels=0L
    var pictureBytes=0L
    json.optJSONArray("images")?.let { images ->
        for(index in 0 until images.length()) {
            val source=view(images.getJSONObject(index).getInt("bufferView"))
            // Many small entries could otherwise all name the same large piece of the file.
            pictureBytes+=source.getLong("byteLength")
            require(pictureBytes<=MAX_CURSOR_MODEL_BYTES) { "The textures are too large." }
            val size=imageSize(binaryStart+source.optInt("byteOffset",0),source.getInt("byteLength"))
            require(size!=null && size.first in 1..MAX_CURSOR_TEXTURE_SIDE && size.second in 1..MAX_CURSOR_TEXTURE_SIDE) { "Unsupported texture." }
            pixels+=size.first.toLong()*size.second
        }
    }
    require(pixels<=MAX_CURSOR_TEXTURE_PIXELS) { "The textures are too large." }
    validateGlbMeshes(json,bytes,binaryStart)
    validateGlbNodes(json)
}

/**
 * The renderer follows corner numbers and copies one value per vertex or joint without looking at the length of
 * the list it reads from, so every list has to be as long as the renderer expects.
 */
private fun validateGlbMeshes(json: JSONObject, bytes: ByteArray, binaryStart: Int) {
    val accessors=json.optJSONArray("accessors")
    fun accessor(index: Int): JSONObject {
        require(accessors!=null && index in 0 until accessors.length()) { "Missing geometry." }
        return accessors.getJSONObject(index)
    }
    val highest=HashMap<Int,Long>()
    /** The largest corner number in a list. Parts can share a list, so each one is read once. */
    fun highestCorner(index: Int): Long = highest.getOrPut(index) {
        val entry=accessor(index)
        val width=when(entry.getInt("componentType")) { 5121 -> 1;5123 -> 2;5125 -> 4
            else -> throw IllegalArgumentException("Unknown corner format.") }
        require(entry.getString("type")=="SCALAR") { "Unknown corner format." }
        if(!entry.has("bufferView"))return@getOrPut 0L
        val view=json.getJSONArray("bufferViews").getJSONObject(entry.getInt("bufferView"))
        val stride=view.optInt("byteStride",0).let { if(it==0)width else it }
        val start=binaryStart+view.optInt("byteOffset",0)+entry.optInt("byteOffset",0)
        val data=ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        var largest=0L
        for(item in 0 until entry.getInt("count")) {
            val at=start+item*stride
            val corner=when(width) { 1 -> data.get(at).toLong() and 0xff;2 -> data.getShort(at).toLong() and 0xffff
                else -> data.getInt(at).toLong() and 0xffffffffL }
            if(corner>largest)largest=corner
        }
        largest
    }
    fun checkLengths(attributes: JSONObject, vertices: Long) {
        for(name in attributes.keys())require(accessor(attributes.getInt(name)).getLong("count")==vertices) { "The geometry is inconsistent." }
    }
    var parts=0
    val meshes=json.getJSONArray("meshes")
    for(mesh in 0 until meshes.length()) {
        val primitives=meshes.getJSONObject(mesh).optJSONArray("primitives") ?: continue
        parts+=primitives.length()
        require(parts<=MAX_CURSOR_PARTS) { "The model is too detailed." }
        for(index in 0 until primitives.length()) {
            val primitive=primitives.getJSONObject(index)
            val attributes=primitive.optJSONObject("attributes") ?: continue
            if(!attributes.has("POSITION"))continue
            val vertices=accessor(attributes.getInt("POSITION")).getLong("count")
            checkLengths(attributes,vertices)
            if(primitive.has("indices"))require(highestCorner(primitive.getInt("indices"))<vertices) { "The geometry is inconsistent." }
            val targets=primitive.optJSONArray("targets") ?: continue
            for(target in 0 until targets.length())checkLengths(targets.getJSONObject(target),vertices)
        }
    }
    val skins=json.optJSONArray("skins") ?: return
    for(index in 0 until skins.length()) {
        val skin=skins.getJSONObject(index)
        if(!skin.has("inverseBindMatrices"))continue
        val matrices=accessor(skin.getInt("inverseBindMatrices"))
        require(matrices.getString("type")=="MAT4" && matrices.getInt("componentType")==5126 &&
            matrices.getLong("count")>=skin.getJSONArray("joints").length()) { "The model's joints are inconsistent." }
    }
}

/** The renderer walks the scene by calling itself, so a loop or a very deep scene would crash it. */
private fun validateGlbNodes(json: JSONObject) {
    val nodes=json.optJSONArray("nodes") ?: return
    val count=nodes.length()
    require(count<=MAX_CURSOR_PARTS) { "The model is too detailed." }
    val children=List(count) { index ->
        nodes.getJSONObject(index).optJSONArray("children")?.let { list -> IntArray(list.length()) { list.getInt(it) } } ?: IntArray(0)
    }
    val hasParent=BooleanArray(count)
    for(list in children)for(child in list) {
        require(child in 0 until count && !hasParent[child]) { "The model's parts form no tree." }
        hasParent[child]=true
    }
    var level=(0 until count).filterNot { hasParent[it] }
    var visited=0
    var depth=0
    while(level.isNotEmpty()) {
        require(++depth<=MAX_CURSOR_NODE_DEPTH) { "The model is nested too deeply." }
        visited+=level.size
        level=level.flatMap { children[it].asList() }
    }
    // Every node has one parent at most, so a node that was not reached belongs to a loop.
    require(visited==count) { "The model's parts form a loop." }
}

/**
 * Turns a standard glTF model (Y up, facing +Z) into the bundled models' axes (Z up, facing +Y), then turns it
 * clockwise as seen from above in quarter turns. Column-major, as OpenGL expects.
 */
internal fun importedCursorAxes(quarterTurns: Int): FloatArray {
    val axes=arrayOf(floatArrayOf(-1f,0f,0f),floatArrayOf(0f,0f,1f),floatArrayOf(0f,1f,0f))
    repeat(quarterTurns.mod(4)) { axes.forEach { axis -> val x=axis[0];axis[0]=axis[1];axis[1]=-x } }
    return FloatArray(16).also { matrix ->
        axes.forEachIndexed { column,axis -> axis.copyInto(matrix,column*4) }
        matrix[15]=1f
    }
}

/** The width and height of a picture inside a model, or null when it cannot be read. */
internal fun cursorTextureSize(bytes: ByteArray, offset: Int, length: Int): Pair<Int,Int>? {
    val bounds=BitmapFactory.Options().apply { inJustDecodeBounds=true }
    BitmapFactory.decodeByteArray(bytes,offset,length,bounds)
    return if(bounds.outWidth>0 && bounds.outHeight>0)bounds.outWidth to bounds.outHeight else null
}

/** Cursors people import. Only our own checked copy is kept, in private storage that is never backed up. */
internal object CustomCursors {
    private fun directory(context: Context)=File(context.filesDir,"custom-cursors")

    fun list(context: Context): List<String> =
        directory(context).listFiles().orEmpty().filter { it.isFile && customCursorFile.matches(it.name) }
            .sortedWith(compareBy({ it.lastModified() },{ it.name })).map { CUSTOM_CURSOR_PREFIX+it.name }

    fun file(context: Context, model: String): File? = model.removePrefix(CUSTOM_CURSOR_PREFIX)
        .takeIf { isCustomCursor(model) && customCursorFile.matches(it) }?.let { File(directory(context),it) }

    fun delete(context: Context, model: String) { file(context,model)?.delete() }

    suspend fun import(context: Context, uri: Uri): String = withContext(Dispatchers.IO) {
        if(uri.scheme!="content")throw CursorImportException(R.string.cursor_error_type)
        val name=runCatching {
            context.contentResolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use { if(it.moveToFirst())it.getString(0) else null }
        }.getOrNull()
        val bytes=try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                val output=ByteArrayOutputStream()
                val chunk=ByteArray(8192)
                while(true) {
                    val count=input.read(chunk)
                    if(count<0)break
                    if(output.size()+count>MAX_CURSOR_MODEL_BYTES)throw CursorImportException(R.string.cursor_error_size)
                    output.write(chunk,0,count)
                }
                output.toByteArray()
            }
        } catch(problem: java.io.IOException) { null } catch(problem: SecurityException) { null }
        save(context,name,bytes ?: throw CursorImportException(R.string.cursor_error_type))
    }

    /** Goes by the content, because file managers often report GLB files as unknown data. */
    fun save(context: Context, displayName: String?, bytes: ByteArray): String {
        if(list(context).size>=MAX_CUSTOM_CURSORS)throw CursorImportException(R.string.cursor_error_limit)
        if(bytes.size>MAX_CURSOR_MODEL_BYTES)throw CursorImportException(R.string.cursor_error_size)
        val model=isGlb(bytes)
        val content=if(model) {
            try { validateImportedGlb(bytes) { offset,length -> cursorTextureSize(bytes,offset,length) } }
            catch(problem: IllegalArgumentException) { throw CursorImportException(R.string.cursor_error_model) }
            catch(problem: org.json.JSONException) { throw CursorImportException(R.string.cursor_error_model) }
            bytes
        } else picture(bytes)
        val directory=directory(context).apply { mkdirs() }
        val name="${UUID.randomUUID()}~${customCursorLabel(displayName)}.${if(model)"glb" else "png"}"
        val temporary=File(directory,"$name.tmp")
        try {
            temporary.writeBytes(content)
            check(temporary.renameTo(File(directory,name))) { "Could not save the cursor." }
        } finally { temporary.delete() }
        return CUSTOM_CURSOR_PREFIX+name
    }

    /** Re-encoded small and upright, which also drops location and other photo metadata. */
    private fun picture(bytes: ByteArray): ByteArray {
        val bounds=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        BitmapFactory.decodeByteArray(bytes,0,bytes.size,bounds)
        if(bounds.outWidth !in 1..16000 || bounds.outHeight !in 1..16000)throw CursorImportException(R.string.cursor_error_type)
        var sample=1
        while(maxOf(bounds.outWidth,bounds.outHeight)/sample>1024)sample*=2
        val decoded=BitmapFactory.decodeByteArray(bytes,0,bytes.size,BitmapFactory.Options().apply { inSampleSize=sample })
            ?: throw CursorImportException(R.string.cursor_error_type)
        val scaled=scaleCursorPicture(decoded,exifTransform(bytes),MAX_CURSOR_PICTURE_SIDE,enlarge=false)
        try {
            if(!scaled.hasVisiblePixels())throw CursorImportException(R.string.cursor_error_type)
            return ByteArrayOutputStream().also { check(scaled.compress(Bitmap.CompressFormat.PNG,100,it)) }.toByteArray()
        } finally { scaled.recycle();decoded.recycle() }
    }

    /** The picture ready to draw, [side] pixels along its longer edge. */
    suspend fun loadPicture(context: Context, model: String, quarterTurns: Int, side: Int): Bitmap? = withContext(Dispatchers.IO) {
        val decoded=file(context,model)?.takeIf { it.isFile }?.let { BitmapFactory.decodeFile(it.path) } ?: return@withContext null
        scaleCursorPicture(decoded,Matrix().apply { setRotate(90f*quarterTurns.mod(4)) },side,enlarge=true)
            .also { if(it!==decoded)decoded.recycle() }
    }
}

private fun scaleCursorPicture(source: Bitmap, transform: Matrix, side: Int, enlarge: Boolean): Bitmap {
    val fit=side.toFloat()/maxOf(source.width,source.height)
    val scale=if(enlarge)fit else minOf(1f,fit)
    return Bitmap.createBitmap(source,0,0,source.width,source.height,Matrix(transform).apply { postScale(scale,scale) },true)
}
