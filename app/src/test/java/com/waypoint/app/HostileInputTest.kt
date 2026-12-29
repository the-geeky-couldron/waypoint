package com.waypoint.app

import com.waypoint.app.places.PmtilesReader
import com.waypoint.app.places.VelaPlacesArchiveSearch
import org.json.JSONException
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Base64
import java.util.Random

/**
 * Answers from the internet, links and files can hold anything. Each reader gets thousands of damaged versions of a
 * good example. It may refuse them, in the way its callers expect, but it must never fail in any other way.
 * The damage is the same in every run, so a failure can be repeated.
 */
class HostileInputTest {
    private val random = Random(20261229)

    /** Values that most often break a reader: extremes, other types and characters with a meaning of their own. */
    private val strange = listOf("0", "-1", "1e308", "-1e308", "1e-320", "2147483648", "9223372036854775807", "-9223372036854775808", "99999999999999999999",
        "null", "true", "[]", "{}", "[[]]", "\"\"", "\"NaN\"", "\"-0\"", "\"\\u0000\"", "\"\\ud800\"", "\"%00%ff%\"", "\"" + "9".repeat(400) + "\"")
    private val value = Regex("\"(?:[^\"\\\\]|\\\\.)*\"(?!\\s*:)|-?[0-9][0-9.eE+-]*|true|false|null")

    private fun damagedJson(source: String): String {
        var text = source
        repeat(1 + random.nextInt(3)) {
            val places = value.findAll(text).toList()
            if (places.isEmpty()) return text
            text = text.replaceRange(places[random.nextInt(places.size)].range, strange[random.nextInt(strange.size)])
        }
        return text
    }
    private fun damagedText(source: String): String {
        var text = source
        repeat(1 + random.nextInt(4)) {
            val at = random.nextInt(text.length + 1)
            val piece = listOf("%", "%2", "%00", "+", "-", ",", ".", "@", "\\", "//", "?q=", "&q=", "#", "\u0000", "\ud83d", "é", "٣", "9".repeat(40), " ".repeat(40))
            text = if (random.nextBoolean() || text.isEmpty()) text.substring(0, at) + piece[random.nextInt(piece.size)] + text.substring(at)
                else { val end = minOf(text.length, at + 1 + random.nextInt(8)); text.removeRange(at, end) }
        }
        return text
    }
    private fun damagedBytes(source: ByteArray): ByteArray {
        val bytes = source.copyOf()
        repeat(1 + random.nextInt(4)) { bytes[random.nextInt(bytes.size)] = if (random.nextInt(4) == 0) -1 else random.nextInt(256).toByte() }
        return if (random.nextInt(4) == 0) bytes.copyOf(random.nextInt(bytes.size + 1)) else bytes
    }
    private fun show(input: Any) = when (input) { is ByteArray -> Base64.getEncoder().encodeToString(input); else -> input.toString() }.take(3000)

    /** Runs [read] on damaged input. Only a refusal its callers handle may come out of it. */
    private fun <T : Any> survives(name: String, times: Int, damage: () -> T, refuses: Boolean = false, read: (T) -> Unit) {
        repeat(times) {
            val input = damage()
            try { read(input) } catch (problem: Throwable) {
                val expected = refuses && (problem is IllegalArgumentException || problem is JSONException)
                if (!expected) throw AssertionError("$name failed with $problem for ${show(input)}", problem)
            }
        }
    }

    @Test fun links() {
        val links = listOf("geo:51.5,-0.12?q=51.5,-0.12(Example)", "google.navigation:q=Example+Road&mode=d", "geo:0,0?q=Caf%C3%A9%20Example",
            "https://www.google.com/maps/dir/?api=1&destination=51.5%2C-0.12", "https://maps.google.com/maps?q=Example%20Road", "51.5, -0.12", "12 Example Road, Example Town",
            "https://www.google.com/maps/place/Example+Place/@51.5,-0.1,17z/data=!3m1!4b1!4m2!3m1!3d51.5!4d-0.12")
        survives("a shared link", 6000, { damagedText(links[random.nextInt(links.size)]) }) { text ->
            for (found in listOf(NavigationSharing.parseText(text), NavigationImport.parse("android.intent.action.VIEW", text))) when (found) {
                is NavigationImport.Point -> { assertTrue(found.coordinate.isValid()); assertTrue(found.label.none(Char::isISOControl)) }
                is NavigationImport.Search -> assertTrue(found.query.isNotBlank() && found.query.length <= 256 && found.query.none(Char::isISOControl))
                null -> Unit
            }
        }
    }

    @Test fun transitAnswers() {
        fun leg(mode: String) = """{"mode":"$mode","startTime":"2026-11-09T07:45:00Z","endTime":"2026-11-09T07:52:00Z","from":{"name":"A"},"to":{"name":"B"},"distance":503.5,"routeShortName":"335","headsign":"Airport","realTime":true,"intermediateStops":[{},{}],"agencyName":"Example"}"""
        val answer = """{"itineraries":[{"startTime":"2026-11-09T07:45:00Z","endTime":"2026-11-09T08:20:00Z","transfers":1,"legs":[${leg("WALK")},${leg("BUS")}]}]}"""
        assertEquals(1, parseTransitPlan(JSONObject(answer)).size)
        survives("a transit answer", 5000, { damagedJson(answer) }, refuses = true) { text ->
            JsonSafety.checkDepth(text)
            for (trip in parseTransitPlan(JSONObject(text))) assertTrue(trip.minutes >= 1 && trip.walkMinutes >= 0 && trip.rides.size <= 24)
        }
    }

    @Test fun speedLimitAnswers() {
        val answer = """{"elements":[{"tags":{"maxspeed":"50"},"geometry":[{"lat":28.495,"lon":77.0889},{"lat":28.495,"lon":77.0891}]},{"tags":{"maxspeed":"30 mph"},"geometry":[{"lat":28.4951,"lon":77.0889}]}]}"""
        val point = Coordinate(28.495, 77.089)
        assertEquals(50, nearestSpeedLimitKmh(JSONObject(answer), point))
        survives("a speed limit answer", 5000, { damagedJson(answer) }, refuses = true) { text ->
            JsonSafety.checkDepth(text)
            nearestSpeedLimitKmh(JSONObject(text), point)?.let { assertTrue("$it", it in 5..320) }
        }
    }

    @Test fun releaseAnswers() {
        val answer = """{"tag_name":"v9.8.7","draft":false,"prerelease":false,"body":"Notes","assets":[{"name":"Waypoint.apk","state":"uploaded","size":54000000,"digest":"sha256:${"a".repeat(64)}","browser_download_url":"https://github.com/${ReleaseUpdate.REPOSITORY}/releases/download/v9.8.7/Waypoint.apk"}]}"""
        assertEquals(9_008_007, ReleaseUpdate.parse(answer, 1)?.versionCode)
        survives("a release answer", 5000, { if (random.nextBoolean()) damagedJson(answer) else damagedText(answer) }, refuses = true) { text ->
            ReleaseUpdate.parse(text, 1)?.let {
                assertTrue(it.url, it.url == "https://github.com/${ReleaseUpdate.REPOSITORY}/releases/download/v${it.version}/Waypoint.apk")
                assertTrue(it.size > 0 && it.sha256.length == 64)
            }
        }
    }

    @Test fun savedPlaces() {
        val saved = """[{"id":"a","name":"Home","address":"1 Example Road","lat":51.5,"lon":-0.12,"kind":"home","source":"x"},{"id":"b","name":"Work","address":"2 Example Road","lat":51.6,"lon":-0.13}]"""
        assertEquals(2, parseStoredPlaces(saved).size)
        survives("saved places", 5000, { if (random.nextBoolean()) damagedJson(saved) else damagedText(saved) }) { text ->
            assertTrue(parseStoredPlaces(text).all { it.point.isValid() })
        }
    }

    @Test fun routeShapes() {
        assertEquals(2, decodePolyline6("???o}@").size)
        survives("a route shape", 8000, { damagedText("_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI???o}@") }, refuses = true) { text ->
            assertTrue(decodePolyline6(text).all(Coordinate::isValid))
        }
    }

    @Test fun recordedVoices() {
        val sound = ByteBuffer.allocate(44 + 400).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray()); putInt(436); put("WAVEfmt ".toByteArray()); putInt(16); putShort(1); putShort(2); putInt(22050); putInt(88200); putShort(4); putShort(16)
            put("data".toByteArray()); putInt(400)
        }.array()
        assertEquals(100, WavPcm.parse(sound)?.samples?.size)
        survives("a sound file", 8000, { val bytes = damagedBytes(sound.copyOf(80)); bytes + sound.copyOfRange(80, sound.size) }) { bytes -> WavPcm.parse(bytes) }
    }

    /** The same made-up archive as the iPhone tests: a nested, compressed directory and invented places near London. */
    private val places = Base64.getDecoder().decode(
        "UE1UaWxlcwN/AAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAJgAAAAAAAAAJwAAAAAAAAC/AAAAAAAAALkCAAAAAAAAAwAAAAAAAAADAAAAAAAAAAMAAAAAAAAAAQICAQ4OAAAAAAAAAAAAAA" +
        "AAAAAAAAAAAAAAAAAAAB+LCAAAAAAAAv9jZGBQZwQAXlyAVgUAAAAfiwgAAAAAAAL/Yz769Z2tHAcjI+NCxh7mHkZGBgYAGmK/rxMAAAAfiwgAAAAAAAL/k+KpYOJiLcpPTCnWaFCQamAEctkKchKT" +
        "U4uFRIW4GBgYGZmYmJlZWCQYlVg531n2WUkxZaZIseQl5qZKsaYX5ZcWSLEm5yQWF0ux5RdlpmfmKTFzMaYqiXAJ+ZYWH16ZqpDyqGGma0VqbkFOqhInF3tyaU5JaVGqEgcXW25pcWpprhIXF0d+WW" +
        "oRSBToBADsZFhVkQAAAB+LCAAAAAAAAv9FUb1u1EAQ9r/PkwvJ7R0HbOWsiIiEEvmiFIgKCSEooCHiATbe8Z2Fb8faXYuUFHmOPEQqnoYiT4CoKbAdHUwxo/l+NDMaPr0OIDYklT35nvOfYd8mbSNL" +
        "tOyILT3P94MgDKMojpMkTSeTLAN46os4+33044Q9YVNvz5/2kv3sERyMxN3x7XM2ZxPv0J8FLGQjeLP6xUdw7i+Cx+FyBO/Fnxc8qBWPtNwij9eGupbHZSOt5ZFUyvCwoZLH7YY08vQbXtna9cINdc" +
        "byhEy9rjWH1tC21qhLFCH4Uixh8e5abtsG87dUVYj5B+osigSiikgNtZQVCgaHq3ynvHQG0YkJJB9JK9ID+/LiIj8v8qKPMYl92MMH/RmZtZjD7BOdXnZ58ep1UZyuhixiCMluRfbMe4g3w1JXYgFs" +
        "N+ozWic7I7UTUwDzv+ut0rX/rGK0lmIGBzvre2kUajuc0ErzdeDVsOkXbck4VLtzRAapwkp2jRMpxOQ2aPoH/wXGa6m67wEAAB+LCAAAAAAAAv+T4qlg4mItyk9MKdZoUJDKAfLYCnISk1OLhYSFOB" +
        "gYGBmZmJiZJRiVWDk/KN0Ql2LKTJFiyUvMTZViTS/KLy2QYk3OSSwuVmLmYkxTEucSda1IzC3ISVXwSCxKyi8tUvDIL0nNUeLkYs/JT0nPzEtXYudizQCJAW0DAAm3GnR8AAAA")
    private fun archive(key: String, bytes: ByteArray) = PmtilesReader.Archive(key, PmtilesReader.RangeReader { offset, length ->
        if (offset < 0 || offset > bytes.size - length) null else bytes.copyOfRange(offset.toInt(), offset.toInt() + length)
    }, maxBytesRead = 1_000_000)

    @Test fun placeArchives() {
        val tile = PmtilesReader.tileOf(51.5, -0.12, 14)
        val good = archive("good", places).tile(14, tile.first, tile.second)!!
        assertTrue(VelaPlacesArchiveSearch.decodePlaces(good, 14, tile.first, tile.second).any { it.name == "Example Coffee House" })
        var number = 0
        survives("a place archive", 4000, { damagedBytes(places) }) { bytes ->
            archive("damaged ${number++}", bytes).use { file ->
                file.tile(14, tile.first, tile.second)?.let { VelaPlacesArchiveSearch.decodePlaces(it, 14, tile.first, tile.second) }
            }
        }
        // The archive packs its tiles, so damage inside one is tried on the unpacked tile.
        survives("a place tile", 20_000, { damagedBytes(good) }) { bytes ->
            assertTrue(VelaPlacesArchiveSearch.decodePlaces(bytes, 14, tile.first, tile.second).all { it.point.isValid() && it.name.length <= 160 })
            PmtilesReader.layerNames(bytes)
        }
    }
}
