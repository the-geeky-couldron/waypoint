package com.waypoint.app

import javax.net.ssl.SSLContext
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertTrue
import org.junit.Test

/** Run on Android 8 or 9 as well as a current release: older platforms need the bundled provider. */
class ModernTlsTest {
    @Test fun defaultTlsContextOffersTls13() {
        val context = SSLContext.getInstance("TLS").apply { init(null, null, null) }
        val protocols = context.defaultSSLParameters.protocols.toList()
        assertTrue("${context.provider.name}: $protocols", "TLSv1.3" in protocols)
    }

    /** Live-provider check with public London landmarks, never device GPS. */
    @Test fun bothRoutingProvidersCompleteTheirHandshake() = runBlocking {
        val from = Coordinate(51.5079, -.1684)
        val to = Coordinate(51.5033, -.1195)
        for (mode in listOf(TravelMode.CAR, TravelMode.BICYCLE))
            assertTrue(withTimeout(60_000) { MapRepository().route(from, to, mode) }.meters > 1000)
    }
}
