package com.waypoint.app

import androidx.car.app.HostInfo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Needs a phone with Android Auto installed, because only Google can sign that app. */
@RunWith(AndroidJUnit4::class)
class CarHostSignatureTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    @Test fun signedAndroidAutoHostIsAllowed() {
        val context = instrumentation.targetContext
        val validator = waypointHostValidator(context)
        val host = context.packageManager.getApplicationInfo("com.google.android.projection.gearhead", 0)
        val other = context.packageManager.getApplicationInfo(instrumentation.context.packageName, 0)
        assertTrue("Installed Android Auto host should pass package/signature validation",
            validator.isValidHost(HostInfo(host.packageName, host.uid)))
        assertThrows("Claiming Android Auto's package with a different UID must fail",
            IllegalStateException::class.java) {
            validator.isValidHost(HostInfo(host.packageName, other.uid))
        }
    }
}
