package com.waypoint.app

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.widget.Toast
import androidx.annotation.StringRes
import androidx.core.content.ContextCompat

/** Text for code outside a screen. Before Android 13 only activities follow the in-app language by themselves. */
internal fun Context.appText(@StringRes id: Int, vararg args: Any): String =
    ContextCompat.getContextForLanguage(this).getString(id, *args)

/** An error with a translated explanation. Its own message stays English, for logs and tests. */
internal interface UserFacing {
    @get:StringRes val textId: Int
    val textArgs: List<Any> get() = emptyList()
}

internal fun Throwable.userText(context: Context, @StringRes fallback: Int): String =
    if (this is UserFacing) context.appText(textId, *textArgs.toTypedArray()) else message ?: context.appText(fallback)

/** Opens a link or settings page, or says that nothing on this phone can. */
internal fun Context.openOrExplain(intent: Intent): Boolean = try {
    startActivity(intent)
    true
} catch (_: ActivityNotFoundException) {
    explainNothingOpened()
} catch (_: SecurityException) {
    explainNothingOpened()
}

private fun Context.explainNothingOpened(): Boolean {
    Toast.makeText(this, getString(R.string.open_unavailable), Toast.LENGTH_LONG).show()
    return false
}

internal fun Context.openWebPage(url: String): Boolean =
    openOrExplain(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))

internal fun Context.openAppSettings(): Boolean =
    openOrExplain(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
