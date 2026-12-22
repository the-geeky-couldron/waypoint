package com.waypoint.app

import android.os.Build
import android.util.Log
import java.security.Security
import org.conscrypt.Conscrypt

/**
 * Android enables TLS 1.3 by default only from Android 10. The public routing servers accept nothing older,
 * so on Android 8 and 9 every route request ended in "Handshake failed". Those releases use the bundled
 * Conscrypt instead; certificates are still checked against the phone's own trust store.
 */
internal object ModernTls {
    /** Call before the first network client is created: OkHttp picks its TLS provider once. */
    fun install() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return
        try {
            Security.insertProviderAt(Conscrypt.newProvider(), 1)
        } catch (error: Exception) {
            Log.w("WaypointTls", "Bundled TLS provider unavailable", error)
        } catch (error: LinkageError) {
            // Keep the platform provider: the app still works with servers that accept TLS 1.2.
            Log.w("WaypointTls", "Bundled TLS library could not be loaded", error)
        }
    }
}
