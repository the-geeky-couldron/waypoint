package com.waypoint.app

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Response
import java.io.ByteArrayOutputStream
import java.io.IOException
import kotlinx.coroutines.suspendCancellableCoroutine
import org.json.JSONObject
import org.json.JSONArray
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.InterruptedIOException
import java.net.URLEncoder
import java.net.UnknownHostException
import java.security.cert.CertificateExpiredException
import java.security.cert.CertificateNotYetValidException
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLException
import uniffi.ferrostar.GeographicCoordinate
import uniffi.ferrostar.Waypoint
import uniffi.ferrostar.WaypointKind
import uniffi.ferrostar.createRouteFromOsrmRoute
import uniffi.ferrostar.Route

interface NavigationRepository {
    suspend fun search(query: String, near: Coordinate): List<Place>
    suspend fun reverse(point: Coordinate): String
    suspend fun reversePlace(point: Coordinate): Place? = null
    suspend fun route(from: Coordinate, to: Coordinate, mode: TravelMode = TravelMode.CAR): RoadRoute
    suspend fun routeOptions(from: Coordinate, to: Coordinate, mode: TravelMode = TravelMode.CAR): List<RoadRoute> =
        listOf(route(from, to, mode))
    /** Ways to the same place from where the vehicle is now, kept light enough to ask for repeatedly while driving. */
    suspend fun routeAlternativesNearby(from: Coordinate, to: Coordinate, mode: TravelMode = TravelMode.CAR): List<RoadRoute> =
        routeOptions(from, to, mode)
}

/**
 * True when [b] follows [a] for almost its whole length (the same road, not another way). Samples [b] and checks
 * each sample against [a]'s vertices, which are dense enough on routed geometry for this tolerance.
 */
internal fun routesOverlap(a: List<Coordinate>, b: List<Coordinate>, toleranceMeters: Double = 120.0, share: Double = 0.85): Boolean =
    routeOverlapShare(a, b, toleranceMeters) >= share

/** Fraction of sample points along [b] that lie within [toleranceMeters] of [a]'s vertices. */
internal fun routeOverlapShare(a: List<Coordinate>, b: List<Coordinate>, toleranceMeters: Double = 120.0): Double {
    if (a.isEmpty() || b.isEmpty()) return 0.0
    val samples = 24
    var near = 0
    for (k in 0 until samples) {
        val p = b[(k * (b.size - 1)) / (samples - 1)]
        if (a.any { distance(it, p) <= toleranceMeters }) near++
    }
    return near.toDouble() / samples
}

internal fun decodePolyline6(encoded: String): List<Coordinate> {
    var cursor=0
    var lat=0L
    var lon=0L
    fun value(): Long {
        var result=0L
        var shift=0
        while(true) {
            require(cursor<encoded.length && shift<=35) { "The route geometry is invalid. Try again." }
            val chunk=encoded[cursor++].code-63
            require(chunk in 0..63) { "The route geometry is invalid. Try again." }
            result=result or ((chunk and 31).toLong() shl shift)
            if(chunk<32)break
            shift+=5
        }
        return if((result and 1L)==0L) result shr 1 else -(result shr 1)-1
    }
    return buildList {
        while(cursor<encoded.length) {
            require(size<50_000) { "This route is too short or too complex. Choose a closer destination." }
            lat+=value();lon+=value()
            add(Coordinate(lat/1_000_000.0,lon/1_000_000.0).also {
                require(it.isValid()) { "The map service returned invalid coordinates. Try again." }
            })
        }
    }
}

internal fun ferrostarRouteFromOsrm(route: JSONObject, from: Coordinate, to: Coordinate): Route =
    createRouteFromOsrmRoute(route.toString().toByteArray(Charsets.UTF_8),listOf(
        Waypoint(GeographicCoordinate(from.lat,from.lon),WaypointKind.BREAK,null),
        Waypoint(GeographicCoordinate(to.lat,to.lon),WaypointKind.BREAK,null)),6u)

/** The connection to a map service failed before a usable answer arrived. The message is safe to show. */
internal class MapServiceConnectionException(cause: IOException) : IOException(mapServiceConnectionMessage(cause), cause), UserFacing {
    override val textId = connectionProblem(cause).textId
}

/** The map service answered with something the user can act on. */
internal class MapServiceException(override val textId: Int, message: String, vararg args: Any) :
    IllegalStateException(message), UserFacing {
    override val textArgs = args.toList()
}

/**
 * The error with everything behind it. With several server addresses, OkHttp throws one address's error and only
 * attaches the others, so a refused IPv6 address can hide the TLS failure that matters.
 */
private fun failureChain(error: Throwable): List<Throwable> {
    val found=mutableListOf(error)
    var index=0
    while(index<found.size && found.size<16) {
        val current=found[index++]
        (listOfNotNull(current.cause)+current.suppressed).forEach { next -> if(found.none { it===next })found+=next }
    }
    return found
}

/** Platform text such as "Handshake failed" tells the user nothing, so name the problem and what to try. */
internal fun mapServiceConnectionMessage(error: IOException): String = connectionProblem(error).message

private enum class ConnectionProblem(val textId: Int, val message: String) {
    CLOCK(R.string.service_clock, "Couldn't make a secure connection to the map service. Check that your phone's date and time are correct."),
    SECURE(R.string.service_secure, "Couldn't make a secure connection to the map service. Try another network, or try again later."),
    UNREACHABLE(R.string.service_unreachable, "Couldn't reach the map service. Check your internet connection."),
    SLOW(R.string.service_slow, "The map service took too long to respond. Try again."),
    FAILED(R.string.service_failed, "The connection to the map service failed. Check your connection and try again."),
}

private fun connectionProblem(error: IOException): ConnectionProblem {
    val causes=failureChain(error)
    return when {
        causes.any { it is CertificateExpiredException || it is CertificateNotYetValidException } -> ConnectionProblem.CLOCK
        causes.any { it is SSLException } -> ConnectionProblem.SECURE
        causes.any { it is UnknownHostException } -> ConnectionProblem.UNREACHABLE
        causes.any { it is InterruptedIOException } -> ConnectionProblem.SLOW
        else -> ConnectionProblem.FAILED
    }
}

class MapRepository(private val photonBase:String="https://photon.komoot.io", private val routingBase:String="https://router.project-osrm.org", private val valhallaBase:String="https://valhalla1.openstreetmap.de",
    private val ferrostarParser:(JSONObject,Coordinate,Coordinate)->Route?=::ferrostarRouteFromOsrm,
    private val logFailure:(String)->Unit={ android.util.Log.w("WaypointMaps",it) }) : NavigationRepository {
    private val routeMutex=Mutex()
    private var lastRouteCall=0L
    private val client = OkHttpClient.Builder().connectTimeout(12,TimeUnit.SECONDS).readTimeout(20,TimeUnit.SECONDS).callTimeout(25,TimeUnit.SECONDS)
        .followRedirects(false).followSslRedirects(false).build()
    /** Host and error types only: request URLs and messages can carry the user's coordinates. */
    private fun connectionFailure(call: Call, error: IOException): MapServiceConnectionException {
        val types=failureChain(error).joinToString(" <- ") { it.javaClass.simpleName }
        logFailure("Request to ${call.request().url.host} failed: $types")
        return MapServiceConnectionException(error)
    }
    private suspend fun json(url: String, maxBytes: Int = 2 * 1024 * 1024): JSONObject = suspendCancellableCoroutine { continuation ->
        val call = client.newCall(Request.Builder().url(url).header("User-Agent","WaypointAndroid/${BuildConfig.VERSION_NAME} (https://github.com/the-geeky-couldron/waypoint)").build())
        continuation.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                if (continuation.isActive) continuation.resumeWith(Result.failure(connectionFailure(call,e)))
            }
            override fun onResponse(call: Call, response: Response) {
                try {
                    val result = response.use {
                        if (it.code == 429) throw MapServiceException(R.string.service_busy, "Service is busy. Try again shortly.")
                        if (!it.isSuccessful) throw MapServiceException(R.string.service_unavailable, "Map service unavailable (${it.code}). Try again.", it.code)
                        val body = it.body ?: error("Empty response")
                        if (body.contentLength() > maxBytes) throw tooLarge()
                        val output = ByteArrayOutputStream()
                        body.byteStream().use { input ->
                            val buffer = ByteArray(8192)
                            while (true) {
                                if (!continuation.isActive) throw IOException("Request cancelled")
                                val count = input.read(buffer)
                                if (count < 0) break
                                if (output.size() + count > maxBytes) throw tooLarge()
                                output.write(buffer, 0, count)
                            }
                        }
                        val text = output.toString("UTF-8")
                        JsonSafety.checkDepth(text)
                        JSONObject(text)
                    }
                    if (continuation.isActive) continuation.resumeWith(Result.success(result))
                } catch (e: IOException) {
                    if (continuation.isActive) continuation.resumeWith(Result.failure(connectionFailure(call,e)))
                } catch (e: Exception) {
                    if (continuation.isActive) continuation.resumeWith(Result.failure(e))
                }
            }
        })
    }
    private fun tooLarge() = MapServiceException(R.string.service_too_large, "The map response is too large. Try a shorter route.")
    private fun JSONArray.point(): Coordinate = Coordinate(getDouble(1),getDouble(0)).also {
        require(it.isValid()) { "The map service returned invalid coordinates. Try again." }
    }
    private fun text(value: String, limit: Int = 200) = value.take(limit).map { if (it.isISOControl()) ' ' else it }.joinToString("").trim()
    private fun number(value: Double, maximum: Double): Double = value.also {
        require(it.isFinite() && it >= 0 && it <= maximum) { "The route contains invalid distances or times. Try again." }
    }
    override suspend fun search(query: String, near: Coordinate): List<Place> = withContext(Dispatchers.IO) {
        require(query.length <= 256) { "Use a shorter place name or address (up to 256 characters)." }
        require(near.isValid()) { "Waiting for a valid location." }
        val features = json("${photonBase.trimEnd('/')}/api/?q=${URLEncoder.encode(query,"UTF-8")}&lat=${near.lat}&lon=${near.lon}&limit=8&lang=en&zoom=12&location_bias_scale=0.2").getJSONArray("features")
        require(features.length() <= 8) { "The search response has too many places. Try again." }
        (0 until features.length()).map { i ->
            val f = features.getJSONObject(i); val p = f.getJSONObject("properties"); val c = f.getJSONObject("geometry").getJSONArray("coordinates")
            Place(if(p.has("osm_id"))"${text(p.optString("osm_type"),8)}${p.optLong("osm_id")}" else "photon:${c.getDouble(1)},${c.getDouble(0)}:${text(p.optString("name"))}",text(p.optString("name").ifBlank { p.optString("street","Dropped pin") }),
                listOf(p.optString("housenumber"),p.optString("street"),p.optString("district"),p.optString("city"),p.optString("county"),p.optString("country")).map{ text(it,120) }.filter{it.isNotBlank()}.distinct().joinToString(", "),
                c.point(),text(p.optString("osm_value","place"),60),"OpenStreetMap · Photon")
        }.distinctBy { it.id }
    }
    override suspend fun reverse(point: Coordinate): String = withContext(Dispatchers.IO) {
        require(point.isValid()) { "Waiting for a valid location." }
        val p = json("${photonBase.trimEnd('/')}/reverse?lat=${point.lat}&lon=${point.lon}&limit=1&lang=en").getJSONArray("features").optJSONObject(0)?.optJSONObject("properties")
        text(p?.optString("city")?.ifBlank { p.optString("county") }?.ifBlank { "Your location" } ?: "Your location")
    }
    override suspend fun reversePlace(point: Coordinate): Place? = withContext(Dispatchers.IO) {
        require(point.isValid()) { "Choose a destination with valid coordinates." }
        val features=json("${photonBase.trimEnd('/')}/reverse?lat=${point.lat}&lon=${point.lon}&limit=3&lang=en").getJSONArray("features")
        require(features.length()<=3) { "The place response is too large. Try again." }
        (0 until features.length()).mapNotNull { index ->
            val feature=features.optJSONObject(index) ?: return@mapNotNull null
            val properties=feature.optJSONObject("properties") ?: return@mapNotNull null
            val coordinate=feature.optJSONObject("geometry")?.optJSONArray("coordinates")?.let { runCatching { it.point() }.getOrNull() }
                ?: return@mapNotNull null
            val nearby=distance(point,coordinate)
            val landmark=text(properties.optString("name"),120).takeIf { nearby<=200 }
            val street=text(properties.optString("street"),120).takeIf { nearby<=500 }
            val area=text(properties.optString("district"),120).ifBlank { text(properties.optString("city"),120) }
            val name=landmark?.takeIf { it.isNotBlank() } ?: street?.takeIf { it.isNotBlank() }
                ?: area.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val address=listOf(properties.optString("housenumber"),properties.optString("street"),
                properties.optString("district"),properties.optString("city"),properties.optString("county"),
                properties.optString("country")).map { text(it,120) }.filter { it.isNotBlank() }.distinct().joinToString(", ")
            Place("reverse:${point.lat},${point.lon}",name,address,point,"place","OpenStreetMap · Photon")
        }.firstOrNull()
    }
    override suspend fun route(from: Coordinate, to: Coordinate,mode:TravelMode): RoadRoute =
        routeOptionsInternal(from, to, mode, includeAlternatives=false).first()

    override suspend fun routeOptions(from: Coordinate, to: Coordinate,mode:TravelMode): List<RoadRoute> =
        routeOptionsInternal(from, to, mode, includeAlternatives=true)

    // One provider only: this runs every few seconds while driving and the second provider is rate limited.
    override suspend fun routeAlternativesNearby(from: Coordinate, to: Coordinate, mode: TravelMode): List<RoadRoute> =
        routeOptionsInternal(from, to, mode, includeAlternatives=true, extraProvider=false)

    /** Valhalla's public server is rate limited, so calls are spaced out whichever path asked for them. */
    private suspend fun valhallaRoutes(from: Coordinate, to: Coordinate, mode: TravelMode, alternates: Int): JSONObject = routeMutex.withLock {
        val elapsed=(System.nanoTime()-lastRouteCall)/1_000_000
        if(elapsed<1100)delay(1100-elapsed)
        lastRouteCall=System.nanoTime()
        val payload=JSONObject().put("locations",JSONArray().put(JSONObject().put("lat",from.lat).put("lon",from.lon)).put(JSONObject().put("lat",to.lat).put("lon",to.lon)))
            .put("costing",mode.costing).put("format","osrm").put("shape_format","polyline6").put("alternates",alternates)
            .put("units","kilometers").put("language","en-US")
        json("${valhallaBase.trimEnd('/')}/route?json=${URLEncoder.encode(payload.toString(),"UTF-8")}",8*1024*1024)
    }

    private suspend fun routeOptionsInternal(from: Coordinate, to: Coordinate,mode:TravelMode,includeAlternatives:Boolean,extraProvider:Boolean=true): List<RoadRoute> = withContext(Dispatchers.IO) {
        require(from.isValid() && to.isValid()) { "Choose a destination with valid coordinates." }
        val alternatives=if(includeAlternatives)"&alternatives=3" else ""
        var usedFallback=false
        val obj = if(mode==TravelMode.CAR) {
            try {
                json("${routingBase.trimEnd('/')}/route/v1/driving/${from.lon},${from.lat};${to.lon},${to.lat}?overview=full&geometries=polyline6&steps=true$alternatives",8*1024*1024)
            } catch(primary: MapServiceConnectionException) {
                // The first provider can be unreachable from this phone alone (an old TLS stack, a filtered
                // network). The background alternatives poll stays on one provider.
                if(!extraProvider)throw primary
                usedFallback=true
                try { valhallaRoutes(from,to,mode,if(includeAlternatives)2 else 0) }
                catch(error: kotlinx.coroutines.CancellationException) { throw error }
                catch(error: Exception) { primary.addSuppressed(error);throw primary }
            }
        } else valhallaRoutes(from,to,mode,if(includeAlternatives)2 else 0)
        if (obj.optString("code") != "Ok") throw MapServiceException(R.string.route_error_none, "No ${mode.routeDescription} route found. Choose another destination.")
        val routes = obj.optJSONArray("routes")
        require(routes != null && routes.length() in 1..4) { "The map service returned an invalid number of routes. Try again." }
        val parsed = mutableListOf<RoadRoute>()
        var firstFailure: Exception? = null
        for (index in 0 until minOf(routes.length(), 3)) {
            try {
                parsed += parseRoute(routes.getJSONObject(index), from, to, mode)
            } catch (error: kotlinx.coroutines.CancellationException) {
                throw error
            } catch (error: Exception) {
                if (firstFailure == null) firstFailure = error
            }
        }
        val unique = parsed.distinctBy { it.points }.toMutableList()
        if (unique.isEmpty()) throw firstFailure ?: IllegalStateException("No ${mode.routeDescription} route found. Choose another destination.")
        // The public OSRM server often offers a single route. Ask Valhalla for different ones and keep only
        // those that truly take other roads.
        if (includeAlternatives && extraProvider && !usedFallback && mode == TravelMode.CAR && unique.size < 3) {
            runCatching {
                val extra=valhallaRoutes(from,to,mode,2)
                if(extra.optString("code")=="Ok") {
                    val more=extra.optJSONArray("routes")
                    for (index in 0 until minOf(more?.length() ?: 0,3)) {
                        if (unique.size >= 3) break
                        val candidate=runCatching { parseRoute(more!!.getJSONObject(index),from,to,mode) }.getOrNull() ?: continue
                        if (unique.none { routesOverlap(it.points,candidate.points) }) unique += candidate
                    }
                }
            }.onFailure { if (it is kotlinx.coroutines.CancellationException) throw it }
        }
        // A way that takes far longer than the best one is a detour, not a choice.
        val best = unique.minOf { it.seconds }
        unique.filter { it === unique.first() || it.seconds <= best * 1.6 }
    }

    private fun parseRoute(r: JSONObject, from: Coordinate, to: Coordinate, mode: TravelMode): RoadRoute {
        val points=decodePolyline6(r.getString("geometry"))
        if (points.size !in 2..50_000) throw MapServiceException(R.string.route_error_complex, "This route is too short or too complex. Choose a closer destination.")
        val legs = r.getJSONArray("legs")
        require(legs.length() in 1..64) { "This route has too many sections. Choose a closer destination." }
        val steps = buildList {
            for (i in 0 until legs.length()) {
                val s = legs.getJSONObject(i).getJSONArray("steps")
                require(size + s.length() <= 2000 && (size.toLong()+s.length())*points.size <= 10_000_000) { "This route is too complex. Choose a closer destination." }
                for (j in 0 until s.length()) {
                    val step = s.getJSONObject(j); val m = step.getJSONObject("maneuver"); val c = m.getJSONArray("location")
                    add(Maneuver(c.point(),text(m.getString("type"),40),text(m.optString("modifier"),40),text(step.optString("name").ifBlank { step.optString("ref") }),number(step.getDouble("distance"),40_000_000.0),number(step.getDouble("duration"),31*86400.0),m.optInt("exit").coerceIn(0,99),
                        isRightUTurn(m.optDouble("bearing_before").takeIf { it.isFinite() },
                            m.optDouble("bearing_after").takeIf { it.isFinite() },step.optString("driving_side"))))
                }
            }
        }
        val meters=number(r.getDouble("distance"),40_000_000.0)
        val seconds=number(r.getDouble("duration"),31*86400.0)
        if (steps.isEmpty() || !(meters > 0)) throw MapServiceException(R.string.route_error_close, "That destination is too close. Choose another place.")
        // The public routing endpoints omit voice and banner prompts. Add them to
        // their OSRM response so Ferrostar owns instruction timing and de-duplication.
        val sourceSteps=buildList<JSONObject> {
            for(i in 0 until legs.length()) {
                val items=legs.getJSONObject(i).getJSONArray("steps")
                for(j in 0 until items.length())add(items.getJSONObject(j))
            }
        }
        sourceSteps.forEachIndexed { index, source ->
            val upcoming=steps.getOrNull(index+1) ?: return@forEachIndexed
            val segment=steps[index].distance
            if((source.optJSONArray("voiceInstructions")?.length() ?: 0) == 0) {
                val prompts=JSONArray()
                if(segment>210)prompts.put(JSONObject().put("announcement","In 180 meters, ${upcoming.instruction}").put("distanceAlongGeometry",180.0))
                if(segment>45)prompts.put(JSONObject().put("announcement",upcoming.instruction).put("distanceAlongGeometry",35.0))
                if(prompts.length()>0)source.put("voiceInstructions",prompts)
            }
            if((source.optJSONArray("bannerInstructions")?.length() ?: 0) == 0) {
                source.put("bannerInstructions",JSONArray().put(JSONObject()
                    .put("distanceAlongGeometry",segment.coerceAtMost(300.0))
                    .put("primary",JSONObject().put("text",upcoming.instruction)
                        .put("components",JSONArray().put(JSONObject().put("type","text").put("text",upcoming.instruction))))))
            } else {
                val banners=source.getJSONArray("bannerInstructions")
                for(bannerIndex in 0 until banners.length()) {
                    val banner=banners.getJSONObject(bannerIndex)
                    for(key in listOf("primary","secondary","sub"))
                        banner.optJSONObject(key)?.let { if(!it.has("components"))it.put("components",JSONArray()) }
                }
            }
        }
        if (!(distance(from,points.first()) < 1500 && distance(to,points.last()) < 1500)) throw MapServiceException(R.string.route_error_road, "No nearby road access found for this location.")
        val ferrostar=ferrostarParser(r,from,to)
        if(ferrostar!=null)require(ferrostar.geometry.size==points.size && ferrostar.steps.size==steps.size) {
            "The navigation route could not be matched to the map. Try again."
        }
        return RoadRoute(points,steps,meters,seconds,mode,ferrostar)
    }
}
